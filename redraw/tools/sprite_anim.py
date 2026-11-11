#!/usr/bin/env python3
"""精灵高清化：序列帧服务客户端 + 漂移校验 + 原版落位还原。

为什么需要这个文件
------------------
序列帧服务（8800 `/sprite/animate`）产出的是**统一的 448/576×1152 画布、
按髋部中线水平对齐、按脚底竖直对齐**的帧。而原版 Cha.JVG 每一帧都是
**各自的裁切框**（41×111、40×116…）外加 `x_off / y_off` 落位偏移。
两者不能直接互换：直接把服务产物贴回游戏会整体错位、比例失真。

本文件的职责：
  1. `animate()`     提交/轮询精灵任务，落盘原始帧与 meta
  2. `drift_report()` 逐帧量化漂移（髋宽、身高、质心、面积、脚底），
                     给出阈值判定 —— 这是「严格要求漂移问题」的度量依据
  3. `fit_to_original()` 把服务产物按原版帧的 bbox 缩放并写回原版 x_off/y_off，
                     保证游戏内**尺寸与落点逐帧不变**

用法
----
    import sys; sys.path.insert(0, 'redraw/tools')
    import sprite_anim as SA

    job = SA.animate('ref.png', 'outdir', action='walk', sizes=[64,96])
    rep = SA.drift_report(job, size=96)
    print(SA.drift_summary(rep))
    SA.fit_to_original(job, 'jvg/Cha', block=147, frames=[36,37,38], size=96, out_dir='...')
"""
import base64
import json
import os
import sys
import time
import urllib.request

import numpy as np
from PIL import Image

GW_BASE = os.environ.get('LAN_GW_BASE', 'http://192.168.101.9:8800')
GW_TOKEN = os.environ.get('GATEWAY_TOKEN', '')
PROJ = os.environ.get('TKS_PROJ', '/Users/tianzuoxin/Desktop/sanguo')

# ── 漂移阈值（依据原版精灵实测分布定的，不是拍脑袋）───────────────
# 原版 Cha 同组相邻帧的髋宽/身高波动通常在 ±4% 以内；超过就是肉眼可见的"抽"。
DRIFT_LIMITS = dict(
    height=0.06,    # 身高相对中位数的最大偏差
    hip=0.10,       # 髋部宽度相对中位数的最大偏差
    centroid=0.035, # 质心相对身高的最大偏移
    area=0.18,      # 剪影面积相对中位数的最大偏差
)


# ─────────────────────────── 网关 ───────────────────────────
def _post(path, payload, timeout=900):
    req = urllib.request.Request(GW_BASE + path, data=json.dumps(payload).encode(),
                                 headers={'Content-Type': 'application/json'})
    if GW_TOKEN:
        req.add_header('Authorization', 'Bearer ' + GW_TOKEN)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def _get(path, timeout=120):
    req = urllib.request.Request(GW_BASE + path)
    if GW_TOKEN:
        req.add_header('Authorization', 'Bearer ' + GW_TOKEN)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def health():
    return _get('/health')


def actions():
    return _get('/sprite/actions')


def job_status(job_id):
    return _get('/sprite/jobs/' + job_id)


# ──────────────────────── 提交 / 轮询 ────────────────────────
def animate(ref_path, out_dir, action=None, poses=None, sizes=(64, 96),
            seed=20261111, steps=16, consistency=True,
            width=None, height=None, fps=None, loop=None,
            timeout=3600, poll=10, verbose=True):
    """提交精灵任务并阻塞到完成，产物落盘，返回 job dict（含 result 与本地路径）。

    seed 必须固定且不要传 -1：帧间一致性完全依赖同一个 seed。
    """
    payload = dict(ref_image=base64.b64encode(open(ref_path, 'rb').read()).decode(),
                   sizes=list(sizes), seed=int(seed), steps=int(steps),
                   consistency=bool(consistency))
    if action:
        payload['action'] = action
    if poses:
        payload['poses'] = poses
    if width:
        payload['width'] = int(width)
    if height:
        payload['height'] = int(height)
    if fps:
        payload['fps'] = int(fps)
    if loop is not None:
        payload['loop'] = bool(loop)

    sub = _post('/sprite/animate', payload, timeout=180)
    job_id = sub['job_id']
    if verbose:
        print('submitted %s  action=%s frames=%s sizes=%s seed=%s'
              % (job_id, sub.get('action'), sub.get('frames'), sub.get('sizes'), seed), flush=True)

    t0 = time.time()
    while True:
        st = job_status(job_id)
        if st.get('status') in ('done', 'error'):
            break
        if time.time() - t0 > timeout:
            raise TimeoutError('sprite job %s timed out after %ds' % (job_id, timeout))
        if verbose:
            p = st.get('progress') or {}
            print('  %s %s/%s %s' % (st.get('status'), p.get('done'), p.get('total'),
                                     p.get('refining') or ''), flush=True)
        time.sleep(poll)

    if st.get('status') == 'error':
        raise RuntimeError('sprite job %s failed: %s' % (job_id, st.get('error')))

    _dump(job_id, st, out_dir)
    if verbose:
        print('done %s in %.0fs -> %s' % (job_id, time.time() - t0, out_dir), flush=True)
    return st


