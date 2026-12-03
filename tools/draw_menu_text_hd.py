#!/usr/bin/env python3
"""Rebuild the party-menu text frames as 8x anti-aliased assets.

The original Mu frames 50-54 are 24px bitmap lettering.  This script keeps
their silhouettes by tracing the alpha masks into vector curves, then renders
the curves at 8x for crisp display on high-density screens.

Run with Pillow, numpy and potracer installed:

    python3 -m pip install potracer
    python3 tools/draw_menu_text_hd.py

Outputs lossless WebP files to game/assets/hd/menu_text/.
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
import potrace
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "game" / "assets" / "jvg" / "Mu" / "b000"
OUT = ROOT / "game" / "assets" / "hd" / "menu_text"

SCALE = 8
SUPERSAMPLE = 4
TEXT_COLOR = (222, 219, 222, 255)
FRAMES = {
    50: "party_team",
    51: "party_notes",
    52: "party_feats",
    53: "party_history",
    54: "dismiss",
}


def trace(path: Path) -> tuple[potrace.Path, Image.Image]:
    image = Image.open(path).convert("RGBA")
    alpha = image.getchannel("A").point(lambda value: 255 if value > 127 else 0)
    # Potrace traces black foreground on a white background.
    bitmap = potrace.Bitmap(alpha.point(lambda value: 255 - value))
    return bitmap.trace(turdsize=0, alphamax=1.0,
                        opticurve=True, opttolerance=0.2), image


def render(path: potrace.Path, size: tuple[int, int]) -> Image.Image:
    width, height = size
    render_size = (width * SCALE * SUPERSAMPLE,
                   height * SCALE * SUPERSAMPLE)
    coverage = np.zeros((render_size[1], render_size[0]), dtype=np.uint8)
    for curve in path:
        points = [(point.x * SCALE * SUPERSAMPLE,
                   point.y * SCALE * SUPERSAMPLE)
                  for point in curve.decomposition_points]
        layer = Image.new("1", render_size, 0)
        ImageDraw.Draw(layer).polygon(points, fill=1)
        coverage ^= np.asarray(layer, dtype=np.uint8)

    mask = Image.fromarray((coverage * 255).astype(np.uint8), "L")
    mask = mask.resize((width * SCALE, height * SCALE),
                       Image.Resampling.LANCZOS)
    image = Image.new("RGBA", mask.size, (0, 0, 0, 0))
    image.paste(Image.new("RGBA", mask.size, TEXT_COLOR), (0, 0), mask)
    return image


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for frame, name in FRAMES.items():
        source = SOURCE / f"f{frame:04d}.png"
        path, image = trace(source)
        result = render(path, image.size)
        destination = OUT / f"{name}.webp"
        result.save(destination, "WEBP", lossless=True, method=6)
        print(f"{frame}: {image.size} -> {result.size} {destination.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
