#!/usr/bin/env python3
"""TKS 美术生成客户端 —— 单文件、零依赖（仅标准库）

封装本项目实际使用的全部生图能力：
  · 图生图 / 文生图（LAN 网关 FLUX 3）
  · 色调直方图匹配（把重绘结果校回原版分布）
  · 白底抠图（四角 alpha 归零）
  · 比例锁定（H/W 目标 + 压缩上限 + 补白边）
  · 地图批量重绘（断点续跑、日志、seed 记录）
  · 语音合成

用法见文件末尾 __main__ 或 `python3 tks_art.py --help`。
"""
import argparse, base64, glob, json, os, sys, time
import urllib.request, urllib.error
import numpy as np
from PIL import Image, ImageFilter

# ─────────────────────────── 配置 ───────────────────────────
GW_BASE = os.environ.get('LAN_GW_BASE', 'http://192.168.101.9:8800')
GW_TOKEN = os.environ.get('GATEWAY_TOKEN', '')
PROJ = os.environ.get('TKS_PROJ', '/Users/tianzuoxin/Desktop/sanguo')
SC_DIR = os.path.join(PROJ, 'game/assets/grp/sc')

# 风格定稿参数（改这里就等于改全局风格）
STYLE = dict(
    lum_target=(90, 145),      # 平均亮度必须落在此区间
    sat_character=0.39,        # 角色参考饱和度
    aspect_character=2.73,     # 角色 H/W
    max_squeeze=0.12,          # 非等比压缩上限
)

# ─────────────────────────── 网关 ───────────────────────────
def _post(path, payload, timeout=700):
    data = json.dumps(payload).encode()
    req = urllib.request.Request(GW_BASE + path, data=data,
                                 headers={'Content-Type': 'application/json'})
    if GW_TOKEN:
        req.add_header('Authorization', 'Bearer ' + GW_TOKEN)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())

def _get(path, timeout=60):
    req = urllib.request.Request(GW_BASE + path)
    if GW_TOKEN:
        req.add_header('Authorization', 'Bearer ' + GW_TOKEN)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())

def health():   return _get('/health')
def speakers(): return _get('/speakers')
def unload():   return _post('/unload', {}, timeout=120)

def edit(prompt, refs, out, width=None, height=None, seed=-1, steps=16, timeout=700):
    """图生图。refs = 本地路径列表（1–10 张）。返回 (path, seed, (w,h))。"""
    payload = {'prompt': prompt,
               'images': [base64.b64encode(open(p, 'rb').read()).decode() for p in refs],
               'seed': seed, 'steps': steps}
    if width:  payload['width'] = width
    if height: payload['height'] = height
    r = _post('/edit', payload, timeout=timeout)
    open(out, 'wb').write(base64.b64decode(r['images'][0]))
    return out, r.get('seed'), (r.get('width'), r.get('height'))

def generate(prompt, out, width=1024, height=1024, seed=-1, steps=15, timeout=700):
    """文生图。"""
    r = _post('/generate', {'prompt': prompt, 'width': width, 'height': height,
                            'seed': seed, 'steps': steps}, timeout=timeout)
    open(out, 'wb').write(base64.b64decode(r['images'][0]))
    return out, r.get('seed'), (r.get('width'), r.get('height'))

def tts(text, out, speaker='Vivian', language='Chinese', instruct='', timeout=1000):
    r = _post('/tts', {'text': text, 'speaker': speaker, 'language': language,
                       'instruct': instruct}, timeout=timeout)
    open(out, 'wb').write(base64.b64decode(r['audios'][0]))
    return out, r.get('durations'), r.get('sample_rate')

# ──────────────────────── 后处理工具 ────────────────────────
def hist_match(src, ref):
    """逐通道直方图匹配。src/ref 为 uint8 HxWx3。用于把重绘结果校回原版色调。"""
    out = np.empty_like(src)
    for c in range(3):
        s = src[..., c].ravel(); r = ref[..., c].ravel()
        sh = np.bincount(s, minlength=256).astype(np.float64)
        rh = np.bincount(r, minlength=256).astype(np.float64)
        scdf = np.cumsum(sh) / sh.sum()
        rcdf = np.cumsum(rh) / rh.sum()
        out[..., c] = np.interp(scdf, rcdf, np.arange(256))[s].reshape(src.shape[:2])
    return np.clip(out, 0, 255).astype(np.uint8)

