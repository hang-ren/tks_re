#!/usr/bin/env python3
"""Check evidence indexing boundaries, identities, and unsigned address spaces."""

import contextlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import original_tks_corpus as corpus


class CorpusIndexTests(unittest.TestCase):
    def setUp(self):
        scratch = corpus.WORKSPACE / "index_tests"
        scratch.mkdir(parents=True, exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(dir=scratch)
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.target = self.root / "fixture"
        (self.target / "functions").mkdir(parents=True)
        self.sha = "a" * 64
        self.patcher = patch.multiple(corpus, CORPUS=self.root,
            TARGETS={"fixture": ("", "", "", self.sha)})
        self.patcher.start()
        self.addCleanup(self.patcher.stop)
        function = {"entry": "0x1000", "name": "sample", "status": "complete",
            "external": False, "fingerprint": "current",
            "file": "functions/00001000.json", "body_ranges": [
                {"start": "0x1000", "end_inclusive": "0x1003"},
                {"start": "0x1010", "end_inclusive": "0x1013"}]}
        self.write("inventory.json", [function])
        self.write("externals.json", [{"entry": "EXTERNAL:0x1", "name": "API::sample",
            "external": True, "body_ranges": []}])
        self.write("manifest.json", {"target_sha256": self.sha, "state": "completed",
            "internal_count": 1, "external_count": 1, "function_manager_count": 2,
            "reference_count": 1, "computed_flow_count": 0})
        self.write(function["file"], {"target_sha256": self.sha,
            "function_entry": "0x1000", "fingerprint": "current", "status": "complete",
            "assembly": "1000 RET\n", "pseudocode": "void sample() {}\n"})
        (self.target / "functions/00001000.asm").write_text("1000 RET\n")
        (self.target / "functions/00001000.c").write_text("void sample() {}\n")
        reference = {"from": "0x1000", "to": "Stack:0xfffffffffffffffc",
            "kind": "WRITE", "call": False, "read": False, "write": True, "operand": 0,
            "source_entry": "0x1000"}
        (self.target / "references.jsonl").write_text(json.dumps(reference) + "\n")
        (self.target / "computed_flows.jsonl").write_text("")

    def write(self, relative, value):
        corpus.save(self.target / relative, value)

    def build(self):
        with contextlib.redirect_stdout(io.StringIO()):
            corpus.build()

    def test_discontiguous_body_and_external_namespace(self):
        self.build()
        with corpus.database() as db:
            self.assertEqual(corpus.containing(db, "fixture", "0x1012")[0]["entry"], "0x1000")
            self.assertFalse(corpus.containing(db, "fixture", "0x1008"))
            self.assertFalse(corpus.containing(db, "other-sample", "0x1000"))
            self.assertEqual(corpus.containing(db, "fixture", "EXTERNAL:0x1")[0]["external"], 1)

    def test_unsigned_stack_offset_is_lossless(self):
        self.build()
        with corpus.database() as db:
            row = db.execute("SELECT dst_space,dst_offset FROM refs").fetchone()
            self.assertEqual(tuple(row), ("Stack", "fffffffffffffffc"))
        self.assertLess(corpus.db_offset(9), corpus.db_offset(10))

    def test_mismatched_sample_and_corrupt_mirror_are_rejected(self):
        record = corpus.load(self.target / "functions/00001000.json")
        self.write("functions/00001000.json", {**record, "target_sha256": "b" * 64})
        with self.assertRaisesRegex(ValueError, "Record identity mismatch"):
            self.build()
        self.write("functions/00001000.json", record)
        (self.target / "functions/00001000.asm").write_text("corrupt")
        with self.assertRaisesRegex(ValueError, "Assembly mirror mismatch"):
            self.build()

    def test_stale_and_timeout_remain_visible(self):
        inventory = corpus.load(self.target / "inventory.json")
        inventory[0].update(status="stale", fingerprint="changed-type")
        self.write("inventory.json", inventory)
        self.build()
        self.assertEqual(corpus.load(self.target / "failures.json")[0]["status"], "stale")
        record = corpus.load(self.target / "functions/00001000.json")
        record.update(status="timeout", fingerprint="changed-type", diagnostic="deadline")
        self.write("functions/00001000.json", record)
        inventory[0]["status"] = "timeout"
        self.write("inventory.json", inventory)
        self.build()
        self.assertEqual(corpus.load(self.target / "failures.json")[0]["status"], "timeout")

    def test_bad_instruction_quality_preserves_raw_status(self):
        record = corpus.load(self.target / "functions/00001000.json")
        record["pseudocode"] = "/* WARNING: bad instruction */ halt_baddata();\n"
        self.write("functions/00001000.json", record)
        (self.target / "functions/00001000.c").write_text(record["pseudocode"])
        self.build()
        with corpus.database() as db:
            row = db.execute("SELECT status,quality FROM functions WHERE external=0").fetchone()
            self.assertEqual(tuple(row), ("complete", "bad_instruction"))
        warning = corpus.load(self.target / "warnings.json")[0]
        self.assertIn("bad instruction", warning["warning_lines"][0])

    def test_callback_warning_is_retained_without_pseudocode_warning(self):
        diagnostic = {"file": "fixture.log", "line": 1, "text": "Unable to read bytes"}
        with patch.object(corpus, "logged_diagnostics", return_value={"0x1000": [diagnostic]}):
            self.build()
        self.assertEqual(corpus.load(self.target / "warnings.json")[0]["log_diagnostics"], [diagnostic])

    def test_index_rebuild_respects_export_lock(self):
        with corpus.corpus_lock():
            with self.assertRaises(BlockingIOError):
                self.build()


if __name__ == "__main__":
    unittest.main()
