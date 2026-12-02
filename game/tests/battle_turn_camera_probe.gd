extends Node

## BUG-079：战斗中镜头没有自动聚焦行动者（用户报告）。
##
## 走真实 `Main.tscn` + 真实 `BattleScene._battle_loop()`：盟友回合仍然进入
## `_player_turn()`（`_debug_autoplay` 只替代玩家的点击），敌方回合进入
## `_ai_turn()`。逐回合断言 `_camera_offset` 等于「行动者格像素 - 视口半尺寸」
## 经地图边界 clamp 后的值 —— 这正是 `_focus_camera_on_cells` 对单格的取值。
## 连续玩家/AI 行动者切换时镜头必须各自跟上，且偏移真的随行动者改变。

const MAIN := preload("res://app/main/Main.tscn")
const BOARD_SIZE := Vector2(640, 480)
const DEFAULT_SAVE_ROOT := "/tmp/battle_turn_camera_saves"

var _checks := 0
var _errors := 0
var _battle: BattleScene
var _loop_done := false
var _loop_result := 0
var _shot_dir := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = DEFAULT_SAVE_ROOT
	if save_root.contains("/full_story_20261117/"):
		push_error("battle_turn_camera_probe refuses to run on the story run saves")
		get_tree().quit(2)
		return
	GameState.save_root = save_root
	DirAccess.make_dir_recursive_absolute(save_root)
	_run()

func _run() -> void:
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map := main.get("current_map") as MapScene
	_battle = main.get("battle_ui") as BattleScene
	_check(_battle != null, "real Main mounts the battle scene")
	if _battle == null:
		_finish()
		return
	if map != null:
		map.set_process(false)
	var setup_ok := _battle._setup_battle(101)
	_check(setup_ok, "battle 101 (map 2) loads through Main")
	if not setup_ok:
		_finish()
		return
	# Keep the real player/AI turn loop alive long enough to observe several
	# actor switches. This probe validates camera ownership, so use a durable
	# isolated fixture without changing production battle data or damage rules.
	for unit: Dictionary in _battle.units:
		unit["max_hp"] = 10000
		unit["hp"] = 10000
		unit["atk"] = 1
	_check(_battle.map_width > int(BOARD_SIZE.x) and _battle.map_height > int(BOARD_SIZE.y),
		"battle map %dx%d is larger than the 640x480 viewport so the camera must scroll"
			% [_battle.map_width, _battle.map_height])
	_battle.show()
	_battle.set_process(false)
	_battle.black_fade.hide()
	await _check_movement_camera_follow()
	Engine.time_scale = 20.0
	_battle._state = "busy"
	# 只自动点击，不改分支：盟友仍走 _player_turn，敌方仍走 _ai_turn。
	_battle._debug_autoplay = true
	_shot_dir = OS.get_environment("SANGUO_CAMERA_SHOT_DIR")
	if _shot_dir.is_empty() and DisplayServer.get_name() != "headless":
		_shot_dir = "/tmp/battle_turn_camera_shots"
	if not _shot_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(_shot_dir)
	_run_battle_loop()
	await _sample_turns()
	_battle._cleanup()
	Engine.time_scale = 1.0
	_battle.hide()
	_finish()

func _check_movement_camera_follow() -> void:
	var unit: Dictionary = _battle.allies[0]
	var saved_mov := int(unit.mov)
	unit["mov"] = 10
	var paths := _battle._compute_reachable(unit)
	var short_path: Array = []
	var long_path: Array = []
	for target in paths:
		var candidate: Array = paths[target]
		if short_path.is_empty() and candidate.size() >= 2:
			short_path = [candidate[0], candidate[1]]
		if candidate.size() > long_path.size():
			long_path = candidate
	if short_path.is_empty() or long_path.size() < 5:
		_check(false, "movement-camera fixture has short and long paths")
		unit["mov"] = saved_mov
		return
	var origin: Vector2i = unit.cell
	var saved := {
		"cell": origin,
		"facing": int(unit.facing),
		"anim_group": int(unit.anim_group),
		"anim_kind": String(unit.anim_kind),
		"anim_frame": int(unit.anim_frame),
		"anim_timer": float(unit.anim_timer),
		"action_time": int(unit.get("action_time", 0)),
		"moved_steps": int(unit.get("moved_steps", 0)),
	}
	_battle.active = unit
	_battle._focus_camera_on(unit)
	var centered_offset := _battle._camera_offset
	await _battle._move_unit_along(unit, short_path, true)
	_check(_battle._camera_offset.is_equal_approx(centered_offset),
		"a nearby step stays inside the camera safe area and does not shake")

	_battle._move_unit_to_cell(unit, origin)
	_battle._focus_camera_on(unit)
	var done := [false]
	_run_camera_movement(unit, long_path, done)
	var max_frame_delta := 0.0
	var previous_offset := _battle._camera_offset
	while not bool(done[0]):
		await get_tree().process_frame
		max_frame_delta = maxf(max_frame_delta,
			previous_offset.distance_to(_battle._camera_offset))
		previous_offset = _battle._camera_offset
	await get_tree().create_timer(0.4).timeout
	var actor_screen := _battle.cell_to_px(unit.cell.x, unit.cell.y) - _battle._camera_offset
	_check(unit.cell == Vector2i(long_path.back()),
		"long movement still reaches its destination")
	_check(_battle.BOARD_AREA.has_point(actor_screen),
		"long movement keeps the actor inside the viewport")
	_check(not _battle._camera_offset.is_equal_approx(centered_offset),
		"long movement pans the camera after crossing the safe area")
	_check(max_frame_delta < 32.0,
		"camera follow is interpolated instead of snapping once per cell (max %.1f px)"
			% max_frame_delta)
	_battle._move_unit_to_cell(unit, origin)
	unit["mov"] = saved_mov
	unit["facing"] = saved["facing"]
	unit["anim_group"] = saved["anim_group"]
	unit["anim_kind"] = saved["anim_kind"]
	unit["anim_frame"] = saved["anim_frame"]
	unit["anim_timer"] = saved["anim_timer"]
	unit["action_time"] = saved["action_time"]
	unit["moved_steps"] = saved["moved_steps"]
	_battle._set_unit_frame(unit, true)
	_battle._focus_camera_on(unit)

