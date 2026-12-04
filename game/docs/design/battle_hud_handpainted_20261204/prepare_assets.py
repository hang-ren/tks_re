#!/usr/bin/env python3
"""Generate hand-painted UI materials for the battle HUD concept."""

from __future__ import annotations

import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont


ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent / "assets"
OUT.mkdir(parents=True, exist_ok=True)

RNG = np.random.default_rng(20261204)
PAPER_LIGHT = (230, 217, 190)
PAPER_DARK = (52, 48, 36)
INK = (39, 31, 23)
INK_SOFT = (72, 57, 41)
BRONZE = (139, 105, 57)
CINNABAR = (154, 54, 41)
JADE = (63, 101, 82)
INDIGO = (53, 76, 101)
CREAM = (235, 217, 178)

SONGTI = "/System/Library/Fonts/Supplemental/Songti.ttc"
HEITI = "/System/Library/Fonts/STHeiti Medium.ttc"


def _noise_rgb(width: int, height: int) -> Image.Image:
    arr = RNG.normal(0.0, 10.0, (height, width, 1))
    arr = np.repeat(arr, 3, axis=2)
    return Image.fromarray(np.clip(128 + arr, 0, 255).astype(np.uint8), "RGB")


def paper_texture(width: int, height: int, dark: bool = False) -> Image.Image:
    base = PAPER_DARK if dark else PAPER_LIGHT
    arr = np.full((height, width, 3), base, dtype=np.float32)

    low = _noise_rgb(max(2, width // 4), max(2, height // 4)).resize(
        (width, height), Image.Resampling.BICUBIC).filter(
        ImageFilter.GaussianBlur(18))
    low_arr = np.asarray(low, dtype=np.float32) - 128.0
    arr += low_arr * (0.20 if not dark else 0.08)

    fine = np.asarray(_noise_rgb(width, height), dtype=np.float32) - 128.0
    arr += fine * (0.14 if not dark else 0.06)

    image = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")
    draw = ImageDraw.Draw(image, "RGBA")

    fiber_color = (104, 84, 55, 22) if not dark else (171, 146, 94, 12)
    for _ in range(max(80, width * height // 7000)):
        x = RNG.integers(-40, width + 40)
        y = RNG.integers(0, max(1, height))
        length = int(RNG.integers(18, 150))
        tilt = int(RNG.integers(-3, 4))
        draw.line((x, y, x + length, y + tilt), fill=fiber_color,
                  width=int(RNG.integers(1, 3)))

    if dark:
        for _ in range(max(38, width // 12)):
            x = int(RNG.integers(0, max(1, width)))
            y = int(RNG.integers(-30, max(1, height)))
            length = int(RNG.integers(20, 130))
            draw.line((x, y, x + int(RNG.integers(-2, 3)), y + length),
                      fill=(151, 125, 74, 10), width=1)

    for _ in range(5 if not dark else 7):
        cx = int(RNG.integers(0, max(1, width)))
        cy = int(RNG.integers(0, max(1, height)))
        rx = int(RNG.integers(width // 8, width // 2))
        ry = int(RNG.integers(height // 8, height // 2))
        color = (104, 77, 42, 15) if not dark else (0, 0, 0, 18)
        draw.ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=color)

    image = image.filter(ImageFilter.GaussianBlur(0.55))
    return image


def _rough_series(count: int, amplitude: float, phase: float) -> np.ndarray:
    t = np.linspace(0.0, 1.0, count)
    return (
        0.46 * np.sin(2 * math.pi * (1.33 * t + phase))
        + 0.30 * np.sin(2 * math.pi * (3.17 * t + phase * 2.4))
        + 0.18 * np.sin(2 * math.pi * (7.91 * t + phase * 3.7))
        + 0.06 * RNG.normal(0, 1, count)
    ) * amplitude


def _edge_points(width: int, height: int, margin: float, amp: float,
                 phase: float) -> list[tuple[float, float]]:
    left, top = margin, margin
    right, bottom = width - margin, height - margin
    points: list[tuple[float, float]] = []

    count = 38
    off = _rough_series(count, amp, phase)
    for index in range(count):
        t = index / (count - 1)
        points.append((left + (right - left) * t, top + float(off[index])))
    off = _rough_series(count, amp, phase + 0.27)
    for index in range(count):
        t = index / (count - 1)
        points.append((right + float(off[index]), top + (bottom - top) * t))
    off = _rough_series(count, amp, phase + 0.53)
    for index in range(count):
        t = index / (count - 1)
        points.append((right - (right - left) * t, bottom + float(off[index])))
    off = _rough_series(count, amp, phase + 0.81)
    for index in range(count):
        t = index / (count - 1)
        points.append((left + float(off[index]), bottom - (bottom - top) * t))
    return points


def _rough_mask(width: int, height: int, margin: float, amp: float,
                phase: float, scale: int = 3) -> Image.Image:
    points = _edge_points(width * scale, height * scale, margin * scale,
                          amp * scale, phase)
    mask = Image.new("L", (width * scale, height * scale), 0)
    draw = ImageDraw.Draw(mask)
    draw.polygon(points, fill=255)
    return mask.resize((width, height), Image.Resampling.LANCZOS)


def _ink_border(width: int, height: int, margin: float, amp: float,
                phase: float, color: tuple[int, int, int], width_px: float,
                alpha: int, scale: int = 3) -> Image.Image:
    layer = Image.new("RGBA", (width * scale, height * scale), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer, "RGBA")
    for pass_index in range(3):
        points = _edge_points(width * scale, height * scale,
                              (margin + 1.2 * pass_index) * scale,
                              (amp + 0.45 * pass_index) * scale,
                              phase + 0.013 * pass_index)
        draw.line(points + [points[0]], fill=(*color, max(8, alpha // 3)),
                  width=max(1, int(width_px * scale)),
                  joint="curve")
    return layer.resize((width, height), Image.Resampling.LANCZOS)


def make_panel(width: int, height: int, *, dark: bool = False,
               margin: float = 10, amp: float = 4.6,
               border: tuple[int, int, int] = BRONZE,
               border_width: float = 2.0, phase: float = 0.2,
               fold: bool = False) -> Image.Image:
    paper = paper_texture(width, height, dark).convert("RGBA")
    mask = _rough_mask(width, height, margin, amp, phase)

    # Broad ink wash near the edges.
    wash = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(wash, "RGBA")
    if dark:
        draw.rectangle((0, 0, width, height), fill=(12, 12, 9, 24))
    else:
        draw.rectangle((0, 0, width, height), fill=(95, 70, 39, 8))
        draw.ellipse((-width * 0.25, -height * 0.5, width * 0.38,
                      height * 0.55), fill=(75, 58, 35, 15))
        draw.ellipse((width * 0.62, height * 0.38, width * 1.22,
                      height * 1.35), fill=(83, 57, 33, 13))
    wash = wash.filter(ImageFilter.GaussianBlur(26))
    paper.alpha_composite(wash)

    # A few darker fibre flecks make the stock read as handmade.
    flecks = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    fdraw = ImageDraw.Draw(flecks, "RGBA")
    for _ in range(25):
        x = int(RNG.integers(0, width))
        y = int(RNG.integers(0, height))
        rx = int(RNG.integers(2, 18))
        ry = int(RNG.integers(1, 5))
        fdraw.ellipse((x - rx, y - ry, x + rx, y + ry),
                      fill=(64, 47, 30, int(RNG.integers(5, 16))))
    paper.alpha_composite(flecks.filter(ImageFilter.GaussianBlur(0.8)))

    # The paper edge itself, then a hand-inked contour.
    clip = Image.new("L", (width, height), 0)
    clip.paste(mask)
    paper.putalpha(clip)

    border_layer = _ink_border(width, height, margin, amp, phase, border,
                               border_width, 190)
    inner = _ink_border(width, height, margin + 4, amp * 0.72,
                        phase + 0.11, border, max(1.0, border_width * 0.48),
                        90)
    paper.alpha_composite(border_layer)
    paper.alpha_composite(inner)

    if fold:
        draw = ImageDraw.Draw(paper, "RGBA")
        fold_x = width - margin - 2
        fold_y = height - margin - 16
        draw.polygon([(fold_x - 25, fold_y - 6), (fold_x, fold_y),
                      (fold_x - 12, fold_y + 22)],
                     fill=(189, 168, 128, 180))
        draw.line((fold_x - 25, fold_y - 6, fold_x, fold_y),
                  fill=(96, 71, 43, 130), width=2)

    return paper


def make_scroll(width: int, height: int) -> Image.Image:
    scroll = make_panel(width, height, margin=9, amp=4.2, border=BRONZE,
                        border_width=2.2, phase=0.71)
    draw = ImageDraw.Draw(scroll, "RGBA")

    # Wooden rollers at both ends.
    for x0 in (0, width - 24):
        draw.rounded_rectangle((x0, 3, x0 + 24, height - 3), radius=10,
                               fill=(61, 42, 24, 245),
                               outline=(34, 24, 15, 235), width=2)
        draw.line((x0 + 7, 8, x0 + 7, height - 8),
                  fill=(142, 107, 61, 130), width=2)
        draw.line((x0 + 17, 8, x0 + 17, height - 8),
                  fill=(29, 20, 12, 170), width=2)
        for yy in (0, height - 14):
            draw.rounded_rectangle((x0 - 2, yy, x0 + 26, yy + 14),
                                   radius=5, fill=(126, 91, 47, 245),
                                   outline=(62, 43, 24, 220), width=1)

    # Faint horizontal handling folds.
    fold = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    fdraw = ImageDraw.Draw(fold, "RGBA")
    for y in (36, 112):
        fdraw.line((30, y, width - 30, y + int(RNG.integers(-2, 3))),
                   fill=(78, 59, 37, 20), width=1)
    scroll.alpha_composite(fold.filter(ImageFilter.GaussianBlur(0.6)))
    return scroll


def rough_circle_mask(size: int, seed_phase: float, scale: int = 4) -> Image.Image:
    side = size * scale
    cx = cy = side / 2
    radius = side / 2 - 2 * scale
    points = []
    count = 220
    for i in range(count):
        t = i / count * math.tau
        wobble = (
            1.0
            + 0.014 * math.sin(5 * t + seed_phase)
            + 0.007 * math.sin(11 * t + seed_phase * 2.1)
            + 0.003 * math.sin(23 * t + seed_phase * 0.7)
        )
        r = radius * wobble
        points.append((cx + math.cos(t) * r, cy + math.sin(t) * r))
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def make_portrait(source: Path, size: int, ring: tuple[int, int, int],
                  phase: float, *, warm: bool = True) -> Image.Image:
    src = Image.open(source).convert("RGBA").resize(
        (size, size), Image.Resampling.LANCZOS)
    if warm:
        sepia = Image.new("RGBA", (size, size), (144, 109, 68, 255))
        src = Image.blend(src, sepia, 0.08)

    mask = rough_circle_mask(size, phase)
    disc = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    # Paper rim and ink contour.
    paper = Image.new("RGBA", (size, size), (*CREAM, 255))
    disc.paste(paper, (0, 0), mask)
    inner_mask = rough_circle_mask(size, phase + 0.33)
    scale = 4
    inner = inner_mask.resize((size * scale, size * scale),
                              Image.Resampling.NEAREST)
    # Shrink the mask by drawing a smaller rough circle.
    shrink = Image.new("L", (size * scale, size * scale), 0)
    ImageDraw.Draw(shrink).ellipse((12 * scale, 12 * scale,
                                    (size - 12) * scale,
                                    (size - 12) * scale), fill=255)
    inner = Image.composite(inner, Image.new("L", inner.size, 0), shrink)
    inner = inner.resize((size, size), Image.Resampling.LANCZOS)
    disc.paste(src, (0, 0), inner)

    ring_layer = Image.new("RGBA", (size * scale, size * scale),
                           (0, 0, 0, 0))
    rdraw = ImageDraw.Draw(ring_layer, "RGBA")
    cx = cy = size * scale / 2
    radius = size * scale / 2 - 7 * scale
    points = []
    for i in range(240):
        t = i / 240 * math.tau
        wobble = (1.0 + 0.008 * math.sin(7 * t + phase)
                  + 0.004 * math.sin(17 * t + phase * 1.7))
        points.append((cx + math.cos(t) * radius * wobble,
                       cy + math.sin(t) * radius * wobble))
    rdraw.line(points + [points[0]], fill=(*ring, 235),
               width=3 * scale, joint="curve")
    rdraw.line(points + [points[0]], fill=(*INK, 120),
               width=1 * scale, joint="curve")
    ring_small = ring_layer.resize((size, size), Image.Resampling.LANCZOS)
    disc.alpha_composite(ring_small)
    return disc


def make_seal(lines: list[str], size: int, *, phase: float = 0.4,
              color: tuple[int, int, int] = CINNABAR,
              direction: str = "vertical") -> Image.Image:
    scale = 4
    side = size * scale
    seal = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    draw = ImageDraw.Draw(seal, "RGBA")

    # Rough carved block.
    base = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    bdraw = ImageDraw.Draw(base, "RGBA")
    bdraw.rounded_rectangle((8 * scale, 8 * scale, side - 8 * scale,
                             side - 8 * scale), radius=9 * scale,
                            fill=(*color, 235))
    noise = np.asarray(base, dtype=np.int16).copy()
    grain = RNG.normal(0, 8, (side, side, 1))
    noise[:, :, :3] = np.clip(noise[:, :, :3] + grain, 0, 255)
    base = Image.fromarray(np.clip(noise, 0, 255).astype(np.uint8), "RGBA")
    draw = ImageDraw.Draw(base, "RGBA")

    font_path = SONGTI
    if direction == "horizontal":
        font_size = int(size * scale * 0.48)
        font = ImageFont.truetype(font_path, font_size)
        text = "".join(lines)
        bbox = draw.textbbox((0, 0), text, font=font)
        tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
        draw.text(((side - tw) / 2, (side - th) / 2 - bbox[1]),
                  text, font=font, fill=(*CREAM, 242))
    else:
        font_size = int(size * scale * 0.53) if len(lines) == 1 else (
            int(size * scale * 0.40))
        font = ImageFont.truetype(font_path, font_size)
        line_h = font_size * 1.03
        total = line_h * len(lines)
        for index, text in enumerate(lines):
            bbox = draw.textbbox((0, 0), text, font=font)
            tw = bbox[2] - bbox[0]
            draw.text(((side - tw) / 2, (side - total) / 2
                       + index * line_h - bbox[1] * 0.5),
                      text, font=font, fill=(*CREAM, 242))

    # Carve out small pits and rebuild the torn perimeter.
    pit = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    pdraw = ImageDraw.Draw(pit, "RGBA")
    for _ in range(28):
        x = int(RNG.integers(0, side))
        y = int(RNG.integers(0, side))
        r = int(RNG.integers(1, 4 * scale))
        pdraw.ellipse((x - r, y - r, x + r, y + r),
                      fill=(0, 0, 0, int(RNG.integers(30, 95))))
    mask = _rough_mask(side, side, 8 * scale, 2.0 * scale, phase, scale=1)
    alpha = base.getchannel("A")
    alpha = Image.composite(alpha, Image.new("L", alpha.size, 0), mask)
    base.putalpha(alpha)
    pit = pit.filter(ImageFilter.GaussianBlur(0.5))
    pit_alpha = pit.getchannel("A")
    pit_alpha = ImageChops.multiply(pit_alpha, base.getchannel("A"))
    pit.putalpha(pit_alpha)
    base.alpha_composite(pit)

    # Slight stamp rotation.
    base = base.rotate(RNG.uniform(-2.8, 2.8), resample=Image.Resampling.BICUBIC,
                       expand=False)
    return base.resize((size, size), Image.Resampling.LANCZOS)


def brush_stroke(width: int, height: int, color: tuple[int, int, int],
                 alpha: int = 235, seed: float = 0.4) -> Image.Image:
    scale = 4
    w, h = width * scale, height * scale
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(canvas, "RGBA")
    count = max(20, width // 2)
    t = np.linspace(0, 1, count)
    top = h * 0.16 + _rough_series(count, h * 0.11, seed)
    bottom = h * 0.84 + _rough_series(count, h * 0.10, seed + 0.2)
    inset = w * 0.025
    points = []
    for i in range(count):
        points.append((inset + (w - 2 * inset) * t[i], top[i]))
    for i in range(count - 1, -1, -1):
        points.append((inset + (w - 2 * inset) * t[i], bottom[i]))
    draw.polygon(points, fill=(*color, alpha))
    # Dry-brush streaks.
    for _ in range(max(3, height // 3)):
        yy = int(RNG.uniform(h * 0.25, h * 0.75))
        x0 = int(RNG.uniform(0, w * 0.15))
        x1 = int(RNG.uniform(w * 0.55, w))
        draw.line((x0, yy, x1, yy + int(RNG.integers(-2, 3))),
                  fill=(*color, int(alpha * 0.3)), width=max(1, scale))
    return canvas.resize((width, height), Image.Resampling.LANCZOS)


def make_icon(name: str, size: int, color: tuple[int, int, int],
              alpha: int = 225) -> Image.Image:
    scale = 4
    side = size * scale
    image = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image, "RGBA")

    def line(points, width=3 * scale, a=alpha):
        jittered = [(x * scale + RNG.normal(0, 0.55 * scale),
                     y * scale + RNG.normal(0, 0.55 * scale))
                    for x, y in points]
        draw.line(jittered, fill=(*color, a), width=int(width), joint="curve")

    if name == "sword":
        line([(11, 38), (38, 11)], 3.2 * scale)
        line([(12, 27), (22, 37)], 2.1 * scale)
        line([(9, 40), (15, 34)], 2.2 * scale)
        line([(33, 8), (40, 8), (40, 15)], 1.2 * scale, alpha // 2)
    elif name == "skill":
        draw.arc((10 * scale, 8 * scale, 39 * scale, 37 * scale),
                 200, 510, fill=(*color, alpha), width=2 * scale)
        draw.arc((17 * scale, 15 * scale, 33 * scale, 31 * scale),
                 20, 300, fill=(*color, alpha), width=2 * scale)
        draw.ellipse((22 * scale, 20 * scale, 27 * scale, 25 * scale),
                     fill=(*color, alpha))
    elif name == "item":
        draw.ellipse((17 * scale, 7 * scale, 30 * scale, 19 * scale),
                     outline=(*color, alpha), width=2 * scale)
        draw.ellipse((11 * scale, 17 * scale, 36 * scale, 40 * scale),
                     outline=(*color, alpha), width=2 * scale)
        line([(17, 17), (30, 17)], 1.6 * scale)
        line([(23, 5), (23, 10)], 1.4 * scale)
    elif name == "defend":
        line([(10, 10), (39, 10), (36, 29), (24, 41), (12, 29),
              (10, 10)], 2.7 * scale)
        line([(24, 14), (24, 34)], 1.2 * scale, alpha // 2)
    elif name == "move":
        line([(10, 38), (36, 12)], 2.6 * scale)
        line([(24, 10), (38, 10), (38, 24)], 2.2 * scale)
        line([(8, 29), (17, 38)], 1.4 * scale, alpha // 2)
    elif name == "retreat":
        for x in (12, 26):
            line([(x, 13), (x + 13, 24), (x, 35)], 2.4 * scale)
        line([(7, 9), (7, 39)], 1.2 * scale, alpha // 2)
    return image.resize((size, size), Image.Resampling.LANCZOS)


def make_cloud_motif(width: int, height: int) -> Image.Image:
    scale = 3
    w, h = width * scale, height * scale
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image, "RGBA")
    color = (127, 94, 49, 90)
    for cx, cy, r in [(w * 0.2, h * 0.5, h * 0.22),
                      (w * 0.45, h * 0.42, h * 0.30),
                      (w * 0.72, h * 0.55, h * 0.24)]:
        for delta in (0, 3):
            bbox = (cx - r + delta * scale, cy - r,
                    cx + r + delta * scale, cy + r)
            draw.arc(bbox, 20, 330, fill=color, width=2 * scale)
        draw.arc((cx - r * 0.6, cy - r * 0.5,
                  cx + r * 0.2, cy + r * 0.3),
                 210, 500, fill=color, width=2 * scale)
    draw.line((w * 0.05, h * 0.8, w * 0.92, h * 0.78),
              fill=color, width=1 * scale)
    return image.resize((width, height), Image.Resampling.LANCZOS)


def make_paper_overlay(width: int, height: int) -> Image.Image:
    tex = paper_texture(width, height, False).convert("RGB")
    gray = tex.convert("L")
    arr = np.asarray(gray, dtype=np.int16)
    arr = 128 + (arr - 187) * 0.9
    rgb = np.stack([arr, arr - 4, arr - 12], axis=2)
    overlay = Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")
    alpha = Image.new("L", (width, height), 255)
    overlay.putalpha(alpha)
    return overlay


def make_vignette(width: int, height: int) -> Image.Image:
    yy, xx = np.mgrid[0:height, 0:width]
    nx = np.abs(xx / width * 2 - 1)
    ny = np.abs(yy / height * 2 - 1)
    edge = np.clip((np.maximum(nx, ny) - 0.48) / 0.52, 0, 1) ** 1.7
    grain = RNG.normal(1.0, 0.24, (height, width))
    alpha = np.clip(edge * grain * 78, 0, 95).astype(np.uint8)
    rgba = np.zeros((height, width, 4), dtype=np.uint8)
    rgba[:, :, 0] = 28
    rgba[:, :, 1] = 22
    rgba[:, :, 2] = 14
    rgba[:, :, 3] = alpha
    return Image.fromarray(rgba, "RGBA")


def main() -> None:
    battlefield = ROOT / ("game/docs/design/battle_hud_redesign_20261204/"
                          "assets/battlefield.png")
    Image.open(battlefield).convert("RGB").save(OUT / "battlefield.png")

    make_panel(468, 232, margin=10, amp=4.8, phase=0.15).save(
        OUT / "actor_panel.png")
    make_scroll(1400, 148).save(OUT / "order_scroll.png")
    make_panel(392, 196, margin=10, amp=5.2, phase=0.84,
               fold=True).save(OUT / "target_note.png")
    make_panel(480, 420, dark=True, margin=11, amp=5.0, phase=0.57,
               border=(141, 108, 59), border_width=2.3).save(
        OUT / "command_board.png")

    portraits = [
        ("hero_panel", ROOT / "game/assets/hd/portraits/fa_large/000.webp",
         152, (153, 55, 41), 0.2),
        ("hero_order", ROOT / "game/assets/hd/portraits/fa_large/000.webp",
         96, (153, 55, 41), 0.5),
        ("cao_order", ROOT / "game/assets/hd/portraits/fa_large/004.webp",
         72, (62, 52, 37), 0.9),
        ("guan_order", ROOT / "game/assets/hd/portraits/fa_large/011.webp",
         72, (62, 52, 37), 1.3),
        ("enemy0_order",
         ROOT / "game/docs/design/battle_hud_redesign_20261204/assets/"
         "enemy_0.png", 72, (156, 58, 43), 1.7),
        ("enemy1_order",
         ROOT / "game/docs/design/battle_hud_redesign_20261204/assets/"
         "enemy_1.png", 72, (156, 58, 43), 2.1),
        ("enemy2_order",
         ROOT / "game/docs/design/battle_hud_redesign_20261204/assets/"
         "enemy_2.png", 72, (156, 58, 43), 2.5),
        ("target_portrait",
         ROOT / "game/docs/design/battle_hud_redesign_20261204/assets/"
         "enemy_0.png", 94, (156, 58, 43), 2.9),
    ]
    for name, source, size, ring, phase in portraits:
        make_portrait(source, size, ring, phase).save(OUT / f"{name}.png")

    make_seal(["当", "前"], 88, phase=0.1).save(OUT / "seal_current.png")
    make_seal(["敌"], 64, phase=0.7).save(OUT / "seal_enemy.png")
    make_seal(["序"], 54, phase=1.2).save(OUT / "seal_order.png")
    make_seal(["令"], 54, phase=1.8).save(OUT / "seal_command.png")
    make_seal(["三"], 78, phase=2.3).save(OUT / "seal_round.png")

    brush_stroke(224, 14, INK_SOFT, 210, 0.4).save(
        OUT / "brush_underline_ink.png")
    brush_stroke(210, 82, CINNABAR, 65, 1.2).save(
        OUT / "brush_attack_smear.png")
    brush_stroke(188, 8, BRONZE, 180, 2.4).save(
        OUT / "brush_divider.png")
    brush_stroke(420, 8, BRONZE, 150, 2.7).save(
        OUT / "brush_divider_wide.png")
    brush_stroke(760, 14, INK_SOFT, 85, 0.9).save(
        OUT / "brush_timeline.png")

    brush_stroke(220, 14, (42, 33, 22), 245, 0.6).save(
        OUT / "hp_bg.png")
    brush_stroke(206, 14, JADE, 245, 0.9).save(OUT / "hp_fill.png")
    brush_stroke(220, 11, (42, 33, 22), 245, 1.3).save(
        OUT / "mp_bg.png")
    brush_stroke(146, 11, INDIGO, 245, 1.6).save(OUT / "mp_fill.png")
    brush_stroke(224, 12, (54, 33, 26), 245, 1.9).save(
        OUT / "target_hp_bg.png")
    brush_stroke(154, 12, CINNABAR, 245, 2.2).save(
        OUT / "target_hp_fill.png")

    for name, color in (("cream", CREAM), ("attack", (243, 211, 142))):
        for icon in ("sword", "skill", "item", "defend", "move", "retreat"):
            make_icon(icon, 46, color,
                      222 if name == "cream" else 245).save(
                OUT / f"icon_{icon}_{name}.png")

    make_cloud_motif(220, 100).save(OUT / "cloud_motif.png")
    make_paper_overlay(1920, 1440).save(OUT / "paper_overlay.png")
    make_vignette(1920, 1440).save(OUT / "ink_vignette.png")
    print("wrote", len(list(OUT.glob("*.png"))), "assets to", OUT)


if __name__ == "__main__":
    main()