def _dump(job_id, st, out_dir):
    """把帧、图集、meta 落盘，返回带本地路径的 st（就地补 _local）。"""
    os.makedirs(out_dir, exist_ok=True)
    res = st.get('result') or {}
    frames_dir = os.path.join(out_dir, 'frames')
    sheets_dir = os.path.join(out_dir, 'sheets')
    os.makedirs(frames_dir, exist_ok=True)
    os.makedirs(sheets_dir, exist_ok=True)

    local = {'frames': {}, 'sheets': {}, 'meta': {}}
    for size, arr in (res.get('frames') or {}).items():
        paths = []
        for i, b64 in enumerate(arr):
            p = os.path.join(frames_dir, '%s_%02d.png' % (size, i))
            open(p, 'wb').write(base64.b64decode(b64))
            paths.append(p)
        local['frames'][size] = paths
    for size, b64 in (res.get('sheets') or {}).items():
        meta = (res.get('meta') or {}).get(size) or {}
        name = meta.get('image') or ('sheet_%s.png' % size)
        p = os.path.join(sheets_dir, name)
        open(p, 'wb').write(base64.b64decode(b64))
        local['sheets'][size] = p
    local['meta'] = res.get('meta') or {}
    st['_local'] = local
    st['_job_id'] = job_id
    with open(os.path.join(out_dir, 'job.json'), 'w') as f:
        json.dump({k: v for k, v in st.items() if k != 'result'}, f,
                  ensure_ascii=False, indent=1)
    # result 里的 base64 太大，meta/stats 单独存
    with open(os.path.join(out_dir, 'meta.json'), 'w') as f:
        json.dump({'job_id': job_id, 'action': res.get('action'),
                   'fps': res.get('fps'), 'loop': res.get('loop'),
                   'sizes': res.get('sizes'), 'seed': res.get('seed'),
                   'stats': res.get('stats'), 'meta': res.get('meta')}, f,
                  ensure_ascii=False, indent=1)
    return st


# ──────────────────────── 漂移度量 ────────────────────────
def _silhouette(img):
    a = np.array(img.convert('RGBA'))[:, :, 3]
    return a > 16


def frame_metrics(img):
    """测一帧的几何量：身高、髋宽、质心、面积、脚底 y、水平中线。"""
    m = _silhouette(img)
    if not m.any():
        return None
    ys, xs = np.nonzero(m)
    top, bot = ys.min(), ys.max()
    h = bot - top + 1
    left, right = xs.min(), xs.max()
    # 髋部：自脚底向上 40%–52% 身高之间，剪影的水平宽度（取中位）
    hip_lo = int(bot - h * 0.52)
    hip_hi = int(bot - h * 0.40)
    widths = []
    for y in range(max(top, hip_lo), min(bot, hip_hi) + 1):
        row = np.nonzero(m[y])[0]
        if row.size:
            widths.append(row.max() - row.min() + 1)
    hip = float(np.median(widths)) if widths else 0.0
    # 质心（相对剪影框，归一化到身高）
    cy = float(ys.mean())
    cx = float(xs.mean())
    return dict(
        height=int(h), width=int(right - left + 1),
        hip=hip, area=int(m.sum()),
        top=int(top), bottom=int(bot), left=int(left), right=int(right),
        cx=cx, cy=cy,
        cx_rel=(cx - (left + right) / 2.0) / h,
        cy_rel=(cy - top) / h,
    )


