#!/usr/bin/env python3
"""地图 V2 水彩化管线（线 B）。

对每张原版城镇/场景图做图生图重绘，只带**原图本身**作参考。
（实测：把桃源鄉成品当第二张参考，模型会照着它把整张画面重排成一个村子——
室内图直接被替换掉，所以风格只能写进提示词，不能给风格参考图。）

重绘后跑 `match_tone()` 把明暗拉回原图：原版室内图有大片纯黑外框，
模型会把它们画成白纸、并把有效区整体提亮 30~40 级，必须逐通道直方图匹配校正。

输出 `redraw/fwx/v2_watercolor/map/{sid:03d}_{slug}.png`，同时记 seed 与提示词
到同目录 `manifest.json`。超过服务端 2.1MP 上限的用分块 + 羽化拼接（同大地图做法）。

用法:
  python3 redraw/tools/map_watercolor.py --scenes 3,12,26
  python3 redraw/tools/map_watercolor.py --all --skip 0,2
"""
import argparse
import base64
import io
import json
import os
import re
import time
import urllib.request

import numpy as np
from PIL import Image

ROOT = os.path.expanduser('~/Desktop/sanguo')
SC_DIR = os.path.join(ROOT, 'game/assets/grp/sc')
OUT_DIR = os.path.join(ROOT, 'redraw/fwx/v2_watercolor/map')
RAW_DIR = os.path.join(OUT_DIR, '_raw')
MANIFEST = os.path.join(OUT_DIR, 'manifest.json')
BASE = os.environ.get('LAN_GW_BASE', 'http://192.168.101.9:8800')
LIMIT_PX = 2_050_000          # 服务端约 2.1MP，留一点余量
OVERLAP = 96                  # 分块重叠（源像素）

# ---------------------------------------------------------------- 场景分类
INDOOR = ('住所', '住處', '民房', '王殿', '大廳', '客房', '密道', '密室', '主帳', '帳棚',
          '書房', '廂房', '牢房', '酒館', '酒樓', '茶樓', '客棧', '賭場', '天香閣',
          '書店', '藥店', '藥材店', '藥鋪', '武器店', '珠寶店', '飾品店', '馬廄',
          '村長家', '關羽家', '太史慈家', '許褚家', '張角家', '呂布宅府', '劉宅',
          '李府', '魯肅府', '馬良府', '太守府', '內城', '皇宮正殿', '道觀',
          '宗祠', '祠堂', '亭內', '破廟內', '玄穴', '羅浮穴', '括蒼穴', '石陣')
CAVE = ('玄穴', '羅浮穴', '括蒼穴', '石洞', '密道')
GATE = ('城門', '關', '渡口', '軍營')
STREET = ('市集', '街道', '大街', '村口', '村內', '城區', '城內', '部落', '營區', '營地')
NATURE = ('山道', '密林', '山區', '南峰', '山腳', '山頂', '郊區', '草原', '城外',
          '平原', '長阪坡', '蠻荒', '江岸', '烏林', '馬場', '景')

TYPE_TEXT = {
    'indoor': 'This is an interior room of an ancient Chinese building: keep the wooden '
              'floor boards, the ceiling beams, the plastered walls, the screens, the wall '
              'scrolls, the shelves and every piece of furniture exactly where they are.',
    'cave': 'This is a rough stone cave interior: keep the rock walls, the carved passages, '
            'the rubble and the torch light exactly as they are.',
    'street': 'This is an outdoor town street or market: keep the tiled roofs, the wooden '
              'shopfronts, the hanging signs, the stone paving and the stalls exactly as they are.',
    'gate': 'This is a fortress gate or river crossing: keep the walls, the gate towers, the '
            'banners and the road exactly as they are.',
    'nature': 'This is an outdoor wilderness scene: keep the same hills, trees, rocks, grass, '
              'water and path in the same places, and keep the same sky.',
    'room': 'This is an indoor scene: keep every structure and object exactly where it is.',
}

