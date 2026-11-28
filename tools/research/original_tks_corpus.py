#!/usr/bin/env python3
"""Export once, then query workspace-local original TKS analysis without Ghidra."""

import argparse
from collections import Counter
from contextlib import contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import time

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / "game/docs/evidence/original_tks_rea"
CORPUS = ARCHIVE / "corpus"
WORKSPACE = ROOT / "tools/research/workspaces/original_tks"
TARGETS = {
    "game_restored": ("ghidra", "OriginalRestored", "game_restored.exe",
        "56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23"),
    "loader": ("loader-ghidra", "TKS", "TKS.exe",
        "aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a"),
    "security": ("loader-ghidra", "TKS", "loader_payload.bin",
        "c000978738a9c544fd3d2689bc8017dd42fdbf9428ae9183c8742baf34dd96c4"),
}
SAMPLES = {
    "game_restored": WORKSPACE / "artifacts/game_restored.exe",
    "loader": ROOT / "source/真三国群侠传/TKS.exe",
    "security": WORKSPACE / "artifacts/loader_payload.bin",
}
SCHEMA = """
CREATE TABLE functions(
 target TEXT, entry TEXT, name TEXT, status TEXT, external INTEGER,
 file TEXT, fingerprint TEXT, record_sha256 TEXT, quality TEXT,
 PRIMARY KEY(target, entry));
CREATE TABLE ranges(target TEXT, entry TEXT, space TEXT, start TEXT, end TEXT);
CREATE INDEX ranges_lookup ON ranges(target, space, start, end);
CREATE TABLE refs(
 target TEXT, src TEXT, dst TEXT, src_space TEXT, src_offset TEXT,
 dst_space TEXT, dst_offset TEXT, source_entry TEXT, target_entry TEXT,
 kind TEXT, is_call INTEGER, is_read INTEGER, is_write INTEGER, operand INTEGER);
CREATE INDEX refs_to ON refs(target, dst_space, dst_offset);
CREATE INDEX refs_from ON refs(target, src_space, src_offset);
CREATE INDEX refs_caller ON refs(target, source_entry, is_call);
CREATE INDEX refs_callee ON refs(target, target_entry, is_call);
CREATE TABLE thunks(target TEXT, source_entry TEXT, target_entry TEXT);
CREATE TABLE computed_flows(target TEXT, address TEXT, source_entry TEXT, details TEXT);
"""


def load(path):
    return json.loads(path.read_text())


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def save(path, value):
    temporary = path.with_suffix(path.suffix + ".partial")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    temporary.replace(path)


def split_address(text):
    space, _, value = text.rpartition(":")
    return space or "ram", int(value, 16)


def db_offset(offset):
    # Stack/constant spaces may use unsigned offsets above SQLite's signed INT64.
    if not 0 <= offset < 1 << 64:
        raise ValueError("Address offset is outside the supported 64-bit range")
    return f"{offset:016x}"


def database():
    db = sqlite3.connect(f"file:{CORPUS / 'addresses.sqlite3'}?mode=ro", uri=True)
    db.row_factory = sqlite3.Row
    return db


