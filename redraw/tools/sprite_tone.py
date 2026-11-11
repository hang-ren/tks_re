#!/usr/bin/env python3
"""精灵色调校正：把 AI 重绘结果从「提亮去饱和」拉回原版的明暗与鲜活性。

为什么需要它
------------
FLUX 重绘水彩时系统性偏亮偏灰（实测主角 lum 140 / sat 0.30，原版 115 / 0.38，
高光像素占比 27% vs 原版 14%）。风格规范对此有两条硬性边界（`redraw/ART_STYLE_GUIDE.md`）：

  · 不能过曝 —— 拉亮到 147 被判定「像现代手游立绘」
  · 不能压太狠 —— 压到 88 边缘细节从 7.98 掉到 6.33，被判「不如原版鲜活」

所以这里不整体调暗，而是**只压高光、保暗部、补饱和**：
  1. 高光压缩：对 L 做 1 - (1-x)^k 的反向，最亮处回落、中间调基本不动
  2. 暗部加深：乘一条轻微 S 曲线，让剪影边缘与褶皱重新有重量
  3. 饱和补偿：提亮必然掉饱和，按比例补回；补完再压一次防过饱和

判据（`check()`）：校正后 lum / sat / dark% / bright% 应落进原版 ±15% 带内。
"""
import json
import os

import numpy as np
from PIL import Image

PROJ = os.environ.get('TKS_PROJ', '/Users/tianzuoxin/Desktop/sanguo')

# 原版精灵实测基准（见 SPEC 与本次核对）
BASELINE = dict(lum=110.0, sat=0.37, dark=0.33, bright=0.13)


def measure(path_or_img):
    im = path_or_img if isinstance(path_or_img, Image.Image) else Image.open(path_or_img)
    a = np.array(im.convert('RGBA')).astype(np.float32)
    m = a[:, :, 3] > 16
    if not m.any():
        return None
    rgb = a[:, :, :3][m]
    lum = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    mx, mn = rgb.max(axis=1), rgb.min(axis=1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1), 0)
    return dict(lum=float(lum.mean()), sat=float(sat.mean()),
                dark=float((lum < 60).mean()), bright=float((lum > 200).mean()))


LUMA = np.array([0.299, 0.587, 0.114], dtype=np.float32)