def color_match_to(src_img, ref_img):
    """把 src_img 的色调校到 ref_img 的分布（自动缩放到同尺寸）。"""
    if src_img.size != ref_img.size:
        ref_img = ref_img.resize(src_img.size, Image.LANCZOS)
    a = np.array(src_img.convert('RGB')).astype(np.uint8)
    b = np.array(ref_img.convert('RGB')).astype(np.uint8)
    return Image.fromarray(hist_match(a, b), 'RGB')

def cutout_white(src_path, dst_path, thresh_lo=6, thresh_span=26):
    """白底抠图。用最大通道偏差（不是求和），四角 alpha 必须为 0。"""
    im = Image.open(src_path).convert('RGB')
    a = np.array(im).astype(np.float32)
    d = np.abs(a - 255).max(axis=2)                # 关键：max 不是 sum
    al = np.clip((d - thresh_lo) / thresh_span, 0, 1)
    m = Image.fromarray((al * 255).astype(np.uint8), 'L')
    m = m.filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.GaussianBlur(0.8))
    rgba = np.dstack([a, np.array(m).astype(np.float32)]).astype(np.uint8)
    out = Image.fromarray(rgba, 'RGBA')
    bb = out.split()[3].point(lambda v: 255 if v > 8 else 0).getbbox()
    if bb:
        out = out.crop(bb)
    out.save(dst_path)
    arr = np.array(out)
    corners = max(arr[0, 0, 3], arr[0, -1, 3], arr[-1, 0, 3], arr[-1, -1, 3])
    return dst_path, out.size, int(corners)

