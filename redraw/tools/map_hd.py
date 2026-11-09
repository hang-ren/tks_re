#!/usr/bin/env python3
"""城镇地图 2x 高清化。

规格来自工程既有约定（MapScene.gd:266 `_load_hd_background`）：
HD 地图放 art/hd/{scene_id}.png|webp，尺寸为原始的 2 倍，运行时按 0.5 缩放。

地图是手绘稿（非像素图），AI 超分在瓦片/木纹上确实比 LANCZOS 更实，
且没有观察到编造内容，因此这里用 Real-ESRGAN 4x 后降到 2x。
"""
import sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.expanduser('~/.local/craft-upscale'))
from rrbd_ext import load_model
import torch, torch.nn.functional as F

MODEL = '4x-UltraSharp.pth'
_nets = {}


def _net():
    if MODEL not in _nets:
        _nets[MODEL] = load_model(MODEL)
    return _nets[MODEL]


def upscale4(arr, pad=24):
    net, dev = _net()
    t = torch.from_numpy((arr.astype(np.float32) / 255.).transpose(2, 0, 1)).unsqueeze(0).to(dev)
    t = F.pad(t, (pad, pad, pad, pad), mode='replicate')
    with torch.no_grad():
        o = net(t)
    o = o[:, :, pad * 4:-pad * 4, pad * 4:-pad * 4]
    o = o.clamp(0, 1).float().cpu().numpy()[0].transpose(1, 2, 0)
    return (o * 255 + 0.5).astype(np.uint8)


def map_to_hd(src_path, out_path, factor=2):
    im = Image.open(src_path).convert('RGB')
    big = Image.fromarray(upscale4(np.array(im)))
    out = big.resize((im.width * factor, im.height * factor), Image.LANCZOS)
    out.save(out_path, optimize=True)
    return out.size


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    print('OK', map_to_hd(a.src, a.out))
