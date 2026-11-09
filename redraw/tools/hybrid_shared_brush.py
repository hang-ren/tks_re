#!/usr/bin/env python3
"""Hybrid HD v5 — one brush for the whole sprite.

v1 stacked a PhotoCraft head on a raw GAN body. Beyond any numeric ratio,
the two halves differed in KIND: the head had crisp PhotoCraft resample+
sharpen character, the body had smooth GAN gradients with no equivalent
texture, so the join read as a change of drawing style.

Fix: push the AI body through the SAME PhotoCraft chain the head already
got. Both halves then share one resample/sharpen character, and the head
keeps the faithful eye/mouth structure (no GAN invention).
"""
import json, os, subprocess
import numpy as np
from PIL import Image

PH = '/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli'
BODY_CHAIN = [
    ('image.imageSize', {"width": 160, "height": 436, "resample": "bicubic"}),
    ('filter.noise.median', {"radius": 1}),
    ('filter.sharpen.smartSharpen', {"amount": 70, "radius": 1.8, "reduceNoise": 14}),
    ('image.adjustments.levels', {"inBlack": 8, "gamma": 1.02, "inWhite": 248}),
]
HEAD_FRACTION = 0.32
FEATHER = 10


def _style_body(sharp_png, w, h, tmp):
    cmds = list(BODY_CHAIN)
    cmds[0] = ('image.imageSize', {"width": w, "height": h, "resample": "bicubic"})
    args = [PH, 'run', sharp_png]
    for c, p in cmds:
        args += ['--cmd', c, '--params', json.dumps(p)]
    args += ['--out', tmp]
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError('photocraft body styling failed: %s' % (r.stderr or r.stdout)[-300:])
    return Image.open(tmp).convert('RGBA')


def build(src_path, faithful_path, sharp_path, out_path,
          head=HEAD_FRACTION, feather=FEATHER):
    src = Image.open(src_path).convert('RGBA')
    W, H = src.width * 4, src.height * 4
    tmp = out_path + '.body.png'
    try:
        head_im = Image.open(faithful_path).convert('RGBA').resize((W, H), Image.LANCZOS)
        body_im = _style_body(sharp_path, W, H, tmp).resize((W, H), Image.LANCZOS)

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
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True); ap.add_argument('--faithful', required=True)
    ap.add_argument('--sharp', required=True); ap.add_argument('--out', required=True)
    a = ap.parse_args()
    im = build(a.src, a.faithful, a.sharp, a.out)
    print('OK', im.size)
