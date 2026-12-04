#!/usr/bin/env python3
"""Shared hand-painted assets for menu and shop mockups."""

from __future__ import annotations

import importlib.util
import math
import shutil
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent / "assets"
OUT.mkdir(parents=True, exist_ok=True)
SOURCES = Path(__file__).resolve().parent / "sources"
BATTLE = ROOT / "game/docs/design/battle_hud_handpainted_20261204"

spec = importlib.util.spec_from_file_location(
    "handpaint_core", BATTLE / "prepare_assets.py")
hp = importlib.util.module_from_spec(spec)
assert spec.loader is not None
spec.loader.exec_module(hp)


def add_scroll_rods(image: Image.Image) -> Image.Image:
    draw = ImageDraw.Draw(image, "RGBA")
    w, h = image.size
    for y in (3, h - 21):
        draw.rounded_rectangle((5, y, w - 5, y + 18), radius=8,
                               fill=(55, 38, 22, 242),
                               outline=(30, 21, 13, 230), width=2)
        draw.line((14, y + 5, w - 14, y + 5),
                  fill=(154, 116, 64, 105), width=2)
        for x in (6, w - 22):
            draw.rounded_rectangle((x, y - 4, x + 16, y + 22), radius=6,
                                   fill=(126, 92, 49, 245),
                                   outline=(58, 40, 22, 225), width=1)
    return image


def make_icon_disc(source: Image.Image, size: int, ring: tuple[int, int, int],
                   phase: float) -> Image.Image:
    disc = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = hp.rough_circle_mask(size, phase)
    paper = hp.paper_texture(size, size, False).convert("RGBA")
    disc.paste(paper, (0, 0), mask)

    scale = 4
    ring_layer = Image.new("RGBA", (size * scale, size * scale),
                           (0, 0, 0, 0))
    draw = ImageDraw.Draw(ring_layer, "RGBA")
    cx = cy = size * scale / 2
    radius = size * scale / 2 - 5 * scale
    points = []
    for i in range(220):
        t = i / 220 * math.tau
        wobble = 1.0 + 0.012 * math.sin(7 * t + phase)
        points.append((cx + math.cos(t) * radius * wobble,
                       cy + math.sin(t) * radius * wobble))
    draw.line(points + [points[0]], fill=(*ring, 220),
              width=2 * scale, joint="curve")
    disc.alpha_composite(ring_layer.resize((size, size),
                                          Image.Resampling.LANCZOS))

    icon = source.convert("RGBA").resize((size - 12, size - 12),
                                         Image.Resampling.LANCZOS)
    inner = hp.rough_circle_mask(size - 12, phase + 0.4)
    icon.putalpha(inner)
    disc.alpha_composite(icon, (6, 6))
    return disc


def make_coin(size: int = 64) -> Image.Image:
    scale = 4
    side = size * scale
    image = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image, "RGBA")
    draw.ellipse((4 * scale, 4 * scale, side - 4 * scale, side - 4 * scale),
                 fill=(173, 132, 65, 245),
                 outline=(85, 59, 28, 235), width=3 * scale)
    draw.ellipse((9 * scale, 9 * scale, side - 9 * scale, side - 9 * scale),
                 outline=(220, 180, 100, 115), width=2 * scale)
    draw.rectangle((22 * scale, 22 * scale, 42 * scale, 42 * scale),
                   fill=(73, 52, 27, 235))
    for offset in range(3):
        draw.arc((8 * scale, (10 + offset * 2) * scale,
                  side - 8 * scale, (24 + offset * 2) * scale),
                 200, 330, fill=(238, 204, 130, 85), width=1 * scale)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def make_quantity_chip(text: str, size: int = 46) -> Image.Image:
    chip = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = hp.rough_circle_mask(size, 0.4 + len(text) * 0.3)
    paper = hp.paper_texture(size, size, False).convert("RGBA")
    chip.paste(paper, (0, 0), mask)
    draw = ImageDraw.Draw(chip, "RGBA")
    draw.ellipse((2, 2, size - 3, size - 3),
                 outline=(*hp.CINNABAR, 190), width=2)
    font = hp.ImageFont.truetype(hp.SONGTI, int(size * 0.52))
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text(((size - tw) / 2, (size - th) / 2 - bbox[1]),
              text, font=font, fill=(*hp.INK, 235))
    return chip


def crop_icons(source: Path, centers: list[float], prefix: str) -> None:
    image = Image.open(source).convert("RGBA")
    for index, cy in enumerate(centers):
        crop = image.crop((565, int(cy - 34), 635, int(cy + 34)))
        disc = make_icon_disc(crop, 64, hr(70, 51, 31), 0.3 + index * 0.37)
        disc.save(OUT / f"{prefix}_{index}.png")


def hr(r: int, g: int, b: int) -> tuple[int, int, int]:
    return (r, g, b)


