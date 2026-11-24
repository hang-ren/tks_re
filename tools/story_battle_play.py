#!/usr/bin/env python3
"""Play one specified battle through observed, guarded GUI clicks."""

from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import time

import story_play


def distance(first: list, second: list) -> int:
    return sum(abs(int(a) - int(b)) for a, b in zip(first, second))


def visible(point: list) -> bool:
    return len(point) == 2 and 0 <= point[0] < 640 and 0 <= point[1] < 480


def board_clickable(battle: dict, point: list) -> bool:
    if not visible(point):
        return False
    # GUI buttons receive these clicks before the battlefield input handler.
    for entry in battle.get("commands", []):
        rect = entry.get("rect", [])
        if len(rect) != 2 or any(len(part) != 2 for part in rect):
            return False
        (left, top), (width, height) = rect
        if left <= point[0] < left + width and top <= point[1] < top + height:
            return False
    return True


def grid_basis(battle: dict) -> tuple[list, list] | None:
    """Recover the current affine grid from observed cells and their projections."""
    entries = [entry for key in ("reachable", "targets", "units")
               for entry in battle.get(key, [])
               if len(entry.get("cell", [])) == 2
               and len(entry.get("input_position", [])) == 2
               and all(math.isfinite(value) for value in
                       entry["cell"] + entry["input_position"])]
    if len(entries) < 3:
        return None
    origin = entries[0]
    differences = [
        ([entry["cell"][axis] - origin["cell"][axis] for axis in (0, 1)],
         [entry["input_position"][axis] - origin["input_position"][axis] for axis in (0, 1)])
        for entry in entries[1:]]
    first = next((entry for entry in differences if entry[0] != [0, 0]), None)
    if first is None:
        return None
    a, pa = first
    for b, pb in differences:
        determinant = a[0] * b[1] - a[1] * b[0]
        if abs(determinant) < 0.01:
            continue
        column = [(pa[axis] * b[1] - pb[axis] * a[1]) / determinant for axis in (0, 1)]
        row = [(pb[axis] * a[0] - pa[axis] * b[0]) / determinant for axis in (0, 1)]
        if abs(column[0] * row[1] - column[1] * row[0]) < 1:
            return None
        if all(abs(projected[axis] - cell[0] * column[axis] - cell[1] * row[axis]) < 0.15
               for cell, projected in differences for axis in (0, 1)):
            return column, row
        return None
    return None


def cell_offsets(steps: int = 17, inset: float = 0.45) -> list[tuple[float, float]]:
    """Sample a cell's parallelogram in grid units, nearest to its centre first.

    Clickability gaps between command buttons can be narrower than a coarse
    offset such as 0.2 cell, so the sample density is derived from the observed
    grid basis instead of fixed pixel shifts. Every offset stays inside
    |u|,|v| <= inset < 0.5, which keeps the projected point in the same cell.
    """
    axis = [-inset + 2.0 * inset * index / (steps - 1) for index in range(steps)]
    offsets = [(u, v) for u in axis for v in axis]
    offsets.sort(key=lambda pair: (pair[0] ** 2 + pair[1] ** 2, pair[0], pair[1]))
    return offsets


def board_point(battle: dict, entry: dict) -> list | None:
    center = entry["input_position"]
    basis = grid_basis(battle)
    if basis is None:
        # Without a complete projection the observed input position is the only
        # trustworthy point; never invent one.
        return center if board_clickable(battle, center) else None
    if board_clickable(battle, center):
        return center
    column, row = basis
    for u, v in cell_offsets():
        point = [round(center[axis] + u * column[axis] + v * row[axis], 2)
                 for axis in (0, 1)]
        if board_clickable(battle, point):
            return point
    return None


def button(battle: dict, caption: str) -> list | None:
    for entry in battle.get("commands", []):
        text = entry["text"].replace(" ", "").translate(
            str.maketrans("擊禦動脫離戰場", "击御动脱离战场"))
        text = {"使用物品": "物品", "休息": "待机", "脱离战场": "撤退"}.get(text, text)
        if text == caption and not entry["disabled"] and visible(entry["input_position"]):
            return entry["input_position"]
    return None