def tone(src, dst, highlight=0.30, shadow=0.22, boost_sat=1.0, gamma=0.92,
         target_lum=None, target_sat=None, target_dark=None, iters=6):
    """压高光 + 重建暗部 + 补饱和，收敛到原版的亮度/饱和/暗部占比。

    只压高光是不够的：原版精灵的粗描边与深阴影让 13%–30% 的像素落在
    0–32 亮度段，AI 重绘只有 1%–3%。所以还要一条「暗部占比」的驱动项，
    由 gamma 负责把中间调整体往暗部推。
    """
    im = Image.open(src).convert('RGBA') if isinstance(src, str) else src.convert('RGBA')
    a = np.array(im).astype(np.float32)
    rgb0 = a[:, :, :3] / 255.0
    alpha = a[:, :, 3:4]
    mask = alpha[..., 0] > 16 / 255.0
    if not mask.any():
        img = im
        if isinstance(dst, str):
            img.save(dst)
        return img, dict(error='empty')

    tgt_l = target_lum if target_lum is not None else BASELINE['lum']
    tgt_s = target_sat if target_sat is not None else BASELINE['sat']
    # 暗部占比不做强约束：原版 91×125 的精灵靠 1–2px 硬黑描边堆出 32–46% 的暗像素，
    # 高分辨率下同样粗细的线占的像素比例必然小得多。若强行对齐会把整体压成灰泥、
    # 吃掉紫色/绿色等中间色。这里只设一个宽松上限，真正补暗部靠 prompt 的深色调约束。
    tgt_d = target_dark if target_dark is not None else BASELINE['dark']
    soft_dark = tgt_d * 0.62

    def apply(hl, sh, bs, gm):
        m = np.clip(rgb0 @ LUMA, 0, 1)
        # 高光压缩：只作用于上半段
        comp = 1.0 - hl * np.clip((m - 0.55) / 0.45, 0, 1) ** 1.4
        out = rgb0 * comp[..., None]
        # 暗部加深：下半段下压
        deep = 1.0 - sh * np.clip((0.45 - m) / 0.45, 0, 1) ** 1.2
        out = out * deep[..., None]
        # gamma < 1 把整体往暗部推（PIL/自算一致：x**gamma）
        out = np.power(np.clip(out, 0, 1), gm)
        # 饱和补偿（提亮/压暗都会改变有效饱和）
        g = out @ LUMA
        out = g[..., None] + (out - g[..., None]) * bs
        return np.clip(out, 0, 1)

    hl, sh, bs, gm = highlight, shadow, boost_sat, gamma
    best = None
    for _ in range(iters):
        cur = apply(hl, sh, bs, gm)
        lum = (cur @ LUMA) * 255.0
        mx, mn = cur.max(axis=2), cur.min(axis=2)
        sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
        cur_l = float(lum[mask].mean())
        cur_s = float(sat[mask].mean())
        cur_d = float((lum[mask] < 60).mean())
        # 亮度与饱和是硬指标；暗部只惩罚"明显不足"，过了就停，避免把中间色压死
        dark_pen = max(0.0, soft_dark - cur_d)
        score = abs(cur_l - tgt_l) + dark_pen * 60 + abs(cur_s - tgt_s) * 400
        if best is None or score < best[0]:
            best = (score, cur, cur_l, cur_s, cur_d, hl, sh, bs, gm)
        if score < 2.5:
            break
        hl = float(np.clip(hl + (cur_l - tgt_l) / 260.0, 0.0, 0.8))
        gm = float(np.clip(gm + (soft_dark - cur_d) * 0.35, 0.72, 1.10))
        bs = float(np.clip(bs + (tgt_s - cur_s) * 1.8, 0.6, 2.0))

    _, cur, cur_l, cur_s, cur_d, hl, sh, bs, gm = best
    out = np.dstack([np.clip(cur * 255.0, 0, 255), a[:, :, 3]]).astype(np.uint8)
    img = Image.fromarray(out, 'RGBA')
    if isinstance(dst, str):
        os.makedirs(os.path.dirname(dst) or '.', exist_ok=True)
        img.save(dst, optimize=True)
    return img, dict(highlight=round(hl, 3), shadow=round(sh, 3), sat=round(bs, 3),
                     gamma=round(gm, 3),
                     lum=round(cur_l, 1), sat_after=round(cur_s, 3), dark=round(cur_d, 3),
                     after=measure(img))


def smoothstep_luma(rgb):
    return np.clip(rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32), 0, 1)


def check(path, tolerance=0.15):
    m = measure(path)
    if m is None:
        return False, {'error': 'empty or fully transparent'}
    bad = []
    for k in ('lum', 'sat', 'dark', 'bright'):
        base = BASELINE[k]
        if base <= 0:
            continue
        if abs(m[k] - base) / base > tolerance:
            bad.append(k)
    m['baseline'] = BASELINE
    m['out_of_band'] = bad
    return not bad, m


if __name__ == '__main__':
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == 'check':
        for p in sys.argv[2:]:
            ok, info = check(p)
            print(('OK  ' if ok else 'BAD '), p, json.dumps(info, ensure_ascii=False))


# ─────────────────── 色板引导校正（对抗 /edit 的暖色漂移）───────────────────
# 实测：/edit 会把饱和的紫/蓝系统性地拉向暖褐（左慈紫袍区 mean RGB
# 从 (149,115,127) 变成 (135,92,73)，全图紫色 23.7%→6.5%、蓝色 21.6%→0%）。
# 只用亮度/饱和曲线救不回来，必须按原版实测主色做定向回拉：
# 对每个原版主色，找出当前图中离它够近的像素簇，整簇朝主色平移一部分。
# 只做平移（不做直方图匹配），所以不会像 Lab 全图匹配那样把结构打乱。

