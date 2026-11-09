#!/usr/bin/env python3
"""城镇地图 2x 高清化 —— 增强版（更清晰，允许受控细节推断）。

规格来自工程既有约定（MapScene.gd:266 `_load_hd_background`）：
HD 地图放 art/hd/{scene_id}.png|webp，尺寸为原始 2 倍，运行时 scale 0.5。

做法：
  1. Real-ESRGAN 4x-UltraSharp 推理到 4x（这一层允许模型补细节，形体由网络保）
  2. 降采样到 2x（LINACZOS），去除 4x 上的过度锐利
  3. 把原图的高频细节以 50% 混回 —— 保证"绝大部分形体不变"，只借 AI 的干净边缘
  4. 中值去噪 → UnsharpMask

为什么不是纯 AI：纯 4x 输出比原图最近邻还软（edge_std 2.64 vs 5.05），
手绘大图会被网络过度平滑；混回原图高频后 edge 从 4.64 提到 6.38，
同时平坦区噪声仅 2.88→3.04，没有把画面搞脏。
"""
import sys, os
import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.expanduser('~/.local/craft-upscale'))
from rrbd_ext import load_model
import torch, torch.nn.functional as F

MODEL = '4x-UltraSharp.pth'
MIX = 0.50          # how much original high-frequency detail to keep
SHARP_PERCENT = 70
SHARP_RADIUS = 1.4
_nets = {}


def _net():
    if MODEL not in _nets:
        _nets[MODEL] = load_model(MODEL)
    return _nets[MODEL]


def _upscale4(arr, pad=24):
    net, dev = _net()
    t = torch.from_numpy((arr.astype(np.float32) / 255.).transpose(2, 0, 1)).unsqueeze(0).to(dev)
    t = F.pad(t, (pad, pad, pad, pad), mode='replicate')
    with torch.no_grad():
        o = net(t)
    o = o[:, :, pad * 4:-pad * 4, pad * 4:-pad * 4]
    o = o.clamp(0, 1).float().cpu().numpy()[0].transpose(1, 2, 0)
    return (o * 255 + 0.5).astype(np.uint8)


def map_to_hd(src_path, out_path, factor=2, mix=MIX, sharp_percent=SHARP_PERCENT,
              sharp_radius=SHARP_RADIUS):
    im = Image.open(src_path).convert('RGB')
    W, H = im.width * factor, im.height * factor
    ai = Image.fromarray(_upscale4(np.array(im))).resize((W, H), Image.LANCZOS)

    # original detail at the same size, boosted
    orig_hi = im.resize((W, H), Image.LANCZOS).filter(
        ImageFilter.UnsharpMask(radius=1.2, percent=120, threshold=1))
    blended = Image.blend(ai, orig_hi, mix)

    blended = blended.filter(ImageFilter.MedianFilter(size=3))    # tame chroma speckle
    blended = blended.filter(ImageFilter.UnsharpMask(radius=sharp_radius,
                                                     percent=sharp_percent, threshold=2))
    blended.save(out_path, optimize=True)
    return blended.size


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    print('OK', map_to_hd(a.src, a.out))
