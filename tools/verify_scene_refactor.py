#!/usr/bin/env python3
"""Run real Godot scene regressions with isolated saves and checked log markers."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"


@dataclass(frozen=True)
class Check:
    name: str
    scene: str
    markers: tuple[str, ...]
    environment: tuple[tuple[str, str], ...] = ()


CHECKS = (
    Check("architecture", "scene_architecture_check", ("SCENE_ARCH PASS",)),
    Check("maps", "map_scenes_check", ("[maps] OK: all map scenes consistent",)),
    Check("map_behavior", "map_behavior_probe", ("MAP_PROBE PASS",), (
        ("SANGUO_MAP_EXPECT", "res://tests/baseline/map_collision_fixed_20261112.txt"),
    )),
    Check("map_occlusion", "map_occlusion_probe", (
        "MAP_DEPTH original maps=206 entities=3089 points=86838", "MAP_OCCLUSION PASS checks=89938",
    )),
    Check("map_entity_render", "map_entity_render_probe", ("MAP_ENTITY_RENDER PASS maps=206 entities=3089",)),
    Check("map_interaction", "map_interaction_probe", ("MAP_INTERACTION PASS pickups=50 samples=1250",)),
    Check("map_pickup_approach", "map_pickup_approach_probe", (
        "MAP_PICKUP_APPROACH PASS rows=", "MAP_CLICK_WALK_KERNEL PASS directions=140 lines=24 ticks=312",
    )),
    Check("map6_p0_reachability", "map6_p0_reachability_probe", ("MAP6_P0_REACHABILITY PASS",)),
    Check("map_portal_landing", "map_portal_landing_probe", ("MAP_PORTAL_LANDING AUDIT complete routes=395",)),
    Check("map_collision", "map_collision_probe", ("MAP_COLLISION PASS checks=13412",)),
    Check("map_gate", "map_gate_probe", ("MAP_GATE PASS checks=",)),
    Check("entity_animation", "entity_animation_probe", ("ENTITY_ANIMATION PASS checks=65",)),
    Check("battle_navigation", "battle_navigation_probe", ("BATTLE_NAV PASS maps=100 cases=404",), (
        ("SANGUO_NAV_EXPECT", "res://tests/baseline/battle_navigation_20261112.txt"),
    )),
    Check("battle_player", "battle_behavior_probe", ("BATTLE_PROBE PASS",), (
        ("SANGUO_PROBE_MODE", "player"),
        ("SANGUO_PROBE_EXPECT", "res://tests/baseline/arch_battle_player_20261112.txt"),
    )),
    Check("battle_ai", "battle_behavior_probe", ("BATTLE_PROBE PASS",), (
        ("SANGUO_PROBE_MODE", "ai"),
        ("SANGUO_PROBE_EXPECT", "res://tests/baseline/arch_battle_ai_20261112.txt"),
    )),
    Check("ui", "ui_scene_probe", ("UI_SCENE_PASS groups=40",)),
    Check("menu", "menu_scene_probe", ("MENU_SCENE_PROBE PASS snapshots=33",)),
    Check("world_battle", "world_battle_scene_probe", ("WORLD_BATTLE_SCENE PASS",)),
    Check("play", "play_harness", ("[harness] done failures=0",)),
    Check("original_logic", "original_logic_probe", ("ORIGINAL_LOGIC PASS",)),
    Check("sequence", "", (
        "Cha block147 dir1 frames=9 offsets=9 fps=16.67 mismatch=0",
        "Cha block147 dir5 frames=9 offsets=9 fps=16.67 mismatch=0",
        "Cha block147 dir7 frames=9 offsets=9 fps=16.67 mismatch=0",
        "Aa block91 dir2 frames=5 offsets=5 fps=16.67 mismatch=0",
        "Ani block60 dir1 frames=10 offsets=10 fps=16.67 mismatch=0",
        "playing=true expect_offset=(-19.0, -105.0)",
    ), (("SANGUO_SCENE", "12"), ("SANGUO_SEQCHECK", "1"), ("SANGUO_EXIT_AT", "3"))),
    Check("data_save", "", (
        "[itemcheck] total=560 with_bonus=242 mismatch=0",
        "[equipverify] equipment=123 mismatches=0",
        "[selfcheck] sav.1 char1 lv=36 hp=304/304 equipment=[301, 403, -1, -1]",
        "[selfcheck] roundtrip ok=true A=true B=true C=true",
        "[selfcheck] diff A count=0", "[selfcheck] diff B count=0", "[selfcheck] diff C count=0",
    ), (
        ("SANGUO_SCENE", "12"), ("SANGUO_SELFCHECK", "1"),
        ("SANGUO_ITEMCHECK", "1"), ("SANGUO_TEXTCHECK", "1"), ("SANGUO_GRANTCHECK", "1"),
    )),
)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=shutil.which("godot") or
                        "/Applications/Godot.app/Contents/MacOS/Godot")
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--only", nargs="+", choices=[check.name for check in CHECKS])
    args = parser.parse_args()
    output = args.output_dir or Path(tempfile.mkdtemp(prefix="sanguo_scene_verify_"))
    output = output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    # Ignore inherited debug switches, so a local shell cannot change a fixture's case.
    environment = {key: value for key, value in os.environ.items() if not key.startswith("SANGUO_")}
    environment["SANGUO_SAVE_ROOT"] = str(output / "editor_saves")
    command = [args.godot, "--headless", "--path", str(GAME)]

    def run(name: str, arguments: list[str], env: dict[str, str], markers: tuple[str, ...]) -> tuple:
        try:
            result = subprocess.run(arguments, env=env, text=True, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, timeout=180)
            log = result.stdout
            return_code = result.returncode
        except subprocess.TimeoutExpired as error:
            log = (error.stdout or b"").decode(errors="replace") if isinstance(error.stdout, bytes) else (error.stdout or "")
            log += "\nERROR: regression timed out\n"
            return_code = 124
        (output / f"{name}.log").write_text(log)
        errors = [line for line in log.splitlines() if any(token in line for token in (
            "SCRIPT ERROR:", "ERROR:", "Parse Error:", "Compile Error:",
        ))]
        missing = [marker for marker in markers if marker not in log]
        warnings = [line for line in log.splitlines() if "WARNING:" in line]
        return name, return_code == 0 and not errors and not missing, errors, missing, warnings

    editor = run("editor", command + ["--editor", "--quit"], environment, ())
    print(f"{'PASS' if editor[1] else 'FAIL'} editor", flush=True)
    if not editor[1]:
        print("\n".join(editor[2] + editor[3]))
        print(f"Logs: {output}")
        return 1

    generator = run("map_generator", ["python3", str(ROOT / "tools/gen_map_scenes.py"), "--check"],
                    environment, ("scenes=206 written=0 stale=0 orphans=0 entity_nodes=3089",))
    print(f"{'PASS' if generator[1] else 'FAIL'} map_generator", flush=True)
    results = [editor, generator]

    def run_check(check: Check) -> tuple:
        env = environment | dict(check.environment)
        env["SANGUO_SAVE_ROOT"] = str(output / (check.name + "_saves"))
        env["SANGUO_ENTITY_RENDER_OUTPUT"] = str(output / "map_entity_render.json")
        env["SANGUO_INTERACTION_OUTPUT"] = str(output / "map_interaction.json")
        env["SANGUO_PICKUP_APPROACH_OUTPUT"] = str(output / "map_pickup_approach.json")
        env["SANGUO_NAV_OUTPUT"] = str(output / "battle_navigation.txt")
        env["SANGUO_MAP_OUTPUT"] = str(output / "map_signature.txt")
        env["SANGUO_OCCLUSION_OUTPUT"] = str(output / "map_occlusion.json")
        env["SANGUO_PORTAL_LANDING_OUTPUT"] = str(output / "map_portal_landing.json")
        env["SANGUO_PROBE_OUTPUT"] = str(output / (check.name + ".txt"))
        env["SANGUO_UI_OUTPUT"] = str(output / "ui_digest.json")
        env["SANGUO_MENU_PROBE_OUTPUT"] = str(output / "menu_snapshots.json")
        env["SANGUO_WORLD_OUTPUT"] = str(output / "world_attributes.json")
        env["SANGUO_ORIGINAL_LOGIC_OUTPUT"] = str(output / "original_logic_assertions.json")
        arguments = command + ([f"tests/{check.scene}.tscn"] if check.scene else [])
        return run(check.name, arguments, env, check.markers)

    selected = [check for check in CHECKS if not args.only or check.name in args.only]
    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futures = [pool.submit(run_check, check) for check in selected]
        for future in as_completed(futures):
            result = future.result()
            results.append(result)
            name, passed, errors, missing, warnings = result
            print(f"{'PASS' if passed else 'FAIL'} {name}" +
                  (f" ({len(warnings)} exit warning(s))" if warnings else ""), flush=True)
            if not passed:
                print("\n".join(errors + [f"Missing: {marker}" for marker in missing]))

    passed = sum(result[1] for result in results)
    report = f"Scene regression: {passed}/{len(results)} passed\nLogs: {output}\n"
    warning_lines = [f"{result[0]}: {line}" for result in results for line in result[4]]
    if warning_lines:
        report += "Exit warnings:\n" + "\n".join(warning_lines) + "\n"
    (output / "report.txt").write_text(report)
    print(report, end="")
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
