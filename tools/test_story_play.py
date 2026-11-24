"""Guard automatic travel retreats at the real-input driver boundary."""

import unittest
import copy
import hashlib
import json
from pathlib import Path
import tempfile
from unittest.mock import patch

import story_play


class VerifyLoadTests(unittest.TestCase):
    def test_wrong_gui_slot_is_detected_without_any_gameplay_input(self):
        expected = {"session_id": "old", "scene": 134, "money": 56974,
                    "items": {"105": 75}, "counters": {"12": 70},
                    "party": [{"id": 0, "level": 41, "hp": 442, "mp": 194}]}
        with tempfile.TemporaryDirectory() as folder:
            run = Path(folder)
            checkpoint = run / "checkpoints" / "before_chain"
            checkpoint.mkdir(parents=True)
            save = checkpoint / "slot_2.json"
            story_play.atomic_json(save, {"flags": {"502": 0, "122": 2}})
            native = checkpoint / "sav.2"
            native.write_bytes(b"isolated native fixture")
            story_play.atomic_json(checkpoint / "checkpoint.json", {
                "slot": 2, "state": expected,
                "sha256": {path.name: hashlib.sha256(path.read_bytes()).hexdigest()
                           for path in (save, native)}})
            restored = copy.deepcopy(expected) | {"session_id": "new",
                                                  "flags": {"502": 0, "122": 2}}
            with patch.object(story_play, "act", return_value={"state": restored}) as act:
                self.assertTrue(story_play.verify_load(run, "before_chain")["ok"])
                restored["scene"] = 12
                restored["money"] = 45214
                restored["party"][0]["level"] = 39
                restored["flags"]["122"] = 1
                result = story_play.verify_load(run, "before_chain")
                self.assertFalse(result["ok"])
                self.assertEqual(result["mismatches"], ["scene", "money", "party", "flags.122"])
                self.assertEqual([call.args[1] for call in act.call_args_list],
                                 [{"op": "inspect"}, {"op": "inspect"}])
            self.assertEqual(len(list((run / "load_checks").glob("*.json"))), 2)
            self.assertEqual(json.loads(save.read_text()), {"flags": {"502": 0, "122": 2}})

class TravelRetreatTests(unittest.TestCase):
    def test_story_and_unknown_battles_never_receive_a_retreat_click(self):
        for marker in (False, None):
            with self.subTest(random_encounter=marker):
                state = {
                    "driver": {"failures": 0},
                    "choice": {"active": False}, "minigame": False,
                    "ending": False, "safe_to_save": False,
                    "battle": {
                        "visible": True, "auto": False, "state": "select_move",
                        "active": {"ally": True}, "generation": 1, "turn_serial": 1,
                        "random_encounter": marker,
                        "commands": [{"text": "撤 退", "disabled": False,
                                      "input_position": [502, 229]}],
                    },
                }
                with patch.object(story_play, "read_state", return_value=state), \
                        patch.object(story_play, "act", return_value={"state": state}) as act:
                    result = story_play.wait(Path("/unused"), 0, escape_battles=True)
                self.assertEqual(result["reason"], "story_battle_requires_input")
                self.assertEqual(result["escape_attempts"], 0)
                self.assertEqual([call.args[1]["op"] for call in act.call_args_list],
                                 ["inspect"])

    def test_random_encounter_uses_the_observed_retreat_button(self):
        for caption in ("撤 退", "脱 离", "脱离战场", "脫離戰場"):
            with self.subTest(caption=caption):
                state = {
                    "session_id": "test", "driver": {"failures": 0},
                    "choice": {"active": False}, "minigame": False,
                    "ending": False, "safe_to_save": False,
                    "battle": {
                        "visible": True, "auto": False, "state": "select_move",
                        "active": {"ally": True}, "generation": 1, "turn_serial": 1,
                        "random_encounter": True,
                        "commands": [{"text": caption, "disabled": False,
                                      "input_position": [502, 229]}],
                    },
                }
                with patch.object(story_play, "read_state", return_value=state), \
                        patch.object(story_play, "act", return_value={"state": state}) as act:
                    result = story_play.wait(Path("/unused"), 0, escape_battles=True)
                self.assertEqual(result["escape_attempts"], 1)
                self.assertEqual(act.call_args_list[-1].args[1],
                                 {"op": "click", "x": 502, "y": 229})


