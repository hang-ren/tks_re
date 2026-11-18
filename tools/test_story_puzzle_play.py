import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import story_puzzle_play as runner
from story_puzzle_plan import INITIAL


def live_state():
    return {"session_id": "fixture-session", "scene": 34, "viewport": [640, 480],
            "choice": {"active": False}, "battle": {"visible": False},
            "ending": False, "minigame": True}


class PuzzleClickGuardTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.run = Path(self.temporary.name)
        self.record = self.run / "puzzle_clicks" / "fixture.json"

    def call(self, verified=True):
        return runner.play(self.run, "fixture", 34, 0.1, verified, INITIAL)

    def test_context_guards(self):
        changes = [
            ("session_id", "other", "session_changed"),
            ("scene", 35, "scene_changed"),
            ("viewport", [1280, 960], "viewport_changed"),
            ("choice", {"active": True}, "story_requires_input"),
            ("battle", {"visible": True}, "story_requires_input"),
            ("ending", True, "story_requires_input"),
            ("minigame", False, "puzzle_not_visible"),
        ]
        for key, value, reason in changes:
            with self.subTest(key=key):
                state = {**live_state(), key: value}
                self.assertEqual(runner.guard(state, "fixture-session", 34), reason)

    @patch.object(runner, "act")
    @patch.object(runner, "read_state", side_effect=lambda _: live_state())
    def test_unverified_board_sends_no_input(self, _read, send):
        with self.assertRaises(ValueError):
            self.call(verified=False)
        send.assert_not_called()
        self.assertFalse(self.record.exists())

    @patch.object(runner, "act")
    @patch.object(runner, "read_state", side_effect=lambda _: live_state())
    def test_chunk_continues_without_repeating_a_move(self, _read, send):
        with patch.object(runner.time, "monotonic", side_effect=[0, 0, 1]):
            first = self.call()
        self.assertEqual(first["moves_done"], 1)
        first_clicks = [entry.args[1] for entry in send.call_args_list]
        send.reset_mock()
        with patch.object(runner.time, "monotonic", side_effect=[0, 0, 1]):
            second = self.call(verified=False)
        self.assertEqual(second["moves_done"], 2)
        self.assertEqual(send.call_count, 2)
        self.assertNotEqual(first_clicks, [entry.args[1] for entry in send.call_args_list])

    @patch.object(runner, "read_state", side_effect=lambda _: live_state())
    def test_missing_receipt_refuses_retry(self, _read):
        with patch.object(runner, "act", side_effect=RuntimeError("lost receipt")) as send:
            with self.assertRaises(RuntimeError):
                self.call()
            self.assertEqual(send.call_count, 1)
        self.assertEqual(json.loads(self.record.read_text())["phase"], "select_pending")
        with patch.object(runner, "act") as send:
            result = self.call()
            self.assertEqual(result["reason"], "ambiguous_click_do_not_retry")
            send.assert_not_called()

    @patch.object(runner, "act")
    def test_scene_change_between_clicks_stops_input(self, send):
        states = [live_state(), live_state(), live_state(), {**live_state(), "scene": 35}]
        with patch.object(runner, "read_state", side_effect=states):
            result = self.call()
        self.assertEqual(result["reason"], "scene_changed")
        self.assertEqual(send.call_count, 1)
        self.assertEqual(json.loads(self.record.read_text())["phase"], "select_pending")

    @patch.object(runner, "act")
    @patch.object(runner, "read_state", side_effect=lambda _: live_state())
    def test_changed_session_cannot_resume_record(self, _read, send):
        with patch.object(runner.time, "monotonic", side_effect=[0, 0, 1]):
            self.call()
        send.reset_mock()
        with patch.object(runner, "read_state",
                          return_value={**live_state(), "session_id": "other-session"}):
            result = self.call()
        self.assertEqual(result["reason"], "session_changed")
        send.assert_not_called()


if __name__ == "__main__":
    unittest.main()
