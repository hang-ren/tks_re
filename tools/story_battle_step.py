#!/usr/bin/env python3
"""Submit one explicit battle input from a fresh observation."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import time

import story_battle_cast as cast
import story_battle_play as board
import story_play


def choose(battle: dict, action: str, value: list[str]) -> dict:
    popup = battle.get("popup", {})
    state = battle.get("state")
    if action == "back":
        if popup.get("visible") and board.visible(popup.get("back", [])):
            return {"kind": "back", "point": popup["back"],
                    "button": popup.get("back_button", 1)}
        if state in ("select_target", "select_cell"):
            return {"kind": "cancel_target", "point": [20, 470], "button": 2}
        return {"reason": "nothing_to_cancel"}
    if action in ("skill", "item"):
        if not popup.get("visible") or popup.get("kind") != action:
            return {"reason": "matching_popup_required"}
        entry_id = int(value[0])
        entry = next((entry for entry in popup.get("entries", [])
                      if entry.get("entry_id") == entry_id), None)
        if entry is None or entry.get("disabled", True):
            return {"reason": "entry_unavailable", "entry_id": entry_id}
        if not board.visible(entry.get("input_position", [])):
            return {"reason": "entry_requires_scroll", "entry_id": entry_id}
        return {"kind": action, "point": entry["input_position"], "entry_id": entry_id}
    if popup.get("visible"):
        return {"reason": "popup_requires_input"}
    if action == "move":
        if state != "select_move":
            return {"reason": "movement_not_available"}
        cell = [int(value[0]), int(value[1])]
        entry = next((entry for entry in battle.get("reachable", [])
                      if entry.get("cell") == cell), None)
        point = board.board_point(battle, entry) if entry is not None else None
        return ({"kind": "move", "point": point, "cell": cell} if point is not None
                else {"reason": "movement_not_reachable_or_occluded"})
    if action == "command":
        if state not in ("select_move", "menu"):
            return {"reason": "command_menu_required"}
        text = " ".join(value)
        entry = next((entry for entry in battle.get("commands", [])
                      if cast.caption(entry.get("text", "")) == cast.caption(text)
                      and not entry.get("disabled", True)
                      and board.visible(entry.get("input_position", []))), None)
        return ({"kind": "command", "point": entry["input_position"], "text": entry["text"]}
                if entry is not None else {"reason": "command_unavailable"})
    if action == "target":
        if state != "select_target":
            return {"reason": "target_selection_required"}
        slot = int(value[0])
        unit = cast.unit_state(battle, slot)
        if unit is None or not unit.get("alive"):
            return {"reason": "target_unavailable", "slot": slot}
        entry = next((entry for entry in battle.get("targets", [])
                      if entry.get("cell") == unit.get("cell")), None)
        point = board.board_point(battle, entry) if entry is not None else None
        return ({"kind": "target", "point": point, "target": unit} if point is not None
                else {"reason": "target_out_of_range_or_occluded", "target": unit})
    return {"reason": "unknown_action"}


def observe(detail: dict) -> dict:
    battle = detail["battle"]
    return {
        "session_id": detail["session_id"], "battle_id": battle.get("id"),
        "generation": battle.get("generation"), "turn": battle.get("turn_serial"),
        "state": battle.get("state"), "active": battle.get("active"),
        "hint": battle.get("hint"), "popup": battle.get("popup"),
        "units": battle.get("units"), "input_token": battle.get("input_token"),
    }


def run(root: Path, battle_id: int, actor: int, action: str, value: list[str]) -> dict:
    detail = story_play.act(root, {"op": "inspect"})["state"]
    battle = detail["battle"]
    if not battle.get("visible") or battle.get("id") != battle_id:
        return {"reason": "battle_id_mismatch_or_not_visible"}
    active = battle.get("active", {})
    if battle.get("auto") or not active.get("ally") or active.get("ai_controlled") \
            or active.get("warpc_id") != actor or battle.get("result_waiting"):
        return {"reason": "actor_not_available"}
    token = battle.get("input_token")
    if not token:
        return {"reason": "missing_battle_input_guard"}
    chosen = choose(battle, action, value)
    if "reason" in chosen:
        return {**chosen, "observation": observe(detail)}
    folder = root / "battle_inputs"
    folder.mkdir(exist_ok=True)
    path = folder / (f"{detail['session_id']}-{battle['generation']}-"
                     f"{battle['turn_serial']}-{token}.json")
    record = {"at": time.time(), "before": observe(detail), "action": chosen}
    try:
        with path.open("x") as stream:
            json.dump(record, stream, ensure_ascii=False, indent=2)
    except FileExistsError:
        return {"reason": "input_already_attempted", "record": str(path)}
    command = {"op": "click", "x": chosen["point"][0], "y": chosen["point"][1],
               "battle_token": token, "button": chosen.get("button", 1)}
    try:
        record["receipt"] = story_play.act(root, command)
    except RuntimeError as error:
        record["error"] = str(error)
        story_play.atomic_json(path, record)
        return {"reason": "input_rejected_or_receipt_missing", "record": str(path)}
    record["after"] = observe(story_play.act(root, {"op": "inspect"})["state"])
    story_play.atomic_json(path, record)
    return {"reason": "input_submitted", "record": str(path), **record}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("battle_id", type=int)
    parser.add_argument("actor", type=int, help="Expected acting player WarPC.")
    parser.add_argument("action", choices=("move", "command", "skill", "item", "target", "back"))
    parser.add_argument("value", nargs="*")
    parser.add_argument("--run-root", type=Path, default=story_play.DEFAULT_RUN)
    args = parser.parse_args()
    count = len(args.value)
    if ((args.action == "back" and count != 0)
            or (args.action == "move" and count != 2)
            or (args.action in ("skill", "item", "target") and count != 1)
            or (args.action == "command" and count == 0)):
        parser.error("Use move X Y, command CAPTION, skill ID, item ID, target SLOT, or back.")
    if args.action in ("move", "skill", "item", "target"):
        try:
            [int(value) for value in args.value]
        except ValueError:
            parser.error("Move takes integer grid coordinates; IDs and slots are integers.")
    print(json.dumps(run(args.run_root, args.battle_id, args.actor, args.action, args.value),
                     ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
