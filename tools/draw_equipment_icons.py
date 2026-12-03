#!/usr/bin/env python3
"""Redraw the four equipment-slot icon slots at 8x.

The original Mu frames 62/64/66 are 27x27, 25x26 and 26x26.  The last two
equipment slots intentionally share the accessory icon (frame 66).

Run:
    python3 tools/draw_equipment_icons.py

The output is written to game/assets/hd/equipment/ as lossless WebP.
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "assets" / "hd" / "equipment"
S = 8
FONT_CANDIDATES = (
    ("/System/Library/Fonts/Supplemental/Songti.ttc", 1),
    ("/System/Library/Fonts/STHeiti Medium.ttc", 0),
    (str(ROOT / "game" / "art" / "font" / "NotoSansSC-Regular.otf"), 0),
)


def rgba(value: str, alpha: int = 255) -> tuple[int, int, int, int]:
    value = value.lstrip("#")
    return (int(value[0:2], 16), int(value[2:4], 16),
            int(value[4:6], 16), alpha)


def load_font(size: int) -> ImageFont.FreeTypeFont:
    for path, index in FONT_CANDIDATES:
        if Path(path).exists():
            return ImageFont.truetype(path, size, index=index)
    return ImageFont.load_default()


def poly(draw: ImageDraw.ImageDraw, points: list[tuple[float, float]],
         fill, outline=None, width: int = 1) -> None:
    draw.polygon(points, fill=fill)
    if outline is not None:
        draw.line(points + [points[0]], fill=outline, width=width, joint="curve")


def rotated_rect(cx: float, cy: float, width: float, height: float,
                 angle: float) -> list[tuple[float, float]]:
    radians = math.radians(angle)
    cos_a, sin_a = math.cos(radians), math.sin(radians)
    points = []
    for dx, dy in ((-width / 2, -height / 2), (width / 2, -height / 2),
                   (width / 2, height / 2), (-width / 2, height / 2)):
        points.append((cx + dx * cos_a - dy * sin_a,
                       cy + dx * sin_a + dy * cos_a))
    return points


def plate(width: int, height: int, x0: float, y0: float,
          x1: float, y1: float) -> tuple[Image.Image, ImageDraw.ImageDraw]:
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    poly(draw, [(x0 + 4, y0), (x1 - 4, y0), (x1, y0 + 4),
                (x1, y1 - 4), (x1 - 4, y1), (x0 + 4, y1),
                (x0, y1 - 4), (x0, y0 + 4)], rgba("272a2b"))
    poly(draw, [(x0 + 8, y0 + 6), (x1 - 10, y0 + 6),
                (x1 - 6, y0 + 10), (x0 + 6, y0 + 10)], rgba("c9ccca"))
    poly(draw, [(x0 + 6, y1 - 10), (x1 - 6, y1 - 10),
                (x1 - 10, y1 - 6), (x0 + 10, y1 - 6)], rgba("3d4142"))
    poly(draw, [(x0 + 10, y0 + 11), (x1 - 12, y0 + 11),
                (x1 - 12, y1 - 12), (x0 + 10, y1 - 12)], rgba("777b7b"))
    split = y0 + int((y1 - y0) * 0.42)
    draw.rectangle((x0 + 11, y0 + 12, x1 - 13, split), fill=rgba("8b8f8f"))
    draw.rectangle((x0 + 11, split, x1 - 13, y1 - 13), fill=rgba("6f7474"))
    draw.line((x0 + 12, y0 + 13, x1 - 14, y0 + 13),
              fill=rgba("aeb1af"), width=4)
    draw.line((x0 + 12, y0 + 13, x0 + 12, y1 - 14),
              fill=rgba("a2a5a3"), width=4)
    draw.line((x0 + 12, y1 - 14, x1 - 14, y1 - 14),
              fill=rgba("55595a"), width=5)
    draw.line((x1 - 14, y0 + 13, x1 - 14, y1 - 14),
              fill=rgba("55595a"), width=5)
    return image, draw


def text_layer(width: int, height: int, char: str, size: int,
               x: int, y: int) -> Image.Image:
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    font = load_font(size)
    draw.text((x + S, y + S), char, font=font, fill=rgba("555859"),
              stroke_width=12, stroke_fill=rgba("1d1f20"), anchor="ls")
    draw.text((x, y), char, font=font, fill=rgba("f8f8f4"),
              stroke_width=10, stroke_fill=rgba("1d1f20"), anchor="ls")
    bottom = image.getbbox()[3] if image.getbbox() is not None else height
    if bottom > height - 8:
        raise ValueError("text is clipped at the bottom: %s" % char)
    return image


def gold_bar(draw: ImageDraw.ImageDraw, cx: float, cy: float,
             width: float, height: float, angle: float) -> None:
    poly(draw, rotated_rect(cx, cy, width + 8, height + 8, angle), rgba("3a2a12"))
    poly(draw, rotated_rect(cx, cy, width, height, angle), rgba("c08a2f"))
    poly(draw, rotated_rect(cx - 3, cy - 4, width - 12, height * 0.28, angle),
         rgba("f0cf76"))
    poly(draw, rotated_rect(cx + 3, cy + 5, width - 16, height * 0.18, angle),
         rgba("7e5a1c"))


def draw_weapon(width: int = 216, height: int = 216) -> Image.Image:
    image, draw = plate(width, height, 8, 45, 170, 208)
    poly(draw, [(109, -4), (83, 20), (145, 132), (176, 104), (174, 96)],
         rgba("20272b"))
    poly(draw, [(112, -2), (88, 20), (150, 130), (177, 104)], rgba("b7bdc0"))
    poly(draw, [(109, 10), (99, 20), (157, 120), (166, 112)], rgba("eef2f3"))
    poly(draw, [(100, 24), (108, 16), (161, 112), (154, 119)], rgba("8c969a"))
    draw.line((103, 24, 161, 117), fill=rgba("f7fbfb"), width=4)
    gold_bar(draw, 163, 140, 74, 18, 45)
    poly(draw, rotated_rect(175, 163, 17, 58, 45), rgba("4b2d16"))
    poly(draw, rotated_rect(175, 163, 9, 58, 45), rgba("251a12"))
    draw.ellipse((188, 178, 212, 202), fill=rgba("3a2a12"))
    draw.ellipse((191, 181, 209, 199), fill=rgba("d0a044"))
    draw.ellipse((195, 184, 203, 190), fill=rgba("f3d27e"))
    image.alpha_composite(text_layer(width, height, "武", 104, 22, 166))
    return image


def draw_armor(width: int = 200, height: int = 208) -> Image.Image:
    image, draw = plate(width, height, 4, 44, 160, 202)
    shield = [(104, 26), (174, 17), (194, 34), (185, 112),
              (145, 181), (105, 112), (95, 34)]
    poly(draw, [(x - 3, y - 3) for x, y in shield], rgba("142d31"))
    poly(draw, shield, rgba("2f7778"))
    inner = [(108, 35), (168, 28), (184, 42), (176, 108),
             (145, 166), (114, 108), (106, 42)]
    poly(draw, inner, rgba("3e9291"))
    poly(draw, [(138, 28), (157, 25), (160, 151), (145, 166), (132, 116)],
         rgba("67b7b5"))
    poly(draw, [(150, 30), (166, 28), (172, 52), (160, 82)], rgba("b9e9e3"))
    draw.line(shield + [shield[0]], fill=rgba("88c9c5"), width=5, joint="curve")
    draw.ellipse((125, 75, 165, 115), fill=rgba("1b4a4d"))
    draw.ellipse((130, 79, 160, 109), fill=rgba("69c4bf"))
    draw.ellipse((137, 84, 151, 98), fill=rgba("d6fbf3"))
    for x, y in ((112, 38), (178, 40), (150, 156)):
        draw.ellipse((x - 5, y - 5, x + 5, y + 5), fill=rgba("d5efea"))
    image.alpha_composite(text_layer(width, height, "防", 104, 18, 160))
    return image


def draw_accessory(width: int = 208, height: int = 208) -> Image.Image:
    image, draw = plate(width, height, 6, 44, 168, 204)
    draw.line((166, 62, 166, 112), fill=rgba("3a2a12"), width=11)
    draw.line((166, 62, 166, 112), fill=rgba("caa24a"), width=5)
    draw.ellipse((128, 8, 206, 86), fill=rgba("3a2a12"))
    draw.ellipse((137, 17, 197, 77), fill=rgba("c28d35"))
    draw.ellipse((149, 29, 185, 65), fill=(0, 0, 0, 0))
    draw.arc((139, 19, 195, 75), 205, 335, fill=rgba("ffe09a"), width=7)
    draw.arc((143, 23, 191, 71), 20, 120, fill=rgba("8a611e"), width=4)
    poly(draw, [(155, 101), (177, 101), (181, 121), (151, 121)], rgba("3a2a12"))
    poly(draw, [(158, 103), (174, 103), (177, 119), (155, 119)], rgba("d1a447"))
    bean = [(166, 110), (189, 110), (196, 132), (195, 158),
            (183, 177), (166, 183), (151, 170), (148, 147), (154, 123)]
    poly(draw, [(x, y + 2) for x, y in bean], rgba("1f3d1a"))
    poly(draw, bean, rgba("58a63b"))
    poly(draw, [(166, 116), (185, 116), (189, 132), (186, 151),
                (174, 160), (160, 140), (157, 123)], rgba("78c54d"))
    draw.ellipse((165, 121, 184, 145), fill=rgba("b7e77d"))
    draw.ellipse((170, 126, 178, 134), fill=rgba("ecffd1"))
    draw.ellipse((190, 166, 202, 178), fill=rgba("3a2a12"))
    draw.ellipse((192, 168, 200, 176), fill=rgba("e4bd60"))
    image.alpha_composite(text_layer(width, height, "飾", 104, 18, 160))
    return image


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, image in (
        ("weapon", draw_weapon()),
        ("armor", draw_armor()),
        ("accessory", draw_accessory()),
    ):
        image.save(OUT / f"{name}.webp", "WEBP", lossless=True, method=6)
    print(f"wrote 3 equipment icons to {OUT}")


if __name__ == "__main__":
    main()
