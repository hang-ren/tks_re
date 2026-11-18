"""Check one-turn skill input ownership and unique battlefield target identity."""

import copy
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import story_battle_cast as caster


def detail():
    return {
        "session_id": "test-session",
        "battle": {
            "id": 216, "generation": 1, "turn_serial": 5, "state": "menu",
            "visible": True, "auto": False, "result_waiting": False,
            "input_token": "menu",
            "active": {"warpc_id": 18, "ally": True, "ai_controlled": False},
            "commands": [
                {"text": "\u7570 \u8853", "disabled": False, "input_position": [502, 200],
                 "rect": [[440, 188], [124, 26]]}],
            "popup": {"visible": False},
            "units": [
                {"id": 18, "warpc_id": 18, "battle_slot": 4, "battle_faction": 100,
                 "name": "player", "alive": True, "hp": 97, "mp": 76, "cell": [4, 4]},
                {"id": 18, "warpc_id": 53, "battle_slot": 5, "battle_faction": 20,
                 "name": "friendly NPC", "alive": True, "hp": 24, "mp": 50, "cell": [5, 4]},
                {"id": 53, "warpc_id": 88, "battle_slot": 6, "battle_faction": 0,
                 "name": "enemy", "alive": True, "hp": 1192, "mp": 614, "cell": [6, 4]}],
            "pending_item": -1,
        },
    }


def popup(state):
    state["battle"].update(
        input_token="popup",
        popup={"kind": "skill", "visible": True, "entries": [
            {"entry_id": 33, "disabled": False, "input_position": [300, 110]}]})


def targeting(state):
    state["battle"].update(
        input_token="targets", state="select_target", popup={"visible": False},
        targets=[{"cell": [4, 4], "input_position": [200, 200]},
                 {"cell": [5, 4], "input_position": [220, 220]},
                 {"cell": [6, 4], "input_position": [240, 240]}])