def drift_report(job_or_dir, size=None):
    """逐帧算几何量并给出相对中位数的偏差。返回 list[dict]。"""
    local = _local_from(job_or_dir)
    size = str(size) if size is not None else list(local['frames'].keys())[0]
    paths = local['frames'][size]
    metas = (local['meta'].get(size) or {}).get('frames') or []
    rows = []
    for i, p in enumerate(paths):
        im = Image.open(p).convert('RGBA')
        m = frame_metrics(im)
        if m is None:
            continue
        m['index'] = i
        m['name'] = metas[i]['name'] if i < len(metas) else str(i)
        m['trim'] = metas[i].get('trim') if i < len(metas) else None
        rows.append(m)
    if not rows:
        return rows
    med = {k: float(np.median([r[k] for r in rows])) for k in ('height', 'hip', 'area')}
    med_cx = float(np.median([r['cx_rel'] for r in rows]))
    for r in rows:
        r['d_height'] = (r['height'] - med['height']) / med['height'] if med['height'] else 0.0
        r['d_hip'] = (r['hip'] - med['hip']) / med['hip'] if med['hip'] else 0.0
        r['d_area'] = (r['area'] - med['area']) / med['area'] if med['area'] else 0.0
        r['d_centroid'] = abs(r['cx_rel'] - med_cx)
        r['flags'] = []
        if abs(r['d_height']) > DRIFT_LIMITS['height']:
            r['flags'].append('height')
        if abs(r['d_hip']) > DRIFT_LIMITS['hip']:
            r['flags'].append('hip')
        if abs(r['d_area']) > DRIFT_LIMITS['area']:
            r['flags'].append('area')
        if r['d_centroid'] > DRIFT_LIMITS['centroid']:
            r['flags'].append('centroid')
    return rows


def drift_summary(rows):
    """人类可读的漂移报告；bad = 有任一帧越界。"""
    if not rows:
        return {'bad': True, 'text': 'no frames measured'}
    lines = ['idx  name      H    hip   area    dH%    dHip%  dArea%  dcx     flags']
    bad = []
    for r in rows:
        lines.append('%-4d %-9s %-4d %-5.0f %-7d %+6.1f %+6.1f %+6.1f  %.4f  %s' % (
            r['index'], r['name'], r['height'], r['hip'], r['area'],
            r['d_height'] * 100, r['d_hip'] * 100, r['d_area'] * 100,
            r['d_centroid'], ','.join(r['flags']) or 'ok'))
        if r['flags']:
            bad.append(r['index'])
    return {'bad': bool(bad), 'bad_frames': bad, 'text': '\n'.join(lines)}


def _local_from(job_or_dir):
    if isinstance(job_or_dir, dict) and '_local' in job_or_dir:
        return job_or_dir['_local']
    d = str(job_or_dir)
    meta_p = os.path.join(d, 'meta.json')
    if not os.path.exists(meta_p):
        raise FileNotFoundError('no meta.json under %s' % d)
    meta = json.load(open(meta_p))
    frames_dir = os.path.join(d, 'frames')
    local = {'frames': {}, 'sheets': {}, 'meta': meta.get('meta') or {}}
    for f in sorted(os.listdir(frames_dir)):
        if not f.endswith('.png'):
            continue
        size = f.split('_')[0]
        local['frames'].setdefault(size, []).append(os.path.join(frames_dir, f))
    for size in local['frames']:
        local['frames'][size].sort()
    return local