def choose_action(battle: dict, protected: set[int], attack_started: bool,
                  last: dict | None = None) -> dict:
    """Decide only from visible units, reachable cells and actual GUI targets."""
    active = battle.get("active", {})
    foes = [unit for unit in battle.get("units", []) if unit["alive"] and not unit["ally"]]
    if not active.get("ally") or active.get("ai_controlled") or not foes:
        return {"reason": "waiting"}
    if battle.get("popup", {}).get("visible"):
        return {"reason": "popup_requires_input"}
    if battle["state"] == "select_target":
        if not attack_started:
            return {"reason": "target_selection_requires_input"}
        targets = {tuple(entry["cell"]): point for entry in battle.get("targets", [])
                   if (point := board_point(battle, entry)) is not None}
        candidates = [foe for foe in foes if tuple(foe["cell"]) in targets]
        if not candidates:
            return {"reason": "no_visible_attack_target"}
        target = min(candidates, key=lambda unit: (unit["hp"], distance(active["cell"], unit["cell"])))
        return {"kind": "target", "point": targets[tuple(target["cell"])],
                "target": target["id"]}
    if battle["state"] not in ("select_move", "menu"):
        return {"reason": "waiting" if battle["state"] in ("busy", "idle") else "manual_state"}

    guarding = int(active["warpc_id"]) in protected
    nearest = min(distance(active["cell"], foe["cell"]) for foe in foes)
    attack_range = int(active.get("attack_range", 1))
    if not guarding and nearest <= attack_range:
        point = button(battle, "攻击")
        if point is not None:
            return {"kind": "attack", "point": point}
    if battle["state"] == "menu" and (last or {}).get("kind") != "cancel_move":
        point = button(battle, "移动")
        if point is not None:
            return {"kind": "move_menu", "point": point}
    if battle["state"] == "select_move":
        choices = [{**entry, "input_position": point} for entry in battle.get("reachable", [])
                   if entry["cell"] != active["cell"]
                   and (point := board_point(battle, entry)) is not None]
        if guarding:
            choices = [entry for entry in choices
                       if min(distance(entry["cell"], foe["cell"]) for foe in foes) > nearest]
            if choices:
                chosen = max(choices, key=lambda entry: (
                    min(distance(entry["cell"], foe["cell"]) for foe in foes),
                    -distance(active["cell"], entry["cell"])))
                return {"kind": "retreat_move", "point": chosen["input_position"],
                        "cell": chosen["cell"]}
        elif nearest > attack_range and choices:
            chosen = min(choices, key=lambda entry: (
                min(distance(entry["cell"], foe["cell"]) for foe in foes),
                sum(distance(entry["cell"], foe["cell"]) <= 2 for foe in foes),
                distance(active["cell"], entry["cell"])))
            if min(distance(chosen["cell"], foe["cell"]) for foe in foes) < nearest:
                return {"kind": "advance", "point": chosen["input_position"], "cell": chosen["cell"]}
        if button(battle, "防御") is None:
            return {"kind": "cancel_move", "point": [320, 240], "button": 2}
    point = button(battle, "防御")
    return {"kind": "defend", "point": point} if point is not None else {"reason": "command_unavailable"}


def intervention(battle: dict, manual: set[int], stop_hp_pct: float) -> dict | None:
    active = battle.get("active", {})
    if not active.get("ally") or battle.get("state") not in ("select_move", "menu"):
        return None
    injured = [
        {"id": unit.get("warpc_id", unit["id"]), "hp": unit["hp"],
         "max_hp": unit["max_hp"]}
        for unit in battle.get("units", [])
        if unit["ally"] and unit["alive"] and unit.get("max_hp", 0) > 0
        and unit["hp"] * 100 <= unit["max_hp"] * stop_hp_pct
    ]
    if injured:
        return {"reason": "healing_requires_input", "injured": injured}
    if int(active["warpc_id"]) in manual:
        return {"reason": "actor_requires_input", "actor": active["warpc_id"]}
    return None


