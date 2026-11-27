extends Node
## 场景 75 八阵图开门脚本探针。
##
## 通过真实 Main.tscn 挂载地图，先执行 #474 的 A 链 DEFINE31064064，
## 由原版命令启用 #488 并走到八阵图前，再执行 #1981 的 B 链
## DEFINE129827072。小游戏只由 SANGUO_MG_AUTO 自动成功，其余命令
## 完整经过 ScriptVM -> MinigameUI -> MapScene，不直接修改门状态。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var main
var phase := -2
var phase_time := 0.0
var checks := 0
var errors: Array[String] = []
var initial_revision := -1
var last_walk_pc := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "75")
	OS.set_environment("SANGUO_X", "239")
	OS.set_environment("SANGUO_Y", "509")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	OS.set_environment("SANGUO_MG_AUTO", "1")
	main = MAIN_SCENE.instantiate()
	add_child(main)

func _process(delta: float) -> void:
	phase_time += delta
	if main == null or not is_instance_valid(main):
		return
	if main.current_map == null or not is_instance_valid(main.current_map):
		return
	var map: MapScene = main.current_map
	if main.dialogue != null and main.dialogue.visible:
		main.dialogue.advance_now()
	_auto_confirm_talk_b(map)
	_trace_walker(map)
	match phase:
		-2:
			_begin_intro(map)
		-1:
			_wait_intro(map)
		0:
			_begin_script(map)
		1:
			_wait_script(map)
		2:
			_check_open(map)
		3:
			_begin_reload()
		4:
			_check_reload(map)
	if phase_time > 45.0:
		var target: EntityRoot = map.entities.get(1981)
		var target_vm: ScriptVM = map.vm_scripts.get(1981)
		var context: Dictionary = map.vm_contexts.get(1981, {})
		_fail("phase timeout=%d map=%d vms=%s minigame=%s target_pc=%d saved_pc=%d wait=%d tick=%d busy=%s target_vm=%s context=%s dialogue=%s input_locked=%s" % [
			phase, map.scene_id, map.vm_scripts.keys(),
			str(main.minigame_ui.visible if main.minigame_ui != null else false),
			target.record.script_pc if target != null else -1,
			target.record.script_saved_pc if target != null else -1,
			target.record.script_wait_ticks if target != null else -1,
			target.record.script_tick_count if target != null else -1,
			target.record.busy if target != null else false,
			str(target_vm != null), context,
			str(main.dialogue.visible if main.dialogue != null else false),
			str(map.input_locked)])
		_finish()

func _trace_walker(map: MapScene) -> void:
	var owner: EntityRoot = map.entities.get(1981)
	var walker: EntityRoot = map.entities.get(488)
	if owner == null or walker == null or owner.record.script_pc == last_walk_pc:
		return
	last_walk_pc = owner.record.script_pc
	print("[story-gate-888] pc=", last_walk_pc,
		" walker_enabled=", walker.enabled_state, " moving=", walker.moving,
		" busy=", walker.record.busy, " pos=", walker.position,
		" target=", walker.move_target, " wait=", walker.record.script_wait_ticks,
		" tick=", walker.record.script_tick_count, "/", walker.record.tick_frames,
		" budget=", walker.record.walk_step_pixels, " flags=", walker.record.flags)

func _auto_confirm_talk_b(map: MapScene) -> void:
	if map.speech_bubbles != null and map.speech_bubbles.is_waiting_for_talk_b():
		map.speech_bubbles.confirm_talk_b()

func _begin_intro(map: MapScene) -> void:
	phase = -1
	phase_time = 0.0
	_abort_other_vms(map)
	map.enable_entity(474)
	map._start_script(31064064, 474, 0)

func _wait_intro(map: MapScene) -> void:
	if not map.pending_scene_change.is_empty():
		_fail("original prelude must not request a portal while Act(0): %s" % [
			map.pending_scene_change])
		_finish()
		return
	if map.vm_scripts.has(474):
		return
	var walker: EntityRoot = map.entities.get(488)
	_expect(walker.enabled_state, true, "original prelude enables #488")
	_expect(walker.position, Vector2(152, 525), "original prelude positions #488")
	_expect(walker.record.moving_mode, 1, "original prelude switches #488 to Ani")
	_expect(_entity_enabled(map, 1981), true, "original prelude enables #1981")
	_begin_script(map)

