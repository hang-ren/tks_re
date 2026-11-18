#!/usr/bin/env python3
"""Read-only route advice from an isolated reference Main and its real AStar."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import time

from story_play import DEFAULT_RUN, ROOT, read_state


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("gate", type=int)
    parser.add_argument("--run-root", type=Path, default=DEFAULT_RUN)
    arguments = parser.parse_args()
    state = read_state(arguments.run_root.resolve())
    if (state["scene"] != 0 or state.get("moving") or state["battle"]["visible"]
            or state["choice"]["active"] or state["minigame"]):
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
            or latest["position"] != state["position"]:
        result = {"error": "official_context_changed_during_planning"}
    result["evidence"] = str(evidence)
    result["session_id"] = state["session_id"]
    result["reference_only"] = True
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 1 if result.get("error") or process.returncode != 0 else 0


if __name__ == "__main__":
    raise SystemExit(main())