def main() -> None:
    # Background and reusable battle-styled assets.
    bg = Image.open(ROOT / "game/assets/gxp/mb_painted.png").convert("RGB")
    bg = bg.resize((1920, 1440), Image.Resampling.LANCZOS)
    bg.save(OUT / "menu_background.png")
    for name in ("paper_overlay.png", "ink_vignette.png"):
        shutil.copy2(BATTLE / "assets" / name, OUT / name)

    for name, size in (("hero_roster", 112), ("cao_roster", 100),
                       ("guan_roster", 100)):
        source = {
            "hero_roster": ROOT / "game/assets/hd/portraits/fa_large/000.webp",
            "cao_roster": ROOT / "game/assets/hd/portraits/fa_large/004.webp",
            "guan_roster": ROOT / "game/assets/hd/portraits/fa_large/011.webp",
        }[name]
        ring = (151, 54, 41) if name == "hero_roster" else (78, 59, 38)
        hp.make_portrait(source, size, ring, 0.8 + size * 0.01).save(
            OUT / f"{name}.png")

    # Menu furniture.
    hp.make_panel(356, 1160, dark=True, margin=12, amp=5.0, phase=0.4,
                  border=(145, 108, 58), border_width=2.2).save(
        OUT / "roster_board.png")
    menu_sheet = add_scroll_rods(hp.make_panel(
        1500, 1210, margin=14, amp=5.4, phase=0.82,
        border=(150, 116, 63), border_width=2.2))
    menu_sheet.save(OUT / "menu_sheet.png")
    hp.make_panel(440, 770, margin=11, amp=5.0, phase=1.26,
                  fold=True).save(OUT / "menu_detail_note.png")

    for index in range(6):
        hp.make_panel(220, 88, margin=8, amp=3.8, phase=1.7 + index * 0.13,
                      border=(139, 105, 57), border_width=1.8).save(
            OUT / f"tab_{index}.png")
    hp.make_panel(220, 88, dark=True, margin=8, amp=3.8, phase=2.1,
                  border=(178, 139, 76), border_width=2.4).save(
        OUT / "tab_selected.png")
    for index in range(6):
        hp.make_panel(160, 58, margin=7, amp=3.2, phase=0.6 + index * 0.09,
                      border=(145, 111, 61), border_width=1.5).save(
            OUT / f"cat_tab_{index}.png")
    hp.make_panel(160, 58, dark=True, margin=7, amp=3.2, phase=0.93,
                  border=(178, 139, 76), border_width=2.0).save(
        OUT / "cat_tab_selected.png")

    # Shop furniture.
    shop_sheet = add_scroll_rods(hp.make_panel(
        1530, 1230, margin=14, amp=5.6, phase=0.48,
        border=(150, 116, 63), border_width=2.2))
    shop_sheet.save(OUT / "shop_sheet.png")
    hp.make_panel(430, 660, margin=10, amp=4.7, phase=1.1,
                  fold=True).save(OUT / "shop_detail_note.png")
    hp.make_panel(500, 108, dark=True, margin=9, amp=3.4, phase=1.5,
                  border=(176, 137, 74), border_width=2.4).save(
        OUT / "shop_title_plaque.png")
    hp.make_panel(220, 76, margin=8, amp=3.1, phase=1.82).save(
        OUT / "shop_mode_idle.png")
    hp.make_panel(220, 76, dark=True, margin=8, amp=3.1, phase=2.2,
                  border=(176, 137, 74), border_width=2.2).save(
        OUT / "shop_mode_selected.png")
    hp.make_panel(180, 70, margin=7, amp=3.1, phase=2.5).save(
        OUT / "shop_button_light.png")
    hp.make_panel(180, 70, dark=True, margin=7, amp=3.1, phase=2.8,
                  border=(176, 137, 74), border_width=2.1).save(
        OUT / "shop_button_dark.png")

    hp.brush_stroke(880, 76, hp.CINNABAR, 65, 3.2).save(
        OUT / "brush_selected_row.png")
    hp.brush_stroke(196, 58, hp.CINNABAR, 50, 2.7).save(
        OUT / "brush_selected_tab.png")
    hp.brush_stroke(430, 8, hp.BRONZE, 155, 3.6).save(
        OUT / "brush_divider.png")
    hp.brush_stroke(240, 14, hp.INK_SOFT, 200, 2.9).save(
        OUT / "brush_underline.png")

    hp.make_seal(["物"], 74, phase=0.5).save(OUT / "seal_inventory.png")
    hp.make_seal(["队"], 58, phase=1.1).save(OUT / "seal_party.png")
    hp.make_seal(["药"], 76, phase=1.6).save(OUT / "seal_shop.png")
    hp.make_seal(["购"], 58, phase=2.0).save(OUT / "seal_buy.png")
    hp.make_seal(["卖"], 58, phase=2.5).save(OUT / "seal_sell.png")
    hp.make_seal(["定"], 54, phase=2.8).save(OUT / "seal_confirm.png")
    hp.make_seal(["返"], 54, phase=3.1).save(OUT / "seal_cancel.png")
    hp.make_seal(["三"], 66, phase=3.4).save(OUT / "seal_three.png")
    hp.make_seal(["义"], 70, phase=3.7).save(OUT / "seal_oath.png")
    make_coin(60).save(OUT / "coin.png")
    for name, value in (("qty_1", "一"), ("qty_5", "五"), ("qty_all", "全")):
        make_quantity_chip(value, 46).save(OUT / f"{name}.png")

    crop_icons(SOURCES / "menu_items.png",
               [302, 380, 457, 534, 612, 690, 767, 845, 922, 1000],
               "menu_icon")
    crop_icons(SOURCES / "shop_items.png",
               [298, 376, 453, 531, 608], "shop_icon")
    print("wrote", len(list(OUT.glob("*.png"))), "assets")


if __name__ == "__main__":
    main()