def choose_recovery(battle: dict, inventory: dict, hp_pct: float, mp_floor: int,
                    mp_actors: set[int], last: dict, hp_item: int = 102,
                    mp_item: int = 105, self_only: bool = False) -> dict | None:
    active = battle.get("active", {})
    if not active.get("ally") or active.get("ai_controlled"):
        return None
    owned = last.get("kind") in ("prepare_item", "item_menu", "item_scroll",
                                 "item_pick", "item_target")
    allies = [unit for unit in battle.get("units", [])
              if unit.get("ally") and unit.get("alive")]
    if owned:
        item_id, target_id = last["item_id"], last["target"]
        identity = last.get("target_identity", {"id": target_id})
    elif battle["state"] in ("select_move", "menu") and not battle.get("popup", {}).get("visible"):
        candidates = [unit for unit in allies
                      if not self_only or (
                          unit["battle_slot"] == active["battle_slot"]
                          if "battle_slot" in unit and "battle_slot" in active
                          else unit.get("warpc_id", unit["id"]) == active.get("warpc_id", active["id"]))]
        injured = [unit for unit in candidates if unit.get("max_hp", 0) > 0
                   and unit["hp"] < unit["max_hp"]
                   and unit["hp"] * 100 <= unit["max_hp"] * hp_pct]
        depleted = [unit for unit in candidates
                    if int(unit.get("warpc_id", unit["id"])) in mp_actors
                    and unit.get("max_mp", 0) > unit.get("mp", 0)
                    and unit.get("mp", 0) < mp_floor]
        if injured:
            target = min(injured, key=lambda unit: unit["hp"] / unit["max_hp"])
            item_id = hp_item
        elif depleted:
            target = min(depleted, key=lambda unit: unit.get("mp", 0))
            item_id = mp_item
        else:
            return None
        target_id = target["id"]
        identity = {key: target[key] for key in ("id", "warpc_id", "battle_slot")
                    if key in target}
    else:
        return None
    matches = [unit for unit in allies
               if all(unit.get(key) == value for key, value in identity.items())]
    context = {"item_id": item_id, "target": target_id, "target_identity": identity}
    if len(matches) != 1:
        return {"reason": "recovery_target_not_visible", **context}
    target = matches[0]
    if int(inventory.get(str(item_id), inventory.get(item_id, 0))) <= 0:
        return {"reason": "recovery_item_unavailable", **context}
    if battle.get("popup", {}).get("visible"):
        if not owned or last["kind"] not in ("item_menu", "item_scroll") \
                or battle["popup"].get("kind") != "item":
            return {"reason": "popup_requires_input"}
        entry = next((entry for entry in battle["popup"].get("entries", [])
                      if entry.get("entry_id") == item_id and not entry["disabled"]), None)
        if entry is None:
            return {"reason": "recovery_item_not_visible", **context}
        if not visible(entry["input_position"]):
            clip = battle["popup"].get("scroll_rect", [])
            rect = entry.get("rect", [])
            if len(clip) != 2 or len(rect) != 2 \
                    or any(len(part) != 2 for part in clip + rect):
                return {"reason": "recovery_item_not_visible", **context}
            (left, top), (width, height) = clip
            (_, row_top), (_, row_height) = rect
            point = [left + width / 2, top + height / 2]
            direction = 5 if row_top >= top + height else (
                4 if row_top + row_height <= top else None)
            if direction is None or width <= 0 or height <= 0 or not visible(point):
                return {"reason": "recovery_item_not_visible", **context}
            return {"kind": "item_scroll", "point": point,
                    "button": direction, **context}
        return {"kind": "item_pick", "point": entry["input_position"], **context}
    if battle["state"] == "select_target":
        if not owned or last["kind"] not in ("item_pick", "item_target") \
                or battle.get("pending_item") != item_id:
            return {"reason": "recovery_target_context_changed", **context}
        cells = {tuple(entry["cell"]): entry for entry in battle.get("targets", [])}
        entry = cells.get(tuple(target["cell"]))
        point = board_point(battle, entry) if entry is not None else None
        if point is None:
            return {"reason": "recovery_target_not_visible", **context}
        return {"kind": "item_target", "point": point, **context}
    if battle["state"] not in ("select_move", "menu"):
        return {"reason": "waiting"}
    point = button(battle, "物品")
    if point is not None:
        return {"kind": "item_menu", "point": point, **context}
    if battle["state"] == "select_move":
        return {"kind": "prepare_item", "point": [320, 240], "button": 2, **context}
    return {"reason": "recovery_command_unavailable", **context}


