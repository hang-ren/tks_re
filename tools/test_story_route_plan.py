import contextlib
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import story_route_plan


class RoutePlanGuardsTest(unittest.TestCase):
    def state(self, **changes):
        state = {"scene": 0, "position": [2517, 2295], "session_id": "official-1",
                 "moving": False, "battle": {"visible": False},
                 "choice": {"active": False}, "minigame": False}
        return state | changes

    def invoke(self, states, stdout="", environment=None):
        with tempfile.TemporaryDirectory() as directory:
            with patch.object(story_route_plan, "ROOT", Path(directory)), \
                    patch.object(sys, "argv", ["story_route_plan.py", "2430"]), \
                    patch.object(story_route_plan, "read_state", side_effect=states), \
                    patch.object(story_route_plan.subprocess, "run") as run, \
                    patch.dict(story_route_plan.os.environ, environment or {}, clear=True), \
                    contextlib.redirect_stdout(io.StringIO()) as output:
                run.return_value = subprocess.CompletedProcess([], 0, stdout, "")
                status = story_route_plan.main()
                return status, json.loads(output.getvalue()), run.call_args

    def test_refuses_active_official_movement(self):
        status, result, call = self.invoke([self.state(moving=True)])
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "stationary_world_map_required")
        self.assertIsNone(call)

    def test_refuses_unfinished_official_driver(self):
        status, result, call = self.invoke([self.state(driver={"finished": False})])
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "stationary_world_map_required")
        self.assertIsNone(call)

    def test_refuses_unsafe_stationary_official_context(self):
        status, result, call = self.invoke([self.state(safe_to_save=False)])
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "stationary_world_map_required")
        self.assertIsNone(call)

    def test_discards_plan_after_official_session_changes(self):
        report = 'STORY_ROUTE_PLAN {"steps":[],"reference_only":true}\n'
        status, result, _ = self.invoke(
            [self.state(), self.state(session_id="official-2")], report)
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "official_context_changed_during_planning")

    def test_discards_plan_after_official_position_changes(self):
        report = 'STORY_ROUTE_PLAN {"steps":[],"reference_only":true}\n'
        status, result, _ = self.invoke(
            [self.state(), self.state(position=[2518, 2295])], report)
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "official_context_changed_during_planning")

    def test_discards_plan_when_new_driver_starts_at_same_position(self):
        report = 'STORY_ROUTE_PLAN {"steps":[],"reference_only":true}\n'
        status, result, _ = self.invoke(
            [self.state(), self.state(driver={"finished": False})], report)
        self.assertEqual(status, 1)
        self.assertEqual(result["error"], "official_context_changed_during_planning")

    def test_child_cannot_inherit_official_story_or_save_environment(self):
        report = 'STORY_ROUTE_PLAN {"steps":[],"reference_only":true}\n'
        status, result, call = self.invoke(
            [self.state(), self.state()], report,
            {"SANGUO_STORY_RUN": "/official/run", "SANGUO_SAVE_ROOT": "/official/save",
             "SANGUO_BATTLE": "56", "PATH": "/usr/bin"})
        self.assertEqual(status, 0)
        environment = call.kwargs["env"]
        self.assertNotIn("SANGUO_STORY_RUN", environment)
        self.assertNotIn("SANGUO_BATTLE", environment)
        self.assertNotEqual(environment["SANGUO_SAVE_ROOT"], "/official/save")
        self.assertTrue(result["reference_only"])


class CheckpointCopyTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "checkpoints" / "saved"
        self.source.mkdir(parents=True)
        self.destination = self.root / "isolated"
        self.state = {"session_id": "official-1", "position": [1103, 1426]}
        (self.source / "slot_3.json").write_text(
            json.dumps({"current_scene": 0, "player_pos": [1103, 1426]}))
        (self.source / "sav.3").write_bytes(b"native checkpoint")
        self.checkpoint = {
            "slot": 3, "receipt": {"session_id": "official-1"},
            "state": {"scene": 0, "safe_to_save": True, "position": [1103, 1426]},
            "sha256": {name: hashlib.sha256((self.source / name).read_bytes()).hexdigest()
                       for name in ("slot_3.json", "sav.3")}}
        self.save_manifest()

    def save_manifest(self):
        (self.source / "checkpoint.json").write_text(json.dumps(self.checkpoint))

    def copy(self):
        return story_route_plan.copy_checkpoint(
            self.root, "saved", self.state, self.destination)

    def test_copies_verified_pair_without_changing_sources(self):
        result = self.copy()
        self.assertEqual(result["slot"], 3)
        for name in ("slot_3.json", "sav.3"):
            self.assertEqual((self.destination / name).read_bytes(),
                             (self.source / name).read_bytes())
            self.assertEqual(hashlib.sha256((self.source / name).read_bytes()).hexdigest(),
                             self.checkpoint["sha256"][name])

    def test_rejects_native_or_json_tampering(self):
        for name in ("slot_3.json", "sav.3"):
            with self.subTest(name=name):
                original = (self.source / name).read_bytes()
                (self.source / name).write_bytes(b"changed")
                with self.assertRaisesRegex(ValueError, "checkpoint_hash_mismatch"):
                    self.copy()
                (self.source / name).write_bytes(original)
                self.assertFalse(self.destination.exists())

    def test_rejects_different_session_or_origin(self):
        for changes in ({"session_id": "other"}, {"position": [1104, 1426]}):
            with self.subTest(changes=changes):
                self.state.update(changes)
                with self.assertRaisesRegex(ValueError, "checkpoint_context_mismatch"):
                    self.copy()
                self.state = {"session_id": "official-1", "position": [1103, 1426]}

    def test_rejects_unsafe_saved_context(self):
        self.checkpoint["state"]["safe_to_save"] = False
        self.save_manifest()
        with self.assertRaisesRegex(ValueError, "checkpoint_context_mismatch"):
            self.copy()

    def test_rejects_manifest_origin_not_matching_saved_payload(self):
        (self.source / "slot_3.json").write_text(
            json.dumps({"current_scene": 0, "player_pos": [1104, 1426]}))
        self.checkpoint["sha256"]["slot_3.json"] = hashlib.sha256(
            (self.source / "slot_3.json").read_bytes()).hexdigest()
        self.save_manifest()
        with self.assertRaisesRegex(ValueError, "checkpoint_context_mismatch"):
            self.copy()

    def test_rejects_invalid_slot(self):
        self.checkpoint["slot"] = "../slot"
        self.save_manifest()
        with self.assertRaisesRegex(ValueError, "invalid_checkpoint_slot"):
            self.copy()

    def test_rejects_path_outside_checkpoint_folder(self):
        with self.assertRaisesRegex(ValueError, "checkpoint_label_required"):
            story_route_plan.copy_checkpoint(
                self.root, "../outside", self.state, self.destination)


if __name__ == "__main__":
    unittest.main()