PROMPT = (
    'Repaint this exact image as a Chinese ink-wash and gouache watercolour painting, '
    'changing only the rendering technique and nothing else. '
    'The image is one background of a 2002 Chinese role-playing game and must be followed '
    'exactly: keep every building, wall, roof, beam, pillar, staircase, step, doorway, window, '
    'railing, piece of furniture, rock, plant, tree, path, puddle, light patch and shadow in '
    'exactly the same position, at the same size, in the same perspective. Do not move, add, '
    'remove, resize, mirror, straighten or rearrange anything, do not change the camera angle, '
    'do not reframe or crop, and do not invent new props, lanterns, banners, signs, decorations, '
    'people or animals. {kind} '
    'Only the brushwork changes: replace flat digital shading with visible soft watercolour '
    'washes, warm dark-brown rounded brush linework of varying thickness, gentle two-tone cel '
    'shading and a faint paper grain. Keep the deep shadows, the floor contact shadows, the '
    'silhouette edges and the overall darkness or lightness of the original exactly as they are; '
    'keep it plain, rustic and ancient, NOT brighter, NOT glowing, NOT washed out, NOT grey, '
    'NOT more saturated. '
    'No text, no letters, no signature, no watermark, no logo, no border, no frame.'
)


def scene_kind(name):
    # 顺序有意义：室内 > 洞穴 > 街道 > 城门 > 野外。
    # 「英雄亭外」既含「亭」也不含街道词，落到 nature 合理；
    # 但「鄴城市集」这类必须先命中 STREET，否则会被野外模板描述成荒地。
    if any(k in name for k in INDOOR):
        return 'indoor'
    if any(k in name for k in CAVE):
        return 'cave'
    if any(k in name for k in STREET):
        return 'street'
    if any(k in name for k in GATE):
        return 'gate'
    if any(k in name for k in NATURE):
        return 'nature'
    return 'street'


def slug(name):
    return re.sub(r'[^0-9A-Za-z\u4e00-\u9fff]+', '', name)[:24] or 'scene'


def is_flat_placeholder(src):
    """Black 这类纯色占位图重绘没有意义（原图唯一色、均值为 0）。"""
    a = np.asarray(Image.open(src).convert('RGB'), np.uint8)
    return int(a.max()) == 0 or len(np.unique(a.reshape(-1, 3), axis=0)) <= 2


# ---------------------------------------------------------------- 网关
def _post(payload, timeout=900):
    req = urllib.request.Request(BASE + '/edit', data=json.dumps(payload).encode(), method='POST')
    req.add_header('Content-Type', 'application/json')
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read() or b'{}')


def _b64(path):
    with open(path, 'rb') as f:
        return base64.b64encode(f.read()).decode()


def edit(prompt, images, width, height, seed=-1, steps=16, retries=2):
    payload = {'prompt': prompt, 'images': [_b64(p) for p in images],
               'width': width, 'height': height, 'seed': seed, 'steps': steps}
    last = None
    for attempt in range(retries + 1):
        try:
            r = _post(payload)
            blob = base64.b64decode(r['images'][0])
            return blob, r.get('seed'), (r.get('width'), r.get('height'))
        except Exception as exc:                                   # noqa: BLE001
            last = exc
            print('    retry %d after %s' % (attempt + 1, exc), flush=True)
            time.sleep(20)
    raise RuntimeError(last)


