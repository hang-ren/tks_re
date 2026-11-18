#!/usr/bin/env python3
"""Read-only route advice from an isolated reference Main and its real AStar."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

from story_play import DEFAULT_RUN, ROOT, read_state


def copy_checkpoint(run_root: Path, label: str, state: dict, destination: Path) -> dict:
    directory = (run_root / "checkpoints" / label).resolve()
    if directory.parent != (run_root / "checkpoints").resolve():
        raise ValueError("checkpoint_label_required")
    checkpoint = json.loads((directory / "checkpoint.json").read_text())
    saved_state = checkpoint["state"]
    if (checkpoint["receipt"]["session_id"] != state["session_id"]
            or saved_state["scene"] != 0 or not saved_state.get("safe_to_save")
            or saved_state["position"] != state["position"]):
        raise ValueError("checkpoint_context_mismatch")
    slot = checkpoint["slot"]
    if type(slot) is not int or not 1 <= slot <= 4:
        raise ValueError("invalid_checkpoint_slot")
    names = (f"slot_{slot}.json", f"sav.{slot}")
    payloads = {name: (directory / name).read_bytes() for name in names}
    for name, payload in payloads.items():
        if hashlib.sha256(payload).hexdigest() != checkpoint["sha256"][name]:
            raise ValueError("checkpoint_hash_mismatch")
    saved = json.loads(payloads[names[0]])
    if saved["current_scene"] != 0 or saved["player_pos"] != state["position"]:
        raise ValueError("checkpoint_context_mismatch")
    destination.mkdir()
    for name, payload in payloads.items():
        (destination / name).write_bytes(payload)
    return {"label": label, "slot": slot, "sha256": checkpoint["sha256"]}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gate", type=int)
    parser.add_argument("--run-root", type=Path, default=DEFAULT_RUN)
    parser.add_argument("--checkpoint",
                        help="Read this verified stationary-world checkpoint in an isolated copy.")
    arguments = parser.parse_args()
    state = read_state(arguments.run_root.resolve())
    if (state["scene"] != 0 or state.get("moving") or state["battle"]["visible"]
            or state["choice"]["active"] or state["minigame"]
            or not state.get("safe_to_save", True)
            or not state.get("driver", {}).get("finished", True)):
        print(json.dumps({"error": "stationary_world_map_required"}, ensure_ascii=False))
        return 1
    evidence = ROOT / "game/docs/runs/story_route_plans" / str(time.time_ns())
    evidence.mkdir(parents=True)
    environment = {key: value for key, value in os.environ.items()
                   if not key.startswith("SANGUO_")}
    environment.update({
        "SANGUO_SAVE_ROOT": str(evidence / "saves"),
        "SANGUO_ROUTE_ORIGIN": json.dumps(state["position"]),
        "SANGUO_ROUTE_GATE": str(arguments.gate),
    })
    checkpoint = None
    if arguments.checkpoint:
        try:
            checkpoint = copy_checkpoint(arguments.run_root.resolve(), arguments.checkpoint,
                                         state, evidence / "saves")
        except (OSError, ValueError, KeyError, TypeError) as error:
            print(json.dumps({"error": str(error), "evidence": str(evidence)}, ensure_ascii=False))
            return 1
        environment["SANGUO_ROUTE_SLOT"] = str(checkpoint["slot"])
    command = [
        "/Applications/Godot.app/Contents/MacOS/Godot", "--headless",
        "--path", str(ROOT / "game"), "res://tests/story_route_plan.tscn",
    ]
    try:
        process = subprocess.run(command, env=environment, capture_output=True,
                                 text=True, timeout=30, check=False)
    except subprocess.TimeoutExpired as error:
        output = error.stdout or b""
        (evidence / "planner.log").write_bytes(
            output.encode() if isinstance(output, str) else output)
        print(json.dumps({"error": "isolated_planner_timeout",
                          "evidence": str(evidence)}, ensure_ascii=False))
        return 1
    (evidence / "planner.log").write_text(process.stdout + process.stderr)
    rows = [line.removeprefix("STORY_ROUTE_PLAN ") for line in process.stdout.splitlines()
            if line.startswith("STORY_ROUTE_PLAN ")]
    result = json.loads(rows[-1]) if rows else {"error": "planner_failed"}
    latest = read_state(arguments.run_root.resolve())
    if latest["session_id"] != state["session_id"] or latest["scene"] != 0 \
            or latest["position"] != state["position"] or latest.get("moving") \
            or not latest.get("safe_to_save", True) \
            or not latest.get("driver", {}).get("finished", True):
        result = {"error": "official_context_changed_during_planning"}
    result["evidence"] = str(evidence)
    result["session_id"] = state["session_id"]
    result["reference_only"] = True
    if checkpoint is not None:
        result["checkpoint"] = checkpoint
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 1 if result.get("error") or process.returncode != 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