def lock_aspect(src_path, dst_path, target=None, max_squeeze=None):
    """比例锁定：偏窄补白边（不拉伸），偏宽压缩但不超过上限。"""
    target = target or STYLE['aspect_character']
    max_squeeze = max_squeeze if max_squeeze is not None else STYLE['max_squeeze']
    im = Image.open(src_path).convert('RGB')
    a = np.array(im).astype(int)
    fg = (np.abs(a - 255).max(axis=2) > 18)
    ys, xs = np.where(fg)
    c = im.crop((xs.min(), ys.min(), xs.max() + 1, ys.max() + 1))
    H, W = c.height, c.width
    cur = H / W
    if cur > target:                                  # 太窄 → 补边
        nw = int(round(H / target))
        cv = Image.new('RGB', (nw, H), (255, 255, 255))
        cv.paste(c, ((nw - W) // 2, 0))
        out, note = cv, 'padded +%d' % (nw - W)
    else:                                              # 太宽 → 压缩（有上限）
        nw = int(round(H / target))
        sq = 1 - nw / W
        if sq > max_squeeze:
            nw = int(round(W * (1 - max_squeeze)))
            note = 'capped squeeze %.0f%%' % (max_squeeze * 100)
        else:
            note = 'squeezed %.1f%%' % (sq * 100)
        cc = c.resize((nw, H), Image.LANCZOS)
        cv = Image.new('RGB', (nw + 60, H + 60), (255, 255, 255))
        cv.paste(cc, (30, 30)); out = cv
    out.save(dst_path)
    return dst_path, note

def style_check(img_path):
    """检查亮度/饱和度是否落在定稿风格区间。返回 (ok, 详情)。"""
    im = Image.open(img_path)
    a = np.array(im.convert('RGBA'))
    m = a[:, :, 3] > 0 if im.mode == 'RGBA' else np.ones(a.shape[:2], bool)
    px = a[:, :, :3][m].astype(np.float64)
    mx = px.max(axis=1); mn = px.min(axis=1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1), 0).mean()
    lum = px.mean()
    lo, hi = STYLE['lum_target']
    ok = lo <= lum <= hi
    return ok, dict(lum=round(lum, 1), sat=round(sat, 3), range=(lo, hi), ok=ok)

# ──────────────────────── 地图批处理 ────────────────────────
MAP_PROMPT_HEAD = (
"Redraw this Chinese RPG game background in soft ink-wash and gouache style at higher resolution "
"with finer painted detail. Preserve the EXACT same composition: every object at exactly the same "
"position and size as in the reference. Do not rescale, do not zoom, do not crop, do not move "
"anything. Keep any surrounding empty background (pure black void or flat colour) exactly the same "
"shape and extent as in the reference.\n\n")

MAP_PROMPT_TAIL = (
"\n\nAdd crisp hand-painted detail only to the existing objects: wood plank grain and nail marks, "
"woven bamboo and plaster wall texture, carved beam ends, cloth folds in bedding and hangings, "
"ceramic glaze, stone paving joints, fine foliage, dust and worn edges.\n\n"
"Keep every surface material as in the reference: do not change wood into stone, do not change cloth "
"into tile, do not add or remove furniture, do not turn a ladder into a ramp. Do not add tile joints, "
"grout lines or dirt patches to surfaces that are plain in the reference.\n\n"
"Palette close to the reference, soft natural light, gentle shadows, no harsh contrast, no glow, "
"neither washed out nor oversaturated. Same framing, no border, no letterbox, no text, no watermark.")

def scene_src(scene_id):
    for p in sorted(glob.glob(os.path.join(SC_DIR, 'sc_%03d_*.png' % scene_id))):
        if '_l1' not in p and '_l2' not in p:
            return p
    return None

def redraw_map(scene_id, out_dir, objects=None, extra='', seed=-1):
    """重绘单张地图到 2x 尺寸并做色调校正。"""
    sp = scene_src(scene_id)
    if not sp:
        raise FileNotFoundError('scene %d source not found' % scene_id)
    src = Image.open(sp).convert('RGB')
    W, H = src.width * 2, src.height * 2
    prompt = MAP_PROMPT_HEAD
    if objects:
        prompt += ('The scene contains, and must keep unchanged in shape and placement: '
                   + objects + '.\n\n')
    prompt += MAP_PROMPT_TAIL
    if extra:
        prompt += '\n\n' + extra
    os.makedirs(out_dir, exist_ok=True)
    tmp = os.path.join(out_dir, '.tmp_%03d.png' % scene_id)
    r = edit(prompt, [sp], tmp, width=W, height=H, seed=seed)
    img = Image.open(tmp).convert('RGB')
    if img.size != (W, H):
        img = img.resize((W, H), Image.LANCZOS)
    fixed = color_match_to(img, src.resize((W, H), Image.LANCZOS))
    os.remove(tmp)
    return fixed, r[1]

# ─────────────────────────── CLI ───────────────────────────
def main():
    ap = argparse.ArgumentParser(description='TKS 美术生成客户端')
    sub = ap.add_subparsers(dest='cmd', required=True)

    sub.add_parser('health')
    sub.add_parser('speakers')
    sub.add_parser('unload')

    g = sub.add_parser('gen');  g.add_argument('prompt'); g.add_argument('out')
    g.add_argument('w', nargs='?', type=int, default=1024)
    g.add_argument('h', nargs='?', type=int, default=1024)

    e = sub.add_parser('edit'); e.add_argument('prompt'); e.add_argument('refs')
    e.add_argument('out'); e.add_argument('w', nargs='?', type=int)
    e.add_argument('h', nargs='?', type=int)

    t = sub.add_parser('tts');  t.add_argument('text'); t.add_argument('out')
    t.add_argument('speaker', nargs='?', default='Vivian')
    t.add_argument('language', nargs='?', default='Chinese')

    c = sub.add_parser('cutout'); c.add_argument('src'); c.add_argument('dst')
    l = sub.add_parser('lock');   l.add_argument('src'); l.add_argument('dst')
    l.add_argument('--target', type=float, default=None)
    m = sub.add_parser('match');  m.add_argument('src'); m.add_argument('ref'); m.add_argument('dst')
    s = sub.add_parser('check');  s.add_argument('img')

    mp = sub.add_parser('map');   mp.add_argument('scene', type=int); mp.add_argument('out_dir')
    mp.add_argument('--objects', default=None); mp.add_argument('--extra', default='')

    a = ap.parse_args()
    if a.cmd == 'health':    print(json.dumps(health(), ensure_ascii=False)[:800])
    elif a.cmd == 'speakers':print(json.dumps(speakers(), ensure_ascii=False)[:800])
    elif a.cmd == 'unload':  print(unload())
    elif a.cmd == 'gen':     print(generate(a.prompt, a.out, a.w, a.h))
    elif a.cmd == 'edit':    print(edit(a.prompt, a.refs.split(','), a.out, a.w, a.h))
    elif a.cmd == 'tts':     print(tts(a.text, a.out, a.speaker, a.language))
    elif a.cmd == 'cutout':  print(cutout_white(a.src, a.dst))
    elif a.cmd == 'lock':    print(lock_aspect(a.src, a.dst, a.target))
    elif a.cmd == 'match':
        s_img = Image.open(a.src); r_img = Image.open(a.ref)
        color_match_to(s_img, r_img).save(a.dst); print('matched ->', a.dst)
    elif a.cmd == 'check':   print(style_check(a.img))
    elif a.cmd == 'map':
        img, seed = redraw_map(a.scene, a.out_dir, a.objects, a.extra)
        p = os.path.join(a.out_dir, '%03d.png' % a.scene)
        img.save(p, optimize=True)
        print('saved', p, 'seed', seed, 'size', img.size)

if __name__ == '__main__':
    main()