func _begin_script(map: MapScene) -> void:
	phase = 1
	phase_time = 0.0
	_abort_other_vms(map)
	# 前置脚本把玩家放在入口；本段从玩家走到小游戏触发区的状态开始。
	map.player.set_pos(239, 509, 5)
	GameState.player_act = true
	map.player_act = true
	# #1981 的原始 B 链只有一个阶段，cur_B=1，DEFINE=129827072。
	GameState.set_entity_stage(1981, 1, 1)
	map.set_entity_block(888, true)
	map.set_entity_block(475, true)
	initial_revision = map._l2_revision
	map._start_script(129827072, 1981, 1)

func _wait_script(map: MapScene) -> void:
	# 场景 75 的实体 #484 使用原版 DEFINE 31719424，末尾为 End(0)，
	# 是会持续重入的背景编排脚本。#888 主链完成条件只应观察手动启动
	# 的实体 #1981，不能要求整个场景的 VM 字典为空。
	if map.vm_scripts.has(1981):
		return
	print("[story-gate-888] target VM finished vms=", map.vm_scripts.keys(),
		" input_locked=", map.input_locked)
	phase = 2
	phase_time = 0.0

func _check_open(map: MapScene) -> void:
	_expect(map.scene_id == 75, true, "script remains in scene 75")
	_expect(map.pending_scene_change.is_empty(), true, "gate script has no pending scene change")
	_expect(not bool(GameState.entity_overrides.get(888, {}).get("block", true)),
		true, "#888 open persists global block override")
	_expect(not bool(GameState.entity_overrides.get(475, {}).get("block", true)),
		true, "#475 exit open persists global block override")
	_expect(not _entity_enabled(map, 888), true, "#888 disabled after opening")
	_expect(_entity_enabled(map, 490), true, "#490 enabled after opening")
	_expect(not _entity_enabled(map, 1981), true, "#1981 disabled after opening")
	_expect(GameState.get_flag(140) == 2, true, "八阵图 success flag #140=2")
	_expect(map._l2_revision > initial_revision, true, "SetBlock advances L2 revision")
	map._ensure_astar()
	_expect(map._astar_revision == map._l2_revision, true,
		"AStar revision follows opened gate")
	_expect_gate_markers(map, 888, false, "scene75 open #888")
	_expect_gate_markers(map, 475, false, "scene75 open #475")
	phase = 3
	phase_time = 0.0

func _begin_reload() -> void:
	main._mount_scene(75, Vector2i(239, 509), 0)
	phase = 4
	phase_time = 0.0

func _check_reload(map: MapScene) -> void:
	if map.scene_id != 75:
		return
	map._ensure_astar()
	_expect(not map.is_entity_blocked(888), true, "#888 stays open after scene reload")
	_expect(not map.is_entity_blocked(475), true, "#475 stays open after scene reload")
	_expect(not _entity_enabled(map, 888), true, "#888 disabled state restores after reload")
	_expect(_entity_enabled(map, 490), true, "#490 enabled state restores after reload")
	_expect(not _entity_enabled(map, 1981), true, "#1981 disabled state restores after reload")
	_expect(map._astar_revision == map._l2_revision, true,
		"reload builds AStar at current L2 revision")
	_expect_gate_markers(map, 888, false, "scene75 reload open #888")
	_expect_gate_markers(map, 475, false, "scene75 reload open #475")
	_finish()

func _entity_enabled(map: MapScene, entity_id: int) -> bool:
	var entity: EntityRoot = map.entities.get(entity_id)
	return entity != null and entity.enabled_state

func _abort_other_vms(map: MapScene) -> void:
	for entity_id in map.vm_scripts.keys().duplicate():
		var vm = map.vm_scripts.get(entity_id)
		if vm != null and is_instance_valid(vm):
			vm.abort()

func _expect_gate_markers(map: MapScene, gate_id: int, blocked: bool, label: String) -> void:
	var entity: EntityRoot = map.entities.get(gate_id)
	_expect(entity != null, true, "%s gate exists" % label)
	if entity == null:
		return
	for line in entity.record.gate_lines():
		if line.marker == 0:
			continue
		for point in _line_points(line.start, line.end):
			_expect(map.l2_at(point.x, point.y), 0 if blocked else line.marker,
				"%s marker %s" % [label, str(point)])

func _line_points(start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var dx := absi(end.x - start.x)
	var dy := -absi(end.y - start.y)
	var sx := 1 if start.x < end.x else -1
	var sy := 1 if start.y < end.y else -1
	var err := dx + dy
	var x := start.x
	var y := start.y
	while true:
		points.append(Vector2i(x, y))
		if x == end.x and y == end.y:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
	return points

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _fail(message: String) -> void:
	errors.append(message)

func _finish() -> void:
	phase = 4
	set_process(false)
	for error in errors.slice(0, 20):
		push_error(error)
	print("STORY_GATE_888 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