@contextmanager
def corpus_lock():
    WORKSPACE.mkdir(parents=True, exist_ok=True)
    with (WORKSPACE / "corpus_export.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def export(args):
    targets = TARGETS if args.target == "all" else [args.target]
    if args.refresh and (args.target == "all" or not args.reason):
        raise ValueError("Select one target and document the boundary/type correction with --reason")
    if args.reason and not args.refresh:
        raise ValueError("--reason must accompany --refresh")
    with corpus_lock():
        for target in targets:
            directory, project, program, sha = TARGETS[target]
            output = CORPUS / target
            if digest(SAMPLES[target]) != sha:
                raise ValueError(f"Workspace sample identity mismatch: {SAMPLES[target]}")
            env = os.environ.copy()
            env.setdefault("JAVA_HOME", str(Path.home()
                / "Library/Java/JavaVirtualMachines/azul-25.0.2/Contents/Home"))
            command = [str(ROOT / "tools/ghidra_12.1.4_PUBLIC/support/analyzeHeadless"),
                str(WORKSPACE / directory), project, "-process", program,
                "-noanalysis", "-readOnly", "-scriptPath", str(ROOT / "tools/research"),
                "-postScript", "ExportOriginalTksCorpus.java", str(output), sha,
                f"timeout={args.timeout}", f"artifact={SAMPLES[target]}",
                f"legacy={ARCHIVE / 'headless'}",
                f"legacy={WORKSPACE / 'legacy/sanguo-restored-decomp-v1'}"]
            if args.refresh:
                command.append("refresh=" + ",".join(args.refresh))
            command += ["-log", str(WORKSPACE / f"corpus_{target}.log"),
                "-scriptlog", str(WORKSPACE / f"corpus_{target}_script.log")]
            if args.refresh:
                with (output / "refresh_requests.jsonl").open("a") as stream:
                    stream.write(json.dumps({"at": time.time(), "entries": args.refresh,
                        "reason": args.reason}, ensure_ascii=False) + "\n")
            # Headless can exit zero after a script error; require a fresh completed manifest too.
            started = time.time()
            subprocess.run(command, env=env, cwd=ROOT, check=True)
            manifest = output / "manifest.json"
            if manifest.stat().st_mtime < started or load(manifest)["state"] != "completed":
                raise RuntimeError(f"Export did not complete: inspect {WORKSPACE}/corpus_{target}.log")
        _build()


def build():
    with corpus_lock():
        _build()


def logged_diagnostics(target):
    paths = [WORKSPACE / f"corpus_{target}.log"]
    if target == "game_restored":
        paths += [WORKSPACE / "restored_initial_analysis.log", WORKSPACE / "corpus_restored.log"]
    diagnostics = {}
    for path in paths:
        if not path.exists():
            continue
        for number, line in enumerate(path.read_text(errors="replace").splitlines(), 1):
            match = re.search(r"\bDecompiling ([0-9a-fA-F]{8})(.*)", line)
            if "WARN" not in line or not match:
                continue
            entry = hex(int(match[1], 16))
            row = {"file": str(path.relative_to(ROOT)), "line": number, "text": line.strip()}
            diagnostics.setdefault(entry, []).append(row)
    return diagnostics


def _build():
    CORPUS.mkdir(parents=True, exist_ok=True)
    temporary = CORPUS / "addresses.sqlite3.partial"
    temporary.unlink(missing_ok=True)
    summaries = []
    with sqlite3.connect(temporary) as db:
        db.executescript(SCHEMA)
        for target, (_, _, _, sha) in TARGETS.items():
            directory = CORPUS / target
            if not (directory / "manifest.json").exists():
                continue
            manifest = load(directory / "manifest.json")
            if manifest["target_sha256"] != sha:
                raise ValueError(f"Corpus sample identity mismatch: {target}")
            inventory = load(directory / "inventory.json")
            externals = load(directory / "externals.json")
            if (len(inventory) != manifest["internal_count"]
                    or len(externals) != manifest["external_count"]
                    or len(inventory) + len(externals) != manifest["function_manager_count"]):
                raise ValueError(f"Inventory count mismatch: {target}")
            failures, warnings, reused = [], [], 0
            qualities = Counter()
            log_diagnostics = logged_diagnostics(target)
            record_hashes = hashlib.sha256()
            for function in inventory + externals:
                external = function["external"]
                status = "external" if external else function["status"]
                relative = function.get("file")
                file_hash = None
                quality = "external" if external else "unreviewed"
                if relative:
                    file = directory / relative
                    record = load(file)
                    if record["target_sha256"] != sha or record["function_entry"] != function["entry"]:
                        raise ValueError(f"Record identity mismatch: {file}")
                    if status != "stale" and record["fingerprint"] != function["fingerprint"]:
                        raise ValueError(f"Record fingerprint mismatch: {file}")
                    if status != "stale" and record["status"] != status:
                        raise ValueError(f"Record status mismatch: {file}")
                    if file.with_suffix(".asm").read_text() != record["assembly"]:
                        raise ValueError(f"Assembly mirror mismatch: {file}")
                    if record.get("pseudocode") is not None:
                        if file.with_suffix(".c").read_text() != record["pseudocode"]:
                            raise ValueError(f"Pseudocode mirror mismatch: {file}")
                    file_hash = digest(file)
                    record_hashes.update((function["entry"] + ":" + file_hash + "\n").encode())
                    reused += bool(record.get("reused_from"))
                    diagnostic = record.get("diagnostic", "")
                    pseudocode = record.get("pseudocode", "")
                    logged = log_diagnostics.get(function["entry"], [])
                    if "halt_baddata(" in pseudocode:
                        quality = "bad_instruction"
                    elif diagnostic or "WARNING" in pseudocode or logged:
                        quality = "warning"
                    if quality in ("warning", "bad_instruction"):
                        warnings.append({"entry": function["entry"], "file": relative,
                            "diagnostic": diagnostic,
                            "quality": quality, "log_diagnostics": logged,
                            "pseudocode_warning": "WARNING" in pseudocode,
                            "warning_lines": [line.strip() for line in
                                pseudocode.splitlines() if "WARNING" in line]})
                qualities[quality] += 1
                db.execute("INSERT INTO functions VALUES (?,?,?,?,?,?,?,?,?)",
                    (target, function["entry"], function["name"], status, external,
                     f"{target}/{relative}" if relative else None,
                     function.get("fingerprint"), file_hash, quality))
                for body in function["body_ranges"]:
                    space, start = split_address(body["start"])
                    end_space, end = split_address(body["end_inclusive"])
                    if space != end_space or start > end:
                        raise ValueError(f"Invalid body range: {function['entry']}")
                    db.execute("INSERT INTO ranges VALUES (?,?,?,?,?)",
                        (target, function["entry"], space, db_offset(start), db_offset(end)))
                if function.get("thunk_target"):
                    db.execute("INSERT INTO thunks VALUES (?,?,?)",
                        (target, function["entry"], function["thunk_target"]))
                if status not in ("complete", "external"):
                    failures.append({"entry": function["entry"], "status": status, "file": relative})
            ref_count = flow_count = 0
            with (directory / "references.jsonl").open() as stream:
                for line in stream:
                    ref = json.loads(line)
                    src_space, src_offset = split_address(ref["from"])
                    dst_space, dst_offset = split_address(ref["to"])
                    db.execute("INSERT INTO refs VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                        (target, ref["from"], ref["to"], src_space, db_offset(src_offset),
                         dst_space, db_offset(dst_offset), ref.get("source_entry"), ref.get("target_entry"),
                         ref["kind"], ref["call"], ref["read"], ref["write"], ref["operand"]))
                    ref_count += 1
            with (directory / "computed_flows.jsonl").open() as stream:
                for line in stream:
                    flow = json.loads(line)
                    db.execute("INSERT INTO computed_flows VALUES (?,?,?,?)",
                        (target, flow["address"], flow.get("source_entry"), line.strip()))
                    flow_count += 1
            if (ref_count != manifest["reference_count"]
                    or flow_count != manifest["computed_flow_count"]):
                raise ValueError(f"Reference/flow count mismatch: {target}")
            statuses = dict(Counter(function["status"] for function in inventory))
            summary = {"target": target, "target_sha256": sha,
                "state": manifest["state"], "internal_count": len(inventory),
                "external_count": len(externals), "status_counts": statuses,
                "legacy_records": reused, "reference_count": ref_count,
                "computed_flow_count": flow_count, "warning_count": len(warnings),
                "quality_counts": dict(qualities),
                "workspace_artifact_path": manifest.get("workspace_artifact_path"),
                "function_body_union_bytes": manifest.get("function_body_union_bytes"),
                "executable_bytes": manifest.get("executable_bytes"),
                "executable_bytes_outside_functions": manifest.get("executable_bytes_outside_functions"),
                "manifest": f"{target}/manifest.json", "manifest_sha256": digest(directory / "manifest.json"),
                "inventory_sha256": digest(directory / "inventory.json"),
                "references_sha256": digest(directory / "references.jsonl"),
                "record_set_sha256": record_hashes.hexdigest()}
            save(directory / "failures.json", failures)
            save(directory / "warnings.json", warnings)
            summaries.append(summary)
        if not summaries:
            raise ValueError("No exported corpus; run export first")
        if db.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
            raise ValueError("SQLite integrity check failed")
    temporary.replace(CORPUS / "addresses.sqlite3")
    result = {"schema": 1, "database": "addresses.sqlite3", "targets": summaries,
        "limitations": "Recognized functions and recorded static references only. Computed flow "
            "sites are retained separately; unknown targets and unidentified code remain unknown. "
            "Complete means the decompiler returned C, not that its semantics were verified."}
    save(CORPUS / "index.json", result)
    print(json.dumps(result, ensure_ascii=False, indent=2))


