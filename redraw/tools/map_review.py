#!/usr/bin/env python3
"""批量水彩地图的验收报告：拼版图 + 指标汇总 + 需要人工复核的清单。

判据见 `redraw/fwx/v2_watercolor/map/README.md` 的「验收判据」一节。
"""
import argparse
import json
import os

from PIL import Image

ROOT = os.path.expanduser('~/Desktop/sanguo')
MAP_DIR = os.path.join(ROOT, 'redraw/fwx/v2_watercolor/map')
MANIFEST = os.path.join(MAP_DIR, 'manifest.json')
OUT_DIR = os.path.join(MAP_DIR, '_review')

LUM_TOL = 12.0
DARK_TOL = 8.0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--per-sheet', type=int, default=48)
    ap.add_argument('--thumb', type=int, default=220)
    args = ap.parse_args()

    with open(MANIFEST) as f:
        data = json.load(f)
    keys = sorted(data)
    os.makedirs(OUT_DIR, exist_ok=True)

    flagged = []
    print('%-5s %-16s %-8s %6s %7s %7s %7s' % ('id', 'name', 'kind', 'corr', 'dLum', 'dDark', 'dEdge'))
    for k in keys:
        e = data[k]
        s, o = e['stats_src'], e['stats_out']
        dl = o['lum'] - s['lum']
        dd = o['dark'] - s['dark']
        de = o['edge'] - s['edge']
        bad = []
        if e['edge_corr'] < 0.25:
            bad.append('corr')
        if abs(dl) > LUM_TOL:
            bad.append('lum')
        if abs(dd) > DARK_TOL:
            bad.append('dark')
        if de < -1.5:
            bad.append('edge')
        print('%-5s %-16s %-8s %6.2f %+7.1f %+7.1f %+7.1f %s'
              % (k, e['name'][:16], e['kind'], e['edge_corr'], dl, dd, de,
                 ' <-- ' + ','.join(bad) if bad else ''))
        if bad:
            flagged.append((k, e['name'], bad))

    for start in range(0, len(keys), args.per_sheet):
        chunk = keys[start:start + args.per_sheet]
        cols = 8
        rows = (len(chunk) + cols - 1) // cols
        sheet = Image.new('RGB', (cols * args.thumb, rows * args.thumb), (24, 24, 24))
        for i, k in enumerate(chunk):
            p = os.path.join(MAP_DIR, data[k]['file'])
            if not os.path.exists(p):
                continue
            im = Image.open(p).convert('RGB')
            im.thumbnail((args.thumb - 6, args.thumb - 6))
            sheet.paste(im, ((i % cols) * args.thumb + 3, (i // cols) * args.thumb + 3))
        out = os.path.join(OUT_DIR, 'sheet_%03d_%03d.png' % (start, start + len(chunk) - 1))
        sheet.save(out)
        print('sheet ->', out)

    print('\nneeds review: %d' % len(flagged))
    for k, name, bad in flagged:
        print('  %s %s %s' % (k, name, ','.join(bad)))


if __name__ == '__main__':
    main()