# ---------------------------------------------------------------- 几何
def plan_tiles(w, h, factor=2.0):
    """返回 (tiles, cols, rows, tile_factor)：每块 (x0, y0, x1, y1)。

    块数越少越好（更多跨块上下文），同等块数下取块宽高比最接近源图的方案。
    尺寸判定必须按**含重叠**的实际裁剪尺寸算，否则贴边的块会被服务端二次压缩、
    与相邻块清晰度不一致，接缝可见。实在放不下时整体降倍率。
    """
    # 先看能不能整张一次画完；不行再按块算。排序键：倍率高 → 块少 → 形状接近。
    best = None
    for cols in range(1, 9):
        for rows in range(1, 9):
            tw = (w + cols - 1) // cols
            th = (h + rows - 1) // rows
            max_w = min(w, tw + 2 * OVERLAP) if cols > 1 else w
            max_h = min(h, th + 2 * OVERLAP) if rows > 1 else h
            tf = min(factor, (LIMIT_PX / float(max_w * max_h)) ** 0.5)
            if tf < 1.0:                     # 低于 1x 等于降质，不取
                continue
            key = (-round(tf, 2), cols * rows, abs(tw / float(th) - w / float(h)))
            if best is None or key < best[0]:
                best = (key, cols, rows, tw, th, tf)
    if best is None:
        raise RuntimeError('cannot tile %dx%d' % (w, h))
    _, cols, rows, tw, th, tf = best
    tiles = []
    for r in range(rows):
        for c in range(cols):
            x0 = max(0, c * tw - OVERLAP) if c else 0
            x1 = min(w, (c + 1) * tw + OVERLAP) if c < cols - 1 else w
            y0 = max(0, r * th - OVERLAP) if r else 0
            y1 = min(h, (r + 1) * th + OVERLAP) if r < rows - 1 else h
            tiles.append((x0, y0, x1, y1))
    return tiles, cols, rows, tf