# ─────────────── 还原到原版：尺寸 + 落位偏移 ───────────────
def fit_to_original(frame_paths, source_frames, out_dir, prefix='hd',
                    scale=None, keep_aspect=True):
    """把服务帧按原版每帧的 bbox 缩放，并写回原版 x_off / y_off。

    source_frames: [{'png':..., 'w':..., 'h':..., 'x_off':..., 'y_off':...}, ...]
    返回 manifest 条目列表（含 out/x_off/y_off/out_size）。

    为什么逐帧缩放而不是全组一个缩放：
      原版每帧的裁切框本身就在变（步行时手臂前后摆动会改变 bbox 宽度），
      如果强行统一缩放，还原到原版坐标后反而比原版多出「呼吸式」的尺寸抖动。
      逐帧贴合原版 bbox 可保证游戏内**每帧的落位与尺寸与原版逐像素一致**，
      服务产物只负责"长得像"。
    """
    os.makedirs(out_dir, exist_ok=True)
    rows = []
    for i, (fp, src) in enumerate(zip(frame_paths, source_frames)):
        im = Image.open(fp).convert('RGBA')
        bbox = im.split()[3].getbbox()
        if bbox:
            im = im.crop(bbox)
        tw = int(round(src['w'] * (scale or 1)))
        th = int(round(src['h'] * (scale or 1)))
        if keep_aspect:
            # 等比缩到能放进目标框，再居中补透明边——绝不非等比拉伸
            r = min(tw / im.width, th / im.height)
            nw, nh = max(1, int(round(im.width * r))), max(1, int(round(im.height * r)))
        else:
            nw, nh = tw, th
        body = im.resize((nw, nh), Image.LANCZOS)
        canvas = Image.new('RGBA', (tw, th), (0, 0, 0, 0))
        canvas.alpha_composite(body, ((tw - nw) // 2, th - nh))
        # 原版落位：x_off/y_off 是相对实体锚点的左上角偏移
        out = os.path.join(out_dir, '%s_%04d.png' % (prefix, i))
        canvas.save(out, optimize=True)
        rows.append(dict(index=i, out=os.path.basename(out),
                         out_size=[tw, th],
                         x_off=int(src['x_off']), y_off=int(src['y_off']),
                         scale=scale, source=src.get('png'),
                         aspect=round(nw / nh, 4)))
    return rows


def hud_sheet(paths, out, labels=None, cols=None, scale=1, bg=(245, 245, 248, 255)):
    """把若干帧拼成一张对照图，便于肉眼验收。"""
    ims = [Image.open(p).convert('RGBA') for p in paths]
    n = len(ims)
    cols = cols or n
    rows = (n + cols - 1) // cols
    cw = max(i.width for i in ims) * scale
    ch = max(i.height for i in ims) * scale
    sheet = Image.new('RGBA', (cols * (cw + 8) + 8, rows * (ch + 22) + 8), bg)
    from PIL import ImageDraw
    dr = ImageDraw.Draw(sheet)
    for k, im in enumerate(ims):
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        x = 8 + (k % cols) * (cw + 8)
        y = 8 + (k // cols) * (ch + 22)
        sheet.alpha_composite(big, (x, y + (ch - big.height)))
        dr.text((x + 2, y + ch + 4), (labels[k] if labels else str(k)), fill=(30, 30, 30, 255))
    sheet.save(out)
    return out


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'health'
    if cmd == 'health':
        print(json.dumps(health(), ensure_ascii=False, indent=1)[:1500])
    elif cmd == 'actions':
        print(json.dumps(actions(), ensure_ascii=False, indent=1))
    elif cmd == 'drift':
        rows = drift_report(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
        print(drift_summary(rows)['text'])


# ───────────────── 帧内结构缺陷（重影 / 叠人）检测 ─────────────────
# 背景：job d68ea9cac8ea 的 walk_4..walk_8 把同一个角色在一帧里上下叠成两个人。
# 只查帧高查不出来（1151 vs 中位 1122），必须查**帧内的纵向结构**。
#
# 有效信号是"轮廓的纵向自相似"：把逐行剪影宽度按身高归一化后，
# 与自身向下平移若干像素的版本做相关。叠人时上半身和下半身是同一个角色的两遍，
# 归一化轮廓几乎重合 → 相关系数高。实测：
#   南华叠人帧 f7 = 0.746；同组正常帧 0.14–0.45；主角正常帧全部 0.21–0.29。
# 单用"宽团数"会把正常的分腿误判（腿间也是两块），所以两者取 AND 更稳：
# 只有"自相似高"且"中段出现多个宽团"才报叠影。

def _vprofile(img):
    m = _silhouette(img)
    if not m.any():
        return None, 0
    ys, xs = np.nonzero(m)
    top, bot = int(ys.min()), int(ys.max())
    h = bot - top + 1
    w = np.zeros(h, dtype=np.float64)
    for y in range(top, bot + 1):
        row = np.nonzero(m[y])[0]
        w[y - top] = (row.max() - row.min() + 1) if row.size else 0
    return w / max(h, 1), h


def doubling_score(img, sim_thr=0.55, blocks_thr=2):
    """返回 (score, detail)。score=1.0 表示判定为叠人。"""
    w, h = _vprofile(img)
    if w is None or h < 40:
        return 0.0, {}
    n = len(w)
    best_c, best_shift = 0.0, 0
    for shift in range(int(n * 0.15), int(n * 0.55)):
        a, b = w[:n - shift], w[shift:]
        if len(a) < 20:
            break
        c = float(np.corrcoef(a, b)[0, 1])
        if not np.isnan(c) and c > best_c:
            best_c, best_shift = c, shift

    # 中段宽团数（辅助判据，单独用会误判分腿）
    lo, hi = int(n * 0.25), int(n * 0.85)
    seg = w[lo:hi] * h
    peak = float(seg.max()) if seg.size else 0.0
    blocks = 0
    prev = False
    if peak > 0:
        for v in (seg > peak * 0.62):
            if v and not prev:
                blocks += 1
            prev = v
    detail = dict(height=h, selfsim=round(best_c, 3), sim_shift=best_shift,
                  wide_blocks=blocks)
    score = 1.0 if (best_c >= sim_thr and blocks >= blocks_thr) else 0.0
    return score, detail


def structure_report(job_or_dir, size=None):
    """逐帧查叠影/重影，返回 (ok, rows, bad)。"""
    local = _local_from(job_or_dir)
    size = str(size) if size is not None else list(local['frames'].keys())[0]
    paths = local['frames'][size]
    rows, bad = [], []
    for i, p in enumerate(paths):
        s, det = doubling_score(Image.open(p).convert('RGBA'))
        det['index'] = i
        det['score'] = round(s, 3)
        det['suspicious'] = s > 0.5
        if det['suspicious']:
            bad.append(i)
        rows.append(det)
    return (not bad, rows, bad)
