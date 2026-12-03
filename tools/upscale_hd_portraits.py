#!/usr/bin/env python3
"""Rebuild the 4x portrait assets from the extracted Fa/Mu JVG frames.

Run with an environment that provides Pillow, numpy, OpenCV and
realcugan-ncnn-py, for example the existing upscale lab venv:

    /Users/tianzuoxin/Desktop/sanguo-upscale-lab/.venv/bin/python \
        tools/upscale_hd_portraits.py

The script uses RealCUGAN models-se at 4x, conservative mode, no TTA, and
low-frequency colour matching back to each source frame.
"""
from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from realcugan_ncnn_py import Realcugan

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "game" / "assets"
OUT = ASSETS / "hd" / "portraits"


def color_match(sr: Image.Image, ref: Image.Image, strength: float = 1.0) -> Image.Image:
    a = np.asarray(sr.convert("RGBA")).astype(np.float32)
    r = np.asarray(ref.convert("RGBA")).astype(np.float32)
    down = np.asarray(sr.convert("RGBA").resize(ref.size, Image.BOX)).astype(np.float32)
    diff = np.zeros((ref.height, ref.width, 3), np.float32)
    mask = (down[..., 3] > 250) & (r[..., 3] > 250)
    diff[mask] = (r[..., :3][mask] - down[..., :3][mask]) * strength
    up = np.stack(
        [cv2.resize(diff[..., i], (sr.width, sr.height),
                    interpolation=cv2.INTER_LINEAR)
         for i in range(3)], axis=2)
    out = a.copy()
    out[..., :3] = np.clip(a[..., :3] + up, 0, 255)
    return Image.fromarray(out.astype(np.uint8), "RGBA")


def upscale(engine: Realcugan, source: Path) -> Image.Image:
    image = Image.open(source).convert("RGBA")
    result = engine.process_pil(image)
    result = color_match(result, image)
    if result.size != (image.width * 4, image.height * 4):
        result = result.resize((image.width * 4, image.height * 4), Image.LANCZOS)
    return result


def save_webp(image: Image.Image, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "WEBP", lossless=True, method=6)


def flatten_frames(manifest: dict) -> list[dict]:
    frames: list[dict] = []
    for block in manifest.get("blocks", []):
        frames.extend(block.get("frames", []))
    return frames


def main() -> None:
    fa_manifest = json.loads((ASSETS / "jvg" / "Fa" / "manifest.json").read_text())
    fa_blocks = fa_manifest["blocks"]
    mu_manifest = json.loads((ASSETS / "jvg" / "Mu" / "manifest.json").read_text())
    mu_frames = flatten_frames(mu_manifest)
    engine = Realcugan(
        gpuid=0, tta_mode=False, num_threads=1, noise=-1,
        scale=4, tilesize=0, syncgap=3, model="models-se",
    )

    counts = {"fa_large": 0, "fa_small": 0, "mu": 0}
    for portrait_id in range(90):
        for kind, block, frame_index in (
            ("fa_large", portrait_id * 2, 0),
            ("fa_small", portrait_id * 2 + 1, 0),
        ):
            frame = fa_blocks[block]["frames"][frame_index]
            source = ASSETS / "jvg" / "Fa" / frame["png"]
            out = OUT / kind / f"{portrait_id:03d}.webp"
            save_webp(upscale(engine, source), out)
            counts[kind] += 1

    for portrait_id, frame_index in enumerate(range(211, 242)):
        frame = mu_frames[frame_index]
        source = ASSETS / "jvg" / "Mu" / frame["png"]
        out = OUT / "mu" / f"{portrait_id:03d}.webp"
        save_webp(upscale(engine, source), out)
        counts["mu"] += 1

    total = sum(path.stat().st_size for path in OUT.glob("*/*.webp"))
    print(json.dumps({"output": str(OUT), "counts": counts,
                      "bytes": total}, ensure_ascii=False))


if __name__ == "__main__":
    main()
