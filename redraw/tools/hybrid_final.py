#!/usr/bin/env python3
"""Hybrid HD v4 — unified brushwork, final.

Route 4 put a crisp PhotoCraft head on a soft GAN body. The head kept hard
dark contour lines the body lacked, so the sprite read as two different
drawing styles with a visible join.

Measured against the ORIGINAL sprite itself (Cha/147, 8 directions):
original head-vs-body local contrast ratio ~= 1.65, the first hybrid ~= 1.93.
The gap is real but modest, so the correction is a gentle converge, not a
restyle.

Body sharpening was tried first and rejected: it hit the ratio target but
sprinkled grey-brown speckle across the white shirt. Softening only the head
reaches 1.67 with no noise added, so that is what this uses.
"""
import numpy as np
from PIL import Image, ImageFilter

HEAD_FRACTION = 0.32
FEATHER = 10
HEAD_SOFTEN = 1.0                                   # px, tuned: ratio 2.07 -> 1.67
BODY_SHARPEN = ImageFilter.UnsharpMask(radius=1.1, percent=45, threshold=4)


def original_ratio(src):
    """The source sprite's own head-vs-body contrast, used as the target."""
    W, H = src.width * 4, src.height * 4
    o = src.resize((W, H), Image.NEAREST)
    c = int(H * HEAD_FRACTION)

    def lc(sl):
        g = o.convert('L')
        d = np.abs(np.array(g).astype(np.float32) -
                   np.array(g.filter(ImageFilter.GaussianBlur(2.0))).astype(np.float32))
        m = (np.array(o)[:, :, 3] > 0)[sl]
        v = d[sl][m]
        return float(v.mean()) if v.size else 0.0
    h, b = lc(slice(0, c)), lc(slice(c, H))
    return (h / b) if b else 1.0


def build(src_path, faithful_path, sharp_path, out_path,
          head=HEAD_FRACTION, feather=FEATHER, soften=None, target=None):
    src = Image.open(src_path).convert('RGBA')
    W, H = src.width * 4, src.height * 4
    head_im = Image.open(faithful_path).convert('RGBA').resize((W, H), Image.LANCZOS)
    body_im = Image.open(sharp_path).convert('RGBA').resize((W, H), Image.LANCZOS)

    src_im = Image.open(src_path).convert('RGBA')
    # Each direction has its own head/body ratio (1.21 .. 2.31 in the original),
    # so a single global soften value cannot match all of them. Solve per frame.
    tgt = target if target is not None else original_ratio(src_im)
    body_im = body_im.filter(BODY_SHARPEN)
    if soften is None:
        soften = _solve_soften(src_im, head_im, body_im, head, feather, tgt)
    if soften > 0:
        head_im = head_im.filter(ImageFilter.GaussianBlur(float(soften)))

    cut = int(round(H * head))
    y = np.arange(H, dtype=np.float32)[:, None]
    ramp = np.clip((cut + feather - y) / (2.0 * feather), 0.0, 1.0)
    mask = np.repeat(ramp, W, axis=1)[:, :, None]

    out = np.array(head_im).astype(np.float32) * mask + \
          np.array(body_im).astype(np.float32) * (1.0 - mask)
    out[:, :, 3] = np.array(src.split()[3].resize((W, H), Image.NEAREST)).astype(np.float32)
    img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')
    img.save(out_path, optimize=True)
    return img


def _solve_soften(src_im, head_im, body_im, head, feather, target):
    """Binary-search the head blur that lands closest to the target ratio."""
    W, H = src_im.width * 4, src_im.height * 4
    cut = int(round(H * head))
    y = np.arange(H, dtype=np.float32)[:, None]
    ramp = np.clip((cut + feather - y) / (2.0 * feather), 0.0, 1.0)
    mask = np.repeat(ramp, W, axis=1)[:, :, None]
    alpha = np.array(src_im.split()[3].resize((W, H), Image.NEAREST)).astype(np.float32)

    def attempt(sf):
        hp = head_im.filter(ImageFilter.GaussianBlur(float(sf))) if sf > 0 else head_im
        o = np.array(hp).astype(np.float32) * mask + \
            np.array(body_im).astype(np.float32) * (1.0 - mask)
        o[:, :, 3] = alpha
        return Image.fromarray(np.clip(o, 0, 255).astype(np.uint8), 'RGBA')

    lo, hi, best, best_r = 0.0, 3.0, 0.0, None
    for _ in range(12):
        mid = (lo + hi) / 2
        r = ratio(attempt(mid))
        if best_r is None or abs(r - target) < abs(best_r - target):
            best, best_r = mid, r
        if r > target:      # too crisp -> soften more
            lo = mid
        else:
            hi = mid
    return round(best, 2)


def ratio(im):
    def lc(sl):
        g = im.convert('L')
        d = np.abs(np.array(g).astype(np.float32) -
                   np.array(g.filter(ImageFilter.GaussianBlur(2.0))).astype(np.float32))
        m = (np.array(im)[:, :, 3] > 0)[sl]
        v = d[sl][m]
        return float(v.mean()) if v.size else 0.0
    c = int(im.height * HEAD_FRACTION)
    h, b = lc(slice(0, c)), lc(slice(c, im.height))
    return (h / b) if b else 0.0


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True); ap.add_argument('--faithful', required=True)
    ap.add_argument('--sharp', required=True); ap.add_argument('--out', required=True)
    a = ap.parse_args()
    im = build(a.src, a.faithful, a.sharp, a.out)
    print('OK ratio %.2f' % ratio(im))
