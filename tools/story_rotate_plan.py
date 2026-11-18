#!/usr/bin/env python3
"""Match a saved Type6 screenshot to public art and print ordinary right clicks."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / "game/assets/jvg/MG_rotate"
ORIGIN = (61, 116)
TILE = 80


def plan(screenshot: Path) -> dict:
    with Image.open(screenshot) as image:
        if image.size != (640, 480):
            raise ValueError("Use the 640x480 viewport screenshot, not the native window capture.")
        shot = image.convert("RGB")
    references = []
    for block in range(36):
        with Image.open(ART / f"b{block:03}/f0000.png") as image:
            art = image.convert("RGB").resize((TILE, TILE), Image.Resampling.BILINEAR)
            references.append(np.asarray(art, dtype=float)[6:74, 6:74])
    tiles = []
    for tile in range(9):
        x = ORIGIN[0] + tile % 3 * TILE
        y = ORIGIN[1] + tile // 3 * TILE
        scores = np.full(36, np.inf)
        for dx in range(-1, 2):
            for dy in range(-1, 2):
                crop = np.asarray(shot.crop((x + dx, y + dy, x + dx + TILE,
                                            y + dy + TILE)), dtype=float)[6:74, 6:74]
                errors = [float(np.mean((crop - reference) ** 2))
                          for reference in references]
                scores = np.minimum(scores, errors)
        best, runner = sorted(range(36), key=lambda index: scores[index])[:2]
        error = float(scores[best])
        runner_error = float(scores[runner])
        if error > 200 or runner_error < max(1, error) * 4:
            raise ValueError(f"Tile {tile} is ambiguous; obtain a fresh unobstructed screenshot.")
        tiles.append({
            "tile": tile, "public_art_block": best, "right_clicks": (-best) % 4,
            "position": [x + TILE // 2, y + TILE // 2],
            "mse": round(error, 3), "runner_mse": round(runner_error, 3),
        })
    return {
        "puzzle": "Type6", "screenshot": str(screenshot.resolve()),
        "screenshot_sha256": hashlib.sha256(screenshot.read_bytes()).hexdigest(),
        "viewport": [640, 480], "tiles": tiles,
        "clicks": sum(tile["right_clicks"] for tile in tiles),
        "warning": "Screenshot only. Discard after any board change; verify after each tile. "
                   "This tool never reads a game process or sends input.",
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("screenshot", type=Path)
    args = parser.parse_args()
    print(json.dumps(plan(args.screenshot), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
