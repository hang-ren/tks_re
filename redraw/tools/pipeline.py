#!/usr/bin/env python3
"""TKS 素材高清化重绘流水线

用法:
  python pipeline.py sprite  --lib Cha --block 147 --model 4x-UltraSharp.pth --out <dir>
  python pipeline.py dir     --in <png dir> --out <dir> --model ...
  python pipeline.py compare --src <orig png> --out <dir>

依赖: ~/.local/craft-upscale/venv (torch + Real-ESRGAN 权重)
不修改项目任何文件，只写 --out 指定的目录。
"""
import argparse, json, os, subprocess, sys

ROOT = '/Users/tianzuoxin/Desktop/sanguo'
VENV = os.path.expanduser('~/.local/craft-upscale/venv/bin/python')
sys.path.insert(0, os.path.expanduser('~/.local/craft-upscale'))

def run_sprite(lib, block, model, out):
    from rrbd_ext import load_model
    from sr2 import upscale
    import numpy as np
    from PIL import Image
    src = os.path.join(ROOT, 'game/assets/jvg', lib)
    man = json.load(open(os.path.join(src, 'manifest.json')))
    frames = man['blocks'][block]['frames']
    os.makedirs(out, exist_ok=True)
    net, dev = load_model(model)
    meta = []
    for f in frames:
        im = Image.open(os.path.join(src, f['png'])).convert('RGBA')
        arr = upscale(net, dev, np.array(im), pad=12)
        name = '%s%d_%04d.png' % (lib.lower(), block, f['index'])
        Image.fromarray(arr, 'RGBA').save(os.path.join(out, name), optimize=True)
        meta.append({'index': f['index'], 'src': f['png'], 'out': name,
                     'out_size': [int(arr.shape[1]), int(arr.shape[0])],
                     'x_off_hd': f['x_off'] * 4, 'y_off_hd': f['y_off'] * 4})
    json.dump({'source': '%s block %d' % (lib, block), 'scale': 4, 'model': model,
               'frames': meta}, open(os.path.join(out, 'manifest.json'), 'w'),
              ensure_ascii=False, indent=1)
    print('done %d frames -> %s' % (len(meta), out))

def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('sprite'); s.add_argument('--lib', required=True)
    s.add_argument('--block', type=int, required=True)
    s.add_argument('--model', default='4x-UltraSharp.pth'); s.add_argument('--out', required=True)
    a = ap.parse_args()
    if a.cmd == 'sprite':
        run_sprite(a.lib, a.block, a.model, a.out)

if __name__ == '__main__':
    main()
