#!/usr/bin/env python3
"""Index persisted original-release evidence; never decompile or run a target."""

import argparse
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / "game/docs/evidence/original_tks_rea"
ORIGINAL = "aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a"


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def address(value: str | None) -> str | None:
    return hex(int(value, 16)) if value else None


def build() -> dict:
    previous = json.loads((ARCHIVE / "index.json").read_text())
    records = []
    for old in previous["records"]:
        path = ARCHIVE / old["file"]
        raw = json.loads(path.read_text())
        target_hash = raw["subject"]["digest"]["sha256"]
        if target_hash != ORIGINAL:
            raise ValueError(f"Unexpected REA target: {path}")
        result = raw.get("normalized_result")
        actual = None
        if isinstance(result, dict):
            actual = result.get("procedure", {}).get("address")
        elif isinstance(result, str):
            for line in result.splitlines():
                match = re.search("FUN_([0-9a-fA-F]{8})[(]", line)
                if match:
                    actual = match.group(1)
                    break
        record = {**old, "requested_address": address(old.get("procedure")),
                  "function_entry": address(actual), "record_sha256": sha256(path)}
        record["address_match"] = (
            record["requested_address"] == record["function_entry"]
            if record["requested_address"] and record["function_entry"] else None
        )
        records.append(record)
    headless, artifacts = [], []
    for path in sorted((ARCHIVE / "headless").glob("*.json")):
        raw = json.loads(path.read_text())
        entry = {"file": str(path.relative_to(ARCHIVE)),
                 "record_sha256": sha256(path)}
        if raw.get("operation") == "exact_function_decompile":
            for key in ("provider", "operation", "target_name", "target_sha256",
                        "requested_address", "function_entry", "containing_entry",
                        "function_name", "status"):
                if key in raw:
                    entry[key] = raw[key]
            entry["evidence_id"] = None
            headless.append(entry)
        else:
            entry["kind"] = raw.get("operation", path.stem)
            entry["target_sha256"] = raw.get("target_sha256", raw.get("source_sha256"))
            for key in ("start", "end_exclusive"):
                if key in raw:
                    entry[key] = raw[key]
            if isinstance(raw.get("targets"), list):
                entry["addresses"] = [target["address"] for target in raw["targets"]]
            artifacts.append(entry)
    result = {
        "target": "source/真三国群侠传/TKS.exe", "sha256": ORIGINAL,
        "provider": "REA 6.8.0 / Ghidra 12.1.4; separate headless exports",
        "scope": "Original loader, derived Security.dll, placeholder scaffold, and restored original gameplay PE. Scaffold misses are retained as failed attempts, not gameplay evidence.",
        "reuse_policy": "Look up target SHA256 plus requested_address AND function_entry before decompiling. A request inside a function does not establish an entry. Headless records have no REA Evidence ID.",
        "derived_targets": [{
            "name": "Security.dll (loader_payload.bin)",
            "sha256": "c000978738a9c544fd3d2689bc8017dd42fdbf9428ae9183c8742baf34dd96c4",
            "size": 65536, "parent_sha256": ORIGINAL,
            "derivation_manifest": "headless/first_stream_manifest.json"}, {
            "name": "game_payload.bin (placeholder scaffold; no gameplay code)",
            "sha256": "6536d244e65aed6189d9fb5a9b6a52e19f6eb7f4c4d49c28e20c9e4612d81e2a",
            "size": 1046528, "parent_sha256": ORIGINAL,
            "derivation_manifest": "headless/game_payload_manifest.json"}, {
            "name": "game_restored.exe (offline text restoration)",
            "sha256": "56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23",
            "size": 1046528, "parent_sha256": ORIGINAL,
            "derivation_manifest": "headless/code_restore_manifest.json"}],
        "record_count": len(records),
        "unique_rea_evidence_count": len({r["evidence_id"] for r in records}),
        "headless_function_count": len(headless),
        "headless_completed_function_count": sum(r["status"] == "complete" for r in headless),
        "headless_incomplete_function_count": sum(r["status"] != "complete" for r in headless),
        "records": records, "headless_records": headless, "artifacts": artifacts,
    }
    corpus_file = ARCHIVE / "corpus/index.json"
    if corpus_file.exists():
        corpus = json.loads(corpus_file.read_text())
        result["corpus"] = {"file": "corpus/index.json", "record_sha256": sha256(corpus_file),
            "targets": corpus["targets"],
            "scope": corpus["limitations"],
            "evidence_id": None}
    return result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    result = build()
    destination = ARCHIVE / "index.json"
    if args.check:
        if json.loads(destination.read_text()) != result:
            raise SystemExit("Evidence index is stale; run this script without --check")
    else:
        destination.write_text(json.dumps(result, ensure_ascii=False, indent=2) + chr(10))
    print(f"REA records={result['record_count']} unique_evidence={result['unique_rea_evidence_count']} headless_functions={result['headless_function_count']} artifacts={len(result['artifacts'])}")


if __name__ == "__main__":
    main()
