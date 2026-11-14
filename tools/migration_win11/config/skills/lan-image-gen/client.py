"""Client for the LAN unified API gateway (image + speech + sprite) and feedback-api.

Gateway  : http://192.168.101.9:8800
           /generate /edit /tts /sprite/animate /sprite/jobs /sprite/actions ...
Feedback : http://192.168.101.9:8900
           caller-driven improvement sessions (issue -> agent round -> follow-ups)

Only the standard library is used — no requests / websockets dependency.
"""
import base64
import json
import os
import socket
import struct
import time
import urllib.error
import urllib.parse
import urllib.request

BASE = os.environ.get('LAN_GW_BASE', 'http://192.168.101.9:8800')
TOKEN = os.environ.get('GATEWAY_TOKEN', '')
FEEDBACK_BASE = os.environ.get('FEEDBACK_BASE', 'http://192.168.101.9:8900')
FEEDBACK_TOKEN = os.environ.get('FEEDBACK_TOKEN', 'db0740b8059bdd6b32a52de2659b32f6')


def _request(method, path, payload=None, timeout=60, base=None, token=None):
    data = json.dumps(payload).encode() if payload is not None else None
    req = urllib.request.Request((base or BASE) + path, data=data, method=method)
    if data is not None:
        req.add_header('Content-Type', 'application/json')
    tok = TOKEN if token is None else token
    if tok:
        req.add_header('Authorization', 'Bearer ' + tok)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.loads(r.read() or b'{}')
    except urllib.error.HTTPError as e:
        body = e.read().decode('utf-8', 'replace')
        raise RuntimeError('%s %s -> HTTP %d: %s' % (method, path, e.code, body[:800])) from None


def _post(path, payload, timeout=700):
    return _request('POST', path, payload, timeout)


def _get(path, timeout=60):
    return _request('GET', path, None, timeout)


# ---------------------------------------------------------------- image

def _save_images(resp, out):
    b64 = resp['images'][0]
    with open(out, 'wb') as f:
        f.write(base64.b64decode(b64))
    return out, resp.get('seed'), (resp.get('width'), resp.get('height'))


def generate(prompt, out, width=1024, height=1024, seed=-1, steps=15, timeout=700):
    """Text to image. `prompt` must be a FULL scene caption (100-350 words)."""
    r = _post('/generate', {'prompt': prompt, 'width': width, 'height': height,
                            'seed': seed, 'steps': steps}, timeout=timeout)
    return _save_images(r, out)


def edit(prompt, images, out, width=None, height=None, seed=-1, steps=16, timeout=700):
    """Image to image. `images` = 1-10 local paths; refer to them as
    'the first image', 'the second image' ... in the prompt."""
    payload = {'prompt': prompt,
               'images': [base64.b64encode(open(p, 'rb').read()).decode()
                          for p in images],
               'seed': seed, 'steps': steps}
    if width:
        payload['width'] = width
    if height:
        payload['height'] = height
    r = _post('/edit', payload, timeout=timeout)
    return _save_images(r, out)


# ---------------------------------------------------------------- sprite

def sprite_actions(timeout=30):
    """Built-in actions: frame count, fps, loop, canvas and pose names."""
    return _get('/sprite/actions', timeout=timeout)


def sprite_jobs(timeout=30):
    """The 20 most recent sprite jobs."""
    return _get('/sprite/jobs', timeout=timeout)


def sprite_job(job_id, timeout=30):
    return _get('/sprite/jobs/' + str(job_id), timeout=timeout)


def save_sprite_result(job_id, out, job=None):
    """Write frames/<size>/, sheets/, meta/ and job.json under `out`."""
    job = job or sprite_job(job_id)
    res = job.get('result') or {}
    action = res.get('action') or str(job_id)
    os.makedirs(out, exist_ok=True)
    written = {'frames': {}, 'sheets': {}, 'meta': {}}

    for size, frames in (res.get('frames') or {}).items():
        d = os.path.join(out, 'frames', str(size))
        os.makedirs(d, exist_ok=True)
        meta = (res.get('meta') or {}).get(str(size)) or {}
        names = [f.get('name') for f in meta.get('frames', [])]
        for i, b64 in enumerate(frames):
            name = names[i] if i < len(names) and names[i] else 'frame_%02d' % i
            p = os.path.join(d, name + '.png')
            with open(p, 'wb') as f:
                f.write(base64.b64decode(b64))
            written['frames'].setdefault(str(size), []).append(p)

    for size, b64 in (res.get('sheets') or {}).items():
        d = os.path.join(out, 'sheets')
        os.makedirs(d, exist_ok=True)
        meta = (res.get('meta') or {}).get(str(size)) or {}
        name = meta.get('image') or ('%s_%s.png' % (action, size))
        p = os.path.join(d, name)
        with open(p, 'wb') as f:
            f.write(base64.b64decode(b64))
        written['sheets'][str(size)] = p

    for size, meta in (res.get('meta') or {}).items():
        d = os.path.join(out, 'meta')
        os.makedirs(d, exist_ok=True)
        p = os.path.join(d, '%s_%s.json' % (action, size))
        with open(p, 'w') as f:
            json.dump(meta, f, ensure_ascii=False, indent=1)
        written['meta'][str(size)] = p

    summary = {k: v for k, v in job.items() if k != 'result'}
    summary['result'] = {k: v for k, v in res.items() if k not in ('frames', 'sheets')}
    with open(os.path.join(out, 'job.json'), 'w') as f:
        json.dump(summary, f, ensure_ascii=False, indent=1)
    return written