def palette_extract(path, k=8, merge=48):
    """从原版帧提取主色板：[(rgb, 占比%)...]，按占比降序。"""
    im = Image.open(path).convert('RGBA')
    a = np.array(im).astype(np.float32)
    m = a[:, :, 3] > 16
    rgb = a[:, :, :3][m]
    q = (rgb // 24 * 24 + 12).astype(int)
    from collections import Counter
    top = Counter(map(tuple, q)).most_common(64)
    merged = []
    for col, n in top:
        for i, (mc, mn) in enumerate(merged):
            if sum(abs(x - y) for x, y in zip(col, mc)) < merge:
                merged[i] = (tuple((mc[j] * mn + col[j] * n) // (mn + n) for j in range(3)), mn + n)
                break
        else:
            merged.append((col, n))
    tot = sum(n for _, n in merged) or 1
    return [(c, n / tot * 100) for c, n in sorted(merged, key=lambda t: -t[1])[:k]]


def palette_guide(path, palette, out=None, pull=0.55, near=45.0, min_px=30):
    """把图中各个主色簇朝原版色板平移。palette = [(rgb, 名称或占比), ...]。"""
    a = np.array(Image.open(path).convert('RGBA')).astype(np.float32)
    m = a[:, :, 3] > 16
    rgb = a[:, :, :3].copy()
    flat = rgb[m]
    applied = []
    for item in palette:
        target = np.array(item[0], dtype=np.float32)
        d = np.linalg.norm(flat - target, axis=1)
        sel = d < near
        if sel.sum() < min_px:
            continue
        cur = flat[sel].mean(axis=0)
        delta = (target - cur) * pull
        flat[sel] = np.clip(flat[sel] + delta, 0, 255)
        applied.append({'target': [int(v) for v in target],
                        'moved': [round(float(v), 1) for v in delta],
                        'px': int(sel.sum())})
    rgb[m] = flat
    img = Image.fromarray(np.dstack([rgb, a[:, :, 3]]).astype(np.uint8), 'RGBA')
    if isinstance(out, str):
        img.save(out, optimize=True)
    return img, applied


def hue_profile(path):
    """八色相桶占比（%），用来判断有没有发生系统性偏色。"""
    a = np.array(Image.open(path).convert('RGBA')).astype(np.float32)
    m = a[:, :, 3] > 16
    rgb = a[:, :, :3][m] / 255.0
    mx, mn = rgb.max(axis=1), rgb.min(axis=1)
    df = mx - mn
    sat = np.where(mx > 0, df / np.maximum(mx, 1e-6), 0)
    k = sat > 0.25
    if not k.any():
        return {}
    r, g, b = rgb[k, 0], rgb[k, 1], rgb[k, 2]
    mxk = mx[k]
    dfk = np.maximum(df[k], 1e-6)
    h = np.zeros_like(r)
    i = mxk == r
    h[i] = ((g[i] - b[i]) / dfk[i]) % 6
    i = (mxk == g) & ~(mxk == r)
    h[i] = ((b[i] - r[i]) / dfk[i]) + 2
    i = (mxk == b) & ~(mxk == r) & ~(mxk == g)
    h[i] = ((r[i] - g[i]) / dfk[i]) + 4
    h *= 60
    names = ['red', 'orange', 'yellow', 'green', 'cyan', 'blue', 'purple', 'magenta']
    edges = [0, 20, 45, 70, 160, 200, 250, 290, 330, 361]
    return {n: round(float(((h >= edges[j]) & (h < edges[j + 1])).mean() * 100), 1)
            for j, n in enumerate(names)}
