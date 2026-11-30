#!/usr/bin/env python3
"""Build independent 406E50 depth fixtures from original TKMat and decoded L2."""

import hashlib
import json
from pathlib import Path
import struct

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT / "game/tests/baseline/original_map_depth_20261112.json"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def depth(layer, box, previous):
    # Literal loop bounds of original 406E50. Values outside 2..254 are sentinels.
    x, y, width, height = box
    if x >= layer.width or x <= -width or y >= layer.height or y <= -height:
        return previous
    right = x + width if x < 1 else min(x + width, layer.width - 1)
    bottom = y + height if y < 1 else min(y + height, layer.height - 1)
    left, top = max(x, 0), max(y, 0)
    # The game assumes valid entity extents; flag invalid memory ranges explicitly.
    assert right <= layer.width and bottom <= layer.height, box
    if right <= left or bottom <= top:
        return 1
    value = layer.crop((left, top, right, bottom)).getextrema()[0]
    return 1 if value == 255 else value


def main():
    source = ROOT / "source/真三国群侠传/TKMat.Dat"
    raw = source.read_bytes()
    records = json.loads((ROOT / "game/assets/data/tkmat.json").read_text())
    assert len(raw) == 6000 * 384
    for record in records:
        words = struct.unpack_from("<96i", raw, record["index"] * 384)
        assert list(words) == record["raw"]
    manifest = json.loads((ROOT / "game/assets/grp/sc/manifest.json").read_text())
    rows = []
    sampled = 0
    for scene in manifest:
        if scene.get("type") != "image":
            continue
        path = ROOT / "game/assets/grp/sc" / scene["l2"]
        image = Image.open(path).convert("L")
        assert image.size == (scene["width"], scene["height"])
        layer = image.point([v if 1 < v < 255 else 255 for v in range(256)])
        entities = []
        for record in records:
            if record["type"] == 0 or record["scene"] not in [-1, scene["scene_id"]]:
                continue
            words = record["raw"]
            value = words[22] if record["flags"] & 0x4000 else depth(layer, words[18:22], words[22])
            entities.append([record["index"], value])
        points = []
        for x in range(3, image.width, 37):
            for y in range(3, image.height, 37):
                points.append(depth(layer, [x - 9, y - 8, 18, 16], 1))
        sampled += len(points)
        rows.append({"scene": scene["scene_id"], "l2_sha256": digest(path),
                     "entities": entities, "points": points})
    result = {"source": str(source.relative_to(ROOT)), "source_sha256": digest(source),
              "basis": "Original-release 00406E50; exact-entry archived C and assembly",
              "grid": {"start": 3, "step": 37, "box": [18, 16]},
              "entity_count": sum(len(row["entities"]) for row in rows),
              "point_count": sampled, "maps": rows}
    DEST.write_text(json.dumps(result, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(f"Original map depth: maps={len(rows)} entities={result['entity_count']} points={sampled}")


if __name__ == "__main__":
    main()