def sprite_animate(ref_image, out=None, action=None, poses=None, sizes=(128,),
                   seed=20261110, steps=16, width=None, height=None,
                   fps=None, loop=None, consistency=True,
                   timeout=3600, interval=10, verbose=True, on_progress=None):
    """One-click frame sequence: submit + poll + optionally save the result.

    ref_image : local PNG/JPG path of a standing full-body character.
    action    : idle / walk / attack / hit / death  (or pass `poses`).
    poses     : [{'name': 'run_1', 'pose': 'english pose description'}, ...] (1-24).
    sizes     : export sizes in px (8-256), default [128].
    timeout   : whole-job budget in seconds (each frame takes ~45-90 s).

    Returns {'job_id', 'status', 'result', 'saved'}.
    """
    if not action and not poses:
        raise ValueError('pass action= or poses=')
    if poses is not None and not 1 <= len(poses) <= 24:
        raise ValueError('poses must contain 1-24 entries')
    payload = {
        'ref_image': base64.b64encode(open(ref_image, 'rb').read()).decode(),
        'sizes': list(sizes), 'seed': seed, 'steps': steps,
        'consistency': consistency,
    }
    if action:
        payload['action'] = action
    if poses:
        payload['poses'] = poses
    for key, value in (('width', width), ('height', height),
                       ('fps', fps), ('loop', loop)):
        if value is not None:
            payload[key] = value

    sub = _post('/sprite/animate', payload, timeout=60)
    job_id = sub['job_id']
    if verbose:
        print('[sprite] queued %s action=%s frames=%s sizes=%s'
              % (job_id, sub.get('action'), sub.get('frames'), sub.get('sizes')), flush=True)

    deadline = time.time() + timeout
    last = None
    job = sub
    while True:
        job = sprite_job(job_id)
        status = job.get('status')
        if status in ('done', 'error'):
            break
        prog = job.get('progress') or {}
        line = '%s %s/%s' % (status, prog.get('done', '?'), prog.get('total', '?'))
        if prog.get('refining'):
            line += ' refining=%s' % prog['refining']
        if verbose and line != last:
            print('[sprite] ' + line, flush=True)
            last = line
        if on_progress:
            on_progress(job)
        if time.time() > deadline:
            raise TimeoutError('sprite job %s exceeded %ss' % (job_id, timeout))
        time.sleep(interval)

    if job.get('status') != 'done':
        raise RuntimeError('sprite job %s failed: %s' % (job_id, job.get('error')))
    if verbose:
        print('[sprite] done in %.1fs' % (job.get('elapsed') or 0), flush=True)
    saved = save_sprite_result(job_id, out, job) if out else None
    return {'job_id': job_id, 'status': 'done', 'result': job.get('result'), 'saved': saved}


# ---------------------------------------------------------------- feedback

def feedback_start(issue, target='sprite', context=None, auto_start=True, timeout=30):
    return _request('POST', '/sessions', {
        'issue': issue, 'target': target,
        'context': context or {}, 'auto_start': auto_start,
    }, timeout, FEEDBACK_BASE, FEEDBACK_TOKEN)


def feedback_status(session_id, since=0, timeout=30):
    return _request('GET', '/sessions/%s?since=%d' % (session_id, since),
                    None, timeout, FEEDBACK_BASE, FEEDBACK_TOKEN)


def feedback_delete(session_id, timeout=30):
    return _request('DELETE', '/sessions/' + session_id, None, timeout,
                    FEEDBACK_BASE, FEEDBACK_TOKEN)


