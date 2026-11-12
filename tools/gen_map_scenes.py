#!/usr/bin/env python3
"""把原版地图数据烘焙成「一图一场景」的 Godot 继承场景。

为什么这样做（AGENTS.md 保真原则）：
  每张地图的实体、坐标、尺寸、编号全部来自原版数据，不是手写近似：
    · `game/assets/grp/sc/manifest.json`  → 地图尺寸、背景/L1/L2 贴图名
    · `game/assets/data/tkmat.json`       → 实体（TKMat 记录）

产物：
  game/features/world/map/scenes/map_NNN.tscn
    继承 `res://features/world/map/MapScene.tscn`（基场景），只写两件事：
      1. 根节点的 `scene_id` / `map_size`（编辑器里能直接看到是哪张图）
      2. `World/Entities` 下每个实体的 MapEntity.tscn 实例，带 `entity_id` 与位置
    运行时 MapScene.gd 仍从 tkmat.json 取权威数据（脚本可改的字段太多，
    不适合硬编码进场景），场景里的节点负责「结构可见 + 可单独预览」，
    并在 `_build_entities()` 里按 entity_id 认领、补上运行时状态。

  game/features/world/map/scenes/MapSceneIndex.tres 不需要：查找走 `MapScene.scene_path_for()`。

用法：
  python3 tools/gen_map_scenes.py            # 生成/更新
  python3 tools/gen_map_scenes.py --check    # 只校验，不写文件（CI 用）
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

GAME = Path(__file__).resolve().parent.parent / "game"
MANIFEST = GAME / "assets/grp/sc/manifest.json"
TKMAT = GAME / "assets/data/tkmat.json"
OUT_DIR = GAME / "features/world/map/scenes"
BASE_SCENE = "res://features/world/map/MapScene.tscn"
ENTITY_SCENE = "res://features/world/map/entity/MapEntity.tscn"

# 全局实体（scene == -1）出现在每一张图：原版 #0 是主角，另外两条是跨图脚本实体。
GLOBAL_SCENE = -1


def load_json(path: Path):
    with path.open(encoding="utf-8") as handle:
        return json.load(handle)


def scene_table():
    manifest = load_json(MANIFEST)
    return {
        int(rec["scene_id"]): rec
        for rec in manifest
        if rec.get("type") == "image"
    }


def entities_by_scene():
    """按 scene 分桶；全局实体（scene=-1）单独一份，供每张图共享。"""
    buckets: dict[int, list] = {}
    globals_: list = []
    for rec in load_json(TKMAT):
        # 原版里 type==0 表示空槽；实测 tkmat.json 里一条都没有，保留判断以防数据变化。
        if int(rec.get("type", 0)) == 0:
            continue
        scene_id = int(rec.get("scene", 0))
        if scene_id == GLOBAL_SCENE:
            globals_.append(rec)
        else:
            buckets.setdefault(scene_id, []).append(rec)
    for rows in buckets.values():
        rows.sort(key=lambda r: int(r["index"]))
    globals_.sort(key=lambda r: int(r["index"]))
    return buckets, globals_


def format_float(value) -> str:
    number = float(value)
    if number == int(number):
        return f"{int(number)}.0"
    return repr(number)


def entity_node_lines(record: dict) -> list[str]:
    """一个实体 = MapEntity.tscn 的实例。

    只写 `entity_id` 和世界坐标：其余字段（flags/cha_block/ani_range…）运行时由
    `EntityRecord.from_dict()` 从 tkmat.json 取权威值，避免场景文件与原始数据两份真相。
    position 写进来是为了编辑器里摆位可见、`y_sort` 预览正确。
    """
    index = int(record["index"])
    x = format_float(record.get("x", 0))
    y = format_float(record.get("y", 0))
    return [
        f'[node name="Entity{index}" parent="World/Entities" instance=ExtResource("2_entity")]',
        f"position = Vector2({x}, {y})",
        f"entity_id = {index}",
        "",
    ]


def scene_lines(scene_id: int, info: dict, records: list[dict]) -> str:
    width = int(info["width"])
    height = int(info["height"])
    lines = [
        '[gd_scene load_steps=3 format=3]',
        "",
        f'[ext_resource type="PackedScene" path="{BASE_SCENE}" id="1_base"]',
        f'[ext_resource type="PackedScene" path="{ENTITY_SCENE}" id="2_entity"]',
        "",
        f'[node name="Map{scene_id:03d}" instance=ExtResource("1_base")]',
        f"scene_id = {scene_id}",
        f"map_size = Vector2({width}.0, {height}.0)",
        "",
    ]
    for record in records:
        lines.extend(entity_node_lines(record))
    return "\n".join(lines)


def render_all():
    scenes = scene_table()
    buckets, globals_ = entities_by_scene()
    rendered = {}
    for scene_id, info in sorted(scenes.items()):
        records = list(globals_) + list(buckets.get(scene_id, []))
        records.sort(key=lambda r: int(r["index"]))
        rendered[scene_id] = scene_lines(scene_id, info, records)
    return scenes, rendered


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true", help="只校验，不写文件")
    args = parser.parse_args()

    scenes, rendered = render_all()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    written = 0
    stale = []
    for scene_id, text in rendered.items():
        path = OUT_DIR / f"map_{scene_id:03d}.tscn"
        existing = path.read_text(encoding="utf-8") if path.exists() else None
        if existing == text:
            continue
        if args.check:
            stale.append(path.name)
            continue
        path.write_text(text, encoding="utf-8")
        written += 1

    # 数据里已经不存在的地图：清掉残留场景，避免「能加载一张原版没有的图」。
    wanted = {f"map_{sid:03d}.tscn" for sid in rendered}
    orphans = sorted(p.name for p in OUT_DIR.glob("map_*.tscn") if p.name not in wanted)

    buckets, globals_ = entities_by_scene()
    entity_count = len(globals_) * len(scenes) + sum(
        len(buckets.get(sid, [])) for sid in scenes)

    print(f"scenes={len(rendered)} written={written} stale={len(stale)} "
          f"orphans={len(orphans)} entity_nodes={entity_count}")
    if orphans:
        print("orphan scenes:", ", ".join(orphans))
        if not args.check:
            for name in orphans:
                (OUT_DIR / name).unlink()
            print(f"removed {len(orphans)} orphan scenes")
    if args.check and (stale or orphans):
        print("FAIL: map scenes out of date; run tools/gen_map_scenes.py")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
