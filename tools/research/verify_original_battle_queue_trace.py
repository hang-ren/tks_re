#!/usr/bin/env python3
"""Check a battle-101 trace against archived 43207C/43292C queue arithmetic."""

import argparse
import hashlib
import json
from pathlib import Path


def word(value: int) -> int:
    return (value + 32768) % 65536 - 32768


def active_slot(turn: dict) -> int | None:
    if turn["active"] == "none":
        return None
    ally, character, slot = turn["active"].split(":")
    matches = [unit["battle_slot"] for unit in turn["units"]
               if unit["ally"] == (ally == "true")
               and unit["id"] == int(character) and unit["slot"] == int(slot)]
    if len(matches) != 1:
        raise ValueError(f"Ambiguous active unit: {turn['active']}")
    return matches[0]


def interval(speed: int, cost: int) -> int:
    if cost == -50:
        adjustment = -(speed >> 2)
    elif cost < 0:
        adjustment = -(speed >> 4)
    else:
        adjustment = max(0, cost - 100)
    return word(260 - speed + adjustment)


def verify(path: Path) -> dict:
    raw = path.read_bytes()
    trace = json.loads(raw)
    if trace["battle"] != 101 or trace["seed"] != 20261112:
        raise ValueError("This audit is scoped to battle101/seed20261112")
    turns = trace["turns"]
    checks = []
    first = turns[0]["units"]
    # This fixture has no first-strike accessories. Luck is the sole initial modifier.
    for unit in first:
        base = 260 - unit["spd"]
        allowed = [word(base), word(base - unit["luk"] // 3)]
        checks.append({"kind": "initial", "slot": unit["battle_slot"],
                       "actual": unit["next_time"], "allowed": allowed,
                       "passed": unit["next_time"] in allowed})
    for previous, current in zip(turns, turns[1:]):
        before = {unit["battle_slot"]: unit for unit in previous["units"]}
        after = {unit["battle_slot"]: unit for unit in current["units"]}
        if before.keys() != after.keys():
            raise ValueError("This fixture audit does not cover reinforcements")
        selected = active_slot(current)
        previous_actor = active_slot(previous)
        if selected == previous_actor:
            raise ValueError("Completed cost is unavailable for consecutive same-unit turns")
        times = {slot: unit["next_time"] for slot, unit in before.items()}
        if previous_actor is not None and after[previous_actor]["alive"]:
            finished = after[previous_actor]
            times[previous_actor] = word(
                times[previous_actor] + interval(before[previous_actor]["spd"],
                                                 finished["action_time"]))
        living = [slot for slot, unit in after.items() if unit["alive"]]
        expected_slot = min(living, key=lambda slot: (
            times[slot], -after[slot]["spd"], -after[slot]["level"],
            -after[slot]["luk"], living.index(slot)))
        elapsed = times[expected_slot]
        expected_times = {str(slot): word(times[slot] - elapsed) for slot in living}
        actual_times = {str(slot): after[slot]["next_time"] for slot in living}
        checks.append({"kind": "turn", "turn": current["turn"],
                       "expected_active_slot": expected_slot, "actual_active_slot": selected,
                       "expected_times": expected_times, "actual_times": actual_times,
                       "passed": selected == expected_slot and expected_times == actual_times})
    return {
        "source": str(path), "source_sha256": hashlib.sha256(raw).hexdigest(),
        "scope": ("Replica battle101 trace; archived original queue formulas, no original "
                  "process execution. This fixture uses attack, movement, wait, focus and "
                  "charge; no special timing skills, reactions, or queue-changing effects."),
        "limitations": ("Checks observed queue transitions and initial luck alternatives; "
                        "does not establish original RNG, AI choice, damage, or status semantics."),
        "checks": checks, "passed": all(check["passed"] for check in checks),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = verify(args.trace)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    failures = [check for check in result["checks"] if not check["passed"]]
    print(f"Queue trace: checks={len(result['checks'])} failures={len(failures)}")
    if failures:
        print(json.dumps(failures, ensure_ascii=False, indent=2))
        raise SystemExit(1)


if __name__ == "__main__":
    main()