class _WS:
    """Minimal RFC6455 text-frame client (stdlib only)."""

    def __init__(self, url, timeout=30):
        u = urllib.parse.urlsplit(url)
        host, port = u.hostname, u.port or 80
        self.sock = socket.create_connection((host, port), timeout=timeout)
        self.sock.settimeout(timeout)
        self._buf = b''
        key = base64.b64encode(os.urandom(16)).decode()
        path = u.path + ('?' + u.query if u.query else '')
        req = ('GET %s HTTP/1.1\r\nHost: %s:%d\r\nUpgrade: websocket\r\n'
               'Connection: Upgrade\r\nSec-WebSocket-Key: %s\r\n'
               'Sec-WebSocket-Version: 13\r\n\r\n' % (path, host, port, key))
        self.sock.sendall(req.encode())
        head = b''
        while b'\r\n\r\n' not in head:
            chunk = self.sock.recv(4096)
            if not chunk:
                raise ConnectionError('websocket handshake dropped')
            head += chunk
        status = head.split(b'\r\n', 1)[0]
        if b' 101 ' not in status:
            raise ConnectionError('websocket handshake: ' + status.decode('latin-1'))
        self._buf = head.split(b'\r\n\r\n', 1)[1]

    def _read(self, n):
        buf = b''
        if self._buf:
            buf, self._buf = self._buf[:n], self._buf[n:]
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError('websocket connection lost')
            buf += chunk
        return buf

    def _send_frame(self, opcode, data):
        mask = os.urandom(4)
        n = len(data)
        if n < 126:
            head = bytes([0x80 | opcode, 0x80 | n])
        elif n < 65536:
            head = bytes([0x80 | opcode, 0x80 | 126]) + struct.pack('>H', n)
        else:
            head = bytes([0x80 | opcode, 0x80 | 127]) + struct.pack('>Q', n)
        masked = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
        self.sock.sendall(head + mask + masked)

    def send_json(self, obj):
        self._send_frame(0x1, json.dumps(obj, ensure_ascii=False).encode())

    def recv_json(self, timeout=None):
        if timeout is not None:
            self.sock.settimeout(timeout)
        fragments = []
        while True:
            b1, b2 = self._read(2)
            fin, opcode = b1 & 0x80, b1 & 0x0F
            masked, n = b2 & 0x80, b2 & 0x7F
            if n == 126:
                n = struct.unpack('>H', self._read(2))[0]
            elif n == 127:
                n = struct.unpack('>Q', self._read(8))[0]
            mask = self._read(4) if masked else b'\x00' * 4
            data = self._read(n) if n else b''
            if masked:
                data = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
            if opcode == 0x8:
                raise ConnectionError('websocket closed by server')
            if opcode == 0x9:
                self._send_frame(0xA, data)
                continue
            if opcode == 0xA:
                continue
            fragments.append(data)
            if fin:
                return json.loads(b''.join(fragments).decode('utf-8', 'replace'))

    def close(self):
        try:
            self._send_frame(0x8, b'')
        except Exception:
            pass
        try:
            self.sock.close()
        except Exception:
            pass


def _feedback_poll(session_id, timeout, verbose, on_event):
    since, last_result = 0, None
    deadline = time.time() + timeout
    while time.time() < deadline:
        st = feedback_status(session_id, since)
        for ev in st.get('events', []):
            since = max(since, ev.get('seq', since))
            if on_event:
                on_event(ev)
            if ev.get('type') == 'round_result':
                last_result = ev.get('result')
            elif verbose and ev.get('type') == 'assistant' and ev.get('text'):
                print(ev['text'], flush=True)
        if st.get('status') in ('idle', 'error'):
            return {'session_id': session_id, 'result': last_result}
        time.sleep(5)
    raise TimeoutError('feedback session %s timed out' % session_id)


def feedback(issue, target='sprite', context=None, followups=None, timeout=1800,
             verbose=True, on_event=None, delete=False):
    """Submit an issue to the improvement service and stream the agent's work.

    `issue`     : what is wrong / what should change (plain text, be specific).
    `target`    : image / edit / sprite / tts / gateway / other.
    `followups` : chat messages sent after each round (multi-round negotiation).
    `delete`    : DELETE the session when finished (default keeps it for review).

    Returns {'session_id', 'result'} where result is the last round's final text.
    """
    session = feedback_start(issue, target=target, context=context)
    sid = session['session_id']
    pending = list(followups or [])
    ws_base = FEEDBACK_BASE.replace('https://', 'wss://').replace('http://', 'ws://')
    ws_url = '%s/ws/%s?token=%s&since=0' % (
        ws_base, sid, urllib.parse.quote(FEEDBACK_TOKEN, safe=''))
    if verbose:
        print('[feedback] session %s target=%s' % (sid, target), flush=True)

    try:
        ws = _WS(ws_url)
    except Exception as e:
        if pending:
            raise RuntimeError('feedback websocket unavailable: %s' % e)
        if verbose:
            print('[feedback] websocket unavailable (%s), falling back to polling' % e, flush=True)
        return _feedback_poll(sid, timeout, verbose, on_event)

    last_result = None
    deadline = time.time() + timeout
    try:
        ws.send_json({'type': 'ping'})
        while time.time() < deadline:
            try:
                ev = ws.recv_json(timeout=max(5, min(120, deadline - time.time())))
            except socket.timeout:
                continue
            if on_event:
                on_event(ev)
            kind = ev.get('type')
            if kind == 'assistant' and verbose and (ev.get('text') or '').strip():
                print(ev['text'], flush=True)
            elif kind == 'tool_use' and verbose:
                print('[tool] %s' % ev.get('name'), flush=True)
            elif kind == 'round_start' and verbose:
                print('--- round %s ---' % ev.get('round'), flush=True)
            elif kind == 'round_result':
                last_result = ev.get('result')
            elif kind == 'error' and verbose:
                print('[error] ' + json.dumps(ev, ensure_ascii=False), flush=True)
            elif kind == 'round_end':
                if pending:
                    msg = pending.pop(0)
                    ws.send_json({'type': 'message', 'text': msg})
                    if verbose:
                        print('>>> ' + msg, flush=True)
                else:
                    break
    finally:
        ws.close()
        if delete:
            try:
                feedback_delete(sid)
            except Exception:
                pass
    return {'session_id': sid, 'result': last_result}


