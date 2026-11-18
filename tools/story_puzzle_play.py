#!/usr/bin/env python3
"""Replay a visually verified Type1 plan using only ordinary StoryPilot clicks."""

from __future__ import annotations

import argparse
import json
from pathlib import Path
import time

from story_play import DEFAULT_RUN, act, atomic_json, read_state
from story_puzzle_plan import INITIAL, solve


def guard(state: dict, session: str, scene: int) -> str:
    if state["session_id"] != session:
        return "session_changed"
    if state["scene"] != scene:
        return "scene_changed"
    if state.get("viewport") != [640, 480]:
        return "viewport_changed"
    if state["choice"]["active"] or state["battle"]["visible"] or state["ending"]:
        return "story_requires_input"
    if not state["minigame"]:
        return "puzzle_not_visible"
    return ""


def play(run: Path, label: str, scene: int, seconds: float,
         initial_verified: bool, initial: tuple[int, ...]) -> dict:
    if not label or any(char not in
                        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-" for char in label):
        raise ValueError("Use an ASCII checkpoint-style label.")
    if scene != 34:
        raise ValueError("This helper is limited to the Type1 iron cage in scene 34.")
    state = read_state(run)
    folder = run / "puzzle_clicks"
    path = folder / f"{label}.json"
    if path.exists():
        record = json.loads(path.read_text())
        if record["scene"] != scene or tuple(record["initial"]) != initial:
            raise ValueError("Existing label belongs to a different board plan.")
        if record["phase"] != "ready":
            return {"reason": "ambiguous_click_do_not_retry", "record": str(path),
                    "phase": record["phase"], "next_move": record["next_move"]}
        session = record["session_id"]
    else:
        if not initial_verified:
            raise ValueError("First inspect the screenshot, then pass --initial-verified.")
        session = state["session_id"]
        reason = guard(state, session, scene)
        if reason:
            return {"reason": reason}
        folder.mkdir(exist_ok=True)
        record = {"session_id": session, "scene": scene, "initial": list(initial),
                  "phase": "ready", "next_move": 0, "created_at": time.time()}
        atomic_json(path, record)
    reason = guard(state, session, scene)
    if reason:
        return {"reason": reason, "record": str(path), "next_move": record["next_move"]}
    steps, _visited = solve(initial)
    started = time.monotonic()
    clicks = 0
    while record["next_move"] < len(steps):
        if time.monotonic() - started >= seconds:
            break
        state = read_state(run)
        reason = guard(state, session, scene)
        if reason:
            return {"reason": reason, "record": str(path),
                    "next_move": record["next_move"], "clicks_this_call": clicks}
        index = record["next_move"]
        step = steps[index]
        for phase, coordinates in zip(("select_pending", "move_pending"), step["clicks"]):
            reason = guard(read_state(run), session, scene)
            if reason:
                return {"reason": reason, "record": str(path),
                        "next_move": index, "phase": record["phase"]}
            record["phase"] = phase
            record["updated_at"] = time.time()
            atomic_json(path, record)
            x, y = coordinates
            # Persist intent before input: a missing receipt is never replayed.
            act(run, {"op": "click", "x": x, "y": y})
            clicks += 1
        record["next_move"] = index + 1
        record["phase"] = "ready"
        record["expected_cells"] = step["after"]
        atomic_json(path, record)
    finished = record["next_move"] == len(steps)
    return {"reason": "click_plan_finished_verify_story" if finished else "chunk_finished",
            "record": str(path), "moves_done": record["next_move"], "moves_total": len(steps),
            "clicks_this_call": clicks, "expected_cells": record.get("expected_cells", list(initial)),
            "note": "Only GUI input was sent. Confirm the screenshot and actual story result."}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("label")
    parser.add_argument("--run-root", type=Path, default=DEFAULT_RUN)
    parser.add_argument("--scene", type=int, required=True)
    parser.add_argument("--seconds", type=float, default=20)
    parser.add_argument("--initial-verified", action="store_true")
    parser.add_argument("--pieces", help="JSON top-left cells of the screenshot-verified board.")
    args = parser.parse_args()
    initial = tuple(json.loads(args.pieces)) if args.pieces else INITIAL
    result = play(args.run_root, args.label, args.scene,
                  max(0.1, min(30, args.seconds)), args.initial_verified, initial)
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
