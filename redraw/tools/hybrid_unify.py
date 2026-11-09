#!/usr/bin/env python3
"""Hybrid HD with unified brushwork.

Route 4 originally put a crisp (PhotoCraft) head on a soft (GAN) body, which
reads as two different drawing styles in one sprite: the head keeps hard dark
contour lines while the body has only smooth gradients.

Fix: converge both halves toward a common level of local contrast instead of
picking one style. The body is sharpened a little, the head softened a little,
and the seam is feathered so neither side dominates.
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

HEAD_FRACTION = 0.32
FEATHER = 8
BODY_SHARPEN = ImageFilter.UnsharpMask(radius=1.3, percent=95, threshold=2)
HEAD_SOFTEN = ImageFilter.GaussianBlur(0.7)


def local_contrast(im, region):
    g = im.convert('L')
    d = np.abs(np.array(g).astype(np.float32) -
               np.array(g.filter(ImageFilter.GaussianBlur(2.0))).astype(np.float32))
    a = np.array(im)
    m = (a[:, :, 3] > 0)[region]
    v = d[region][m]
    return float(v.mean()) if v.size else 0.0


def build(src_path, faithful_path, sharp_path, out_path,
          head_fraction=HEAD_FRACTION, feather=FEATHER):
    src = Image.open(src_path).convert('RGBA')
    W, H = src.width * 4, src.height * 4
    head = Image.open(faithful_path).convert('RGBA').resize((W, H), Image.LANCZOS)
    body = Image.open(sharp_path).convert('RGBA').resize((W, H), Image.LANCZOS)

    # converge the two halves
    head_p = head.filter(HEAD_SOFTEN)
    body_p = body.filter(BODY_SHARPEN)

    cut = int(round(H * head_fraction))
    y = np.arange(H, dtype=np.float32)[:, None]
    ramp = np.clip((cut + feather - y) / (2.0 * feather), 0.0, 1.0)
    mask = np.repeat(ramp, W, axis=1)[:, :, None]

    a = np.array(head_p).astype(np.float32)
    b = np.array(body_p).astype(np.float32)
    out = a * mask + b * (1.0 - mask)
    out[:, :, 3] = np.array(src.split()[3].resize((W, H), Image.NEAREST)).astype(np.float32)
    img = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')
    img.save(out_path, optimize=True)
    return img, cut


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--faithful', required=True)
    ap.add_argument('--sharp', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    img, cut = build(a.src, a.faithful, a.sharp, a.out)
    h = local_contrast(img, slice(0, cut)); bd = local_contrast(img, slice(cut, img.height))
    print('OK head %.2f body %.2f ratio %.2f' % (h, bd, h / bd))
