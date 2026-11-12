#!/usr/bin/env python3
"""Sample original 40723C edge masks for the player footprint on every map."""

import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "game/tests/baseline/original_map_collision_20261112.json"
STEP = 13
FOOT = (18, 16)


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def edge_bounds(center, extent, limit):
    start = center - (extent >> 1)
    end = start + extent
    if start < 1:
        end = extent + start
        start = 0
    else:
        end = min(end, limit - 1)
    return start, end


def flags_at(data, width, height, x, y):
    left, right = edge_bounds(x, FOOT[0], width)
    top, bottom = edge_bounds(y, FOOT[1], height)
    flags = 0
    for px in range(left, right + 1):
        if data[top * width + px] == 0:
            flags |= 1
        if data[bottom * width + px] == 0:
            flags |= 0x100
    for py in range(top, bottom + 1):
        if data[py * width + left] == 0:
            flags |= 0x10
        if data[py * width + right] == 0:
            flags |= 0x1000
    return flags


def main():
    source = ROOT / "source/真三国群侠传/TKMat.Dat"
    rawmat = source.read_bytes()
    records = json.loads((ROOT / "game/assets/data/tkmat.json").read_text())
    assert len(rawmat) == 6000 * 384
    assert sum(record["type"] != 0 for record in records) == 2477
    manifest = json.loads((ROOT / "game/assets/grp/sc/manifest.json").read_text())
    rows = []
    for scene in manifest:
        if scene.get("type") != "image":
            continue
        path = ROOT / "game/assets/grp/sc" / scene["l2"]
        image = Image.open(path).convert("L")
        width, height = image.size
        assert (width, height) == (scene["width"], scene["height"])
        pixels = image.tobytes()
        masks = bytearray()
        for x in range(0, width, STEP):
            for y in range(0, height, STEP):
                masks.append(flags_at(pixels, width, height, x, y) & 0xFF)
                masks.append((flags_at(pixels, width, height, x, y) >> 8) & 0xFF)
        rows.append({"scene": scene["scene_id"], "l2_sha256": sha256(path),
                     "size": [width, height], "samples": len(masks) // 2,
                     "flags_sha256": hashlib.sha256(masks).hexdigest()})
    result = {"source": "source/真三国群侠传/TKMat.Dat", "source_sha256": sha256(source),
              "basis": "Original-release 40723C archived C and exact-entry assembly",
              "footprint": list(FOOT), "sample_start": 0, "sample_step": STEP,
              "maps": rows}
    DEST.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"Original collision: maps={len(rows)} footprint={FOOT} step={STEP}")


if __name__ == "__main__":
    main()
