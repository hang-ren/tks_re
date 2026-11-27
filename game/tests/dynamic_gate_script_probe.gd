extends Node
## 动态门脚本本体探针。
##
## 这不是直接写 GameState 的单元测试：探针挂载真实 Main.tscn，使用同一份
## MapScene / ScriptVM / DialogueBox 链路执行原版 DEFINE。只有为隔离场景开场
## 自动剧情，才会在 Main 挂载完成后中止其它实体的 VM；门脚本本身不走旁路。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var main
var phase := 0
var phase_started := false
var phase_time := 0.0
var checks := 0
var errors: Array[String] = []
var initial_revision := -1
var close_started := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "3")
	OS.set_environment("SANGUO_X", "390")
	OS.set_environment("SANGUO_Y", "378")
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
	# 自动把真实对话推进到下一句；每帧调用一次可同时处理打字完成和确认。
	if main.dialogue != null and main.dialogue.visible:
		main.dialogue.advance_now()
	_auto_confirm_talk_b(map)
	match phase:
		0:
			_begin_open_setup(map)
		1:
			_wait_script(map, "open #822")
		2:
			_check_open(map)
		3:
			_begin_reload_open_check()
		4:
			_check_reload_open(map)
		5:
			_begin_close_setup(map)
		6:
			_begin_close_script(map)
		7:
			_check_close(map)
		8:
			_check_reload_close(map)
	if phase_time > 30.0 and phase < 8:
		_fail("phase timeout=%d map=%d vms=%s" % [phase, map.scene_id, map.vm_scripts.keys()])
		_finish()

func _auto_confirm_talk_b(map: MapScene) -> void:
	if map.speech_bubbles != null and map.speech_bubbles.is_waiting_for_talk_b():
		map.speech_bubbles.confirm_talk_b()

func _begin_open_setup(map: MapScene) -> void:
	phase = 1
	phase_time = 0.0
	# 场景 3 的原版开场自动链会锁玩家；只清理隔离链，门脚本仍由真实 VM 执行。
	_abort_other_vms(map, [])
	_disable_entity(map, 34)
	GameState.player_act = true
	map.player_act = true
	GameState.set_entity_stage(305, 1, 2)
	map.set_entity_block(822, true)
	initial_revision = map._l2_revision
	map._start_script(19988737, 305, 1)

func _wait_script(map: MapScene, label: String) -> void:
	if not map.vm_scripts.is_empty():
		return
	print("[gate-probe] ", label, " VM finished")
	phase = 2
	phase_time = 0.0

func _check_open(map: MapScene) -> void:
	_expect(not bool(GameState.entity_overrides.get(822, {}).get("block", true)), true,
		"#822 open persists global block override")
	_expect(GameState.get_entity_stage(305, 1, -1) == 3, true, "#305 B stage advances 2->3 on End(2)")
	phase = 3
	phase_time = 0.0

func _begin_reload_open_check() -> void:
	# 822 属于场景 0；重新挂载真实地图场景，验证持久化 override 由
	# MapScene._apply_gate_lines() 重新绘制，而不是只留在旧实例的 L2 缓存里。
	main._mount_scene(0, Vector2i(1000, 1000), 0)
	phase = 4
	phase_time = 0.0

func _check_reload_open(map: MapScene) -> void:
	if map.scene_id != 0:
		return
	map._ensure_astar()
	_expect(not map.is_entity_blocked(822), true, "#822 stays open after scene reload")
	_expect(map._astar_revision == map._l2_revision, true, "#822 reload builds AStar at current revision")
	_expect_gate_markers(map, 822, false, "scene0 reload open")
	phase = 5
	phase_time = 0.0

func _begin_close_setup(map: MapScene) -> void:
	# 回到场景 3，按原版 A 链 DEFINE 执行关门脚本。
	main._mount_scene(3, Vector2i(390, 378), 0)
	phase = 6
	phase_time = 0.0
	close_started = false

func _begin_close_script(map: MapScene) -> void:
	if map.scene_id != 3 or close_started:
		return
	# 实际挂载发生在 deferred/await 之后，下一帧在新 MapScene 上隔离开场链。
	_abort_other_vms(map, [])
	_disable_entity(map, 34)
	# #1205 的原始 TKMat flags=2（仅可见，未启用）。真实 A 链进入
	# 前由事件入口把该实体置为可调度；否则 SetWait 写入 d[3] 后，
	# 原版 sub_409618 也不会递减它，脚本会按原语义保持等待。
	_enable_entity(map, 1205)
	GameState.player_act = true
	map.player_act = true
	map._start_script(78970880, 1205, 0)
	close_started = true
	phase = 7
	phase_time = 0.0

func _check_close(map: MapScene) -> void:
	if map.scene_id != 3:
		return
	if not map.vm_scripts.is_empty():
		return
	_expect(bool(GameState.entity_overrides.get(822, {}).get("block", false)), true,
		"#822 close persists global block override")
	main._mount_scene(0, Vector2i(1000, 1000), 0)
	phase = 8
	phase_time = 0.0

func _check_reload_close(map: MapScene) -> void:
	if map.scene_id != 0:
		return
	map._ensure_astar()
	_expect(map.is_entity_blocked(822), true, "#822 closes after scene reload")
	_expect(map._astar_revision == map._l2_revision, true, "#822 close reload builds AStar")
	_expect_gate_markers(map, 822, true, "scene0 reload close")
	_finish()

func _abort_other_vms(map: MapScene, keep: Array) -> void:
	for entity_id in map.vm_scripts.keys().duplicate():
		if keep.has(int(entity_id)):
			continue
		var vm = map.vm_scripts.get(entity_id)
		if vm != null and is_instance_valid(vm):
			vm.abort()

func _disable_entity(map: MapScene, entity_id: int) -> void:
	GameState.set_entity_state(entity_id, "enabled", false)
	var entity: EntityRoot = map.entities.get(entity_id)
	if entity != null:
		entity.set_entity_enabled(false)

func _enable_entity(map: MapScene, entity_id: int) -> void:
	GameState.set_entity_state(entity_id, "enabled", true)
	var entity: EntityRoot = map.entities.get(entity_id)
	if entity != null:
		entity.set_entity_enabled(true)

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
	phase = 8
	set_process(false)
	for error in errors.slice(0, 20):
		push_error(error)
	print("DYNAMIC_GATE_SCRIPT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
