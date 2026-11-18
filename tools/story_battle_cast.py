#!/usr/bin/env python3
"""Submit one explicitly selected skill through observed battle GUI controls."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import time

import story_battle_play as board
import story_play


def caption(text: str) -> str:
    return "".join(text.split()).translate(str.maketrans({
        "\u8853": "\u672f", "\u64ca": "\u51fb", "\u5fa9": "\u590d",
    }))


def snapshot(detail: dict) -> dict:
    battle = detail["battle"]
    return {
        "session_id": detail["session_id"], "battle_id": battle["id"],
        "generation": battle["generation"], "turn": battle["turn_serial"],
        "actor": battle["active"].get("warpc_id"),
    }


def unit_state(battle: dict, slot: int) -> dict | None:
    unit = next((unit for unit in battle.get("units", [])
                 if unit.get("battle_slot") == slot), None)
    return ({key: unit.get(key) for key in
             ("battle_slot", "warpc_id", "name", "alive", "hp", "mp", "cell")}
            if unit is not None else None)


def choose(battle: dict, group: str, skill: int, slot: int,
           move: list[int] | None, previous: str | None) -> dict:
    """Never infer a spell, destination, target or replacement action."""
    if battle.get("popup", {}).get("visible"):
        if previous not in ("group", "scroll") or battle["popup"].get("kind") != "skill":
            return {"reason": "unexpected_popup"}
        entry = next((entry for entry in battle["popup"].get("entries", [])
                      if entry.get("entry_id") == skill), None)
        if entry is None or entry.get("disabled", True):
            return {"reason": "skill_unavailable", "skill": skill}
        point = entry.get("input_position", [])
        if board.visible(point):
            return {"kind": "skill", "point": point}
        clip, rect = battle["popup"].get("scroll_rect", []), entry.get("rect", [])
        if len(clip) == 2 and len(rect) == 2 and all(
                len(part) == 2 for part in clip + rect):
            (left, top), (width, height) = clip
            (_, row_top), (_, row_height) = rect
            point = [left + width / 2, top + height / 2]
            direction = 5 if row_top >= top + height else (
                4 if row_top + row_height <= top else None)
            if direction is not None and width > 0 and height > 0 and board.visible(point):
                return {"kind": "scroll", "point": point, "button": direction}
        return {"reason": "skill_not_visible", "skill": skill}
    if battle["state"] == "select_target":
        if previous != "skill" or battle.get("pending_item", -1) != -1:
            return {"reason": "unowned_target_selection"}
        target = unit_state(battle, slot)
        if target is None or not target["alive"]:
            return {"reason": "target_unavailable", "slot": slot}
        entry = next((entry for entry in battle.get("targets", [])
                      if entry["cell"] == target["cell"]), None)
        point = board.board_point(battle, entry) if entry is not None else None
        if point is None:
            return {"reason": "target_out_of_range_or_occluded", "target": target}
        return {"kind": "target", "point": point, "target": target}
    if battle["state"] in ("busy", "idle"):
        return {"reason": "waiting"}
    if battle["state"] not in ("select_move", "menu"):
        return {"reason": "unexpected_battle_state"}
    if previous in ("skill", "target"):
        return {"reason": "skill_did_not_start"}
    if move is not None and previous is None:
        if battle["state"] != "select_move":
            return {"reason": "movement_not_available"}
        entry = next((entry for entry in battle.get("reachable", [])
                      if entry["cell"] == move), None)
        point = board.board_point(battle, entry) if entry is not None else None
        return ({"kind": "move", "point": point} if point is not None else
                {"reason": "movement_not_reachable_or_occluded"})
    entry = next((entry for entry in battle.get("commands", [])
                  if caption(entry["text"]) == caption(group)
                  and not entry.get("disabled", True)
                  and board.visible(entry.get("input_position", []))), None)
    if entry is not None:
        return {"kind": "group", "point": entry["input_position"]}
    return {"reason": "move_required" if battle["state"] == "select_move"
            else "group_unavailable"}


def run(run_root: Path, battle_id: int, actor: int, group: str, skill: int,
        target_slot: int, move: list[int] | None = None, seconds: float = 15) -> dict:
    deadline = time.monotonic() + min(20, max(0, seconds))
    detail = story_play.act(run_root, {"op": "inspect"})["state"]
    battle = detail["battle"]
    if not battle.get("visible") or battle.get("id") != battle_id:
        return {"reason": "battle_id_mismatch_or_not_visible"}
    active = battle.get("active", {})
    if battle.get("auto") or not active.get("ally") or active.get("ai_controlled") \
            or active.get("warpc_id") != actor:
        return {"reason": "actor_not_available"}
    if battle.get("result_waiting"):
        return {"reason": "battle_result_requires_input"}
    if battle.get("popup", {}).get("visible") or battle["state"] not in ("menu", "select_move"):
        return {"reason": "start_requires_clean_player_turn"}
    initial = snapshot(detail)
    folder = run_root / "battle_casts"
    folder.mkdir(exist_ok=True)
    path = folder / ("{session_id}-{generation}-{battle_id}-{turn}.json".format(**initial))
    if path.exists():
        return {"reason": "cast_already_attempted", "record": str(path)}
    actor_slot = next((unit.get("battle_slot") for unit in battle.get("units", [])
                       if unit.get("warpc_id") == actor and unit.get("battle_faction") == 100),
                      None)
    record = {
        **initial, "group": group, "skill": skill, "target_slot": target_slot,
        "move": move, "actor_before": unit_state(battle, actor_slot),
        "target_before": unit_state(battle, target_slot), "actions": [],
    }
    if actor_slot is None or record["target_before"] is None:
        return {"reason": "missing_battle_slot_identity"}
    story_play.atomic_json(path, record)

    def finish(reason: str, **extra: object) -> dict:
        result = {"reason": reason, "clicks": len(record["actions"]), "record": str(path),
                  "actor_before": record["actor_before"],
                  "actor_after": unit_state(battle, actor_slot),
                  "target_before": record["target_before"],
                  "target_after": unit_state(battle, target_slot), **extra}
        record["result"] = result
        story_play.atomic_json(path, record)
        return result

    previous = None
    seen: set[str] = set()
    last_input_at = 0.0
    while True:
        if detail["session_id"] != initial["session_id"] \
                or battle.get("id") != battle_id \
                or battle.get("generation") != initial["generation"]:
            return finish("battle_context_changed")
        if not battle.get("visible") or battle.get("result_waiting") \
                or battle.get("turn_serial") != initial["turn"]:
            return finish("turn_advanced" if previous in ("skill", "target")
                          else "turn_changed_before_cast")
        if snapshot(detail) != initial or battle.get("auto"):
            return finish("actor_context_changed")
        token = battle.get("input_token")
        if not token:
            return finish("missing_battle_input_guard")
        if token in seen:
            if time.monotonic() - last_input_at > 3:
                return finish("input_did_not_advance")
        else:
            action = choose(battle, group, skill, target_slot, move, previous)
            if action.get("reason") not in (None, "waiting"):
                return finish(action["reason"], observation=action)
            if "point" in action:
                submission = {**action, "token": token, "at": time.time()}
                record["actions"].append(submission)
                story_play.atomic_json(path, record)
                x, y = action["point"]
                request = {"op": "click", "x": x, "y": y, "battle_token": token}
                if "button" in action:
                    request["button"] = action["button"]
                receipt = story_play.act(run_root, request)
                submission["receipt"] = receipt
                story_play.atomic_json(path, record)
                if not receipt.get("ok"):
                    return finish("input_rejected", receipt=receipt)
                previous = action["kind"]
                seen.add(token)
                last_input_at = time.monotonic()
        if time.monotonic() >= deadline:
            return finish("deadline_requires_inspection")
        time.sleep(0.05)
        detail = story_play.act(run_root, {"op": "inspect"})["state"]
        battle = detail["battle"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("battle_id", type=int)
    parser.add_argument("actor", type=int, help="Expected player WarPC ID.")
    parser.add_argument("--group", required=True, help="Observed command caption.")
    parser.add_argument("--skill", type=int, required=True, help="Observed popup entry ID.")
    parser.add_argument("--target-slot", type=int, required=True, help="Unique battle_slot.")
    parser.add_argument("--move", type=int, nargs=2, help="Explicit observed reachable cell.")
    parser.add_argument("--run-root", type=Path, default=story_play.DEFAULT_RUN)
    args = parser.parse_args()
    print(json.dumps(run(args.run_root, args.battle_id, args.actor, args.group,
                         args.skill, args.target_slot, args.move), ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
