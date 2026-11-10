#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从已解出的原版数据生成「剧情线路图」。

只读 game/assets/{data,text,grp}，不改任何数据。产出 docs/STORY_ROUTE.md：
- 场景有向图（谁通往谁，入口坐标、方向、条件）
- 每个场景的主线触发体（A 链脚本 = 剧情自动推进点）
- 关键分支：CheckFlag / CheckTeam / Switch 出现的 DEFINE 与文本
- 战斗点（War 指令）
- 结局分支（TheEnd）

用法: python3 tools/build_story_route.py
"""
from __future__ import annotations

import json
import re
from collections import defaultdict, Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "game" / "assets" / "data"
TEXT = ROOT / "game" / "assets" / "text"
GRP = ROOT / "game" / "assets" / "grp" / "sc"


def load(name: str):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


def load_text(name: str):
    return json.loads((TEXT / name).read_text(encoding="utf-8"))


def scene_names() -> dict[int, str]:
    manifest = json.loads((GRP / "manifest.json").read_text(encoding="utf-8"))
    out = {}
    for s in manifest:
        sid = s.get("scene_id")
        if sid is not None:
            out[int(sid)] = s.get("name") or f"scene{sid}"
    return out


CMD_RE = re.compile(r"\b([A-Z][A-Za-z0-9]+)\s*\(([^()]*(?:\([^()]*\)[^()]*)*)\)")


def parse_calls(body: str):
    return [(m.group(1), m.group(2)) for m in CMD_RE.finditer(body)]


def ints(args: str):
    out = []
    for part in args.split(","):
        part = part.strip()
        num = re.match(r"^-?\d+", part)
        if num:
            out.append(int(num.group(0)))
    return out


def main() -> None:
    mats = load("tkmat.json")
    defines = load_text("tkd_defines_sc.json")
    defunits = load("tkdefunit.json")
    defunit_by_index = {int(d["index"]): d for d in defunits}
    names = scene_names()
    by_id = {int(r["id"]): r for r in defines}

    # ---- 传送图 -------------------------------------------------------
    portals = defaultdict(list)
    for r in mats:
        if r.get("type") != 10:
            continue
        raw = r.get("raw") or []
        if len(raw) < 57:
            continue
        src = int(r.get("scene", -1))
        portals[src].append({
            "entity": int(r["index"]),
            "box": r.get("box"),
            "dst": int(raw[52]),
            "x": int(raw[53]),
            "y": int(raw[54]),
            "dir": int(raw[56]),
            "cond": int(raw[50]),
            "dirmask": int(raw[51]),
            "blocked": int(raw[62]) if len(raw) > 62 else 0,
        })

    # ---- 每场景的脚本体 ----------------------------------------------
    scene_records = defaultdict(list)
    for r in mats:
        sid = int(r.get("scene", -1))
        if sid < 0:
            continue
        scene_records[sid].append(r)

    # DEFINE 内的关键事件
    def summarize(body: str):
        calls = parse_calls(body)
        kinds = Counter(c[0] for c in calls)
        return kinds, calls

    # 主线枢纽：含 ChangeScene 的 DEFINE，按源场景归类
    transitions = defaultdict(list)
    battles = []
    endings = []
    flags_gate = defaultdict(list)
    for r in defines:
        body = r.get("body") or ""
        did = int(r["id"])
        ent = int(r.get("entity", -1))
        comment = r.get("comment") or ""
        for name, args in parse_calls(body):
            nums = ints(args)
            if name == "ChangeScene" and len(nums) >= 1:
                transitions[nums[0]].append({"define": did, "entity": ent, "comment": comment})
            elif name == "War" and nums:
                battles.append({"define": did, "entity": ent, "comment": comment, "war": nums[0]})
            elif name in ("TheEnd",):
                endings.append({"define": did, "entity": ent, "comment": comment,
                                "ending": nums[0] if nums else None})
            elif name == "AddFlag" and len(nums) >= 2:
                flags_gate[nums[0]].append({"define": did, "entity": ent, "delta": nums[1], "comment": comment})

    # 九鼎（名称见 text/tkt_sc_by_id.json）：从 GetItem 注释反查获取点
    ding_names = {8053: "中天鼎", 8054: "干天鼎", 8055: "坤天鼎", 8056: "震天鼎",
                  8057: "艮天鼎", 8058: "坎天鼎", 8059: "离天鼎", 8060: "兑天鼎", 8061: "巽天鼎"}
    owner = defaultdict(list)
    for rec in mats:
        raw = rec.get("raw") or []
        if len(raw) <= 39:
            continue
        for chain in range(3):
            head = int(raw[39 + chain]) if len(raw) > 39 + chain else 0
            max_stage = int(raw[30 + chain]) if len(raw) > 30 + chain else 0
            index, stage = head, 1
            while index in defunit_by_index and stage <= max(max_stage, 1):
                owner[int(defunit_by_index[index].get("define_id", -1))].append(
                    (int(rec["index"]), int(rec.get("scene", -1)), chain, stage))
                nxt = int(defunit_by_index[index].get("next", 0))
                if nxt == 0:
                    break
                index, stage = nxt, stage + 1
    ding_rows = []
    for item_id, item_name in ding_names.items():
        for did, rec in by_id.items():
            if ("GetItem(%d,1)" % item_id) not in (rec.get("body") or ""):
                continue
            locs = owner.get(did) or [(-1, -1, -1, -1)]
            eid, scene, chain, _stage = locs[0]
            ding_rows.append({"item": item_id, "name": item_name, "scene": scene,
                              "entity": eid, "chain": chain, "define": did})
    ding_rows.sort(key=lambda r: (r["item"], r["scene"], r["entity"], r["define"]))
    # 同一道具在多处出现时，多数是互斥分支（幼帝生/死、吕布认识/不认识）。
    # 用首行注释作为分支标签，让读者一眼看出「只需拿一个」。
    for row in ding_rows:
        body = by_id.get(row["define"], {}).get("body") or ""
        first = next((ln.strip().lstrip(";") for ln in body.splitlines() if ln.strip()), "")
        row["label"] = first
        row["exclusive"] = False
    by_item = defaultdict(list)
    for row in ding_rows:
        by_item[row["item"]].append(row)
    for rows in by_item.values():
        if len(rows) > 1:
            for row in rows:
                row["exclusive"] = True

    lines: list[str] = []
    add = lines.append

    add("# 剧情线路图（自动生成）")
    add("")
    add("> 由 `tools/build_story_route.py` 从 `game/assets/` 的原版数据生成，不要手改。")
    add("> 数据源：TKMat（实体/传送/战斗区）、TKDefUnit（脚本链）、TKD DEFINE（脚本本体）、SC.GRP manifest（场景名）。")
    add("")
    add("## 1. 场景传送图")
    add("")
    add("每行：源场景 → 目标场景，附传送盒、落点、朝向、通过条件。")
    add("`cond` 为原版 d50：大于 0 时必须等于玩家实时 d22（`sub_406E50` 从 L2 网格算的深度），")
    add("不是静态数据；`dirmask` 是方向掩码，只有踩进盒子里且朝向命中的位才触发。")
    add("")
    add("| 源场景 | 传送体 | 传送盒 | → 目标场景 | 落点 | 朝向 | cond | dirmask |")
    add("|---|---|---|---|---|---|---|---|")
    for src in sorted(portals):
        for p in sorted(portals[src], key=lambda x: x["entity"]):
            src_name = names.get(src, f"scene{src}")
            dst_name = names.get(p["dst"], f"scene{p['dst']}")
            add(f"| {src} {src_name} | #{p['entity']} | {p['box']} | {p['dst']} {dst_name} "
                f"| ({p['x']}, {p['y']}) | {p['dir']} | {p['cond']} | {p['dirmask']} |")
    add("")

    add("## 2. 场景切换脚本（主线枢纽）")
    add("")
    add("按目标场景聚合：哪些 DEFINE 会 `ChangeScene` 到这里，以及它们的原注。")
    add("")
    for dst in sorted(transitions):
        dst_name = names.get(dst, f"scene{dst}")
        add(f"### → {dst} {dst_name}")
        add("")
        for t in transitions[dst]:
            add(f"- DEFINE `{t['define']}`（实体 #{t['entity']}）{('· ' + t['comment']) if t['comment'] else ''}")
        add("")

    add("## 2.5 主线道具（九鼎）获取点")
    add("")
    add("九鼎是打开英雄亭决战与结局的前置条件（`CheckFlag(146,7,1)` = 已拿七鼎以上）。")
    add("下表从 `GetItem(<id>,1)` 与 `;得…鼎` 注释反查，来源场景取首次挂载该 DEFINE 的实体链。")
    add("")
    add("| 道具 | 名称 | 来源场景 | 实体 | 链 | DEFINE | 触发分支 |")
    add("|---|---|---|---|---|---|---|")
    for row in ding_rows:
        branch = row["label"] if row["exclusive"] else ""
        add("| %d | %s | %d %s | #%d | %d | %d | %s |" % (
            row["item"], row["name"], row["scene"], names.get(row["scene"], ""),
            row["entity"], row["chain"], row["define"], branch))
    add("")
    if any(r["exclusive"] for r in ding_rows):
        add("同一道具出现多行表示**互斥分支**：只需在其中一条路线拿到即可（例如幼帝死/活、吕布是否认识主角）。")
        add("")

    add("## 3. 战斗点")
    add("")
    add(f"共 {len(battles)} 处 `War` 指令。")
    add("")
    add("| DEFINE | 实体 | 战斗 ID | 原注 |")
    add("|---|---|---|---|")
    for b in sorted(battles, key=lambda x: x["war"]):
        add(f"| {b['define']} | #{b['entity']} | {b['war']} | {b['comment']} |")
    add("")

    add("## 4. 结局分支")
    add("")
    add(f"共 {len(endings)} 处 `TheEnd`。貂蝉结局需要标志 #353 且貂蝉（角色 26）在队；")
    add("孙尚香结局需要标志 #360 且孙尚香（角色 27）在队；两者都不满足则走一般结局。")
    add("")
    add("| DEFINE | 实体 | 结局号 | 原注 |")
    add("|---|---|---|---|")
    for e in endings:
        add(f"| {e['define']} | #{e['entity']} | {e['ending']} | {e['comment']} |")
    add("")

    add("## 5. 主线标志增量点（前 60）")
    add("")
    add("`AddFlag` 是剧情推进的主要记录方式。分支判定用 `CheckFlag`，")
    add("出现次数最多的标志即为多结局/多分支的枢纽。")
    add("")
    add("| 标志 | 出现次数 | 涉及 DEFINE |")
    add("|---|---|---|")
    for flag, items in sorted(flags_gate.items(), key=lambda kv: -len(kv[1]))[:60]:
        dids = ", ".join(str(i["define"]) for i in items[:4])
        add(f"| #{flag} | {len(items)} | {dids}{' …' if len(items) > 4 else ''} |")
    add("")

    add("## 6. 每场景主线触发体（A 链）")
    add("")
    add("A 链脚本由 tick 自动执行，是「走进场景后剧情自己往下走」的实现方式。")
    add("下表列出每个场景里挂了 A 链的实体与首个 DEFINE 的原注。")
    add("")
    for sid in sorted(scene_records):
        recs = scene_records[sid]
        rows = []
        for r in recs:
            raw = r.get("raw") or []
            if len(raw) <= 39:
                continue
            head = int(raw[39])
            stages = int(raw[30])
            if head <= 0 or stages <= 0:
                continue
            node = next((d for d in defunits if int(d.get("index", -1)) == head), None)
            if node is None:
                continue
            did = int(node.get("define_id", -1))
            rec = by_id.get(did, {})
            rows.append((int(r["index"]), head, stages, did, rec.get("comment") or ""))
        if not rows:
            continue
        add(f"### {sid} {names.get(sid, '')}")
        add("")
        add("| 实体 | 头索引 | 链长 | 首 DEFINE | 原注 |")
        add("|---|---|---|---|---|")
        for eid, head, stages, did, comment in rows:
            add(f"| #{eid} | {head} | {stages} | {did} | {comment} |")
        add("")

    out = ROOT / "game" / "docs" / "STORY_ROUTE.md"
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {out} ({len(lines)} lines)")
    print(f"portals={sum(len(v) for v in portals.values())} transitions={sum(len(v) for v in transitions.values())} "
          f"battles={len(battles)} endings={len(endings)}")


if __name__ == "__main__":
    main()
