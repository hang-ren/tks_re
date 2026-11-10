#!/usr/bin/env python3
"""把 `redraw/fwx/v2_watercolor/map/` 的水彩地图接进游戏。

工程约定：`game/art/hd/{scene_id}.png|webp` 是原版 **2 倍尺寸**，运行时按
实际贴图尺寸回落到逻辑地图尺寸（`MapScene._load_hd_background` +
`background.scale = map_size / texture_size`）。因此这里统一：

  1. 从 manifest 读场景的原始尺寸（800×600 等）
  2. 把水彩图 lanczos 缩放到 2×（不足 2× 的放大，超过的缩小）
  3. 无损 WebP 写入 `game/art/hd/{id}.webp`

只跑 manifest 里记录的、且水彩图存在的场景；`--scenes` 可限定范围。
"""
import argparse
import json
import os
import subprocess
import sys

from PIL import Image

ROOT = os.path.expanduser('~/Desktop/sanguo')
MAP_DIR = os.path.join(ROOT, 'redraw/fwx/v2_watercolor/map')
MANIFEST = os.path.join(MAP_DIR, 'manifest.json')
HD_DIR = os.path.join(ROOT, 'game/art/hd')
SC_MANIFEST = os.path.join(ROOT, 'game/assets/grp/sc/manifest.json')
PHOTOCRAFT = '/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli'

# 已由其它流程接入且已验收，不要覆盖
PROTECTED = {0, 2}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scenes', default='')
    ap.add_argument('--dry-run', action='store_true')
    ap.add_argument('--max-diff', type=float, default=3.0)
    args = ap.parse_args()

    with open(SC_MANIFEST) as f:
        scenes = {r['scene_id']: r for r in json.load(f) if r.get('type') == 'image'}
    with open(MANIFEST) as f:
        done = json.load(f)

    want = ({int(x) for x in args.scenes.split(',') if x.strip()}
            if args.scenes else set(int(k) for k in done))
    todo = sorted(want - PROTECTED)
    print('scenes to integrate: %d' % len(todo), flush=True)

    for sid in todo:
        entry = done.get('%03d' % sid)
        info = scenes.get(sid)
        if not entry or not info:
            print('[skip] %03d (no manifest entry)' % sid, flush=True)
            continue
        src_png = os.path.join(MAP_DIR, entry['file'])
        if not os.path.exists(src_png):
            print('[skip] %03d (file missing)' % sid, flush=True)
            continue
        tw, th = info['width'] * 2, info['height'] * 2
        out = os.path.join(HD_DIR, '%03d.webp' % sid)
        im = Image.open(src_png).convert('RGB')
        if im.size != (tw, th):
            im = im.resize((tw, th), Image.LANCZOS)
        tmp = '/tmp/hd_%03d.png' % sid
        im.save(tmp)
        if args.dry_run:
            print('[dry] %03d %s -> %dx%d' % (sid, entry['name'], tw, th), flush=True)
            continue
        if os.path.exists(PHOTOCRAFT):
            # 不传 --quality：给了就是有损 WebP，水彩渐变会出现色带
            subprocess.run([PHOTOCRAFT, 'run', tmp, '--cmd', 'image.imageSize',
                            '--params', json.dumps({'width': tw, 'height': th,
                                                    'resample': 'lanczos'}),
                            '--out', out], check=True, capture_output=True)
        else:
            im.save(out, 'WEBP', lossless=True, method=5)
        os.remove(tmp)
        back = Image.open(out).convert('RGB')
        diff = max(abs(a - b) for a, b in zip(back.getpixel((tw // 2, th // 2)),
                                              im.getpixel((tw // 2, th // 2))))
        print('[hd] %03d %-14s %dx%d diff_center=%d' % (sid, entry['name'], tw, th, diff),
              flush=True)
    print('done', flush=True)


if __name__ == '__main__':
    sys.exit(main())
