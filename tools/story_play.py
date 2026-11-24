#!/usr/bin/env python3
"""Control a real Main session through its opt-in StoryPilot mailbox."""

from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parent.parent
GODOT = Path("/Applications/Godot.app/Contents/MacOS/Godot")
DEFAULT_RUN = ROOT / "game/docs/runs/full_story_20261117"


def read_state(run: Path, *, allow_stale: bool = False) -> dict:
    path = run / "state.json"
    if not path.exists():
        raise RuntimeError(f"No game state at {path}; run launch first.")
    state = json.loads(path.read_text())
    if not allow_stale and time.time() - state["at"] > 15:
        raise RuntimeError("Game state is stale; inspect game.log and the saved PID.")
    return state


def atomic_json(path: Path, value: dict) -> None:
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    temporary.replace(path)


def act(run: Path, command: dict, timeout: float = 20) -> dict:
    if command.get("op") == "play":
        operations = {
            entry.strip().partition(":")[0]
            for entry in str(command.get("spec", "")).replace("\n", ";").split(";")
        }
        if operations & {"walk", "interact", "portal"} and "expected_scene" not in command:
            raise RuntimeError("World plans require expected_scene from the intended starting scene.")
    state = read_state(run)
    identifier = f"{time.time_ns()}-{uuid.uuid4().hex[:8]}"
    command = {**command, "session_id": state["session_id"]}
    request = run / "requests" / f"{identifier}.json"
    response = run / "responses" / request.name
    atomic_json(request, command)
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if response.exists():
            result = json.loads(response.read_text())
            if not result.get("ok"):
                raise RuntimeError(json.dumps(result, ensure_ascii=False))
            if command.get("op") == "screenshot":
                native = Path(result["path"])
                preview = native.with_suffix(".input.png")
                width, height = (round(value) for value in state["viewport"])
                converted = subprocess.run(
                    ["sips", "-z", str(height), str(width), str(native), "--out", str(preview)],
                    capture_output=True, text=True, timeout=10,
                )
                if converted.returncode != 0:
                    raise RuntimeError(f"Cannot resize screenshot; native image remains at {native}.")
                result = {**result, "native_path": str(native),
                          "native_width": result["width"], "native_height": result["height"],
                          "path": str(preview), "width": width, "height": height,
                          "coordinate_space": "viewport"}
            return result
        time.sleep(0.1)
    raise RuntimeError(f"No receipt for {identifier}; inspect state and actions before retrying.")


def launch(run: Path, headless: bool) -> dict:
    run.mkdir(parents=True, exist_ok=True)
    state_path = run / "state.json"
    if state_path.exists():
        old = json.loads(state_path.read_text())
        try:
            os.kill(int(old["pid"]), 0)
        except ProcessLookupError:
            pass
        else:
            raise RuntimeError("This run already has a live PID. Adopt it with status.")
        state_path.unlink()
    for name in ("requests", "responses", "saves", "screenshots", "checkpoints"):
        (run / name).mkdir(exist_ok=True)
    # Every SANGUO_* variable from the ambient environment is dropped so a story run
    # cannot inherit debug state by accident. The few switches below are explicit
    # opt-ins: they must be named here to reach the game process.
    PASSTHROUGH = ("SANGUO_NO_ENCOUNTER",)
    environment = {key: value for key, value in os.environ.items()
                   if not key.startswith("SANGUO_") or key in PASSTHROUGH}
    environment["SANGUO_STORY_RUN"] = str(run)
    environment["SANGUO_SAVE_ROOT"] = str(run / "saves")
    arguments = [str(GODOT), "--path", str(ROOT / "game")]
    if headless:
        arguments.append("--headless")
    with (run / "game.log").open("a") as output:
        process = subprocess.Popen(
            arguments, env=environment, stdout=output, stderr=subprocess.STDOUT,
            start_new_session=True,
        )
    atomic_json(run / "process.json", {"pid": process.pid, "command": arguments, "started": time.time()})
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        if process.poll() is not None:
            raise RuntimeError(f"Godot exited {process.returncode}; inspect {run / 'game.log'}.")
        if state_path.exists():
            return read_state(run)
        time.sleep(0.2)
    raise RuntimeError(f"Game did not publish state; inspect {run / 'game.log'}.")