def _fit(w, h):
    """缩到 16 倍数且不超过上限。"""
    k = min(1.0, (LIMIT_PX / float(w * h)) ** 0.5)
    return max(16, int(w * k) // 16 * 16), max(16, int(h * k) // 16 * 16)


def feather_mask(w, h, seam_left, seam_top, seam_right, seam_bottom, band):
    """只在接缝侧做线性羽化；贴着画布边的一侧保持权重 1，避免边缘被压暗。"""
    mx = np.ones(w, np.float64)
    my = np.ones(h, np.float64)
    ramp = np.linspace(0.0, 1.0, band, endpoint=False)
    if seam_left:
        mx[:band] = ramp
    if seam_right:
        mx[-band:] = ramp[::-1]
    if seam_top:
        my[:band] = ramp
    if seam_bottom:
        my[-band:] = ramp[::-1]
    return np.outer(my, mx)


def render_tiled(src, out, kind, factor, seed, steps=16):
    im = Image.open(src).convert('RGB')
    w, h = im.size
    tiles, cols, rows, tf = plan_tiles(w, h, factor)
    factor = tf
    band = int(OVERLAP * factor)
    cw, ch = int(w * factor), int(h * factor)
    acc = np.zeros((ch, cw, 3), np.float64)
    wsum = np.zeros((ch, cw), np.float64)
    seeds = []
    prompt = PROMPT.format(kind=TYPE_TEXT[kind])
    for i, (x0, y0, x1, y1) in enumerate(tiles):
        part = im.crop((x0, y0, x1, y1))
        tmp = os.path.join('/tmp', 'mwtile_%d_%d.png' % (os.getpid(), i))
        part.save(tmp)
        rw, rh = _fit((x1 - x0) * factor, (y1 - y0) * factor)
        blob, s, _ = edit(prompt, [tmp], rw, rh, seed, steps)
        os.remove(tmp)
        got = Image.open(io.BytesIO(blob)).convert('RGB')
        got = got.resize((int((x1 - x0) * factor), int((y1 - y0) * factor)), Image.LANCZOS)
        m = feather_mask(got.width, got.height,
                         x0 > 0, y0 > 0, x1 < w, y1 < h, band)
        dst = (slice(int(y0 * factor), int(y1 * factor)), slice(int(x0 * factor), int(x1 * factor)))
        acc[dst] += np.asarray(got, np.float64) * m[..., None]
        wsum[dst] += m
        seeds.append(s)
        print('    tile %d/%d src=(%d,%d)-(%d,%d) req=%dx%d seed=%s'
              % (i + 1, len(tiles), x0, y0, x1, y1, rw, rh, s), flush=True)
    canvas = acc / np.maximum(wsum, 1e-6)[..., None]
    raw = np.clip(canvas, 0, 255).astype(np.uint8)
    # 原样保留模型输出：色调匹配/裁边是一次可重跑的后处理，
    # 没有 raw 就得重新排队生图（每张 50~210 秒）。
    raw_path = os.path.join(RAW_DIR, os.path.basename(out))
    Image.fromarray(raw).save(raw_path)
    Image.fromarray(raw).save(out)
    match_tone(src, out)
    return seeds, prompt, factor


# ---------------------------------------------------------------- 校验
def _erode(mask, px):
    """方形结构元腐蚀。重绘的笔触会溢出原版轮廓 1~3px，边缘会留白毛刺，
    必须先腐蚀再羽化，否则深色背景上会出现一圈纸白描边。"""
    if px <= 0:
        return mask
    out = mask.copy()
    for _ in range(px):
        er = out.copy()
        er[1:, :] &= out[:-1, :]
        er[:-1, :] &= out[1:, :]
        er[:, 1:] &= out[:, :-1]
        er[:, :-1] &= out[:, 1:]
        out = er
    return out


def _frame_mask(lum, dark_th=24, max_share=0.92):
    """原版室内图的「画框」= 与画布边缘连通的近黑区域。

    不能简单用亮度阈值：洞窟/密道本身就有大片接近黑的画面内容，
    一刀切会把真实画面当边框抹掉。这里先取近黑像素，再从四条边向内
    做一次连通扩张，只有连着画布边缘的那一大片才算画框。
    """
    dark = lum < dark_th
    if dark.mean() > max_share:      # 整张都很暗的图不适合这套判定
        return np.zeros_like(dark)
    h, w = dark.shape
    frame = np.zeros_like(dark)
    frame[0, :] = dark[0, :]
    frame[-1, :] = dark[-1, :]
    frame[:, 0] = dark[:, 0]
    frame[:, -1] = dark[:, -1]
    while True:
        grow = frame.copy()
        grow[1:, :] |= frame[:-1, :]
        grow[:-1, :] |= frame[1:, :]
        grow[:, 1:] |= frame[:, :-1]
        grow[:, :-1] |= frame[:, 1:]
        grow &= dark
        if np.array_equal(grow, frame):
            break
        frame = grow
    return frame


def match_tone(src_path, out_path, valid_only=True, strength=0.85, edge_shrink=2):
    """把重绘结果的整体明暗/色彩分布拉回原图。

    原版室内图有大片纯黑外框，模型会把它们画成白纸；有效区域也会被整体提亮。
    做法：取原图的非黑像素作掩码，对有效区做逐通道直方图匹配（CDF→LUT），
    掩码外的像素直接压回原图（纯黑/背景不动）；掩码再向内腐蚀 edge_shrink 像素
    并羽化，把模型溢出轮廓的笔触裁掉。
    """
    src = Image.open(src_path).convert('RGB')
    out = Image.open(out_path).convert('RGB')
    if out.size != src.size:
        src = src.resize(out.size, Image.LANCZOS)
    a = np.asarray(src, np.uint8)
    b = np.asarray(out, np.uint8)
    lum_a = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
    # 「有效区」= 非画框。原版画框不是纯黑（实测 10~16），单纯用亮度阈值
    # 会把它并进有效区，模型的溢出笔触就留成了一圈纸白描边。
    frame = _frame_mask(lum_a)
    valid = ~frame

    if valid_only:
        b = b.copy()
        b[~valid] = a[~valid]

    res = b.astype(np.float64).copy()
    for ch in range(3):
        s = a[..., ch][valid].astype(np.float64)
        t = b[..., ch][valid].astype(np.float64)
        if s.size < 64:
            continue
        lut = _hist_lut(t, s)
        mapped = np.interp(b[..., ch].astype(np.float64), np.arange(256), lut)
        res[..., ch][valid] = t + (mapped[valid] - t) * strength
    res = np.clip(res, 0, 255)

    if valid_only:
        # 模型的水彩笔触会在原版轮廓外溢 1~3px（画成一圈纸白）。在有效区最外
        # edge_shrink 像素内与原图做羽化混合，把白边过渡掉；不能直接填均值——
        # 那会在深色背景上留下明显的一圈亮描边。
        inner = _erode(valid, edge_shrink)
        band = valid & ~inner
        if band.any() and edge_shrink > 0:
            blend = np.zeros_like(valid, np.float64)
            blend[inner] = 1.0
            # 越靠外权重越低：band 内按到 inner 的距离线性降到 0.15
            steps = np.zeros_like(valid, np.int32)
            cur = band.copy()
            for i in range(edge_shrink):
                steps[cur] = edge_shrink - i
                cur = _erode(cur, 1) & band
            blend[band] = 0.15 + 0.55 * (steps[band].astype(np.float64) / float(edge_shrink + 1))
            res = res * blend[..., None] + a.astype(np.float64) * (1.0 - blend[..., None])
        res[~valid] = a[~valid]
    Image.fromarray(np.clip(res, 0, 255).astype(np.uint8)).save(out_path)
    return valid


def _hist_lut(source, target, bins=256):
    """source 的 CDF 映射到 target 的 CDF，返回 256 项 LUT。"""
    s_hist, _ = np.histogram(source, bins=bins, range=(0, 256))
    t_hist, _ = np.histogram(target, bins=bins, range=(0, 256))
    s_cdf = np.cumsum(s_hist).astype(np.float64)
    t_cdf = np.cumsum(t_hist).astype(np.float64)
    s_cdf /= max(s_cdf[-1], 1)
    t_cdf /= max(t_cdf[-1], 1)
    return np.interp(s_cdf, t_cdf, np.arange(bins, dtype=np.float64))


def stats(path):
    im = Image.open(path).convert('RGB')
    a = np.asarray(im, np.float64)
    lum = 0.299 * a[..., 0] + 0.587 * a[..., 1] + 0.114 * a[..., 2]
    gy, gx = np.gradient(lum)
    edge = np.sqrt(gx * gx + gy * gy)
    mx = a.max(axis=2)
    mn = a.min(axis=2)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    return {'lum': float(lum.mean()), 'sat': float(sat.mean()),
            'edge': float(edge.std()), 'dark': float((lum < 60).mean() * 100)}


def edge_corr(orig, new):
    a = np.asarray(Image.open(orig).convert('L').resize((800, 600), Image.LANCZOS), np.float64)
    b = np.asarray(Image.open(new).convert('L').resize((800, 600), Image.LANCZOS), np.float64)
    ga = np.hypot(*np.gradient(a))
    gb = np.hypot(*np.gradient(b))
    ga = (ga - ga.mean()) / (ga.std() + 1e-6)
    gb = (gb - gb.mean()) / (gb.std() + 1e-6)
    return float((ga * gb).mean())


# ---------------------------------------------------------------- 主流程
def load_manifest():
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            return json.load(f)
    return {}


def save_manifest(data):
    with open(MANIFEST, 'w') as f:
        json.dump(data, f, ensure_ascii=False, indent=2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scenes', default='')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--skip', default='0,2')
    ap.add_argument('--force', action='store_true')
    ap.add_argument('--factor', type=float, default=2.0)
    ap.add_argument('--seed', type=int, default=-1)
    ap.add_argument('--repost', action='store_true',
                    help='不重新生图，只把 _raw/ 里已有的模型输出重跑色调匹配与裁边')
    ap.add_argument('--edge-shrink', type=int, default=2)
    args = ap.parse_args()

    with open(os.path.join(ROOT, 'game/assets/grp/sc/manifest.json')) as f:
        scenes = [r for r in json.load(f) if r.get('type') == 'image']

    skip = {int(x) for x in args.skip.split(',') if x.strip()}
    if args.scenes:
        want = {int(x) for x in args.scenes.split(',') if x.strip()}
    elif args.all:
        want = {r['scene_id'] for r in scenes} - skip
    else:
        ap.error('need --scenes or --all')

    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(RAW_DIR, exist_ok=True)
    manifest = load_manifest()
    todo = [r for r in scenes if r['scene_id'] in want]
    print('scenes to render: %d' % len(todo), flush=True)

    if args.repost:
        for r in todo:
            key = '%03d' % r['scene_id']
            entry = manifest.get(key)
            if not entry:
                print('[skip] %s not rendered yet' % key, flush=True)
                continue
            out = os.path.join(OUT_DIR, entry['file'])
            raw = os.path.join(RAW_DIR, entry['file'])
            if not os.path.exists(raw):
                print('[skip] %s no raw' % key, flush=True)
                continue
            src = os.path.join(SC_DIR, r['image'])
            Image.open(raw).save(out)
            match_tone(src, out, edge_shrink=args.edge_shrink)
            before = stats(src)
            after = stats(out)
            entry['stats_out'] = {k: round(v, 2) for k, v in after.items()}
            entry['edge_corr'] = round(edge_corr(src, out), 3)
            save_manifest(manifest)
            print('[repost] %s corr=%.2f lum %.1f->%.1f sat %.2f->%.2f edge %.2f->%.2f'
                  % (key, entry['edge_corr'], before['lum'], after['lum'],
                     before['sat'], after['sat'], before['edge'], after['edge']), flush=True)
        return

    for r in todo:
        sid = r['scene_id']
        src = os.path.join(SC_DIR, r['image'])
        kind = scene_kind(r['name'])
        out = os.path.join(OUT_DIR, '%03d_%s.png' % (sid, slug(r['name'])))
        key = '%03d' % sid
        if os.path.exists(out) and not args.force:
            print('[skip] %s %s (exists)' % (key, r['name']), flush=True)
            continue
        if is_flat_placeholder(src):
            print('[skip] %s %s (纯色占位图，无需重绘)' % (key, r['name']), flush=True)
            continue
        t0 = time.time()
        print('[render] %s %s %dx%d kind=%s' % (key, r['name'], r['width'], r['height'], kind), flush=True)
        try:
            seeds, prompt_used, used_factor = render_tiled(src, out, kind, args.factor, args.seed)
        except Exception as exc:                                    # noqa: BLE001
            print('[FAIL] %s %s' % (key, exc), flush=True)
            continue
        before = stats(src)
        after = stats(out)
        corr = edge_corr(src, out)
        manifest[key] = {
            'scene_id': sid, 'name': r['name'], 'file': os.path.basename(out),
            'src': r['image'], 'seeds': seeds, 'kind': kind,
            'prompt': prompt_used, 'factor': round(used_factor, 3),
            'seconds': round(time.time() - t0, 1),
            'stats_src': {k: round(v, 2) for k, v in before.items()},
            'stats_out': {k: round(v, 2) for k, v in after.items()},
            'edge_corr': round(corr, 3),
        }
        save_manifest(manifest)
        print('[done] %s %.1fs corr=%.2f lum %.1f->%.1f sat %.2f->%.2f edge %.2f->%.2f dark%% %.1f->%.1f'
              % (key, time.time() - t0, corr, before['lum'], after['lum'], before['sat'], after['sat'],
                 before['edge'], after['edge'], before['dark'], after['dark']), flush=True)

    lows = [(k, v['edge_corr']) for k, v in manifest.items() if v.get('edge_corr', 1) < 0.5]
    print('low-correlation scenes:', lows, flush=True)


if __name__ == '__main__':
    main()