class TaskWaypointTests(unittest.TestCase):
    def state(self, **changes):
        return {
            "session_id": "test", "at": 10, "scene": 0, "position": [100, 100],
            "moving": False, "safe_to_save": True,
            "driver": {"finished": True, "failures": 0, "step": ""},
            "choice": {"active": False}, "minigame": False, "ending": False,
            "battle": {"visible": False}, "entities": [], "flags": {}, "items": {},
        } | changes

    def active_record(self, run, steps):
        directory = run / "tasks"
        directory.mkdir()
        story_play.atomic_json(directory / "waypoints.json", {
            "session_id": "test", "steps": steps, "index": 0,
            "active": True, "submitted_at": 9,
        })

    def test_walk_coordinates_and_mixed_operations_rejected_before_input(self):
        invalid = [
            {"scene": 0, "walk": [True, 100]},
            {"scene": 0, "walk": [1.5, 100]},
            {"scene": 0, "walk": [-1, 100]},
            {"scene": 0, "walk": [100]},
            {"scene": 0, "walk": [100, 100], "portal": 3, "to": 1},
            {"scene": 0, "walk": [100, 100], "to": "1"},
        ]
        for step in invalid:
            with self.subTest(step=step), patch.object(story_play, "act") as act:
                with self.assertRaises(RuntimeError):
                    story_play.task_steps(Path("/unused"), "waypoints", [step], 0)
                act.assert_not_called()

    def test_serial_walks_wait_for_exact_arrival_and_final_scene(self):
        state = self.state()
        steps = [{"scene": 0, "walk": [120, 100]},
                 {"scene": 0, "walk": [140, 100], "to": 53}]
        submitted = []

        def perform(_run, command, **_kwargs):
            if command["op"] == "inspect":
                return {"state": state.copy()}
            submitted.append(command)
            state["at"] += 1
            state["position"] = steps[len(submitted) - 1]["walk"]
            state["driver"] = {"finished": True, "failures": 0, "step": ""}
            if len(submitted) == 2:
                state["scene"] = 53
            return {"ok": True, "at": state["at"]}

        with tempfile.TemporaryDirectory() as directory, \
                patch.object(story_play, "read_state", return_value=state), \
                patch.object(story_play, "act", side_effect=perform):
            result = story_play.task_steps(Path(directory), "waypoints", steps, 5)
        self.assertEqual(result["reason"], "complete")
        self.assertEqual(result["completed"], 2)
        self.assertEqual([command["spec"] for command in submitted],
                         ["walk:120,100", "walk:140,100"])
        self.assertTrue(all(command["expected_scene"] == 0 for command in submitted))

    def test_finished_driver_does_not_advance_while_player_still_moving(self):
        steps = [{"scene": 0, "walk": [100, 100]},
                 {"scene": 0, "walk": [140, 100]}]
        state = self.state(position=[90, 100], moving=True, safe_to_save=False)
        with tempfile.TemporaryDirectory() as directory:
            run = Path(directory)
            self.active_record(run, steps)
            with patch.object(story_play, "read_state", return_value=state), \
                    patch.object(story_play, "act") as act:
                result = story_play.task_steps(run, "waypoints", steps, 0)
            self.assertEqual(result["reason"], "still_running")
            self.assertEqual(result["completed"], 0)
            act.assert_not_called()

    def test_nearby_but_wrong_waypoint_stops_before_next_input(self):
        steps = [{"scene": 0, "walk": [100, 100]},
                 {"scene": 0, "walk": [140, 100]}]
        state = self.state(position=[98, 100])
        with tempfile.TemporaryDirectory() as directory:
            run = Path(directory)
            self.active_record(run, steps)
            with patch.object(story_play, "read_state", return_value=state), \
                    patch.object(story_play, "act") as act:
                result = story_play.task_steps(run, "waypoints", steps, 0)
            self.assertEqual(result["reason"], "waypoint_not_reached")
            self.assertEqual(result["completed"], 0)
            act.assert_not_called()

    def test_unexpected_scene_stops_before_next_input(self):
        steps = [{"scene": 0, "walk": [100, 100]}]
        with tempfile.TemporaryDirectory() as directory:
            run = Path(directory)
            self.active_record(run, steps)
            with patch.object(story_play, "read_state", return_value=self.state(scene=208)), \
                    patch.object(story_play, "act") as act:
                result = story_play.task_steps(run, "waypoints", steps, 0)
            self.assertEqual(result["reason"], "destination_not_reached")
            act.assert_not_called()

    def test_battle_interrupt_preserves_active_leg_without_new_input(self):
        steps = [{"scene": 0, "walk": [100, 100]}]
        state = self.state(
            safe_to_save=False,
            battle={"visible": True, "auto": False, "state": "select_move"})
        with tempfile.TemporaryDirectory() as directory:
            run = Path(directory)
            self.active_record(run, steps)
            with patch.object(story_play, "read_state", return_value=state), \
                    patch.object(story_play, "act") as act:
                result = story_play.task_steps(run, "waypoints", steps, 0)
            self.assertEqual(result["reason"], "battle_requires_input")
            self.assertTrue(result["active"])
            self.assertEqual(result["completed"], 0)
            act.assert_not_called()

    def test_resumed_plan_from_another_session_rejected_before_input(self):
        steps = [{"scene": 0, "walk": [100, 100]}]
        with tempfile.TemporaryDirectory() as directory:
            run = Path(directory)
            self.active_record(run, steps)
            with patch.object(story_play, "read_state", return_value=self.state(session_id="new")), \
                    patch.object(story_play, "act") as act:
                with self.assertRaisesRegex(RuntimeError, "another plan or game session"):
                    story_play.task_steps(run, "waypoints", steps, 0)
            act.assert_not_called()

    def test_scripted_interaction_requires_live_eligibility(self):
        for entity_type, enabled, interactive, accepted in [
                (5, True, True, True), (20, True, True, True),
                (5, True, False, False), (20, True, None, False),
                (5, False, True, False), (10, True, True, False),
                (200, True, None, True)]:
            with self.subTest(entity_type=entity_type, enabled=enabled,
                              interactive=interactive):
                entity = {"id": 1299, "type": entity_type, "enabled": enabled}
                if interactive is not None:
                    entity["interactive"] = interactive
                state = self.state(entities=[entity])
                submitted = []

                def perform(_run, command, **_kwargs):
                    if command["op"] == "inspect":
                        return {"state": state.copy()}
                    submitted.append(command)
                    state["at"] += 1
                    return {"ok": True, "at": state["at"]}

                with tempfile.TemporaryDirectory() as directory, \
                        patch.object(story_play, "read_state", return_value=state), \
                        patch.object(story_play, "act", side_effect=perform):
                    result = story_play.task_steps(Path(directory), "interaction", [
                        {"scene": 0, "interact": 1299}], 5)
                self.assertEqual(result["reason"], "complete" if accepted else (
                    "target_disabled" if not enabled else "target_not_interactive"))
                self.assertEqual([command["spec"] for command in submitted],
                                 ["interact:1299@0"] if accepted else [])


