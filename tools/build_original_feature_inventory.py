#!/usr/bin/env python3
"""Build the C1 original-function inventory from extracted original data and the audit matrix.

The generator deliberately keeps data coverage and behavioral coverage separate.  It does not
turn a parsed table into a claim that the matching gameplay is complete.
"""
from __future__ import annotations

import json
import re
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "game/assets/data"
TEXT = ROOT / "game/assets/text"
AUDIT = ROOT / "game/docs/FEATURE_AUDIT.md"
OUT_JSON = ROOT / "game/docs/ORIGINAL_FEATURE_INVENTORY.json"
OUT_MD = ROOT / "game/docs/ORIGINAL_FEATURE_INVENTORY.md"


def load_json(name: str):
    return json.loads((DATA / name).read_text(encoding="utf-8"))


def count_files(path: Path, suffix: str | None = None) -> int:
    return sum(1 for p in path.rglob("*") if p.is_file() and (suffix is None or p.suffix == suffix))


def normalize_status(raw: str) -> str:
    value = raw.replace("**", "").strip()
    if "FAIL" in value:
        return "bug"
    if "PART" in value:
        return "partial"
    if "MISS" in value:
        return "missing"
    if "PASS" in value:
        return "implemented"
    return "unclassified"


def parse_audit_rows() -> list[dict]:
    rows: list[dict] = []
    section = "unsectioned"
    for line in AUDIT.read_text(encoding="utf-8").splitlines():
        if line.startswith("## "):
            section = line[3:].strip()
        if not re.match(r"^\| [A-Z][0-9A-Z]+ \|", line):
            continue
        cells = [cell.strip() for cell in line.strip("|").split("|")]
        if len(cells) < 5 or cells[0] in {"#", "---"}:
            continue
        key, name, basis, acceptance, raw_status = cells[:5]
        rows.append(
            {
                "id": key,
                "system": section,
                "name": name,
                "original_basis": basis,
                "acceptance": acceptance,
                "legacy_status": raw_status,
                "status": normalize_status(raw_status),
                "verification": "legacy_audit",
            }
        )
    return rows


