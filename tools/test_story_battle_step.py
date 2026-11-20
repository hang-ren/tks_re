"""Check explicit single-input recovery from observed battle UI states."""

import copy
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import story_battle_step as step
from test_story_battle_cast import detail, popup, targeting


class StepTests(unittest.TestCase):
    def test_popup_uses_observed_right_click_back(self):
        state = detail()
        popup(state)
        state["battle"]["popup"].update({"back": [436, 171], "back_button": 2})
        chosen = step.choose(state["battle"], "back", [])
        self.assertEqual(chosen["point"], [436, 171])
        self.assertEqual(chosen["button"], 2)

    def test_skill_uses_id_despite_spaced_text(self):
        state = detail()
        popup(state)
        state["battle"]["popup"]["entries"][0]["text"] = "unrelated spaced text"
        self.assertEqual(step.choose(state["battle"], "skill", ["33"])["point"], [300, 110])

    def test_wrong_popup_and_disabled_entry_stop(self):
        state = detail()
        popup(state)
        self.assertEqual(step.choose(state["battle"], "item", ["33"])["reason"],
                         "matching_popup_required")
        state["battle"]["popup"]["entries"][0]["disabled"] = True
        self.assertEqual(step.choose(state["battle"], "skill", ["33"])["reason"],
                         "entry_unavailable")

    def test_target_uses_unique_slot(self):
        state = detail()
        targeting(state)
        chosen = step.choose(state["battle"], "target", ["5"])
        self.assertEqual(chosen["point"], [220, 220])
        self.assertEqual(chosen["target"]["warpc_id"], 53)
        state["battle"]["units"][1]["alive"] = False
        self.assertEqual(step.choose(state["battle"], "target", ["5"])["reason"],
                         "target_unavailable")

    def test_target_outside_actual_range_stops(self):
        state = detail()
        targeting(state)
        state["battle"]["targets"] = []
        self.assertEqual(step.choose(state["battle"], "target", ["6"])["reason"],
                         "target_out_of_range_or_occluded")

    def test_move_uses_observed_grid_and_avoids_gui(self):
        state = detail()["battle"]
        state.update(state="select_move", reachable=[
            {"cell": [7, 8], "input_position": [300.5, 350.25]}])
        self.assertEqual(step.choose(state, "move", ["7", "8"])["point"],
                         [300.5, 350.25])
        self.assertEqual(step.choose(state, "move", ["300", "350"])["reason"],
                         "movement_not_reachable_or_occluded")
        state["reachable"][0]["input_position"] = [502, 200]
        self.assertEqual(step.choose(state, "move", ["7", "8"])["reason"],
                         "movement_not_reachable_or_occluded")

    def test_command_normalizes_spaces(self):
        state = detail()["battle"]
        self.assertEqual(step.choose(state, "command", ["\u7570\u672f"])["point"],
                         [502, 200])
        self.assertEqual(step.choose(state, "command", ["unknown"])["reason"],
                         "command_unavailable")

    def test_back_is_explicit_and_state_limited(self):
        state = detail()["battle"]
        self.assertEqual(step.choose(state, "back", [])["reason"], "nothing_to_cancel")
        state["state"] = "select_target"
        self.assertEqual(step.choose(state, "back", [])["button"], 2)
        state["popup"] = {"visible": True, "back": [300, 250]}
        self.assertEqual(step.choose(state, "back", [])["point"], [300, 250])

    def test_run_sends_one_guarded_input_and_never_replays(self):
        state = detail()
        popup(state)
        calls = []

        def act(_root, command):
            calls.append(command)
            return {"ok": True, "state": copy.deepcopy(state)}

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(step.story_play, "act", side_effect=act):
                first = step.run(Path(directory), 216, 18, "skill", ["33"])
                second = step.run(Path(directory), 216, 18, "skill", ["33"])
        self.assertEqual(first["reason"], "input_submitted")
        self.assertEqual(second["reason"], "input_already_attempted")
        clicks = [call for call in calls if call["op"] == "click"]
        self.assertEqual(len(clicks), 1)
        self.assertEqual(clicks[0]["battle_token"], "popup")

    def test_wrong_actor_or_ai_sends_no_input(self):
        for active in ({"warpc_id": 13, "ally": True},
                       {"warpc_id": 18, "ally": True, "ai_controlled": True}):
            state = detail()
            state["battle"]["active"] = active
            with tempfile.TemporaryDirectory() as directory:
                with patch.object(step.story_play, "act",
                                  return_value={"ok": True, "state": state}) as act:
                    result = step.run(Path(directory), 216, 18, "command", ["attack"])
            self.assertEqual(result["reason"], "actor_not_available")
            self.assertEqual(act.call_count, 1)

    def test_lost_receipt_keeps_attempt_and_prevents_replay(self):
        state = detail()
        popup(state)

        def act(_root, command):
            if command["op"] == "click":
                raise RuntimeError("No receipt")
            return {"ok": True, "state": state}

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(step.story_play, "act", side_effect=act):
                first = step.run(Path(directory), 216, 18, "skill", ["33"])
                second = step.run(Path(directory), 216, 18, "skill", ["33"])
        self.assertEqual(first["reason"], "input_rejected_or_receipt_missing")
        self.assertEqual(second["reason"], "input_already_attempted")


if __name__ == "__main__":
    unittest.main()
