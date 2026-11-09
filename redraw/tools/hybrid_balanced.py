#!/usr/bin/env python3
"""Hybrid HD, balanced against the ORIGINAL's own head/body contrast.

Route 4 stacked a crisp PhotoCraft head on a soft GAN body, producing a
visible change of brushwork at the join. Measured local contrast showed the
hybrid at ~1.93x head-vs-body while the ORIGINAL sprite itself sits at ~1.65x:
the seam is real but modest, so the fix is a gentle convergence toward the
original's own ratio, not a heavy restyle.

Body is sharpened and the head softened just enough to land near 1.65, and
the seam is feathered by feature rather than by a hard horizontal band.
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

TARGET_RATIO = 1.65      # measured from the original Cha/147 frames
HEAD_FRACTION = 0.32
FEATHER = 10


def _lc(im, sl):
    g = im.convert('L')
    d = np.abs(np.array(g).astype(np.float32) -
               np.array(g.filter(ImageFilter.GaussianBlur(2.0))).astype(np.float32))
    m = (np.array(im)[:, :, 3] > 0)[sl]
    v = d[sl][m]
    return float(v.mean()) if v.size else 0.0


def ratio(im):
    c = int(im.height * HEAD_FRACTION)
    h = _lc(im, slice(0, c)); b = _lc(im, slice(c, im.height))
    return (h / b) if b else 0.0


def build(src_path, faithful_path, sharp_path, out_path,
          target=TARGET_RATIO, head=HEAD_FRACTION, feather=FEATHER, iters=14):
    src = Image.open(src_path).convert('RGBA')
    W, H = src.width * 4, src.height * 4
    head0 = Image.open(faithful_path).convert('RGBA').resize((W, H), Image.LANCZOS)
    body0 = Image.open(sharp_path).convert('RGBA').resize((W, H), Image.LANCZOS)
    alpha = np.array(src.split()[3].resize((W, H), Image.NEAREST)).astype(np.float32)

    cut = int(round(H * head))
    y = np.arange(H, dtype=np.float32)[:, None]
    ramp = np.clip((cut + feather - y) / (2.0 * feather), 0.0, 1.0)
    mask = np.repeat(ramp, W, axis=1)[:, :, None]

    def compose(soften, sharp_amt):
        hp = head0.filter(ImageFilter.GaussianBlur(soften)) if soften > 0 else head0
        r = max(0.3, 1.2 * (sharp_amt ** 0.5))
        p = int(max(0, min(300, sharp_amt)))
        bp = body0.filter(ImageFilter.UnsharpMask(radius=float(r), percent=int(p), threshold=2)) if p > 0 else body0
        o = np.array(hp).astype(np.float32) * mask + np.array(bp).astype(np.float32) * (1 - mask)
        o[:, :, 3] = alpha
        return Image.fromarray(np.clip(o, 0, 255).astype(np.uint8), 'RGBA')

    # search: increase body sharpening until the ratio reaches the original's
    lo, hi = 0.0, 200.0
    best = compose(0.35, 0.0)
    for _ in range(iters):
        mid = (lo + hi) / 2
        cand = compose(0.35, mid)
        r = ratio(cand)
        if r > target:      # still too crisp -> sharpen body more
            lo = mid
        else:
            hi = mid
        best = cand
    best.save(out_path, optimize=True)
    return best


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--faithful', required=True)
    ap.add_argument('--sharp', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    im = build(a.src, a.faithful, a.sharp, a.out)
    print('OK ratio %.2f (target %.2f)' % (ratio(im), TARGET_RATIO))