func _run_camera_movement(unit: Dictionary, path: Array, done: Array) -> void:
	await _battle._move_unit_along(unit, path, true)
	done[0] = true

func _run_battle_loop() -> void:
	_loop_result = await _battle._battle_loop()
	_loop_done = true

func _sample_turns() -> void:
	var samples: Array = []
	var last_serial := -1
	var deadline := Time.get_ticks_msec() + 90000
	var shot_player := false
	var shot_ai := false
	while Time.get_ticks_msec() < deadline and not _loop_done:
		await get_tree().process_frame
		# BattleScene is intentionally not processing in this probe (to keep
		# idle random draws out of the trace), but action waits still use its
		# 60ms clock. Advance only that clock so camera sampling stays fast.
		_battle._action_clock += BattleScene.ACTION_TICK_SECONDS * 1000.0
		if _loop_done:
			break
		if _battle._turn_serial == last_serial or _battle.active.is_empty():
			continue
		last_serial = _battle._turn_serial
		var unit: Dictionary = _battle.active
		var cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
		var name := String(unit.get("name", ""))
		var ally_branch := bool(unit.get("ally", false)) \
			and not bool(unit.get("ai_controlled", false)) and not _battle._debug_auto
		var branch := "player" if ally_branch else "ai"
		var expected := _expected_offset(cell)
		var actual := _battle._camera_offset
		samples.append({"turn": last_serial, "name": name, "cell": cell,
			"branch": branch, "offset": actual})
		_check(actual.distance_to(expected) < 0.01,
			"turn %d %s (%s) at cell %s focuses the camera on the actor: got %s expected %s"
				% [last_serial, name, branch, cell, actual, expected])
		if not _shot_dir.is_empty():
			if branch == "player" and not shot_player:
				shot_player = true
				await _capture("player_turn%d_%s" % [last_serial, name], unit)
			elif branch == "ai" and not shot_ai:
				shot_ai = true
				await _capture("ai_turn%d_%s" % [last_serial, name], unit)
		if _branch_count(samples, "player") >= 3 and _branch_count(samples, "ai") >= 3:
			break
	var player_turns := _branch_count(samples, "player")
	var ai_turns := _branch_count(samples, "ai")
	_check(samples.size() >= 6, "sampled at least six consecutive turns (got %d)" % samples.size())
	_check(player_turns >= 3, "player-branch turns were sampled (got %d)" % player_turns)
	_check(ai_turns >= 3, "AI-branch turns were sampled (got %d)" % ai_turns)
	_check(_has_branch_switch(samples),
		"camera follows consecutive player/AI actor switches")
	_check(_distinct_offsets(samples) >= 2,
		"camera offset actually changes between actors (distinct offsets=%d)"
			% _distinct_offsets(samples))
	for entry in samples:
		print("BATTLE_TURN_CAMERA turn=", entry["turn"], " branch=", entry["branch"],
			" unit=", entry["name"], " cell=", entry["cell"], " camera=", entry["offset"],
			" expected=", _expected_offset(entry["cell"]))

func _expected_offset(cell: Vector2i) -> Vector2:
	var px := _battle.cell_to_px(cell.x, cell.y)
	var wanted := px - BOARD_SIZE * 0.5
	return Vector2(
		clampf(wanted.x, 0.0, maxf(0.0, float(_battle.map_width) - BOARD_SIZE.x)),
		clampf(wanted.y, 0.0, maxf(0.0, float(_battle.map_height) - BOARD_SIZE.y)))

func _capture(label: String, unit: Dictionary) -> void:
	# 截图只做视觉佐证：先把同样的回合开始聚焦重新施加一次，保证截图里的
	# 镜头确实落在行动者上（自动点击可能已经切到目标包围盒聚焦）。
	_battle._focus_camera_on(unit)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _shot_dir.path_join(label + ".png")
	var error := image.save_png(path)
	print("BATTLE_TURN_CAMERA shot=", path, " error=", error,
		" camera=", _battle._camera_offset)

func _branch_count(samples: Array, branch: String) -> int:
	var count := 0
	for entry in samples:
		if String(entry["branch"]) == branch:
			count += 1
	return count

func _has_branch_switch(samples: Array) -> bool:
	for index in range(1, samples.size()):
		if String(samples[index]["branch"]) != String(samples[index - 1]["branch"]):
			return true
	return false

func _distinct_offsets(samples: Array) -> int:
	var seen: Array = []
	for entry in samples:
		if not seen.has(entry["offset"]):
			seen.append(entry["offset"])
	return seen.size()

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("BATTLE_TURN_CAMERA FAIL ", description)

func _finish() -> void:
	print("BATTLE_TURN_CAMERA ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors, " loop_result=", _loop_result)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