class LaunchEnvironmentTests(unittest.TestCase):
    """launch() must forward only the explicitly whitelisted switches."""

    def _launch_environment(self, ambient):
        captured = {}

        class _FakeProcess:
            pid = 4242
            def poll(self):
                return None

        def _fake_popen(arguments, env=None, **kwargs):
            captured["env"] = dict(env or {})
            captured["arguments"] = list(arguments)
            return _FakeProcess()

        with tempfile.TemporaryDirectory() as folder:
            run = Path(folder)
            with patch.dict("os.environ", ambient, clear=False), \
                    patch("story_play.subprocess.Popen", _fake_popen):
                # state.json never appears, so launch() raises on its wait loop.
                with self.assertRaises(RuntimeError):
                    story_play.launch(run, True)
        return captured

    def test_no_encounter_switch_reaches_the_game_process(self):
        captured = self._launch_environment({"SANGUO_NO_ENCOUNTER": "1"})
        self.assertEqual(captured["env"].get("SANGUO_NO_ENCOUNTER"), "1",
                         "the whitelisted switch must be forwarded")

    def test_other_sanguo_switches_stay_filtered(self):
        captured = self._launch_environment({
            "SANGUO_NO_ENCOUNTER": "1",
            "SANGUO_SCENE": "82",
            "SANGUO_BATTLE": "9",
            "SANGUO_FLAGS": "331=10",
        })
        env = captured["env"]
        self.assertNotIn("SANGUO_SCENE", env, "debug scene must not leak into a story run")
        self.assertNotIn("SANGUO_BATTLE", env, "debug battle must not leak into a story run")
        self.assertNotIn("SANGUO_FLAGS", env, "flag injection must not leak into a story run")

    def test_run_paths_are_always_present(self):
        captured = self._launch_environment({"SANGUO_NO_ENCOUNTER": "1"})
        self.assertIn("SANGUO_STORY_RUN", captured["env"])
        self.assertIn("SANGUO_SAVE_ROOT", captured["env"])


if __name__ == "__main__":
    unittest.main()
