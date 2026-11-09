#!/usr/bin/env python3
"""PhotoCraft 驱动的「基于原图内容重新手绘」流水线。

思路：
  1. 先按透明度通道反选出背景，填成中性灰 —— 让滤镜有连续画面可画，
     否则透明区的黑色会渗进剪影边缘。
  2. 在 8x 画布上做油彩笔触 + 智能锐化 + 色阶/饱和度，
     放大后再作画，滤镜的小核才有足够的像素去形成笔触。
  3. 降回 4x，最后由外部把「源图 alpha 的最近邻放大」重新盖回去，
     保证剪影逐像素不变（PhotoCraft 的 --out 会压平图层，蒙版留不住）。

用法：
  python photocraft_repaint.py --src <png> --out <png> [--scale 4] [--work-scale 8]
"""
import argparse, json, os, subprocess, tempfile
from PIL import Image

PH = '/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli'


def _chain(src, out, W, H, w4, h4, w8, h8):
    cmds = [
        ('image.imageSize', {"width": int(w8), "height": int(h8), "resample": "bicubic"}),
        ('select.loadSelection', {"channel": "transparency", "operation": "replace"}),
        ('select.inverse', {}),
        ('edit.fill', {"contents": "color", "color": "#646f65"}),
        ('select.deselect', {}),
        # Median smooths the 8x interpolation staircase without the oil-paint
        # smear that oilPaint leaves across flat areas (white shirt).
        ('filter.noise.median', {"radius": 2}),
        ('filter.sharpen.smartSharpen', {"amount": 140, "radius": 2.0, "reduceNoise": 10}),
        ('image.adjustments.levels', {"inBlack": 10, "gamma": 1.06, "inWhite": 246}),
        ('image.adjustments.hueSaturation', {"saturation": 16}),
        ('image.imageSize', {"width": int(w4), "height": int(h4), "resample": "bicubic"}),
    ]
    args = [PH, 'run', src]
    for c, p in cmds:
        args += ['--cmd', c, '--params', json.dumps(p)]
    args += ['--out', out]
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError('photocraft failed: %s' % (r.stderr or r.stdout)[-400:])


def repaint(src, out, scale=4, work=8):
    im = Image.open(src).convert('RGBA')
    w4, h4 = im.width * scale, im.height * scale
    w8, h8 = im.width * work, im.height * work
    tmp = tempfile.mktemp(suffix='.png')
    try:
        _chain(src, tmp, im.width, im.height, w4, h4, w8, h8)
        flat = Image.open(tmp).convert('RGB')
        if flat.size != (w4, h4):
            flat = flat.resize((w4, h4), Image.LANCZOS)
        rgba = flat.convert('RGBA')
        # exact silhouette from the source, nearest-scaled
        rgba.putalpha(im.split()[3].resize((w4, h4), Image.NEAREST))
        rgba.save(out, optimize=True)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    return (w4, h4)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--scale', type=int, default=4)
    ap.add_argument('--work-scale', type=int, default=8)
    a = ap.parse_args()
    print('OK', repaint(a.src, a.out, a.scale, a.work_scale))
