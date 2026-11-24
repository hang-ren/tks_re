#!/usr/bin/env python3
"""Run real Godot scene regressions with isolated saves and checked log markers."""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from dataclasses import dataclass
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / "game"


def check_script_command_lengths() -> tuple[str, bool, list[str], list[str], list[str]]:
    section = ""
    expected: dict[str, int] = {}
    for line in (ROOT / "source/真三国群侠传/DEFCMD.LST").read_text(
            encoding="big5").splitlines():
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            continue
        fields = stripped.split()
        if len(fields) != 3 or section not in ("Normal", "Special"):
            continue
        name, arg_count, _command_id = fields
        base_length = int(arg_count) + 1
        expected[name] = base_length + (1 if section == "Special" else 0)

    source = (GAME / "features/story/script_runtime/ScriptVM.gd").read_text()
    table = source.split("const COMMAND_WORD_LENGTHS: Dictionary = {", 1)[1]
    table = table.split("}\n\nstatic var _ast_cache", 1)[0]
    actual = {name: int(length) for name, length in re.findall(
        r'"([A-Za-z]\w*)":\s*(\d+)', table)}
    errors = []
    for name in sorted(expected.keys() | actual.keys()):
        if expected.get(name) != actual.get(name):
            errors.append(
                f"{name}: expected {expected.get(name)} WORD, actual {actual.get(name)}")
    if len(expected) != 64:
        errors.append(f"DEFCMD.LST yielded {len(expected)} executable commands, expected 64")
    return ("script_command_lengths", not errors, errors, [], [])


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
    Check("map_collision", "map_collision_probe", ("MAP_COLLISION PASS checks=27831",)),
    Check("map_scene_movement_profile", "map_scene_movement_profile_probe",
          ("MAP_SCENE_MOVEMENT_PROFILE PASS checks=38 errors=0",)),
    Check("map_motion_encounter", "map_motion_encounter_probe",
          ("MAP_MOTION_ENCOUNTER PASS checks=18 errors=0",)),
    Check("map_encounter_groups", "map_encounter_groups_probe",
          ("MAP_ENCOUNTER_GROUPS PASS checks=1085 errors=0",)),
    Check("map_portal_background", "map_portal_background_probe",
          ("MAP_PORTAL_BACKGROUND PASS checks=9 errors=0",)),
    Check("map_portal_click", "map_portal_click_probe",
          ("MAP_PORTAL_CLICK PASS",)),
    Check("map_portal_encounter_race", "map_portal_encounter_race_probe",
          ("MAP_PORTAL_ENCOUNTER_RACE PASS checks=7 errors=0",)),
    Check("map_transition_fade", "map_transition_fade_probe",
          ("MAP_TRANSITION_FADE PASS checks=13 errors=0",)),
    Check("script_war_return", "script_war_return_probe",
          ("SCRIPT_WAR_RETURN PASS checks=33 errors=0",)),
    Check("script_war8_retreat", "script_war8_retreat_probe",
          ("WAR8_RETREAT PASS checks=7 errors=0",)),
    Check("story_battle_flee", "story_battle_flee_probe",
          ("STORY_BATTLE_FLEE PASS checks=15 errors=0",)),
    Check("map_gate", "map_gate_probe", ("MAP_GATE PASS checks=",)),
    Check("map_gate_default_block", "map_gate_default_block_probe",
          ("MAP_GATE_DEFAULT_BLOCK PASS checks=7 errors=0",)),
    Check("story_chengdu_navigation", "story_chengdu_navigation_probe",
          ("STORY_CHENGDU_NAV PASS checks=23 errors=0",)),
    Check("story_diagonal_escape", "story_diagonal_escape_probe",
          ("STORY_DIAGONAL_ESCAPE PASS checks=15 errors=0",)),
    Check("bug053_portal_exit_cell", "bug053_portal_exit_cell_probe",
          ("BUG053_PORTAL_EXIT PASS",)),
    Check("portal_self_target", "portal_self_target_probe",
          ("PORTAL_SELF_TARGET PASS",)),
    Check("entity_animation", "entity_animation_probe", ("ENTITY_ANIMATION PASS checks=65",)),
    Check("entity_tick", "entity_tick_probe", ("ENTITY_TICK_PROBE PASS",)),
    Check("tkact_action", "tkact_action_probe", ("TKACT_ACTION PASS",)),
    Check("battle_navigation", "battle_navigation_probe", ("BATTLE_NAV PASS maps=100 cases=404",), (
        ("SANGUO_NAV_EXPECT", "res://tests/baseline/battle_navigation_20261112.txt"),
    )),
    Check("battle_viewport_interaction", "battle_viewport_interaction_probe",
          ("BATTLE_VIEWPORT_INTERACTION PASS",)),
    Check("battle_viewport_visual_measurement", "battle_viewport_visual_measurement_probe",
          ("BATTLE_VIEWPORT_VISUAL_MEASUREMENT PASS",)),
    Check("battle_turn_camera", "battle_turn_camera_probe",
          ("BATTLE_TURN_CAMERA PASS",)),
    Check("battle_board_overlay_video", "battle_board_overlay_video_probe",
          ("BATTLE_BOARD_OVERLAY_VIDEO PASS",)),
    Check("battle_video_flow", "battle_video_flow_probe",
          ("BATTLE_VIDEO_FLOW PASS",)),
    Check("video_battle_ui", "video_battle_ui_probe",
          ("VIDEO_BATTLE_UI PASS checks=15 errors=0",)),
    Check("battle_hud_faction_color", "battle_hud_faction_color_probe",
          ("BATTLE_HUD_FACTION_COLOR PASS checks=31 errors=0",)),
    Check("shop_video_flow", "shop_video_flow_probe",
          ("SHOP_VIDEO_FLOW PASS",)),
    Check("menu_palette", "menu_palette_probe",
          ("MENU_PALETTE PASS",)),
    Check("bug061_cast_sprite", "bug061_cast_sprite_probe",
          ("BUG061_CAST_SPRITE PASS",)),
    Check("bug078_battle_reentry", "bug078_battle_reentry_probe",
          ("BUG078_BATTLE_REENTRY PASS",)),
    Check("bug080_attack_range", "bug080_attack_range_probe",
          ("BUG080_ATTACK_RANGE PASS",)),
    Check("bug085_ai_attack_range", "bug085_ai_attack_range_probe",
          ("BUG085_AI_ATTACK_RANGE PASS",)),
    Check("bug081_item_targets", "bug081_item_self_target_probe",
          ("BUG081_ITEM_TARGETS PASS",)),
    Check("battle_player", "battle_behavior_probe", ("BATTLE_PROBE PASS",), (
        ("SANGUO_PROBE_MODE", "player"),
        ("SANGUO_PROBE_EXPECT", "res://tests/baseline/original_queue_battle_player_20261114.txt"),
        ("SANGUO_REWARD_TRACE", "1"),
    )),
    Check("battle_ai", "battle_behavior_probe", ("BATTLE_PROBE PASS",), (
        ("SANGUO_PROBE_MODE", "ai"),
        ("SANGUO_PROBE_EXPECT", "res://tests/baseline/original_queue_battle_ai_20261114.txt"),
        ("SANGUO_REWARD_TRACE", "1"),
    )),
    Check("ui", "ui_scene_probe", ("UI_SCENE_PASS groups=40",)),
    Check("minigame_eight_original", "minigame_eight_original_probe",
          ("MINIGAME_EIGHT_ORIGINAL PASS checks=", "errors=0")),
    Check("menu", "menu_scene_probe", ("MENU_SCENE_PROBE PASS snapshots=35",)),
    Check("menu_skill_slot_input", "menu_skill_slot_input_probe",
          ("MENU_SKILL_SLOT_INPUT PASS checks=20 errors=0",)),
    Check("bug029_skill_list", "bug029_skill_list_probe",
          ("BUG029_SKILL_LIST PASS",)),
    Check("menu_command_slot", "menu_command_slot_probe",
          ("MENU_COMMAND_SLOT PASS checks=24 errors=0",)),
    Check("menu_confirmation", "menu_confirmation_probe",
          ("MENU_CONFIRMATION PASS checks=23 errors=0",)),
    Check("battle_choice_popup_input", "battle_choice_popup_input_probe",
          ("BATTLE_CHOICE_POPUP_INPUT PASS checks=14 errors=0",)),
    Check("battle_item_command_input", "battle_item_command_input_probe",
          ("BATTLE_ITEM_COMMAND_INPUT PASS",)),
    Check("battle_story_objective", "battle_story_objective_probe",
          ("BATTLE_STORY_OBJECTIVE PASS checks=39 errors=0",)),
    Check("battle_zombie_story_flag", "battle_zombie_story_flag_probe",
          ("BATTLE_ZOMBIE_STORY_FLAG PASS checks=58 errors=0",)),
    Check("world_battle", "world_battle_scene_probe", ("WORLD_BATTLE_SCENE PASS",)),
    Check("play", "play_harness", ("[harness] done failures=0",)),
    Check("story_pilot", "story_pilot_probe", ("STORY_PILOT PASS checks=52 errors=0",)),
    Check("story_pilot_input_validation", "story_pilot_input_validation_probe",
          ("STORY_PILOT_INPUT PASS checks=18 errors=0",)),
    Check("opening_caption_layout", "opening_caption_layout_probe",
          ("OPENING_CAPTION_LAYOUT PASS",)),
    Check("story_interaction_guard", "story_interaction_guard_probe",
          ("STORY_INTERACTION_GUARD PASS checks=16 errors=0",)),
    Check("story_portal_avoidance", "story_portal_avoidance_probe",
          ("STORY_PORTAL_AVOIDANCE PASS",)),
    Check("story_rewards", "story_reward_multiplier_probe", ("STORY_REWARDS PASS checks=12 errors=0",)),
    Check("story_getitem", "story_getitem_probe", ("STORY_GETITEM PASS",)),
    Check("original_logic", "original_logic_probe", ("ORIGINAL_LOGIC PASS",)),
    Check("script_pc", "script_pc_probe", ("SCRIPT_PC_PROBE PASS",)),
    Check("script_else_chain", "script_else_chain_probe",
          ("SCRIPT_ELSE_CHAIN PASS checks=610 errors=0",)),
    Check("dynamic_gate_script", "dynamic_gate_script_probe", (
        "DYNAMIC_GATE_SCRIPT PASS",
    )),
    Check("story_gate_1026", "story_gate_1026_probe", (
        "STORY_GATE_1026 PASS",
    )),
    Check("story_gate_888", "story_gate_888_probe", (
        "STORY_GATE_888 PASS",
    )),
    Check("story_gate_2429", "story_gate_2429_probe", (
        "STORY_GATE_2429 PASS",
    )),
    Check("story_gate_75_opening", "story_gate_75_opening_probe", (
        "STORY_GATE_75_OPENING PASS",
    )),
    Check("setnowdef_stage", "setnowdef_stage_probe", ("SETNOWDEF_STAGE PASS",)),
    Check("story_initial_stage", "story_initial_stage_probe",
          ("STORY_INITIAL_STAGE PASS",)),
    Check("main_setwait_save_load", "main_setwait_save_load_probe", (
        "MAIN_SETWAIT_SAVE_LOAD_PROBE PASS",
    ), (("SANGUO_SCENE", "6"),)),
    Check("main_save_load", "main_save_load_probe", (
        "MAIN_SAVE_LOAD_PROBE PASS",
    ), (("SANGUO_SCENE", "6"),)),
    Check("main_disabled_entity_save_load", "main_disabled_entity_save_load_probe", (
        "MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE PASS",
    )),
    Check("main_redraw", "main_redraw_probe", ("MAIN_REDRAW_PROBE PASS",)),
    Check("main_modal_clock", "main_modal_clock_probe", ("MAIN_MODAL_CLOCK_PROBE PASS",)),
    Check("main_minigame_clock", "main_minigame_clock_probe", ("MAIN_MINIGAME_CLOCK_PROBE PASS",)),
    Check("main_redraw_cursor", "main_redraw_cursor_probe", ("MAIN_REDRAW_CURSOR_PROBE PASS",)),
    Check("a22_enter_type_guard", "a22_enter_type_guard_probe", ("A22_ENTER_TYPE_GUARD PASS",)),
    Check("a15_pickup_rate", "a15_pickup_rate_probe", ("A15_PICKUP_RATE_PROBE PASS",)),
    Check("a14_zhanling_text_conflict", "a14_zhanling_text_conflict_probe",
        ("A14_ZHANLING_TEXT_CONFLICT PASS",)),
    Check("b03_weapon_hidden_stats", "b03_weapon_hidden_stats_probe",
        ("B03_WEAPON_HIDDEN_STATS PASS",)),
    Check("b04_rainbow_data", "b04_rainbow_data_probe",
        ("B04_RAINBOW_DATA PASS",)),
    Check("a13_heal_overflow_guard", "a13_heal_overflow_guard_probe",
        ("A13_HEAL_OVERFLOW_GUARD PASS",)),
    Check("a18_clear_slots", "a18_clear_slots_probe",
        ("A18_RAINBOW_KNIFE_CLEAR PASS",)),
    Check("a16_xiuluo_self_damage", "a16_xiuluo_self_damage_probe",
        ("A16_XIULUO_SELF_DAMAGE PASS",)),
    Check("a17_seven_stars_timing", "a17_seven_stars_timing_probe",
        ("A17_SEVEN_STARS_TIMING PASS",)),
    Check("a23_wardata_offset70", "a23_wardata_offset70_probe",
        ("A23_WARDATA_OFFSET70 PASS",)),
    Check("a04_a08_skill_data", "a04_a08_skill_data_probe",
        ("A04_A08_SKILL_DATA PASS",)),
    Check("a09_a12_a19_a27_state", "a09_a12_a19_a27_state_probe",
        ("A09_A12_A19_A27_STATE PASS",)),
    Check("a11_a24_a25_rules", "a11_a24_a25_rules_probe",
        ("A11_A24_A25_RULES PASS",)),
    Check("a01_text_baseline", "a01_text_baseline_probe",
        ("A01_TEXT_BASELINE PASS",)),
    Check("b03d_accessory_text_conflict", "b03d_accessory_text_conflict_probe",
        ("B03D_ACCESSORY_TEXT_CONFLICT PASS",)),
    Check("skills_jp_gate", "skills_jp_gate_probe", ("SKILLS_JP_GATE PASS",)),
    Check("battle_menu_category", "battle_menu_category_probe",
        ("BATTLE_MENU_CATEGORY PASS",)),
    Check("menu_detail_drag", "menu_detail_drag_probe",
        ("MENU_DETAIL_DRAG PASS",)),
    Check("menu_equip_hit", "menu_equip_hit_probe",
        ("MENU_EQUIP_HIT PASS",)),
    Check("tks_random", "tks_random_probe", ("TKS_RANDOM PASS",)),
    Check("a12_ai_score", "a12_ai_score_probe", ("A12_AI_SCORE PASS",)),
    Check("a04_status_mark", "a04_status_mark_probe", ("A04_STATUS_MARK PASS",)),
    Check("a05_lianpo", "a05_lianpo_probe", ("A05_LIANPO PASS",)),
    Check("a06_combo", "a06_combo_probe", ("A06_COMBO PASS",)),
    Check("a07_dragon", "a07_dragon_probe", ("A07_DRAGON PASS",)),
    Check("a09c_obstacle", "a09c_obstacle_probe", ("A09C_OBSTACLE PASS",)),
    Check("a23_faction", "a23_faction_probe", ("A23_FACTION PASS",)),
    Check("a24_debate", "a24_debate_probe", ("A24_DEBATE PASS",)),
    Check("a25_negate", "a25_negate_probe", ("A25_NEGATE PASS",)),
    Check("b04_rainbow_status", "b04_rainbow_status_probe", ("B04_RAINBOW PASS",)),
    Check("a11e_intel", "a11e_intel_probe", ("A11E_INTEL PASS",)),
    Check("a11a_intel_bits", "a11a_intel_bits_probe", ("A11A_INTEL_BITS PASS",)),
    Check("a11b_oddeven", "a11b_oddeven_probe", ("A11B_ODDEVEN PASS",)),
    Check("a11c_dice", "a11c_dice_probe", ("A11C_DICE PASS",)),
    Check("a11d_eighteen", "a11d_eighteen_probe", ("A11D_EIGHTEEN PASS",)),
    Check("a13_item_status", "a13_item_status_probe", ("A13_ITEM_STATUS PASS",)),
    Check("a16_xiuluo", "a16_xiuluo_probe", ("A16_XIULUO PASS",)),
    Check("a08_restore", "a08_restore_probe", ("A08_RESTORE PASS",)),
    Check("a19_a20_targets", "a19_a20_targets_probe", ("A19_A20_TARGETS PASS",)),
    Check("a21_a27", "a21_a27_probe", ("A21_A27_TRAVEL PASS",)),
    Check("b02_visual", "b02_visual_probe", ("B02_VISUAL PASS",)),
    Check("review_characters", "review_characters_probe", ("CHAR_WARPC PASS",)),
    Check("review_equipment", "review_equipment_probe", ("EQUIP_REVIEW PASS",)),
    Check("review_status", "review_status_probe", ("STATUS_REVIEW PASS",)),
    Check("review_passives", "review_passives_probe", ("PASSIVE_REVIEW PASS",)),
    Check("review_skill_matrix", "review_skill_matrix_probe", ("SKILL_MATRIX PASS",)),
    Check("review_skill_categories", "review_skill_categories_probe", ("SKILL_CATEGORIES PASS",)),
    Check("review_skill_wiring", "review_skill_wiring_probe", ("SKILL_WIRING PASS",)),
    Check("review_jingsuan", "review_jingsuan_probe", ("JINGSUAN PASS",)),
    Check("review_char_growth", "review_char_growth_probe", ("CHAR_GROWTH PASS",)),
    Check("review_char_equip", "review_char_equip_probe", ("CHAR_EQUIP_JOIN PASS",)),
    Check("review_party_initialization", "review_party_initialization_probe",
          ("PARTY_INITIALIZATION PASS",)),
    Check("review_levelup_value", "review_levelup_value_probe", ("LEVELUP_VALUE PASS",)),
    Check("review_anim_timing", "review_anim_timing_probe", ("ANIM_TIMING PASS",)),
    Check("review_sprite_binding", "review_sprite_binding_probe", ("SPRITE_BINDING PASS",)),
    Check("review_move_flags", "review_move_flags_probe", ("A09A_MOVE PASS",)),
    Check("review_reaction_groups", "review_reaction_groups_probe", ("REACTION_GROUPS PASS",)),
    Check("review_a17_a18", "review_a17_a18_probe", ("A17_A18_TIMING PASS",)),
    Check("review_a23_a24_a25", "review_a23_a24_a25_probe", ("A23_A24_A25 PASS",)),
    Check("review_a27_summon", "review_a27_summon_probe", ("A27_SUMMON PASS",)),
    Check("review_six_skill_slots", "review_six_skill_slots_probe", ("SIX_SKILL_SLOTS PASS",)),
    Check("review_status_duration", "review_status_duration_probe", ("STATUS_DURATION PASS",)),
    Check("review_status_slot", "review_status_slot_probe", ("STATUS_SLOT PASS",)),
    Check("review_target_cell", "review_target_cell_probe", ("TARGET_CELL PASS",)),
    Check("review_spell_reflect", "review_spell_reflect_probe", ("SPELL_REFLECT PASS",)),
    Check("review_skill_slot_types", "review_skill_slot_types_probe", ("SLOT_TYPES PASS",)),
    Check("review_escape", "review_escape_probe", ("ESCAPE PASS",)),
    Check("review_item_description_fix", "review_item_description_fix_probe", ("ITEM_DESC_FIX PASS",)),
    Check("review_skill_description_fix", "review_skill_description_fix_probe", ("SKILL_DESC_FIX PASS",)),
    Check("review_book_data", "review_book_data_probe", ("BOOK_DATA PASS",)),
    Check("main_shop_modal_clock", "main_shop_modal_clock_probe", (
        "MAIN_SHOP_MODAL_CLOCK_PROBE PASS",
    )),
    Check("main_ending", "main_ending_probe", ("MAIN_ENDING_PROBE PASS",)),
    Check("main_waitwalk", "main_waitwalk_probe", ("MAIN_WAITWALK_PROBE PASS",)),
    Check("main_world_travel", "main_world_travel_probe", ("MAIN_WORLD_TRAVEL_PROBE PASS",)),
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
    command_lengths = check_script_command_lengths()
    print(f"{'PASS' if command_lengths[1] else 'FAIL'} {command_lengths[0]}", flush=True)
    if not command_lengths[1]:
        print("\n".join(command_lengths[2]))
    results = [editor, generator, command_lengths]

    def run_check(check: Check) -> tuple:
        env = environment | dict(check.environment)
        env["SANGUO_SAVE_ROOT"] = str(output / (check.name + "_saves"))
        # Concurrent verification runs also need distinct bridge ports.
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            env["GODOT_BRIDGE_PORT"] = str(listener.getsockname()[1])
        env["SANGUO_ENTITY_RENDER_OUTPUT"] = str(output / "map_entity_render.json")
        env["SANGUO_INTERACTION_OUTPUT"] = str(output / "map_interaction.json")
        env["SANGUO_PICKUP_APPROACH_OUTPUT"] = str(output / "map_pickup_approach.json")
        env["SANGUO_NAV_OUTPUT"] = str(output / "battle_navigation.txt")
        env["SANGUO_MAP_OUTPUT"] = str(output / "map_signature.txt")
        env["SANGUO_OCCLUSION_OUTPUT"] = str(output / "map_occlusion.json")
        env["SANGUO_PORTAL_LANDING_OUTPUT"] = str(output / "map_portal_landing.json")
        env["SANGUO_PROBE_OUTPUT"] = str(output / (check.name + ".txt"))
        if check.name in ("battle_player", "battle_ai"):
            env["SANGUO_PROBE_TRACE"] = str(output / (check.name + "_trace.json"))
        env["SANGUO_UI_OUTPUT"] = str(output / "ui_digest.json")
        env["SANGUO_MENU_PROBE_OUTPUT"] = str(output / "menu_snapshots.json")
        env["SANGUO_WORLD_OUTPUT"] = str(output / "world_attributes.json")
        env["SANGUO_ORIGINAL_LOGIC_OUTPUT"] = str(output / "original_logic_assertions.json")
        arguments = command + ([f"tests/{check.scene}.tscn"] if check.scene else [])
        result = run(check.name, arguments, env, check.markers)
        if result[1] and check.name in ("battle_player", "battle_ai"):
            audits = (
                ("queue", "verify_original_battle_queue_trace.py",
                 output / (check.name + "_trace.json"), "Queue trace: checks="),
                ("reward", "verify_original_reward_trace.py",
                 output / (check.name + ".log"), "Reward trace: events="),
            )
            for kind, script, source, marker in audits:
                audited = run(check.name + "_" + kind + "_audit", [
                    "python3", str(ROOT / "tools/research" / script), str(source),
                    "--output", str(output / (check.name + "_" + kind + "_audit.json")),
                ], env, (marker,))
                result = (result[0], result[1] and audited[1],
                          result[2] + audited[2], result[3] + audited[3],
                          result[4] + audited[4])
        return result

    selected = [check for check in CHECKS if not args.only or check.name in args.only]
    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as pool:
        futures = [
            pool.submit(run_check, check)
            for check in selected
        ]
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
