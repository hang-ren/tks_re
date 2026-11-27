extends Node
## 场景 122 劫狱开门脚本探针。
##
## 通过真实 Main.tscn 挂载场景 122，执行原版实体 #1033 的 A 链 DEFINE
## 67698688。对话自动确认，走位、等待、SetBlock、SetNowDef、旗标和收尾
## 仍由真实 ScriptVM / MapScene 执行。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var main
var phase := 0
var phase_time := 0.0
var checks := 0
var errors: Array[String] = []
var initial_revision := -1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "122")
	OS.set_environment("SANGUO_X", "265")
	OS.set_environment("SANGUO_Y", "354")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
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
	match phase:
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
	if phase_time > 90.0 and phase < 4:
		var owner: EntityRoot = map.entities.get(1033)
		var controlled: EntityRoot = map.entities.get(0)
		var vm: ScriptVM = map.vm_scripts.get(1033)
		_fail("phase timeout=%d map=%d vms=%s dialogue=%s" % [
			phase, map.scene_id, map.vm_scripts.keys(),
			str(main.dialogue.visible if main.dialogue != null else false)] +
			" owner_pc=%d saved_pc=%d wait=%d tick=%d busy=%s player_pos=%s player_moving=%s player_busy=%s input_locked=%s" % [
			owner.record.script_pc if owner != null else -1,
			owner.record.script_saved_pc if owner != null else -1,
			owner.record.script_wait_ticks if owner != null else -1,
			owner.record.script_tick_count if owner != null else -1,
			str(owner.record.busy) if owner != null else "missing",
			str(controlled.position) if controlled != null else "missing",
			str(controlled.moving) if controlled != null else "missing",
			str(controlled.record.busy) if controlled != null else "missing",
			str(map.input_locked)])
		_finish()

func _auto_confirm_talk_b(map: MapScene) -> void:
	if map.speech_bubbles != null and map.speech_bubbles.is_waiting_for_talk_b():
		map.speech_bubbles.confirm_talk_b()

func _begin_script(map: MapScene) -> void:
	phase = 1
	phase_time = 0.0
	_abort_other_vms(map)
	GameState.player_act = true
	map.player_act = true
	# 原版劫狱战斗结束链先执行 Enable(1033)，再由 sub_409618
	# 调度这个 type-5 自动剧情实体。#1033 原始 flags=0，若直接
	# 手工启动而不恢复该入口状态，Redraw/SetWait 写入的 d[3]
	# 不会被实体逻辑拍递减，探针会永远停在第一段等待。
	map.enable_entity(1033)
	# #1033 的原始 A 链 cur_A=1，DEFINE=67698688。
	GameState.set_entity_stage(1033, 0, 1)
	map.set_entity_block(1026, true)
	initial_revision = map._l2_revision
	map._start_script(67698688, 1033, 0)

func _wait_script(map: MapScene) -> void:
	if not map.vm_scripts.is_empty():
		return
	print("[story-gate-1026] VM finished")
	phase = 2
	phase_time = 0.0

func _check_open(map: MapScene) -> void:
	_expect(map.scene_id == 122, true, "script remains in scene 122")
	_expect(not bool(GameState.entity_overrides.get(1026, {}).get("block", true)),
		true, "#1026 open persists global block override")
	_expect(not _entity_enabled(map, 1026), true, "#1026 disabled after opening")
	_expect(_entity_enabled(map, 1024), true, "#1024 enabled after opening")
	_expect(not _entity_enabled(map, 4016), true, "#4016 disabled after escort")
	_expect(GameState.get_flag(1011), 1, "jailbreak flag #1011=1")
	_expect(GameState.get_flag(1002), 1, "jailbreak flag #1002=1")
	_expect(int(GameState.notes.get(13, -1)), 0, "jailbreak note #13=0")
	_expect(GameState.get_entity_stage(1033, 0, -1), 0,
		"#1033 A stage clears after End(1)")
	_expect(GameState.get_entity_stage(4007, 1, -1), 4,
		"#4007 B stage set to 4")
	_expect(GameState.get_entity_stage(4008, 1, -1), 3,
		"#4008 B stage set to 3")
	_expect(map._l2_revision > initial_revision, true, "SetBlock advances L2 revision")
	map._ensure_astar()
	_expect(map._astar_revision == map._l2_revision, true,
		"AStar revision follows opened gate")
	_expect_gate_markers(map, 1026, false, "scene122 open #1026")
	phase = 3
	phase_time = 0.0

func _begin_reload() -> void:
	main._mount_scene(122, Vector2i(265, 354), 0)
	phase = 4
	phase_time = 0.0

func _check_reload(map: MapScene) -> void:
	if map.scene_id != 122:
		return
	map._ensure_astar()
	_expect(not map.is_entity_blocked(1026), true, "#1026 stays open after scene reload")
	_expect(not _entity_enabled(map, 1026), true, "#1026 disabled state restores after reload")
	_expect(_entity_enabled(map, 1024), true, "#1024 enabled state restores after reload")
	_expect(not _entity_enabled(map, 4016), true, "#4016 disabled state restores after reload")
	_expect(map._astar_revision == map._l2_revision, true,
		"reload builds AStar at current L2 revision")
	_expect_gate_markers(map, 1026, false, "scene122 reload open #1026")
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
	print("STORY_GATE_1026 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
