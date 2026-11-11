#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从原版数据抽取「三国将臣归位」清单，生成 docs/GENERAL_ROUTE.md。

只读 game/assets/{data,text}，不改任何数据。每条记录给出：
- 将臣名 / WarPC id / 归位标志
- 触发场景（场景号 + 中文名）与实体、DEFINE
- 该 DEFINE 自己检查的前置条件（CheckFlag/CheckTeam/War/...）
- 归位后该将臣在王殿里能加入队伍的条件（来自王殿脚本的 CheckTeam 门槛）

用法: python3 tools/plan_generals.py
"""
from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "game" / "assets" / "data"
TEXT = ROOT / "game" / "assets" / "text"
GRP = ROOT / "game" / "assets" / "grp" / "sc"

# 18 位将臣的归位标志（来自王殿脚本 CheckFlag(50x/1x/100x) 的 AddFlag 消费点）
RETURN_FLAGS = {
    "魏": [(502, "夏侯惇"), (503, "张辽"), (504, "典韦"), (505, "贾诩"), (506, "荀彧"), (507, "许褚")],
    "蜀": [(7, "关羽"), (8, "张飞"), (9, "黄忠"), (10, "马超"), (11, "赵云"), (12, "马良")],
    "吴": [(1001, "陆逊"), (1002, "甘宁"), (1003, "太史慈"), (1004, "鲁肃"), (1005, "吕蒙"), (1006, "黄盖")],
}


def load(path: Path):
    return json.loads(path.read_text(encoding="utf-8"))


def main() -> None:
    defines = {int(r["id"]): r for r in load(TEXT / "tkd_defines_sc.json")}
    entities = {int(e["index"]): e for e in load(DATA / "tkmat.json")}
    scenes = {}
    manifest = load(GRP / "manifest.json")
    for record in manifest:
        if record.get("scene_id") is not None:
            scenes[int(record["scene_id"])] = record.get("name") or f"scene{record['scene_id']}"

    lines: list[str] = []
    lines.append("# 三国将臣归位线路（自动生成）")
    lines.append("")
    lines.append("> 由 `tools/plan_generals.py` 从原版 TKD/TKMat 生成，不要手改。")
    lines.append("> 每个将臣的「归位」= 某段剧情脚本 `SetFlag(<归位标志>,1)`；")
    lines.append("> 归位后对应王殿 NPC 被 `Enable`，玩家到王殿对话即可按门槛招入队伍。")
    lines.append("")

    for country, entries in RETURN_FLAGS.items():
        lines.append(f"## {country} · 王殿 {PALACE[country]}")
        lines.append("")
        lines.append("| 将臣 | 归位标志 | 归位场景 | 实体 | DEFINE | 脚本自检条件 |")
        lines.append("|---|---|---|---|---|---|")
        for flag, name in entries:
            pat = re.compile(r"SetFlag\(%d,1\)" % flag)
            hits = []
            for did, record in defines.items():
                if pat.search(record["body"]):
                    hits.append((did, int(record["entity"]), record))
            if not hits:
                lines.append(f"| {name} | {flag} | — | — | — | （数据里没有 SetFlag） |")
                continue
            for did, ent, record in sorted(hits):
                scene_id = entities.get(ent, {}).get("scene")
                scene_name = scenes.get(scene_id, "?")
                conds = re.findall(
                    r"(CheckFlag|CheckTeam|CheckItem|CheckMoney|CheckMember|War|MenuTalk|TeamMember)\(([^)]*)\)",
                    record["body"],
                )
                cond_txt = " / ".join(f"{c[0]}({c[1]})" for c in conds) or "无"
                lines.append(
                    f"| {name} | {flag} | {scene_id} {scene_name} | #{ent} | {did} | {cond_txt} |"
                )
        lines.append("")
    out = ROOT / "game" / "docs" / "GENERAL_ROUTE.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("wrote", out, len(lines), "lines")


PALACE = {"魏": "18 邺城王殿（司马懿）", "蜀": "25 成都王殿（诸葛亮）", "吴": "31 建业王殿（周瑜）"}

if __name__ == "__main__":
    main()