def wait(run: Path, seconds: float, escape_battles: bool = False) -> dict:
    deadline = time.monotonic() + seconds
    last_escape_turn = None
    escape_attempts = 0
    while True:
        state = read_state(run)
        driver = state["driver"]
        reason = ""
        if state["choice"]["active"]:
            reason = "choice_required"
        elif state["minigame"]:
            reason = "minigame_requires_input"
        elif driver["failures"]:
            reason = "driver_failed"
        elif state["ending"]:
            reason = "ending_visible"
        elif state.get("menu", {}).get("visible"):
            reason = "menu_requires_input"
        elif state["safe_to_save"]:
            reason = "idle"
        elif state.get("opening"):
            reason = "opening_requires_input"
        elif state.get("title"):
            reason = "title_or_game_over"
        elif state["battle"]["visible"]:
            if escape_battles and state["battle"]["auto"]:
                act(run, {"op": "battle_auto", "enabled": False})
            if state["battle"]["state"] not in ("busy", "idle"):
                if escape_battles and state["battle"]["state"] in ("select_move", "menu"):
                    detail = act(run, {"op": "inspect"})["state"]
                    battle = detail["battle"]
                    if battle.get("random_encounter") is not True:
                        return {"reason": "story_battle_requires_input",
                                "escape_attempts": escape_attempts, "state": detail}
                    if battle.get("active", {}).get("ally") and battle.get("state") in ("select_move", "menu"):
                        turn = (detail["session_id"], battle["generation"], battle["turn_serial"])
                        button = next((entry for entry in battle.get("commands", [])
                                       if entry["text"].replace(" ", "") in (
                                           "撤退", "脱离", "脱离战场", "脫離戰場")
                                       and not entry["disabled"] and len(entry["input_position"]) == 2), None)
                        if button is None:
                            reason = "battle_requires_input"
                        elif turn != last_escape_turn:
                            x, y = button["input_position"]
                            act(run, {"op": "click", "x": x, "y": y})
                            last_escape_turn = turn
                            escape_attempts += 1
                elif not state["battle"]["auto"]:
                    reason = "battle_requires_input"
        if reason or time.monotonic() >= deadline:
            result = {"reason": reason or "still_running", "state": state}
            if escape_battles:
                result["escape_attempts"] = escape_attempts
            return result
        time.sleep(0.3)


