#!/usr/bin/env python3
"""Hybrid: faithful repaint for the head, AI super-res for the rest.

Why: at 41x110 the eyes are 2-3 px wide. A 4x GAN asked to infer them
invents brows/eyeballs that are not in the original. The head therefore
keeps the PhotoCraft repaint (which only resamples + sharpens, so the
pupils and mouth survive), while the body keeps the sharper AI result.
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

HEAD_FRACTION = 0.40   # head occupies the top ~40% of the sprite height
FEATHER = 6            # px of cross-fade at the seam (4x space)


def blend(src, faithful, sharp, head_fraction=HEAD_FRACTION, feather=FEATHER):
    w, h = faithful.size
    cut = int(round(h * head_fraction / 4.0)) * 4  # seam on a source-pixel boundary
    # vertical ramp mask: 1 above the cut, 0 below, softened over `feather`
    y = np.arange(h, dtype=np.float32)[:, None]
    ramp = np.clip((cut + feather - y) / (2.0 * feather), 0.0, 1.0)
    mask = np.repeat(ramp, w, axis=1)

    a = np.array(faithful.convert('RGBA')).astype(np.float32)
    b = np.array(sharp.convert('RGBA')).astype(np.float32)
    out = a * mask[:, :, None] + b * (1.0 - mask[:, :, None])

    alpha = np.array(src.split()[3].resize((w, h), Image.NEAREST)).astype(np.float32)
    out[:, :, 3] = alpha
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), 'RGBA')


def make(src_path, faithful_path, sharp_path, out_path, **kw):
    src = Image.open(src_path).convert('RGBA')
    f = Image.open(faithful_path).convert('RGBA')
    s = Image.open(sharp_path).convert('RGBA')
    w, h = src.width * 4, src.height * 4
    f = f.resize((w, h), Image.LANCZOS)
    s = s.resize((w, h), Image.LANCZOS)
    blend(src, f, s, **kw).save(out_path, optimize=True)
    return (w, h)


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--faithful', required=True)
    ap.add_argument('--sharp', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--head', type=float, default=HEAD_FRACTION)
    ap.add_argument('--feather', type=int, default=FEATHER)
    a = ap.parse_args()
    print('OK', make(a.src, a.faithful, a.sharp, a.out, head_fraction=a.head, feather=a.feather))
