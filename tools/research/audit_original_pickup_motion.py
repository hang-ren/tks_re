#!/usr/bin/env python3
"""Replay archived original 407430/407AA8 movement over original L2 resources.

This is a static transcription, not execution of TKS.exe. It deliberately keeps
integer major-axis steps, the initial direction, and the original d50 budget.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
EVIDENCE = ROOT / "game/docs/evidence/original_tks_rea/headless"
RESTORED_SHA = "56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23"


def direction(start: tuple[int, int], target: tuple[int, int], mode: int = 8) -> int:
    dx, dy = target[0] - start[0], target[1] - start[1]
    if mode == 4:
        if dx > 0:
            if target[1] < start[1] - 5:
                return 2 if abs(dy) < abs(dx) else 1
            return 3 if abs(dy) < abs(dx) else 4
        if target[1] < start[1] - 5:
            return 7 if abs(dy) < abs(dx) else 8
        return 6 if abs(dy) < abs(dx) else 5
    if mode != 8:
        return 0
    if abs(dy) * 3 < abs(dx):
        return 3 if dx > 0 else 7
    if abs(dx) * 3 < abs(dy):
        return 5 if dy > 0 else 1
    if dy < 0:
        return 2 if dx > 0 else 8
    return 4 if dx > 0 else 6


def line_points(start: tuple[int, int], target: tuple[int, int], budget: int) -> list[tuple[int, int]]:
    """407430 emits points after the start; accumulator begins at zero."""
    x, y = start
    dx, dy = abs(target[0] - x), abs(target[1] - y)
    sx, sy = (1 if x < target[0] else -1), (1 if y < target[1] else -1)
    error = 0
    points = []
    for _ in range(min(max(dx, dy), budget)):
        if dx > dy:
            x += sx
            error += dy
            if error >= dx:
                error -= dx
                y += sy
        else:
            y += sy
            error += dx
            if error >= dy:
                error -= dy
                x += sx
        points.append((x, y))
    return points


def slide(facing: int, edges: int) -> tuple[int, int] | None:
    """The 407AA8 switch, including its literal 0xfffff masks in cases 6/8."""
    if facing in (1, 5):
        y = (1 if edges & 1 else 0) if facing == 1 else (-1 if edges & 0x100 else 0)
        if edges & 0x10:
            return 1, y
        return (-1, y) if edges & 0x1000 else None
    if facing in (3, 7):
        x = (-1 if edges & 0x1000 else 0) if facing == 3 else (1 if edges & 0x10 else 0)
        if edges & 1:
            return x, 1
        return (x, -1) if edges & 0x100 else None
    if facing == 2:
        return (1, 1) if edges & 1 else ((-1, -1) if edges & 0x1000 else None)
    if facing == 4:
        return (1, -1) if edges & 0x100 else ((-1, 1) if edges & 0x1000 else None)
    if facing == 6:
        return (-1, -1) if edges & 0x100 else ((1, 1) if edges & 0xFFFFF else None)
    if facing == 8:
        return (-1, 1) if edges & 1 else ((1, -1) if edges & 0xFFFFF else None)
    return 0, 0


class Terrain:
    def __init__(self, path: Path, foot: tuple[int, int]):
        image = Image.open(path).convert("L")
        self.width, self.height = image.size
        self.pixels = image.tobytes()
        self.foot = foot

    def flags(self, position: tuple[int, int]) -> int:
        x, y = position
        left, top = x - (self.foot[0] >> 1), y - (self.foot[1] >> 1)
        right, bottom = left + self.foot[0], top + self.foot[1]
        if left < 1:
            right, left = self.foot[0] + left, 0
        else:
            right = min(right, self.width - 1)
        if top < 1:
            bottom, top = self.foot[1] + top, 0
        else:
            bottom = min(bottom, self.height - 1)
        # The selected original portal/target cases stay inside the L2 buffer.
        if min(left, top) < 0 or right >= self.width or bottom >= self.height:
            raise ValueError(f"outside original L2 buffer: {position}")
        flags = 0
        for px in range(left, right + 1):
            if self.pixels[top * self.width + px] == 0:
                flags |= 1
            if self.pixels[bottom * self.width + px] == 0:
                flags |= 0x100
        for py in range(top, bottom + 1):
            if self.pixels[py * self.width + left] == 0:
                flags |= 0x10
            if self.pixels[py * self.width + right] == 0:
                flags |= 0x1000
        return flags

    def tick(self, start: tuple[int, int], target: tuple[int, int], facing: int,
             budget: int) -> tuple[tuple[int, int], bool]:
        current = start
        if budget <= 0:
            return current, False
        target_sampled = False
        while budget > 0:
            points = line_points(current, target, budget)
            if not points:
                return current, False
            target_sampled |= points[-1] == target
            blocked = next(((i, self.flags(p)) for i, p in enumerate(points) if self.flags(p)), None)
            if blocked is None:
                return points[-1], not target_sampled
            index, flags = blocked
            offset = slide(facing, flags)
            if offset is None:
                return current, False
            point = points[index]
            corrected = point[0] + offset[0], point[1] + offset[1]
            if corrected == current or self.flags(corrected):
                return current, False
            current = corrected
            budget -= index + 1
        return current, not target_sampled and current != target


def kernel_cases() -> dict:
    vectors = [(x, y) for x in [-9, -3, -1, 0, 1, 3, 9]
               for y in [-9, -6, -5, -4, -3, -1, 0, 1, 3, 9]]
    directions = [{"start": [100, 100], "target": [100 + x, 100 + y],
                   "mode": mode, "direction": direction((100, 100), (100 + x, 100 + y), mode)}
                  for mode in [4, 8] for x, y in vectors]
    lines = [{"start": [10, 10], "target": [10 + x, 10 + y], "budget": budget,
              "points": line_points((10, 10), (10 + x, 10 + y), budget)}
             for x, y in [(8, 2), (2, 8), (-8, 2), (2, -8), (-8, -2), (0, 0)]
             for budget in [0, 1, 3, 8]]
    terrain = Terrain.__new__(Terrain)
    terrain.width, terrain.height, terrain.foot = 40, 40, (3, 3)
    pixels = bytearray([1] * 1600)
    walls = [(23, y) for y in range(7, 34) if y not in (20, 21)]
    walls += [(x, 14) for x in range(5, 18)] + [(9, 30), (36, 36)]
    for x, y in walls:
        pixels[y * 40 + x] = 0
    terrain.pixels = bytes(pixels)
    ticks = []
    for start in [(10, 10), (18, 18), (30, 30)]:
        assert terrain.flags(start) == 0
        for dx, dy in [(0, -7), (7, -7), (7, 0), (7, 7), (0, 7), (-7, 7), (-7, 0), (-7, -7),
                       (9, -3), (9, -4), (-9, -3), (-9, -4), (0, 0)]:
            goal = start[0] + dx, start[1] + dy
            for mode in [4, 8]:
                for budget in [0, 1, 3, 8]:
                    facing = direction(start, goal, mode)
                    position, moving = terrain.tick(start, goal, facing, budget)
                    ticks.append({"start": start, "target": goal, "mode": mode,
                                  "budget": budget, "position": position, "moving": moving})
    return {"directions": directions, "lines": lines, "size": [40, 40], "foot": [3, 3],
            "walls": walls, "ticks": ticks}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    addresses = ["00407430", "004075c0", "0040723c", "00407aa8", "0040818c", "004099b0"]
    sources = []
    for address in addresses:
        path = EVIDENCE / f"game-{address}.json"
        evidence = json.loads(path.read_text())
        assert evidence["target_sha256"] == RESTORED_SHA and evidence["status"] == "complete"
        assert evidence["function_entry"].lower() == "0x" + address
        sources.append({"file": str(path.relative_to(ROOT)),
                        "sha256": hashlib.sha256(path.read_bytes()).hexdigest()})
    mat_path = ROOT / "source/真三国群侠传/TKMat.Dat"
    data = mat_path.read_bytes()
    assert len(data) == 6000 * 384
    raw = [struct.unpack_from("<96i", data, index * 384) for index in range(6000)]
    hero = raw[0]
    foot = hero[20], hero[21]
    budget = hero[50]
    assert budget > 0
    records = json.loads((ROOT / "game/assets/data/tkmat.json").read_text())
    for record in records:
        if record["type"] in (10, 110) or record["index"] == 0:
            assert tuple(record["raw"]) == raw[record["index"]]
    manifest = {r["scene_id"]: r for r in json.loads((ROOT / "game/assets/grp/sc/manifest.json").read_text())
                if r.get("type") == "image"}
    previous = json.loads((ROOT / "game/docs/evidence/runtime_review/r04_pickup_approach_before_20261113.json").read_text())["rows"]
    maps = {}
    rows = []
    for case in previous:
        pickup, portal = raw[case["entity"]], raw[case["source_portal"]]
        scene = case["scene"]
        assert pickup[1] == scene == portal[52]
        start, target = (portal[53], portal[54]), (pickup[10], pickup[11])
        terrain = maps.setdefault(scene, None)
        if terrain is None:
            terrain = Terrain(ROOT / "game/assets/grp/sc" / manifest[scene]["l2"], foot)
            maps[scene] = terrain
        current = start
        facing = direction(start, target)
        limit = pickup[15]
        in_range = lambda p: limit == 0 or abs(p[0] - target[0]) + abs(p[1] - target[1]) <= limit
        ticks = 0
        seen = {current}
        timeline = hashlib.sha256()
        first_repeat = -1
        moving = True
        reason = "initial_range" if in_range(current) else ""
        while not reason and ticks < 3600:
            current, moving = terrain.tick(current, target, facing, budget)
            ticks += 1
            timeline.update(struct.pack("<ii", *current))
            if in_range(current):
                reason = "entered_range"
            elif not moving:
                reason = "blocked_outside_range"
            elif current in seen:
                if first_repeat < 0:
                    first_repeat = ticks
            seen.add(current)
        rows.append({"scene": scene, "entity": case["entity"], "portal": case["source_portal"],
                     "spawn": start, "target": target, "facing": facing,
                     "initial_click_classification": case["result"],
                     "final": current, "ticks": ticks, "in_range": in_range(current),
                     "timeline_sha256": timeline.hexdigest(), "first_repeat_tick": first_repeat,
                     "result": reason or ("repeated_position_outside_range" if first_repeat >= 0
                                           else "tick_limit_outside_range")})
    result = {"method": "Static Python transcription of archived original C and exact-entry assembly; not Windows runtime",
              "scope": "Initial hero d50/footprint, original TKMat portal arrivals, unmodified L2; no story scripts or input events",
              "mat_sha256": hashlib.sha256(data).hexdigest(), "restored_target_sha256": RESTORED_SHA,
              "footprint": foot, "d50_step_budget": budget, "functions": sources,
              "kernel": kernel_cases(), "rows": rows}
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    from collections import Counter
    print("ORIGINAL_PICKUP_MOTION", len(rows), dict(Counter(r["result"] for r in rows)))


if __name__ == "__main__":
    main()