def data_inventory() -> list[dict]:
    datasets = [
        ("scene_bgm", "场景音乐表", "scene_bgm.json"),
        ("tkmat", "地图实体记录", "tkmat.json"),
        ("tkitem", "物品记录", "tkitem.json"),
        ("warpc", "人物/敌人 WarPC", "warpc.json"),
        ("tkskill", "技能记录", "tkskill.json"),
        ("tkkon", "技能效果/目标记录", "tkkon.json"),
        ("tkact", "动作记录", "tkact.json"),
        ("wardata", "战斗配置", "wardata.json"),
        ("warway", "战场地图", "warway.json"),
        ("tkshop", "商店库存记录", "tkshop.json"),
        ("tkdefunit", "脚本 DEFINE 链", "tkdefunit.json"),
    ]
    result: list[dict] = []
    for key, label, filename in datasets:
        records = load_json(filename)
        item = {
            "id": f"DATA-{key.upper()}",
            "kind": "original_dataset",
            "label": label,
            "source": f"game/assets/data/{filename}",
            "record_count": len(records),
            "behavior_status": "parsed_reference",
            "implementation_status": "separate_behavior_audit_required",
        }
        if key == "tkmat":
            item["scene_count"] = len({int(row.get("scene", -1)) for row in records})
            item["type_counts"] = dict(sorted(Counter(int(row.get("type", -1)) for row in records).items()))
        elif key == "tkskill":
            item["type_counts"] = dict(sorted(Counter(int(row.get("type", -1)) for row in records).items()))
        elif key == "tkshop":
            item["area_count"] = len({int(row.get("area_id", -1)) for row in records})
        elif key == "wardata":
            item["battle_count"] = len({int(row.get("battle_id", -1)) for row in records})
        result.append(item)

    defines = json.loads((TEXT / "tkd_defines_sc.json").read_text(encoding="utf-8"))
    tkt = json.loads((TEXT / "tkt_sc.json").read_text(encoding="utf-8"))
    result.extend(
        [
            {
                "id": "DATA-TKD-DEFINES",
                "kind": "original_dataset",
                "label": "脚本文本/DEFINE 正文",
                "source": "game/assets/text/tkd_defines_sc.json",
                "record_count": len(defines),
                "behavior_status": "parsed_reference",
                "implementation_status": "static_command_coverage_only",
            },
            {
                "id": "DATA-TKT-TEXT",
                "kind": "original_dataset",
                "label": "原版文本表",
                "source": "game/assets/text/tkt_sc.json",
                "record_count": len(tkt),
                "behavior_status": "parsed_reference",
                "implementation_status": "text_lookup_coverage_requires_runtime_review",
            },
        ]
    )
    assets = ROOT / "game/assets"
    result.extend(
        [
            {
                "id": "DATA-MAP-SCENES",
                "kind": "generated_scene_set",
                "label": "地图 TSCN 场景",
                "source": "game/features/world/map/scenes",
                "record_count": count_files(ROOT / "game/features/world/map/scenes", ".tscn"),
                "behavior_status": "scene_nodes_present",
                "implementation_status": "scene_structure_audit_required",
            },
            {
                "id": "DATA-GRP-SC",
                "kind": "original_resource_index",
                "label": "SC 地图资源索引",
                "source": "game/assets/grp/sc/manifest.json",
                "record_count": len(json.loads((assets / "grp/sc/manifest.json").read_text(encoding="utf-8"))),
                "behavior_status": "parsed_reference",
                "implementation_status": "visual_runtime_review_required",
            },
            {
                "id": "DATA-GRP-WSC",
                "kind": "original_resource_index",
                "label": "WSC 战斗地图资源索引",
                "source": "game/assets/grp/wsc/manifest.json",
                "record_count": len(json.loads((assets / "grp/wsc/manifest.json").read_text(encoding="utf-8"))),
                "behavior_status": "parsed_reference",
                "implementation_status": "visual_runtime_review_required",
            },
            {
                "id": "DATA-JVG",
                "kind": "original_resource_set",
                "label": "JVG 帧资源",
                "source": "game/assets/jvg",
                "record_count": count_files(assets / "jvg", ".png"),
                "behavior_status": "frame_set_extracted",
                "implementation_status": "animation_binding_review_required",
            },
            {
                "id": "DATA-GXP",
                "kind": "original_resource_set",
                "label": "GXP 背景/界面资源",
                "source": "game/assets/gxp",
                "record_count": count_files(assets / "gxp", ".png"),
                "behavior_status": "resource_set_extracted",
                "implementation_status": "visual_runtime_review_required",
            },
        ]
    )
    return result


# Conservative overrides based on the current evidence files.  A legacy PASS remains useful
# as an implementation hint, but does not become a fresh runtime claim automatically.
VERIFIED = {
    "A1", "A2", "A5", "A6", "A8", "A9", "A10", "A13", "A15",
    "B5", "D2", "D3", "D20", "D21", "H4", "H5", "N1", "N7",
    "P3", "P4",
}
PARTIAL = {"A12", "C9", "G5", "O3", "O6", "O7", "P2", "P6"}
BUG = {"M13"}


def finalize_features(rows: list[dict]) -> None:
    for row in rows:
        key = row["id"]
        if key in {"F10", "F11"}:
            row["status"] = "intentional_deviation"
            row["verification"] = "documented_rebuild_difference"
        elif key in BUG:
            row["status"] = "bug"
            row["verification"] = "runtime_or_source_mismatch"
        elif key in PARTIAL:
            row["status"] = "partial"
            row["verification"] = "known_gap_or_incomplete_runtime_evidence"
        elif key in VERIFIED:
            row["status"] = "implemented"
            row["verification"] = "runtime_or_static_evidence"
        elif row["status"] == "implemented":
            row["verification"] = "legacy_audit_only"
            row["status"] = "implemented_pending_verification"

    rows.append(
        {
            "id": "R04-SCRIPT-CONTEXT",
            "system": "C0/R04 运行时",
            "name": "A/B/C 链 VM 上下文与 End(0) 记账",
            "original_basis": "tksexe/script_engine_SCE.md; mat_editor/实体脚本关联机制分析.md",
            "acceptance": "B 链结束不污染 A 链；A 链 End(0) 不被一次性完成表抑制",
            "legacy_status": "new",
            "status": "implemented",
            "verification": "runtime_verified_2026-11-13",
        }
    )


