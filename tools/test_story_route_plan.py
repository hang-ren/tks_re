import contextlib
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


if __name__ == "__main__":
    unittest.main()
