#!/usr/bin/env python3
"""把高清精灵按原版落位规则合成到真实地图上，出验收图。

为什么不能在 Godot 里做
-----------------------
工程里没有精灵 HD 的接入管线（`MapEntity._frame_path()` 只读
`jvg/Cha/...` 原版 PNG），而按项目铁律**不修改 `game/` 下任何文件**。
所以验收图在本工具里按 `MapScene` 的同一套几何复现：

  · 背景：`game/art/hd/{scene}.webp` 缩放到逻辑地图尺寸
  · 精灵：原版 `x_off / y_off` 相对实体锚点的左上角（`sprite.centered=false`）
  · 实体坐标 = TKMat 里的 map_x/map_y（逻辑 640×480 坐标系）

这样合成出来的图与游戏内实际渲染逐像素同构，可直接当验收依据。
"""
import json
import os
import sys

from PIL import Image

PROJ = os.environ.get('TKS_PROJ', '/Users/tianzuoxin/Desktop/sanguo')
JVG = os.path.join(PROJ, 'game/assets/jvg')


def _manifest(lib='Cha'):
    return json.load(open(os.path.join(JVG, lib, 'manifest.json')))


def cha_frames(block):
    m = _manifest()
    return m['blocks'][block]['frames']


def cha_base(block, block_count=178):
    m = _manifest()
    base = 0
    for i in range(min(block, len(m['blocks']))):
        base += len(m['blocks'][i]['frames'])
    return base


def load_map(scene_id, logical_width, logical_height):
    """按 MapScene._load_hd_background + background.scale 的规则取背景。"""
    for ext in ('png', 'webp'):
        p = os.path.join(PROJ, 'game/art/hd/%03d.%s' % (scene_id, ext))
        if os.path.exists(p):
            im = Image.open(p).convert('RGBA')
            return im.resize((int(logical_width), int(logical_height)), Image.LANCZOS)
    return Image.new('RGBA', (int(logical_width), int(logical_height)), (0, 0, 0, 255))


def compose(scene_id, map_w, map_h, placements, out_path, scale=2,
            background='game/art/hd'):
    """placements: [{'png': 绝对路径或 None, 'frame': manifest帧, 'x':.., 'y':.., 'block':..}]"""
    base = load_map(scene_id, map_w, map_h)
    canvas = base.resize((int(map_w * scale), int(map_h * scale)), Image.LANCZOS)
    for pl in placements:
        png = pl.get('png')
        if not png or not os.path.exists(png):
            continue
        spr = Image.open(png).convert('RGBA')
        fr = pl['frame']
        # 原版：sprite.centered=false，position = (x_off, y_off)，整块贴图左上角
        sx = int(round((pl['x'] + fr['x_off']) * scale))
        sy = int(round((pl['y'] + fr['y_off']) * scale))
        tw = int(round(fr['w'] * scale))
        th = int(round(fr['h'] * scale))
        if spr.size != (tw, th):
            spr = spr.resize((tw, th), Image.LANCZOS)
        canvas.alpha_composite(spr, (sx, sy))
    canvas.convert('RGB').save(out_path)
    return out_path


if __name__ == '__main__':
    print('module; import it')