def write_outputs(features: list[dict], datasets: list[dict]) -> None:
    payload = {
        "schema": "original-feature-inventory/v1",
        "generated_on": "2026-11-13",
        "scope": "原版资源/数据全集基线 + 当前复刻行为映射初版",
        "rules": {
            "dataset_coverage_is_not_behavior_coverage": True,
            "legacy_pass_requires_runtime_evidence": True,
            "source_is_read_only": True,
            "2013_reverse_engineering_excluded": True,
        },
        "datasets": datasets,
        "features": features,
    }
    OUT_JSON.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    counts = Counter(row["status"] for row in features)
    dataset_counts = Counter(item["behavior_status"] for item in datasets)
    lines = [
        "# 原版功能全集与复刻覆盖基线（C1 v1）",
        "",
        "> 生成日期：2026-11-13。该文件以 `game/assets/data`、`game/assets/text`、地图资源索引和现有功能审计为基线。数据记录数量只说明原版条目已解析，不等于对应行为已完成。2013 强化版逆向代码不在来源范围内。",
        "",
        "## 量化规则",
        "",
        "- `implemented`：当前有实现且本轮存在运行或静态证据。",
        "- `implemented_pending_verification`：旧审计标为 PASS，但本轮尚未重新取得对应运行证据。",
        "- `partial`：实现存在，但有已知缺口、视觉/时序未对齐或证据不完整。",
        "- `bug`：已有实现与原版证据冲突，需优先修复。",
        "- `intentional_deviation`：重制版明确保留的功能/数值差异，单独统计，不计入原版一致覆盖。",
        "- 数据集单独统计，不能与行为项相加为一个百分比。",
        "",
        "## 当前行为项统计",
        "",
        "| 状态 | 数量 |",
        "|---|---:|",
    ]
    for key in ["implemented", "implemented_pending_verification", "partial", "bug", "intentional_deviation", "missing", "unclassified"]:
        lines.append(f"| {key} | {counts.get(key, 0)} |")
    lines += [
        "",
        "## 原版数据与资源分母",
        "",
        "| 稳定 ID | 原版目录/表 | 条目数 | 当前意义 |",
        "|---|---|---:|---|",
    ]
    for item in datasets:
        extra = []
        for field in ["scene_count", "battle_count", "area_count", "type_counts"]:
            if field in item:
                extra.append(f"{field}={item[field]}")
        lines.append(f"| {item['id']} | `{item['source']}` | {item['record_count']} | {item['label']}; " + ("; ".join(extra) if extra else item["behavior_status"]) + " |")
    lines += [
        "",
        "## 行为清单",
        "",
        "| ID | 系统 | 原版功能 | 状态 | 证据级别 | 原版依据 |",
        "|---|---|---|---|---|---|",
    ]
    for row in features:
        basis = row["original_basis"].replace("|", "\\|")
        lines.append(f"| {row['id']} | {row['system']} | {row['name']} | {row['status']} | {row['verification']} | {basis} |")
    lines += [
        "",
        "## 当前优先队列",
        "",
        "1. `M13` 十八啦：现有战斗实现与原版 42A690 赌博小游戏链路混用，按 `evidence/original_tks_a11_dice.md` 重新拆分。",
        "2. `C9` 战斗动作：567 个被技能引用的 TKAct 中 561 个含多层，当前复刻仍需补齐技能/受击/死亡层级播放。",
        "3. `G5`、`P2`、`P6` 与 `R04-SCRIPT-CONTEXT`：继续逐 tick 对齐 wait/tick/script_PC、SetNowDef、End 模式和重进场景持久化。",
        "4. `A12`、`O3`、`O6`、`O7`：天气精灵、Logo 过场、小游戏规则、天气资源运行时证据不足或存在已知缺口。",
        "5. 对 `implemented_pending_verification` 项按系统补充真实 Main 入口探针；旧 PASS 不作为最终完成声明。",
        "",
        "## 追溯",
        "",
        "- 旧行为矩阵：`game/docs/FEATURE_AUDIT.md`。",
        "- C0 运行时清单：`game/docs/REPLICA_RUNTIME_REVIEW.md`。",
        "- C0 脚本时序证据：`game/docs/evidence/original_tks_r04_script_timing.md`。",
        "- 机器可读版本：`game/docs/ORIGINAL_FEATURE_INVENTORY.json`。",
    ]
    OUT_MD.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"features={len(features)} datasets={len(datasets)} counts={dict(counts)}")


if __name__ == "__main__":
    features = parse_audit_rows()
    finalize_features(features)
    write_outputs(features, data_inventory())
