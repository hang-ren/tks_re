"""Verify GUI battle policy decisions and ambiguous-input protection."""

import copy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import story_battle_play as player


def battle():
    return {
        "visible": True, "id": 9, "generation": 1, "turn_serial": 3, "round": 1,
        "auto": False, "state": "select_move", "input_token": "input-1",
        "active": {"id": 16, "warpc_id": 16, "ally": True, "cell": [4, 4]},
        "units": [{"id": 16, "ally": True, "alive": True, "hp": 45, "cell": [4, 4]},
                  {"id": 100, "ally": False, "alive": True, "hp": 70, "cell": [6, 4]}],
        "commands": [{"text": "防 御", "disabled": False, "input_position": [502, 220],
                      "rect": [[440, 207], [124, 26]]},
                     {"text": "攻 击", "disabled": False, "input_position": [502, 180],
                      "rect": [[440, 167], [124, 26]]}],
        "reachable": [{"cell": [3, 4], "input_position": [220, 240]},
                      {"cell": [5, 4], "input_position": [260, 240]}],
        "popup": {"visible": False},
    }


class BattleGuiTests(unittest.TestCase):
    def test_friendly_npc_is_not_attacked_or_given_player_orders(self):
        observation = battle()
        observation.update(state="select_target", targets=[
            {"cell": [5, 4], "input_position": [260, 240]},
            {"cell": [6, 4], "input_position": [280, 240]}])
        observation["units"].append({
            "id": 18, "warpc_id": 53, "ally": True, "ai_controlled": True,
            "alive": True, "hp": 1, "max_hp": 240, "cell": [5, 4]})
        action = player.choose_action(observation, set(), True)
        self.assertEqual((action["kind"], action["target"]), ("target", 100))
        observation["active"] = {
            "id": 18, "warpc_id": 53, "ally": True, "ai_controlled": True,
            "cell": [5, 4]}
        self.assertEqual(player.choose_action(observation, set(), True)["reason"], "waiting")
        self.assertIsNone(player.choose_recovery(
            observation, {"104": 3}, 70, 0, set(), {}, hp_item=104))

    def recovery_battle(self):
        observation = battle()
        observation["active"].update(id=16, warpc_id=16)
        observation["units"][0].update(max_hp=100, hp=20, mp=5, max_mp=100,
                                        input_position=[240, 240])
        observation["commands"].append({
            "text": "物 品", "disabled": False, "input_position": [502, 250],
            "rect": [[440, 237], [124, 26]]})
        return observation

    def test_recovery_owns_popup_and_legal_target_before_consumption(self):
        observation = self.recovery_battle()
        action = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), {})
        self.assertEqual((action["kind"], action["item_id"], action["target"]),
                         ("item_menu", 102, 16))
        observation["popup"] = {"visible": True, "kind": "item", "entries": [
            {"entry_id": 105, "disabled": False, "input_position": [308, 123]},
            {"entry_id": 102, "disabled": False, "input_position": [308, 104]}]}
        action = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), action)
        self.assertEqual((action["kind"], action["point"]), ("item_pick", [308, 104]))
        observation["popup"]["visible"] = False
        observation.update(state="select_target", pending_item=102,
                           targets=[{"cell": [4, 4], "input_position": [240, 240]}])
        action = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), action)
        self.assertEqual((action["kind"], action["point"]), ("item_target", [240, 240]))

    def test_recovery_does_not_accept_changed_item_or_illegal_target(self):
        observation = self.recovery_battle()
        observation.update(state="select_target", pending_item=105,
                           targets=[{"cell": [4, 4], "input_position": [240, 240]}])
        last = {"kind": "item_pick", "item_id": 102, "target": 16}
        self.assertEqual(player.choose_recovery(observation, {"102": 3}, 60, 0, set(), last)["reason"],
                         "recovery_target_context_changed")
        observation["pending_item"] = 102
        observation["targets"] = []
        self.assertEqual(player.choose_recovery(observation, {"102": 3}, 60, 0, set(), last)["reason"],
                         "recovery_target_not_visible")

    def test_recovery_tracks_friendly_npc_with_duplicate_source_id(self):
        observation = self.recovery_battle()
        observation["units"][0].update(id=18, warpc_id=18, battle_slot=4, hp=100)
        observation["active"].update(id=18, warpc_id=18, battle_slot=4)
        npc = {"id": 18, "warpc_id": 53, "battle_slot": 5, "ally": True,
               "ai_controlled": True, "alive": True, "hp": 24, "max_hp": 240,
               "cell": [5, 4], "input_position": [260, 240]}
        observation["units"].append(npc)
        action = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), {})
        self.assertEqual(action["target_identity"], {"id": 18, "warpc_id": 53, "battle_slot": 5})
        self.assertIsNone(player.choose_recovery(
            observation, {"102": 3}, 60, 0, set(), {}, self_only=True))
        observation.update(state="select_target", pending_item=102,
                           targets=[{"cell": [4, 4], "input_position": [240, 240]},
                                    {"cell": [5, 4], "input_position": [260, 240]}])
        action["kind"] = "item_pick"
        result = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), action)
        self.assertEqual(result["point"], [260, 240])
        npc["cell"] = [6, 4]
        observation["targets"].append({"cell": [6, 4], "input_position": [280, 240]})
        self.assertEqual(player.choose_recovery(
            observation, {"102": 3}, 60, 0, set(), action)["point"], [280, 240])
        npc["alive"] = False
        self.assertEqual(player.choose_recovery(
            observation, {"102": 3}, 60, 0, set(), action)["reason"], "recovery_target_not_visible")

    def test_legacy_recovery_context_rejects_ambiguous_source_id(self):
        observation = self.recovery_battle()
        observation["units"].append({**observation["units"][0], "battle_slot": 5})
        last = {"kind": "item_pick", "item_id": 102, "target": 16}
        self.assertEqual(player.choose_recovery(
            observation, {"102": 3}, 60, 0, set(), last)["reason"], "recovery_target_not_visible")

    def test_recovery_cancels_movement_before_opening_the_item_command(self):
        observation = self.recovery_battle()
        observation["commands"] = observation["commands"][:2]
        action = player.choose_recovery(observation, {"102": 3}, 60, 0, set(), {})
        self.assertEqual(action["kind"], "prepare_item")
        self.assertEqual((action["button"], action["point"]), (2, [320, 240]))

    def test_original_command_labels_and_bow_range(self):
        observation = battle()
        observation.update(state="menu", reachable=[])
        observation["active"]["attack_range"] = 6
        observation["commands"] = [
            {"text": text, "disabled": False, "input_position": [502, 145 + 28 * index]}
            for index, text in enumerate(("移 動", "攻 擊", "使用物品", "防 禦", "脱離戰場", "休 息"))]
        self.assertEqual(player.choose_action(observation, set(), False)["kind"], "attack")
        self.assertEqual(player.button(observation, "物品"), [502, 201])
        self.assertEqual(player.button(observation, "撤退"), [502, 257])
        self.assertEqual(player.button(observation, "待机"), [502, 285])

    def test_movement_command_and_cancel_return_do_not_loop(self):
        observation = battle()
        observation["state"] = "menu"
        observation["commands"].append({
            "text": "移 動", "disabled": False, "input_position": [502, 145]})
        self.assertEqual(player.choose_action(observation, set(), False)["kind"], "move_menu")
        self.assertEqual(player.choose_action(
            observation, set(), False, {"kind": "cancel_move"})["kind"], "defend")
        observation.update(state="select_move", reachable=[], commands=[])
        action = player.choose_action(observation, set(), False)
        self.assertEqual((action["kind"], action["button"]), ("cancel_move", 2))

    def test_recovery_never_guesses_popup_ids_or_clicks_missing_inventory(self):
        observation = self.recovery_battle()
        self.assertEqual(player.choose_recovery(observation, {}, 60, 0, set(), {})["reason"],
                         "recovery_item_unavailable")
        observation["popup"] = {"visible": True, "kind": "item", "entries": [
            {"text": "recovery", "disabled": False, "input_position": [308, 104]}]}
        last = {"kind": "item_menu", "item_id": 102, "target": 16}
        self.assertEqual(player.choose_recovery(observation, {"102": 1}, 60, 0, set(), last)["reason"],
                         "recovery_item_not_visible")
        self.assertIsNone(player.choose_recovery(observation, {"102": 1}, 60, 0, set(), {}))

    def test_mp_recovery_only_applies_to_requested_living_actors(self):
        observation = self.recovery_battle()
        observation["units"][0]["hp"] = 100
        self.assertIsNone(player.choose_recovery(observation, {"105": 3}, 60, 40, {0}, {}))
        action = player.choose_recovery(observation, {"105": 3}, 60, 40, {16}, {})
        self.assertEqual((action["kind"], action["item_id"], action["target"]),
                         ("item_menu", 105, 16))
        observation["units"][0]["alive"] = False
        self.assertIsNone(player.choose_recovery(observation, {"105": 3}, 60, 40, {16}, {}))

    def test_explicit_larger_recovery_items_keep_their_actual_ids(self):
        observation = self.recovery_battle()
        action = player.choose_recovery(observation, {"104": 3}, 60, 40, {16}, {},
                                        hp_item=104, mp_item=106)
        self.assertEqual(action["item_id"], 104)
        observation["units"][0]["hp"] = 100
        action = player.choose_recovery(observation, {"106": 3}, 60, 40, {16}, {},
                                        hp_item=104, mp_item=106)
        self.assertEqual(action["item_id"], 106)

    def test_self_recovery_ignores_a_more_injured_distant_ally(self):
        observation = self.recovery_battle()
        observation["units"].append({
            "id": 13, "warpc_id": 13, "ally": True, "alive": True,
            "hp": 1, "max_hp": 200, "mp": 0, "max_mp": 100, "cell": [20, 20]})
        action = player.choose_recovery(observation, {"104": 3}, 70, 80, {13, 16}, {},
                                        hp_item=104, self_only=True)
        self.assertEqual((action["item_id"], action["target"]), (104, 16))
        observation["units"][0]["hp"] = 100
        action = player.choose_recovery(observation, {"105": 3}, 70, 80, {13, 16}, {},
                                        self_only=True)
        self.assertEqual((action["item_id"], action["target"]), (105, 16))
        observation["units"][0]["mp"] = 100
        self.assertIsNone(player.choose_recovery(
            observation, {"104": 3}, 70, 80, {13, 16}, {}, self_only=True))

    def test_recovery_scrolls_toward_the_observed_hidden_row(self):
        observation = self.recovery_battle()
        observation["popup"] = {
            "visible": True, "kind": "item", "scroll_rect": [[178, 96], [280, 210]],
            "entries": [{"entry_id": 104, "disabled": False,
                         "rect": [[178, 360], [260, 20]], "input_position": []}]}
        last = {"kind": "item_menu", "item_id": 104, "target": 16}
        action = player.choose_recovery(observation, {"104": 3}, 70, 0, set(), last)
        self.assertEqual((action["kind"], action["button"], action["point"]),
                         ("item_scroll", 5, [318, 201]))
        observation["popup"]["entries"][0]["rect"][0][1] = 50
        action = player.choose_recovery(observation, {"104": 3}, 70, 0, set(), action)
        self.assertEqual(action["button"], 4)
        observation["popup"]["entries"][0]["input_position"] = [308, 123]
        action = player.choose_recovery(observation, {"104": 3}, 70, 0, set(), action)
        self.assertEqual((action["kind"], action["point"]), ("item_pick", [308, 123]))

    def test_hidden_recovery_row_without_scroll_geometry_is_refused(self):
        observation = self.recovery_battle()
        observation["popup"] = {
            "visible": True, "kind": "item", "entries": [
                {"entry_id": 104, "disabled": False, "input_position": []}]}
        action = player.choose_recovery(observation, {"104": 3}, 70, 0, set(),
                                        {"kind": "item_menu", "item_id": 104, "target": 16})
        self.assertEqual(action["reason"], "recovery_item_not_visible")

    def test_scroll_execution_keeps_the_battle_guard_and_receipt(self):
        observation = self.recovery_battle()
        observation["popup"] = {
            "visible": True, "kind": "item", "scroll_rect": [[178, 96], [280, 210]],
            "entries": [{"entry_id": 104, "disabled": False,
                         "rect": [[178, 360], [260, 20]], "input_position": []}]}
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            directory = root / "battle_tactics"
            directory.mkdir()
            (directory / "test-1-9.json").write_text(json.dumps({
                "protected": [16], "actions": [{
                    "turn": 3, "kind": "item_menu", "item_id": 104, "target": 16,
                    "token": "previous", "receipt": {"ok": True}}]}))
            state = {"session_id": "test", "choice": {"active": False},
                     "minigame": False, "ending": False, "items": {"104": 3},
                     "battle": observation}
            with patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act",
                                 side_effect=lambda _, command: {"state": state}
                                 if command["op"] == "inspect" else {"ok": True}) as act:
                result = player.run(root, 9, {16}, 0, hp_item=104, self_recovery=True)
                self.assertEqual(result["clicks"], 1)
                self.assertEqual(act.call_args_list[-1].args[1],
                                 {"op": "click", "x": 318, "y": 201, "button": 5,
                                  "battle_token": "input-1"})

    def projected_battle(self):
        observation = battle()
        observation["state"] = "select_target"
        observation["targets"] = [{"cell": [11, 12], "input_position": [531.38, 157.85]}]
        observation["units"] = [
            {"id": 0, "ally": True, "alive": True, "hp": 178, "cell": [10, 13],
             "input_position": [437.55, 157.85]},
            {"id": 92, "ally": False, "alive": True, "hp": 277, "cell": [11, 12],
             "input_position": [531.38, 157.85]},
            {"id": 16, "ally": True, "alive": True, "hp": 82, "cell": [11, 17],
             "input_position": [296.82, 275.13]},
        ]
        observation["reachable"] = []
        observation["commands"] = [
            {"text": caption, "disabled": False, "input_position": [502, 145 + 28 * index],
             "rect": [[440, 132 + 28 * index], [124, 26]]}
            for index, caption in enumerate(("攻 击", "待 机", "防 御", "撤 退"))]
        return observation

    def test_covered_target_uses_uncovered_point_in_same_cell(self):
        observation = self.projected_battle()
        action = player.choose_action(observation, set(), True)
        self.assertEqual(action["kind"], "target")
        self.assertEqual(action["target"], 92)
        self.assertTrue(player.board_clickable(observation, action["point"]))
        dx = action["point"][0] - 531.38
        dy = action["point"][1] - 157.85
        self.assertLess(abs((dx / 46.915 + dy / 23.456) / 2), 0.5)
        self.assertLess(abs((dy / 23.456 - dx / 46.915) / 2), 0.5)

    def test_covered_move_uses_same_projection_without_changing_cell(self):
        observation = self.projected_battle()
        observation["state"] = "select_move"
        observation["active"]["cell"] = [11, 17]
        observation["reachable"] = observation["targets"]
        observation["units"][1]["cell"] = [11, 11]
        observation["units"][1]["input_position"] = [578.29, 134.39]
        action = player.choose_action(observation, set(), False)
        self.assertEqual(action["kind"], "advance")
        self.assertEqual(action["cell"], [11, 12])
        self.assertTrue(player.board_clickable(observation, action["point"]))

    def narrow_gap_battle(self):
        """OBS-010：目标格中心被按钮遮住，仅在两枚按钮间留下 2 像素横缝。"""
        observation = battle()
        observation["state"] = "select_target"
        column = [29.57, 14.785]
        row = [-29.57, 14.785]
        center = [482.85, 232.67]
        observation["targets"] = [{"cell": [11, 12], "input_position": center}]
        observation["units"] = [
            {"id": 0, "ally": True, "alive": True, "hp": 100, "cell": [10, 12],
             "input_position": [round(center[0] - column[0], 2),
                                round(center[1] - column[1], 2)]},
            {"id": 92, "ally": False, "alive": True, "hp": 277, "cell": [11, 12],
             "input_position": center},
            {"id": 16, "ally": True, "alive": True, "hp": 82, "cell": [11, 11],
             "input_position": [round(center[0] - row[0], 2),
                                round(center[1] - row[1], 2)]},
        ]
        observation["reachable"] = []
        observation["commands"] = [
            {"text": "物 品", "disabled": False, "input_position": [502, 227],
             "rect": [[440, 213], [124, 29]]},
            {"text": "防 御", "disabled": False, "input_position": [502, 257],
             "rect": [[440, 244], [124, 28]]},
        ]
        return observation

    def test_narrow_gap_between_buttons_is_found_in_the_same_cell(self):
        observation = self.narrow_gap_battle()
        point = player.board_point(observation, observation["targets"][0])
        self.assertIsNotNone(point)
        self.assertTrue(player.board_clickable(observation, point))
        self.assertGreaterEqual(point[1], 242)
        self.assertLess(point[1], 244)
        dx = point[0] - 482.85
        dy = point[1] - 232.67
        u = (dx / 29.57 + dy / 14.785) / 2
        v = (dy / 14.785 - dx / 29.57) / 2
        self.assertLess(abs(u), 0.5)
        self.assertLess(abs(v), 0.5)

    def test_narrow_gap_cell_is_refused_when_the_gap_is_closed(self):
        observation = self.narrow_gap_battle()
        observation["commands"].append({
            "text": "待 机", "disabled": False, "input_position": [502, 243],
            "rect": [[440, 242], [124, 2]]})
        self.assertIsNone(player.board_point(observation, observation["targets"][0]))

    def test_invalid_projection_uses_only_the_observed_center(self):
        observation = self.narrow_gap_battle()
        observation["units"] = observation["units"][:1]
        center = list(observation["targets"][0]["input_position"])
        observation["commands"] = []
        self.assertEqual(player.board_point(observation, observation["targets"][0]), center)
        observation["commands"] = [{
            "text": "物 品", "disabled": False, "input_position": center,
            "rect": [[440, 213], [124, 29]]}]
        self.assertIsNone(player.board_point(observation, observation["targets"][0]))

    def test_fully_covered_cell_and_inconsistent_projection_are_refused(self):
        observation = self.projected_battle()
        observation["commands"][0]["rect"] = [[0, 0], [640, 480]]
        self.assertEqual(player.choose_action(observation, set(), True)["reason"],
                         "no_visible_attack_target")
        observation = self.projected_battle()
        observation["units"].append({
            "cell": [1, 1], "input_position": [1, 1]})
        self.assertIsNone(player.board_point(observation, observation["targets"][0]))

    def test_protected_actor_retreats_instead_of_approaching(self):
        action = player.choose_action(battle(), {16}, False)
        self.assertEqual(action["kind"], "retreat_move")
        self.assertEqual(action["cell"], [3, 4])

    def test_protected_actor_defends_after_moving(self):
        observation = battle()
        observation["state"] = "menu"
        self.assertEqual(player.choose_action(observation, {16}, False)["kind"], "defend")

    def test_fighter_approaches_and_attacks_only_when_adjacent(self):
        observation = battle()
        self.assertEqual(player.choose_action(observation, set(), False)["cell"], [5, 4])
        observation["active"]["cell"] = [5, 4]
        self.assertEqual(player.choose_action(observation, set(), False)["kind"], "attack")

    def test_unowned_target_selection_requires_manual_input(self):
        observation = battle()
        observation["state"] = "select_target"
        observation["targets"] = [{"cell": [6, 4], "input_position": [310, 200]}]
        self.assertEqual(player.choose_action(observation, set(), False)["reason"],
                         "target_selection_requires_input")
        self.assertEqual(player.choose_action(observation, set(), True)["target"], 100)

    def test_offscreen_or_unavailable_target_is_never_clicked(self):
        observation = battle()
        observation["state"] = "select_target"
        observation["targets"] = [{"cell": [6, 4], "input_position": [700, 200]}]
        self.assertEqual(player.choose_action(observation, set(), True)["reason"],
                         "no_visible_attack_target")

    def test_move_behind_escape_button_is_never_clicked(self):
        observation = battle()
        observation["commands"].append({
            "text": "撤 退", "disabled": False, "input_position": [502, 229],
            "rect": [[440, 216], [124, 26]],
        })
        observation["reachable"][1]["input_position"] = [499, 238]
        action = player.choose_action(observation, set(), False)
        self.assertEqual(action["kind"], "defend")

    def test_protected_actor_avoids_disabled_button_hitbox(self):
        observation = battle()
        observation["commands"].append({
            "text": "撤 退", "disabled": True, "input_position": [220, 240],
            "rect": [[200, 220], [40, 40]],
        })
        action = player.choose_action(observation, {16}, False)
        self.assertEqual(action["kind"], "defend")

    def test_attack_target_behind_button_requires_manual_input(self):
        observation = battle()
        observation["state"] = "select_target"
        observation["targets"] = [{"cell": [6, 4], "input_position": [310, 200]}]
        observation["commands"].append({
            "text": "撤 退", "disabled": False, "input_position": [310, 200],
            "rect": [[300, 190], [40, 30]],
        })
        self.assertEqual(player.choose_action(observation, set(), True)["reason"],
                         "no_visible_attack_target")

    def test_unobserved_button_geometry_blocks_board_clicks(self):
        observation = battle()
        observation["commands"][0].pop("rect")
        self.assertEqual(player.choose_action(observation, set(), False)["kind"], "defend")

    def test_gui_execution_uses_token_and_does_not_repeat_same_context(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            state = {"session_id": "test", "choice": {"active": False},
                     "minigame": False, "ending": False, "battle": battle()}
            with patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act",
                                 side_effect=lambda _, command: {"state": state}
                                 if command["op"] == "inspect" else {"ok": True}) as act:
                self.assertEqual(player.run(root, 9, {16}, 0)["clicks"], 1)
                click = act.call_args_list[-1].args[1]
                self.assertEqual(click, {"op": "click", "x": 220, "y": 240,
                                         "battle_token": "input-1"})
                self.assertEqual(player.run(root, 9, {16}, 0)["clicks"], 0)

    def test_mismatched_battle_and_auto_never_receive_clicks(self):
        for change in ({"id": 10}, {"auto": True}):
            state = {"session_id": "test", "choice": {"active": False},
                     "minigame": False, "ending": False, "battle": battle()}
            state["battle"].update(change)
            with tempfile.TemporaryDirectory() as folder, \
                    patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act", return_value={"state": state}) as act:
                self.assertEqual(player.run(Path(folder), 9, {16}, 0)["clicks"], 0)
                self.assertEqual([call.args[1]["op"] for call in act.call_args_list], ["inspect"])

    def test_lost_receipt_prevents_retry(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            state = {"session_id": "test", "choice": {"active": False},
                     "minigame": False, "ending": False, "battle": battle()}
            def lost_receipt(_, command):
                if command["op"] == "inspect":
                    return {"state": copy.deepcopy(state)}
                raise RuntimeError("missing receipt")
            with patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act", side_effect=lost_receipt):
                with self.assertRaisesRegex(RuntimeError, "missing receipt"):
                    player.run(root, 9, {16}, 0)
            with patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act", return_value={"state": state}) as act:
                result = player.run(root, 9, {16}, 0)
                self.assertEqual(result["reason"], "ambiguous_input_receipt")
                self.assertEqual(len(act.call_args_list), 1)
            record = json.loads(next((root / "battle_tactics").glob("*.json")).read_text())
            self.assertNotIn("receipt", record["actions"][0])

    def test_manual_actor_and_low_health_handoff_send_no_clicks(self):
        for manual, threshold, expected in [
            ({16}, 0, "actor_requires_input"),
            (set(), 50, "healing_requires_input"),
        ]:
            observation = battle()
            observation["units"][0].update(hp=20, max_hp=45)
            state = {"session_id": "test", "choice": {"active": False},
                     "minigame": False, "ending": False, "battle": observation}
            with tempfile.TemporaryDirectory() as folder, \
                    patch.object(player.story_play, "read_state", return_value=state), \
                    patch.object(player.story_play, "act", return_value={"state": state}) as act:
                result = player.run(Path(folder), 9, set(), 0, manual, threshold)
                self.assertEqual(result["reason"], expected)
                self.assertEqual(result["clicks"], 0)
                self.assertEqual([call.args[1]["op"] for call in act.call_args_list], ["inspect"])

    def test_health_handoff_ignores_dead_allies_and_enemy_turns(self):
        observation = battle()
        observation["units"][0].update(hp=0, max_hp=45, alive=False)
        self.assertIsNone(player.intervention(observation, set(), 50))
        observation["units"][0].update(hp=20, alive=True)
        observation["active"]["ally"] = False
        self.assertIsNone(player.intervention(observation, {16}, 50))

    def test_owned_target_selection_finishes_before_health_handoff(self):
        observation = battle()
        observation["state"] = "select_target"
        observation["units"][0].update(hp=20, max_hp=45)
        self.assertIsNone(player.intervention(observation, {16}, 50))
        observation["state"] = "menu"
        self.assertEqual(player.intervention(observation, {16}, 50)["injured"],
                         [{"id": 16, "hp": 20, "max_hp": 45}])


if __name__ == "__main__":
    unittest.main()