def run(run_root: Path, battle_id: int, protected: set[int], seconds: float,
        manual: set[int] | None = None, stop_hp_pct: float = 0,
        heal_hp_pct: float = 0, mp_floor: int = 0, mp_actors: set[int] | None = None,
        hp_item: int = 102, mp_item: int = 105, self_recovery: bool = False) -> dict:
    deadline = time.monotonic() + min(55, max(0, seconds))
    state = story_play.read_state(run_root)
    session = state["session_id"]
    generation = None
    clicks = 0
    while True:
        state = story_play.read_state(run_root)
        if state["session_id"] != session:
            return {"reason": "session_changed", "clicks": clicks}
        if state["choice"]["active"] or state["minigame"] or state["ending"]:
            return {"reason": "story_requires_input", "clicks": clicks}
        if not state["battle"]["visible"]:
            return {"reason": "battle_not_visible", "clicks": clicks}
        detail = story_play.act(run_root, {"op": "inspect"})["state"]
        battle = detail["battle"]
        if detail["session_id"] != session:
            return {"reason": "session_changed", "clicks": clicks}
        if not battle["visible"]:
            return {"reason": "battle_not_visible", "clicks": clicks}
        if battle.get("id") != battle_id:
            return {"reason": "battle_id_mismatch", "clicks": clicks}
        if battle["auto"]:
            return {"reason": "disable_battle_auto_first", "clicks": clicks}
        if generation is None:
            generation = battle["generation"]
        if battle["generation"] != generation:
            return {"reason": "battle_generation_changed", "clicks": clicks}
        if battle.get("result_waiting"):
            return {"reason": "battle_result_requires_input", "clicks": clicks}
        if not battle.get("input_token"):
            return {"reason": "missing_battle_input_guard", "clicks": clicks}
        handoff = intervention(battle, manual or set(), stop_hp_pct)
        if handoff is not None:
            return {**handoff, "clicks": clicks, "round": battle["round"],
                    "turn": battle["turn_serial"]}
        folder = run_root / "battle_tactics"
        folder.mkdir(exist_ok=True)
        path = folder / f"{session}-{generation}-{battle_id}.json"
        record = json.loads(path.read_text()) if path.exists() else {
            "session_id": session, "generation": generation, "battle_id": battle_id,
            "protected": sorted(protected), "actions": [],
        }
        if record["protected"] != sorted(protected):
            return {"reason": "battle_policy_changed", "clicks": clicks}
        if any("receipt" not in entry for entry in record["actions"]):
            return {"reason": "ambiguous_input_receipt", "clicks": clicks}
        turn_actions = [entry for entry in record["actions"] if entry["turn"] == battle["turn_serial"]]
        last = turn_actions[-1] if turn_actions else {}
        action = choose_recovery(battle, detail.get("items", {}), heal_hp_pct, mp_floor,
                                 mp_actors or set(), last, hp_item, mp_item, self_recovery)
        if action is None:
            action = choose_action(battle, protected, last.get("kind") == "attack", last)
        if "reason" in action and action["reason"] != "waiting":
            return {**action, "clicks": clicks}
        if "point" in action:
            previous = next((entry for entry in turn_actions
                             if entry["token"] == battle["input_token"]), None)
            if previous is not None:
                if time.time() - previous["at"] > 3:
                    return {"reason": "input_did_not_advance", "clicks": clicks, "last": previous}
            else:
                submission = {**action, "turn": battle["turn_serial"], "at": time.time(),
                              "token": battle["input_token"], "actor": battle["active"]["warpc_id"]}
                record["actions"].append(submission)
                story_play.atomic_json(path, record)
                x, y = action["point"]
                command = {"op": "click", "x": x, "y": y,
                           "battle_token": battle["input_token"]}
                if "button" in action:
                    command["button"] = action["button"]
                submission["receipt"] = story_play.act(run_root, command)
                story_play.atomic_json(path, record)
                clicks += 1
        if time.monotonic() >= deadline:
            return {"reason": "still_running", "clicks": clicks, "round": battle["round"]}
        time.sleep(0.15)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("battle_id", type=int)
    parser.add_argument("--run-root", type=Path, default=story_play.DEFAULT_RUN)
    parser.add_argument("--protect", type=int, nargs="*", default=[])
    parser.add_argument("--manual", type=int, nargs="*", default=[],
                        help="Return without clicking when one of these characters acts.")
    parser.add_argument("--stop-hp-pct", type=float, default=0,
                        help="Pause at a player turn if a living ally is at this HP percentage.")
    parser.add_argument("--heal-hp-pct", type=float, default=0,
                        help="Use a carried HP item through normal GUI for injured living allies.")
    parser.add_argument("--hp-item", type=int, choices=(101, 102, 103, 104), default=102)
    parser.add_argument("--mp-floor", type=int, default=0,
                        help="Use carried item 105 when a listed MP actor is below this value.")
    parser.add_argument("--mp-actors", type=int, nargs="*", default=[],
                        help="Character IDs whose MP the recovery policy maintains.")
    parser.add_argument("--mp-item", type=int, choices=(105, 106, 107), default=105)
    parser.add_argument("--self-recovery", action="store_true",
                        help="Only restore the acting character during their own turn.")
    parser.add_argument("--seconds", type=float, default=25)
    args = parser.parse_args()
    if not math.isfinite(args.stop_hp_pct) or not 0 <= args.stop_hp_pct <= 100:
        parser.error("--stop-hp-pct must be between 0 and 100")
    if not math.isfinite(args.heal_hp_pct) or not 0 <= args.heal_hp_pct <= 100:
        parser.error("--heal-hp-pct must be between 0 and 100")
    if args.mp_floor < 0:
        parser.error("--mp-floor must be nonnegative")
    print(json.dumps(run(args.run_root, args.battle_id, set(args.protect), args.seconds,
                         set(args.manual), args.stop_hp_pct, args.heal_hp_pct,
                         args.mp_floor, set(args.mp_actors), args.hp_item, args.mp_item,
                         args.self_recovery),
                     ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
