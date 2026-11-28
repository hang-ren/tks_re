#!/usr/bin/env python3
"""Independently recompute original 4400DC rewards from a replica battle trace."""

import argparse
import hashlib
import json
from pathlib import Path


def signed_dword(value: int) -> int:
    return (value + 2**31) % 2**32 - 2**31


def trunc_third(value: int) -> int:
    return value // 3 if value >= 0 else -((-value) // 3)


def verify(path: Path) -> dict:
    raw = path.read_bytes()
    lines = raw.decode().splitlines()
    events = [json.loads(line.removeprefix("[reward] "))
              for line in lines if line.startswith("[reward] ")]
    if not events:
        raise ValueError("No reward events; run with SANGUO_REWARD_TRACE=1")
    exp = jp = gold = 0
    personal = {}
    checks = []
    for ordinal, event in enumerate(events, 1):
        def scaled(value: int) -> int:
            return signed_dword(value + trunc_third(signed_dword(value * event["power"])))

        amount = scaled(event["amount"])
        if event["kind"] == "kill":
            amount = signed_dword(amount + (amount >> 1))
            source = str(event["attacker"])
            personal[source] = signed_dword(personal.get(source, 0) + amount)
            jp = signed_dword(jp + scaled(event["jp_base"]))
            gold = signed_dword(gold + 2 * scaled(event["gold_base"]))
        elif event["kind"] != "hit":
            raise ValueError(f"Unknown event kind: {event['kind']}")
        exp = signed_dword(exp + 2 * amount)
        expected = {"exp_pool": exp, "jp_pool": jp, "gold_pool": gold,
                    "personal_exp": dict(personal)}
        actual = {key: event[key] for key in expected}
        checks.append({"ordinal": ordinal, "input": event, "expected": expected,
                       "passed": actual == expected})
    final_lines = [line for line in lines if line.startswith("REWARDS ")]
    if len(final_lines) != 1:
        raise ValueError("Expected exactly one final REWARDS line")
    final = json.loads(final_lines[0].removeprefix("REWARDS "))
    final_match = [final["exp"], final["jp"], final["gold"], final["personal"]] == [exp, jp, gold, personal]
    return {"source": str(path), "source_sha256": hashlib.sha256(raw).hexdigest(),
            "scope": "Replica events checked against archived original 4400DC formulas; original process not executed",
            "events": checks, "event_count": len(events),
            "totals": {"exp": exp, "jp": jp, "gold": gold, "personal": personal},
            "final_matches": final_match,
            "passed": all(row["passed"] for row in checks) and final_match}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    result = verify(args.trace)
    args.output.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(f"Reward trace: events={result['event_count']} passed={result['passed']} totals={result['totals']}")
    if not result["passed"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