class CastTests(unittest.TestCase):
    def test_normalizes_observed_caption(self):
        self.assertEqual(caster.caption(" \u7570 \u8853 "), "\u7570\u672f")
        self.assertEqual(caster.choose(detail()["battle"], "\u7570\u672f", 33, 6, None, None),
                         {"kind": "group", "point": [502, 200]})

    def test_never_opens_a_different_command(self):
        self.assertEqual(caster.choose(
            detail()["battle"], "other", 33, 6, None, None)["reason"], "group_unavailable")

    def test_popup_requires_own_group_click(self):
        state = detail()
        popup(state)
        self.assertEqual(caster.choose(
            state["battle"], "\u7570\u672f", 33, 6, None, None)["reason"], "unexpected_popup")

    def test_missing_or_disabled_skill_stops(self):
        state = detail()
        popup(state)
        self.assertEqual(caster.choose(
            state["battle"], "group", 34, 6, None, "group")["reason"], "skill_unavailable")
        state["battle"]["popup"]["entries"][0]["disabled"] = True
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, None, "group")["reason"], "skill_unavailable")

    def test_target_uses_unique_slot_instead_of_colliding_id(self):
        state = detail()
        targeting(state)
        action = caster.choose(state["battle"], "group", 33, 5, None, "skill")
        self.assertEqual(action["point"], [220, 220])
        self.assertEqual(action["target"]["warpc_id"], 53)

    def test_dead_missing_or_out_of_range_target_stops(self):
        state = detail()
        targeting(state)
        state["battle"]["units"][1]["alive"] = False
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 5, None, "skill")["reason"], "target_unavailable")
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 99, None, "skill")["reason"], "target_unavailable")
        state["battle"]["targets"] = []
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, None, "skill")["reason"],
            "target_out_of_range_or_occluded")

    def test_foreign_item_or_target_selection_is_refused(self):
        state = detail()
        targeting(state)
        for previous in (None, "group", "move"):
            self.assertEqual(caster.choose(
                state["battle"], "group", 33, 6, None, previous)["reason"],
                "unowned_target_selection")
        state["battle"]["pending_item"] = 103
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, None, "skill")["reason"],
            "unowned_target_selection")

    def test_only_explicit_reachable_movement(self):
        state = detail()
        state["battle"].update(
            state="select_move", commands=[],
            reachable=[{"cell": [3, 4], "input_position": [180, 200]}])
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, None, None)["reason"], "move_required")
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, [3, 4], None)["kind"], "move")
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, [9, 9], None)["reason"],
            "movement_not_reachable_or_occluded")

    def test_hidden_skill_scroll_uses_observed_clip(self):
        state = detail()
        popup(state)
        state["battle"]["popup"].update(scroll_rect=[[178, 96], [280, 210]])
        state["battle"]["popup"]["entries"][0].update(
            input_position=[], rect=[[178, 360], [260, 20]])
        action = caster.choose(state["battle"], "group", 33, 6, None, "group")
        self.assertEqual((action["kind"], action["button"], action["point"]),
                         ("scroll", 5, [318, 201]))

    def test_hidden_skill_without_geometry_is_refused(self):
        state = detail()
        popup(state)
        state["battle"]["popup"]["entries"][0]["input_position"] = []
        self.assertEqual(caster.choose(
            state["battle"], "group", 33, 6, None, "group")["reason"], "skill_not_visible")

    def test_full_turn_keeps_guard_and_does_not_repeat_inputs(self):
        state = detail()
        requests = []

        def act(_root, request):
            if request["op"] == "inspect":
                return {"ok": True, "state": copy.deepcopy(state)}
            requests.append(request)
            self.assertEqual(request["battle_token"], state["battle"]["input_token"])
            if len(requests) == 1:
                popup(state)
            elif len(requests) == 2:
                targeting(state)
            else:
                state["battle"]["turn_serial"] += 1
                state["battle"]["units"][0]["mp"] -= 40
                state["battle"]["units"][2]["hp"] -= 75
            return {"ok": True}

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(caster.story_play, "act", side_effect=act):
                result = caster.run(Path(directory), 216, 18, "\u7570\u672f", 33, 6)
        self.assertEqual(result["reason"], "turn_advanced")
        self.assertEqual(len(requests), 3)
        self.assertEqual(requests[-1]["x"], 240)
        self.assertEqual(result["actor_after"]["mp"], 36)
        self.assertEqual(result["target_after"]["hp"], 1117)

    def test_wrong_battle_or_npc_actor_sends_no_click(self):
        for changes in (
                {"id": 215},
                {"active": {"warpc_id": 18, "ally": True, "ai_controlled": True}},
                {"auto": True}):
            state = detail()
            state["battle"].update(changes)
            with tempfile.TemporaryDirectory() as directory:
                with patch.object(caster.story_play, "act",
                                  return_value={"ok": True, "state": state}) as act:
                    result = caster.run(Path(directory), 216, 18, "group", 33, 6)
            self.assertIn(result["reason"],
                          ("battle_id_mismatch_or_not_visible", "actor_not_available"))
            self.assertEqual(act.call_count, 1)

    def test_existing_attempt_is_not_replayed_even_without_receipt(self):
        state = detail()
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            folder = root / "battle_casts"
            folder.mkdir()
            caster.story_play.atomic_json(folder / "test-session-1-216-5.json",
                                          {"actions": [{"kind": "group"}]})
            with patch.object(caster.story_play, "act",
                              return_value={"ok": True, "state": state}) as act:
                result = caster.run(root, 216, 18, "group", 33, 6)
            self.assertEqual(result["reason"], "cast_already_attempted")
            self.assertEqual(act.call_count, 1)

    def test_session_change_stops_after_first_input(self):
        state = detail()
        snapshots = [copy.deepcopy(state)]
        popup(state)
        state["session_id"] = "other-session"
        snapshots.append(state)
        calls = []

        def act(_root, request):
            calls.append(request)
            return ({"ok": True, "state": snapshots.pop(0)}
                    if request["op"] == "inspect" else {"ok": True})

        with tempfile.TemporaryDirectory() as directory:
            with patch.object(caster.story_play, "act", side_effect=act):
                result = caster.run(Path(directory), 216, 18, "\u7570\u672f", 33, 6)
        self.assertEqual(result["reason"], "battle_context_changed")
        self.assertEqual(sum(call["op"] == "click" for call in calls), 1)


if __name__ == "__main__":
    unittest.main()