def checkpoint(run: Path, slot: int, label: str) -> dict:
    if not label or any(character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-" for character in label):
        raise RuntimeError("Checkpoint label must use ASCII letters, numbers, '_' or '-'.")
    destination = run / "checkpoints" / label
    if destination.exists():
        raise RuntimeError("Checkpoint already exists; choose a new label.")
    receipt = act(run, {"op": "save", "slot": slot})
    state = read_state(run)
    if state["session_id"] != receipt["session_id"]:
        raise RuntimeError("Game session changed while saving.")
    destination.mkdir()
    hashes = {}
    for key in ("json", "native"):
        source = Path(receipt[key])
        target = destination / source.name
        shutil.copy2(source, target)
        hashes[target.name] = hashlib.sha256(target.read_bytes()).hexdigest()
    manifest = {"slot": slot, "label": label, "sha256": hashes, "receipt": receipt, "state": state}
    atomic_json(destination / "checkpoint.json", manifest)
    return {"ok": True, "checkpoint": str(destination), "sha256": hashes}


def battle_command(run: Path, battle_id: int, command: str, seconds: float) -> dict:
    """Repeat one explicitly selected legal command through visible GUI buttons."""
    caption = {"wait": "待机", "defend": "防御"}[command]
    deadline = time.monotonic() + seconds
    clicks = 0
    while True:
        state = read_state(run)
        if state["choice"]["active"] or state["minigame"] or state["ending"]:
            return {"reason": "story_requires_input", "clicks": clicks, "state": state}
        if not state["battle"]["visible"]:
            return {"reason": "battle_not_visible", "clicks": clicks, "state": state}
        detail = act(run, {"op": "inspect"})["state"]
        battle = detail["battle"]
        if not battle["visible"]:
            return {"reason": "battle_not_visible", "clicks": clicks, "state": detail}
        if battle["id"] != battle_id:
            return {"reason": "battle_id_mismatch", "clicks": clicks, "state": detail}
        if battle["auto"]:
            return {"reason": "disable_battle_auto_first", "clicks": clicks, "state": detail}
        folder = run / "battle_commands"
        folder.mkdir(exist_ok=True)
        record_path = folder / f"{detail['session_id']}-{battle['generation']}-{battle_id}.json"
        record = json.loads(record_path.read_text()) if record_path.exists() else {
            "session_id": detail["session_id"], "battle_id": battle_id,
            "generation": battle["generation"], "turns": [],
        }
        turn = battle["turn_serial"]
        if battle.get("result_waiting"):
            return {"reason": "battle_result_requires_input", "clicks": clicks, "state": detail}
        if battle["state"] in ("select_move", "menu") and battle["active"].get("ally"):
            prior = next((entry for entry in record["turns"] if entry["turn"] == turn), None)
            if prior is not None and prior["command"] != command:
                return {"reason": "turn_already_submitted", "clicks": clicks, "state": detail}
            if prior is None:
                button = next((entry for entry in battle.get("commands", [])
                               if entry["text"].replace(" ", "").translate(
                                   str.maketrans({"機": "机", "禦": "御"})) == caption
                               and not entry["disabled"] and len(entry["input_position"]) == 2), None)
                if button is None or battle.get("popup", {}).get("visible"):
                    return {"reason": "command_not_available", "clicks": clicks, "state": detail}
                x, y = button["input_position"]
                # Reserve the observed turn before sending input. An interrupted
                # receipt must not cause the same action to be submitted again.
                submission = {"turn": turn, "command": command, "position": [x, y], "at": time.time()}
                record["turns"].append(submission)
                atomic_json(record_path, record)
                receipt = act(run, {"op": "click", "x": x, "y": y})
                submission["receipt"] = receipt
                atomic_json(record_path, record)
                clicks += 1
        elif battle["state"] not in ("busy", "idle"):
            return {"reason": "battle_requires_input", "clicks": clicks, "state": detail}
        if time.monotonic() >= deadline:
            return {"reason": "still_running", "clicks": clicks, "state": detail}
        time.sleep(0.15)


def travel(run: Path, label: str, steps: list, seconds: float) -> dict:
    """Follow explicit portal legs using the existing player input driver."""
    if not isinstance(steps, list) or not steps:
        raise RuntimeError("Travel requires a nonempty list of {scene, portal, to} objects.")
    for step in steps:
        if not isinstance(step, dict) or set(step) != {"scene", "portal", "to"}:
            raise RuntimeError("Each travel leg requires exactly scene, portal and to.")
    return task_steps(run, label, steps, seconds, record_kind="travel")


def task_steps(run: Path, label: str, steps: list, seconds: float, *, record_kind: str = "tasks") -> dict:
    """Execute explicit input legs and verify stable arrivals and postconditions."""
    if not label or any(character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-" for character in label):
        raise RuntimeError("Task label must use ASCII letters, numbers, '_' or '-'.")
    if not isinstance(steps, list) or not steps:
        raise RuntimeError("Task requires a nonempty list of portal/interact/walk steps.")
    previous_scene = None
    for step in steps:
        if not isinstance(step, dict):
            raise RuntimeError("Each task step must be an object.")
        operations = set(step) & {"portal", "interact", "walk"}
        if len(operations) != 1:
            raise RuntimeError("Each task step requires exactly one portal/interact/walk operation.")
        operation = operations.pop()
        required = {"scene", operation}
        if operation == "portal":
            required.add("to")
        optional = {"expect", "to"} if operation == "walk" else {"expect"}
        if not required.issubset(step) or set(step) - required - optional:
            raise RuntimeError("Task steps require scene and one operation, with optional expect.")
        integer_keys = (required - {"walk"}) | ({"to"} if "to" in step else set())
        if any(type(step[key]) is not int or step[key] < 0 for key in integer_keys):
            raise RuntimeError("Task scene and entity IDs must be nonnegative integers.")
        if operation == "walk" and (
                not isinstance(step["walk"], list) or len(step["walk"]) != 2
                or any(type(value) is not int or value < 0 for value in step["walk"])):
            raise RuntimeError("Task walk requires two nonnegative integer coordinates.")
        if previous_scene is not None and previous_scene != step["scene"]:
            raise RuntimeError("Task steps must form a continuous scene chain.")
        previous_scene = step.get("to", step["scene"])
        expect = step.get("expect", {})
        if not isinstance(expect, dict) or set(expect) - {"flags", "items", "entities"}:
            raise RuntimeError("Task expect supports only flags, items and entities.")
        for group, checks in expect.items():
            if not isinstance(checks, dict):
                raise RuntimeError("Task condition groups must be ID/value objects.")
            for key, value in checks.items():
                if not str(key).isdigit() or (type(value) is not bool if group == "entities" else type(value) is not int):
                    raise RuntimeError("Task conditions require integer IDs and integer values (boolean entity enabled).")
    state = read_state(run)
    directory = run / record_kind
    directory.mkdir(exist_ok=True)
    path = directory / f"{label}.json"
    if path.exists():
        record = json.loads(path.read_text())
        if record["steps"] != steps or record["session_id"] != state["session_id"]:
            raise RuntimeError("Task label belongs to another plan or game session; use a new label.")
    else:
        record = {"steps": steps, "session_id": state["session_id"], "index": 0, "active": False}
        atomic_json(path, record)
    deadline = time.monotonic() + max(0, min(55, seconds))

    def result(reason: str, **extra) -> dict:
        return {"reason": reason, "label": label, "completed": record["index"],
                "count": len(steps), "active": record["active"], **extra, "state": read_state(run)}

    while record["index"] < len(steps):
        state = read_state(run)
        if state["session_id"] != record["session_id"]:
            raise RuntimeError("Game session changed during task.")
        step = steps[record["index"]]
        entity_id = step.get("portal", step.get("interact"))
        operation = next(name for name in ("portal", "interact", "walk") if name in step)
        if operation == "walk":
            spec = f"walk:{step['walk'][0]},{step['walk'][1]}"
        else:
            spec = f"portal:{entity_id}" if operation == "portal" else f"interact:{entity_id}@{step['scene']}"
        if record["active"]:
            if state["at"] < record.get("submitted_at", 0):
                if time.monotonic() >= deadline:
                    return result("still_running")
                time.sleep(0.1)
                continue
            if not state["driver"]["finished"] and state["driver"]["step"] != spec:
                return result("driver_changed")
            observed = wait(run, min(1, max(0, deadline - time.monotonic())))
            state = observed["state"]
            if observed["reason"] not in ("idle", "still_running"):
                return result(observed["reason"])
            if state["driver"]["finished"] and state["safe_to_save"]:
                if state["scene"] != step.get("to", step["scene"]):
                    return result("destination_not_reached")
                if operation == "walk" and state["scene"] == step["scene"] \
                        and sum((actual - expected) ** 2 for actual, expected in
                                zip(state["position"], step["walk"])) > 0.75 ** 2:
                    return result("waypoint_not_reached", expected_position=step["walk"])
                detail = act(run, {"op": "inspect"})["state"]
                mismatches = []
                for group, checks in step.get("expect", {}).items():
                    actual = ({str(entity["id"]): entity["enabled"] for entity in detail["entities"]}
                              if group == "entities" else detail[group])
                    for key, expected in checks.items():
                        value = actual.get(str(key), None if group == "entities" else 0)
                        if value != expected:
                            mismatches.append({"group": group, "id": key, "expected": expected, "actual": value})
                if mismatches:
                    return result("postcondition_failed", mismatches=mismatches)
                record["index"] += 1
                record["active"] = False
                atomic_json(path, record)
                continue
        else:
            if state["scene"] != step["scene"]:
                return result("source_scene_mismatch")
            observed = wait(run, 0)
            if observed["reason"] != "idle":
                return result(observed["reason"])
            detail = act(run, {"op": "inspect"})["state"]
            if operation != "walk":
                target = next((entity for entity in detail["entities"] if entity["id"] == entity_id), None)
                if target is None or (operation == "portal" and target["type"] != 10):
                    return result("portal_missing" if operation == "portal" else "target_missing", entity=entity_id)
                if not target["enabled"]:
                    return result("portal_disabled" if operation == "portal" else "target_disabled", entity=entity_id)
                if operation == "portal" and target["destination"] != step["to"]:
                    return result("portal_destination_mismatch")
                if operation == "interact" and (
                        target["type"] not in (5, 20, 110, 200)
                        or not target.get("interactive", target["type"] in (110, 200))):
                    return result("target_not_interactive", entity=entity_id)
            if time.monotonic() >= deadline:
                return result("still_running")
            record["active"] = True
            record["submitted_at"] = 0
            # Persist before submission: an ambiguous receipt must never cause a retry.
            atomic_json(path, record)
            receipt = act(run, {"op": "play", "expected_scene": step["scene"], "spec": spec, "timeout": 180})
            record["submitted_at"] = receipt["at"]
            atomic_json(path, record)
        if time.monotonic() >= deadline:
            return result("still_running")
    return result("complete")


def verify_load(run: Path, label: str) -> dict:
    if not label or any(character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-" for character in label):
        raise RuntimeError("Checkpoint label must use ASCII letters, numbers, '_' or '-'.")
    source = run / "checkpoints" / label
    manifest = json.loads((source / "checkpoint.json").read_text())
    for name, expected in manifest["sha256"].items():
        if hashlib.sha256((source / name).read_bytes()).hexdigest() != expected:
            raise RuntimeError(f"Checkpoint hash mismatch: {name}.")
    state = act(run, {"op": "inspect"})["state"]
    expected = manifest["state"]
    mismatches = []
    for field in ("scene", "money", "items", "counters"):
        if state.get(field) != expected.get(field):
            mismatches.append(field)
    fields = ("id", "level", "exp", "hp", "max_hp", "mp", "max_mp", "jp",
              "equipment", "skill_slots")
    project = lambda party: [{field: member.get(field) for field in fields}
                             for member in party]
    if project(state.get("party", [])) != project(expected.get("party", [])):
        mismatches.append("party")
    saved = json.loads((source / f"slot_{manifest['slot']}.json").read_text())
    for key, value in saved.get("flags", {}).items():
        if state.get("flags", {}).get(key, 0) != value:
            mismatches.append(f"flags.{key}")
    result = {"ok": not mismatches, "checkpoint": label, "slot": manifest["slot"],
              "session_id": state["session_id"], "scene": state["scene"],
              "money": state["money"], "mismatches": mismatches}
    folder = run / "load_checks"
    folder.mkdir(exist_ok=True)
    atomic_json(folder / f"{time.time_ns()}.json", result)
    return result


def restart(run: Path, label: str, headless: bool) -> dict:
    if not label or any(character not in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-" for character in label):
        raise RuntimeError("Checkpoint label must use ASCII letters, numbers, '_' or '-'.")
    source = run / "checkpoints" / label
    manifest = json.loads((source / "checkpoint.json").read_text())
    original_slot = int(manifest["slot"])
    slot = original_slot if 1 <= original_slot <= 4 else 1
    sources = (source / f"slot_{original_slot}.json", source / f"sav.{original_slot}")
    for path in sources:
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        if digest != manifest["sha256"].get(path.name):
            raise RuntimeError(f"Checkpoint hash mismatch: {path.name}. Game was not stopped.")

    process_record = json.loads((run / "process.json").read_text())
    pid = int(process_record["pid"])
    observed = subprocess.run(
        ["ps", "-p", str(pid), "-o", "command="], capture_output=True, text=True, timeout=5,
    )
    live = observed.returncode == 0 and bool(observed.stdout.strip())
    expected = f"{GODOT} --path {ROOT / 'game'}"
    if live and not observed.stdout.strip().startswith(expected):
        raise RuntimeError("Saved PID no longer belongs to this game's launch command.")
    if live:
        # A blocked main thread cannot refresh state; PID and command still identify
        # the instance for checkpoint recovery, without enabling stale input.
        state = read_state(run, allow_stale=True)
        if int(state["pid"]) != pid:
            raise RuntimeError("Live game PID does not match this run's process record.")

    evidence = run / "restarts" / str(time.time_ns())
    evidence.mkdir(parents=True)
    for name in ("state.json", "process.json"):
        if (run / name).exists():
            shutil.copy2(run / name, evidence / name)
    if live:
        os.kill(pid, signal.SIGTERM)
        deadline = time.monotonic() + 10
        while True:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                break
            if time.monotonic() >= deadline:
                raise RuntimeError("Game did not exit after SIGTERM; no saves were replaced.")
            time.sleep(0.1)

    # Only this isolated run's working copies change; archived checkpoints stay immutable.
    save_root = run / "saves"
    save_root.mkdir(exist_ok=True)
    for path, name in zip(sources, (f"slot_{slot}.json", f"sav.{slot}")):
        target = save_root / name
        if target.exists():
            shutil.copy2(target, evidence / name)
        temporary = target.with_name(target.name + ".restore")
        shutil.copy2(path, temporary)
        temporary.replace(target)
    record = {"checkpoint": str(source), "slot": slot, "previous_pid": pid,
              "sha256": manifest["sha256"], "at": time.time()}
    atomic_json(evidence / "restart.json", record)
    state = launch(run, headless)
    return {"ok": True, **record, "evidence": str(evidence),
            "note": "At the real title; use its normal load menu to read this slot.",
            "state": state}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run-root", type=Path, default=DEFAULT_RUN)
    commands = parser.add_subparsers(dest="command", required=True)
    start = commands.add_parser("launch")
    start.add_argument("--headless", action="store_true")
    restarting = commands.add_parser("restart")
    restarting.add_argument("label", help="An existing immutable checkpoint label.")
    restarting.add_argument("--headless", action="store_true")
    verifying = commands.add_parser("verify-load")
    verifying.add_argument("label", help="Compare the freshly GUI-loaded game with this checkpoint.")
    commands.add_parser("status")
    commands.add_parser("inspect")
    action = commands.add_parser("act")
    action.add_argument("json", help="A JSON object, e.g. '{\"op\":\"click\",\"x\":300,\"y\":240}'")
    waiting = commands.add_parser("wait")
    waiting.add_argument("--seconds", type=float, default=25)
    waiting.add_argument("--escape-battles", action="store_true",
                         help="Use actual menu clicks to attempt escape once per player turn.")
    saving = commands.add_parser("checkpoint")
    saving.add_argument("label")
    saving.add_argument("--slot", type=int, default=1)
    travelling = commands.add_parser("travel")
    travelling.add_argument("label", help="A unique label for this journey; reuse it only to resume.")
    travelling.add_argument("json", help="Explicit portal legs, e.g. '[{\"scene\":54,\"portal\":341,\"to\":53}]'")
    travelling.add_argument("--seconds", type=float, default=25)
    tasking = commands.add_parser("task")
    tasking.add_argument("label", help="A unique label for a verified sequence; reuse only to resume.")
    tasking.add_argument("json", help="Portal/interact/walk steps with optional observed postconditions.")
    tasking.add_argument("--seconds", type=float, default=25)
    passing = commands.add_parser("battle-command")
    passing.add_argument("battle_id", type=int, help="Only act in this currently visible battle.")
    passing.add_argument("action", choices=("wait", "defend"))
    passing.add_argument("--seconds", type=float, default=25)
    arguments = parser.parse_args()
    run = arguments.run_root.expanduser().resolve()
    try:
        if arguments.command == "launch":
            result = launch(run, arguments.headless)
        elif arguments.command == "restart":
            result = restart(run, arguments.label, arguments.headless)
        elif arguments.command == "verify-load":
            result = verify_load(run, arguments.label)
        elif arguments.command == "status":
            result = read_state(run)
        elif arguments.command == "inspect":
            result = act(run, {"op": "inspect"})
        elif arguments.command == "act":
            command = json.loads(arguments.json)
            if not isinstance(command, dict):
                raise RuntimeError("Action must be a JSON object.")
            result = act(run, command)
        elif arguments.command == "wait":
            result = wait(run, max(0, min(55, arguments.seconds)), arguments.escape_battles)
        elif arguments.command == "travel":
            result = travel(run, arguments.label, json.loads(arguments.json), arguments.seconds)
        elif arguments.command == "task":
            result = task_steps(run, arguments.label, json.loads(arguments.json), arguments.seconds)
        elif arguments.command == "battle-command":
            result = battle_command(run, arguments.battle_id, arguments.action,
                                    max(0, min(55, arguments.seconds)))
        else:
            result = checkpoint(run, arguments.slot, arguments.label)
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 1 if arguments.command == "verify-load" and not result["ok"] else 0
    except (RuntimeError, ValueError, OSError, KeyError) as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False), file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
