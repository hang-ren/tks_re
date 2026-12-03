#!/usr/bin/env python3
"""Redraw the four unique skill-slot icons as smooth vector artwork.

Mu frames 58/59/60/61 are the four skill types.  The six visible slots use
[58, 58, 59, 59, 60, 61], so the first two and the middle two intentionally
share artwork.

Run with an environment that has OpenCV, numpy and Pillow, for example:

    /Users/tianzuoxin/Desktop/sanguo-upscale-lab/.venv/bin/python \
        tools/draw_skill_icons.py
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "game" / "assets" / "hd" / "skills"
CONTENT_SCALE = 0.85

# Design canvas: 37x36 logical pixels, rendered at 8x and then supersampled.
DESIGN_W, DESIGN_H = 296, 288
SUPERSAMPLE = 4
RENDER_W, RENDER_H = DESIGN_W * SUPERSAMPLE, DESIGN_H * SUPERSAMPLE
OUT_W, OUT_H = 592, 576

SPECS = (
    ("type0_silver", (0xF2F7F7, 0xB6C5C9, 0x64757A), 0x14232B),
    ("type1_blue", (0xB8DDFF, 0x4F90E2, 0x1B4A8F), 0x101B33),
    ("type2_gold", (0xFFF0AD, 0xD9AD3D, 0x946511), 0x2A1C07),
    ("type3_green", (0xDBFF91, 0x7BD13C, 0x318516), 0x15250D),
)


def rgb(value: int) -> np.ndarray:
    return np.array([(value >> 16) & 255, (value >> 8) & 255, value & 255],
                    np.float32)


def curve(points: list[tuple[float, float]],
          steps: int = 28) -> list[tuple[float, float]]:
    """Sample a Catmull-Rom spline through points."""
    result: list[tuple[float, float]] = []
    for index in range(len(points) - 1):
        p0 = points[max(0, index - 1)]
        p1 = points[index]
        p2 = points[index + 1]
        p3 = points[min(len(points) - 1, index + 2)]
        for step in range(steps):
            t = step / steps
            t2, t3 = t * t, t * t * t
            x = 0.5 * (2 * p1[0] + (-p0[0] + p2[0]) * t
                       + (2 * p0[0] - 5 * p1[0] + 4 * p2[0] - p3[0]) * t2
                       + (-p0[0] + 3 * p1[0] - 3 * p2[0] + p3[0]) * t3)
            y = 0.5 * (2 * p1[1] + (-p0[1] + p2[1]) * t
                       + (2 * p0[1] - 5 * p1[1] + 4 * p2[1] - p3[1]) * t2
                       + (-p0[1] + 3 * p1[1] - 3 * p2[1] + p3[1]) * t3)
            result.append((x, y))
    result.append(points[-1])
    return result


def ribbon(points: list[tuple[float, float]], width: float) -> Image.Image:
    """Build a solid, gap-free thick stroke mask."""
    left: list[tuple[float, float]] = []
    right: list[tuple[float, float]] = []
    for index, point in enumerate(points):
        previous = points[max(0, index - 1)]
        following = points[min(len(points) - 1, index + 1)]
        dx, dy = following[0] - previous[0], following[1] - previous[1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        left.append((point[0] + nx * width / 2, point[1] + ny * width / 2))
        right.append((point[0] - nx * width / 2, point[1] - ny * width / 2))
    mask = Image.new("L", (RENDER_W, RENDER_H), 0)
    draw = ImageDraw.Draw(mask)
    polygon = [(x * SUPERSAMPLE, y * SUPERSAMPLE)
               for x, y in left + list(reversed(right))]
    draw.polygon(polygon, fill=255)
    radius = round(width * SUPERSAMPLE / 2)
    for x, y in (points[0], points[-1]):
        draw.ellipse((x * SUPERSAMPLE - radius, y * SUPERSAMPLE - radius,
                      x * SUPERSAMPLE + radius, y * SUPERSAMPLE + radius),
                     fill=255)
    return mask


def polygon_mask(points: list[tuple[float, float]],
                 outline_width: float = 0) -> Image.Image:
    mask = Image.new("L", (RENDER_W, RENDER_H), 0)
    draw = ImageDraw.Draw(mask)
    scaled = [(x * SUPERSAMPLE, y * SUPERSAMPLE) for x, y in points]
    draw.polygon(scaled, fill=255)
    if outline_width > 0:
        draw.line(scaled + [scaled[0]], fill=255,
                  width=round(outline_width * SUPERSAMPLE), joint="curve")
    return mask


def union(*masks: Image.Image) -> Image.Image:
    data = np.zeros((RENDER_H, RENDER_W), np.uint8)
    for mask in masks:
        data = np.maximum(data, np.array(mask))
    return Image.fromarray(data, "L")


def arrow_polygon(tail: tuple[float, float], tip: tuple[float, float],
                  shaft_width: float, head_width: float,
                  head_length: float) -> list[tuple[float, float]]:
    dx, dy = tip[0] - tail[0], tip[1] - tail[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    nx, ny = -uy, ux
    base = (tip[0] - ux * head_length, tip[1] - uy * head_length)
    return [
        tail,
        (base[0] + nx * shaft_width / 2, base[1] + ny * shaft_width / 2),
        (base[0] + nx * head_width / 2, base[1] + ny * head_width / 2),
        tip,
        (base[0] - nx * head_width / 2, base[1] - ny * head_width / 2),
        (base[0] - nx * shaft_width / 2, base[1] - ny * shaft_width / 2),
    ]


def finish(fill_mask: Image.Image, outline_mask: Image.Image,
           spec: tuple[str, tuple[int, int, int], int]) -> Image.Image:
    _, colors, outline_color = spec
    fill_alpha = np.array(fill_mask.resize(
        (OUT_W, OUT_H), Image.Resampling.LANCZOS)).astype(np.float32) / 255
    outline_alpha = np.array(outline_mask.resize(
        (OUT_W, OUT_H), Image.Resampling.LANCZOS)).astype(np.float32) / 255

    ys, xs = np.mgrid[0:OUT_H, 0:OUT_W]
    amount = np.clip(0.62 * ys / OUT_H + 0.38 * xs / OUT_W, 0, 1)
    top, mid, bottom = (rgb(color) for color in colors)
    gradient = np.where(
        (amount < 0.55)[..., None],
        top + (mid - top) * (amount / 0.55)[..., None],
        mid + (bottom - mid) * ((amount - 0.55) / 0.45)[..., None],
    )
    gradient = np.clip(gradient * (1.03 - 0.18 * amount)[..., None], 0, 255)

    outline = np.zeros((OUT_H, OUT_W, 4), np.uint8)
    outline[..., :3] = rgb(outline_color).astype(np.uint8)
    outline[..., 3] = (outline_alpha * 255).astype(np.uint8)
    image = Image.fromarray(outline, "RGBA")
    fill = np.dstack([gradient.astype(np.uint8),
                      (fill_alpha * 255).astype(np.uint8)]).astype(np.uint8)
    image.alpha_composite(Image.fromarray(fill, "RGBA"))
    result = np.array(image)

    shifted = cv2.warpAffine(
        (fill_alpha * 255).astype(np.uint8),
        np.float32([[1, 0, -9], [0, 1, -11]]), (OUT_W, OUT_H)
    ).astype(np.float32) / 255
    rim = np.clip(fill_alpha - shifted, 0, 1)
    rim = cv2.GaussianBlur(rim.astype(np.float32), (0, 0), 1.6)[..., None]
    result[..., :3] = np.clip(
        result[..., :3].astype(np.float32) * (1 - 0.38 * rim)
        + 255 * 0.38 * rim, 0, 255).astype(np.uint8)

    shifted = cv2.warpAffine(
        (fill_alpha * 255).astype(np.uint8),
        np.float32([[1, 0, 9], [0, 1, 11]]), (OUT_W, OUT_H)
    ).astype(np.float32) / 255
    edge = np.clip(fill_alpha - shifted, 0, 1)
    edge = cv2.GaussianBlur(edge.astype(np.float32), (0, 0), 1.6)[..., None]
    result[..., :3] = np.clip(
        result[..., :3].astype(np.float32) * (1 - 0.22 * edge),
        0, 255).astype(np.uint8)
    return Image.fromarray(result, "RGBA")


def silver(spec) -> Image.Image:
    center = [
        (76, 54), (128, 62), (185, 84), (222, 126), (230, 176),
        (214, 218), (178, 244), (135, 245), (94, 224), (69, 190),
        (66, 151), (82, 118), (111, 99), (142, 101), (168, 118),
        (180, 145), (176, 172), (158, 190),
    ]
    path = curve(center, 30)
    flag = [(43, 28), (112, 37), (99, 64), (86, 84), (70, 69), (63, 46)]
    fill = union(ribbon(path, 42), polygon_mask(flag))
    outline = union(ribbon(path, 66), polygon_mask(flag, 24))
    return finish(fill, outline, spec)


def blue(spec) -> Image.Image:
    points = arrow_polygon((258, 224), (46, 58), 54, 132, 88)
    return finish(polygon_mask(points), polygon_mask(points, 20), spec)


def gold(spec) -> Image.Image:
    path = curve([
        (108, 190), (145, 184), (180, 160), (207, 130), (222, 102),
    ], 30)
    left_head = [(20, 212), (94, 155), (84, 192), (108, 224)]
    right_head = [(275, 18), (208, 70), (232, 108), (252, 122)]
    fill = union(ribbon(path, 38), polygon_mask(left_head),
                 polygon_mask(right_head))
    outline = union(ribbon(path, 64), polygon_mask(left_head, 26),
                    polygon_mask(right_head, 26))
    return finish(fill, outline, spec)


def green(spec) -> Image.Image:
    bolt = [
        (188, 28), (266, 28), (238, 111), (280, 111), (139, 260),
        (158, 172), (105, 172), (142, 111), (94, 111),
    ]
    return finish(polygon_mask(bolt), polygon_mask(bolt, 22), spec)


def fit_content(image: Image.Image) -> Image.Image:
    width = round(image.width * CONTENT_SCALE)
    height = round(image.height * CONTENT_SCALE)
    scaled = image.resize((width, height), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", image.size, (0, 0, 0, 0))
    canvas.alpha_composite(scaled, ((image.width - width) // 2,
                                    (image.height - height) // 2))
    return canvas


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = {
        "scale": 16,
        "content_scale": CONTENT_SCALE,
        "source": "Mu frames 58-61; smooth vector redraw",
        "slots": [58, 58, 59, 59, 60, 61],
        "icons": {},
    }
    for spec, draw in zip(SPECS, (silver, blue, gold, green)):
        image = fit_content(draw(spec))
        image.save(OUT / f"{spec[0]}.webp", "WEBP",
                   lossless=True, method=6)
        manifest["icons"][spec[0]] = {
            "frame": 58 + len(manifest["icons"]),
            "size": [OUT_W, OUT_H],
        }
    (OUT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8")
    print("wrote 4 smooth skill icons to %s" % OUT)


if __name__ == "__main__":
    main()