def containing(db, target, selector):
    try:
        space, offset = split_address(selector)
    except ValueError:
        return db.execute("SELECT * FROM functions WHERE target=? AND name=?",
            (target, selector)).fetchall()
    # Use actual, potentially discontiguous body ranges, never an enclosing min/max span.
    rows = db.execute("""SELECT DISTINCT f.* FROM functions f JOIN ranges r
        ON f.target=r.target AND f.entry=r.entry
        WHERE r.target=? AND r.space=? AND r.start<=? AND r.end>=?""",
        (target, space, db_offset(offset), db_offset(offset))).fetchall()
    if rows:
        return rows
    canonical = (space + ":" if space != "ram" else "") + hex(offset)
    return db.execute("SELECT * FROM functions WHERE target=? AND entry=?",
        (target, canonical)).fetchall()


def query(args):
    with database() as db:
        if args.command == "refs":
            space, offset = split_address(args.address)
            field = "src" if args.direction == "from" else "dst"
            rows = db.execute(f"""SELECT src,dst,source_entry,target_entry,kind,
                is_call,is_read,is_write,operand FROM refs
                WHERE target=? AND {field}_space=? AND {field}_offset>=?
                AND {field}_offset<? LIMIT ?""",
                (args.target, space, db_offset(offset), db_offset(offset + args.size),
                 args.limit + 1)).fetchall()
            print(json.dumps({"matches": [dict(row) for row in rows[:args.limit]],
                "truncated": len(rows) > args.limit}, indent=2))
            return
        matches = containing(db, args.target, args.address)
        if not matches:
            raise SystemExit("No recognized function at this address; use refs for data addresses")
        if args.command == "show":
            for match in matches:
                print(json.dumps(dict(match), indent=2))
                if match["file"]:
                    file = CORPUS / match["file"]
                    if digest(file) != match["record_sha256"]:
                        raise ValueError("Record changed since indexing; rebuild the index")
                    if match["status"] == "stale":
                        print("STALE: boundary/type/dependency fingerprint changed; cached text follows.")
                    record = load(file)
                    if record.get("diagnostic"):
                        print("DIAGNOSTIC: " + record["diagnostic"])
                    if record.get("reuse_limit"):
                        print("REUSE LIMIT: " + record["reuse_limit"])
                    print(record.get(args.view, record.get("diagnostic", "No pseudocode")))
        else:
            for match in matches:
                field = "target_entry" if args.command == "callers" else "source_entry"
                opposite = "source_entry" if args.command == "callers" else "target_entry"
                rows = db.execute(f"""SELECT src,dst,{opposite},kind FROM refs
                    WHERE target=? AND {field}=? AND is_call=1 LIMIT ?""",
                    (args.target, match["entry"], args.limit + 1)).fetchall()
                thunks = db.execute(f"SELECT * FROM thunks WHERE target=? AND {field}=?",
                    (args.target, match["entry"])).fetchall()
                computed = db.execute("SELECT details FROM computed_flows WHERE target=? AND source_entry=?",
                    (args.target, match["entry"])).fetchall()
                print(json.dumps({"function": dict(match),
                    "calls": [dict(row) for row in rows[:args.limit]],
                    "truncated": len(rows) > args.limit,
                    "thunks": [dict(row) for row in thunks],
                    "computed_sites_in_function": [json.loads(row[0]) for row in computed]}, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    exporter = commands.add_parser("export")
    exporter.add_argument("--target", choices=[*TARGETS, "all"], default="all")
    exporter.add_argument("--refresh", nargs="+", metavar="EXACT_ENTRY")
    exporter.add_argument("--reason", help="Document the corrected function boundaries or types")
    exporter.add_argument("--timeout", type=int, default=30)
    commands.add_parser("build")
    commands.add_parser("status")
    for command in ("show", "refs", "callers", "callees"):
        query_parser = commands.add_parser(command)
        query_parser.add_argument("address")
        query_parser.add_argument("--target", choices=TARGETS, default="game_restored")
        query_parser.add_argument("--limit", type=int, default=100)
        if command == "show":
            query_parser.add_argument("--view", choices=["pseudocode", "assembly"], default="pseudocode")
        if command == "refs":
            query_parser.add_argument("--direction", choices=["to", "from"], default="to")
            query_parser.add_argument("--size", type=int, default=1)
    args = parser.parse_args()
    if hasattr(args, "limit") and args.limit < 1:
        parser.error("--limit must be positive")
    if getattr(args, "size", 1) < 1 or getattr(args, "timeout", 1) < 1:
        parser.error("--size and --timeout must be positive")
    if args.command == "export":
        export(args)
    elif args.command == "build":
        build()
    elif args.command == "status":
        print(json.dumps(load(CORPUS / "index.json"), ensure_ascii=False, indent=2))
    else:
        query(args)


if __name__ == "__main__":
    main()
