#!/usr/bin/env python3
"""菜单 UI 2x 高清化 —— 刻意不用 AI 超分。

实测（TitleMenu）：
  - 书法大标题：AI 能保住笔锋，可以接受
  - 细笔画菜单文字："的/旅/戏" 等出现笔画断裂与彩色条纹伪影
  - 量化：小字区边缘锐度 原始 9.32 > LANCZOS 8.67 > AI 8.51

细字一旦被 GAN 重写就会缺笔画，而 UI 文字对正确性零容忍，因此 UI 走
"高质量重采样 + 轻度反卷积锐化"的传统路径，宁可少锐一点，也不能改字。
"""
import numpy as np
from PIL import Image, ImageFilter


def ui_to_hd(src_path, out_path, factor=2, sharpen_percent=38, sharpen_radius=1.6):
    im = Image.open(src_path).convert('RGB')
    big = im.resize((im.width * factor, im.height * factor), Image.LANCZOS)
    if sharpen_percent > 0:
        big = big.filter(ImageFilter.UnsharpMask(radius=sharpen_radius,
                                                 percent=sharpen_percent,
                                                 threshold=3))
    big.save(out_path, optimize=True)
    return big.size


if __name__ == '__main__':
    import argparse
    ap = argparse.ArgumentParser()
    ap.add_argument('--src', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--factor', type=int, default=2)
    a = ap.parse_args()
    print('OK', ui_to_hd(a.src, a.out, a.factor))