# ---------------------------------------------------------------- misc

def health(timeout=60):
    return _get('/health', timeout)


def speakers(timeout=30):
    return _get('/speakers', timeout)


def unload(timeout=120):
    """Free VRAM on both engines. Normally unnecessary — engines swap
    each other out automatically before each request."""
    return _post('/unload', {}, timeout=timeout)


if __name__ == '__main__':
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else 'health'
    if mode == 'gen':
        print(generate(sys.argv[2], sys.argv[3],
                       int(sys.argv[4]) if len(sys.argv) > 4 else 1024,
                       int(sys.argv[5]) if len(sys.argv) > 5 else 1024))
    elif mode == 'edit':
        print(edit(sys.argv[2], sys.argv[3].split(','), sys.argv[4],
                   int(sys.argv[5]) if len(sys.argv) > 5 else None,
                   int(sys.argv[6]) if len(sys.argv) > 6 else None))
    elif mode == 'tts':
        spk = sys.argv[4] if len(sys.argv) > 4 else 'Vivian'
        lang = sys.argv[5] if len(sys.argv) > 5 else 'Chinese'
        print(tts(sys.argv[2], sys.argv[3], speaker=spk, language=lang))
    elif mode == 'sprite':
        action = sys.argv[4] if len(sys.argv) > 4 else 'idle'
        sizes = [int(x) for x in sys.argv[5].split(',')] if len(sys.argv) > 5 else [128]
        r = sprite_animate(sys.argv[2], sys.argv[3], action=action, sizes=sizes)
        print(json.dumps({'job_id': r['job_id'], 'status': r['status'], 'saved': r['saved']},
                         ensure_ascii=False, indent=1))
    elif mode == 'sprite-custom':
        poses = json.load(open(sys.argv[4]))
        sizes = [int(x) for x in sys.argv[5].split(',')] if len(sys.argv) > 5 else [128]
        r = sprite_animate(sys.argv[2], sys.argv[3], poses=poses, sizes=sizes)
        print(json.dumps({'job_id': r['job_id'], 'status': r['status'], 'saved': r['saved']},
                         ensure_ascii=False, indent=1))
    elif mode == 'sprite-actions':
        print(json.dumps(sprite_actions(), ensure_ascii=False, indent=1))
    elif mode == 'sprite-jobs':
        print(json.dumps(sprite_jobs(), ensure_ascii=False, indent=1))
    elif mode == 'sprite-job':
        st = sprite_job(sys.argv[2])
        res = st.get('result') or {}
        summary = {k: v for k, v in st.items() if k != 'result'}
        if res:
            summary['result'] = {k: v for k, v in res.items()
                                 if k in ('action', 'fps', 'loop', 'sizes', 'seed', 'stats')}
            summary['result']['frames'] = {k: len(v) for k, v in (res.get('frames') or {}).items()}
        print(json.dumps(summary, ensure_ascii=False, indent=1))
    elif mode == 'feedback':
        target = sys.argv[3] if len(sys.argv) > 3 else 'sprite'
        r = feedback(sys.argv[2], target=target)
        print('\n=== result ===\n' + (r.get('result') or ''))
        print('SESSION_ID ' + r['session_id'])
    elif mode == 'health':
        print(json.dumps(health(), ensure_ascii=False, indent=1))
    elif mode == 'speakers':
        print(json.dumps(speakers(), ensure_ascii=False, indent=1))
    elif mode == 'unload':
        print(unload())
