extends Node
## 真实 Main.tscn 阶段回退/重入隔离探针。
##
## 覆盖原版 A 链中会执行 SetNowDef(-2,1,0) 的三个样本：
## - #1431 / 场景 145 / DEFINE 93782016
## - #1694 / 场景 210 / DEFINE 111017984
## - #1704 / 场景 211 / DEFINE 111673344
##
## 只使用 2002 原版 DEFINE 与当前 Godot 运行时。战斗 UI 在探针中置空，
## 使原版 War 分支按既有 ScriptVM 的“无战斗 UI 自动胜利”诊断路径继续，
## 不改变产品代码或游戏功能。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const CASES: Array[Dictionary] = [
	{"entity": 1431, "scene": 145, "x": 139, "y": 504, "define": 93782016,
		"flag": -1, "label": "#1431 scene145"},
	{"entity": 1694, "scene": 210, "x": 76, "y": 163, "define": 111017984,
		"flag": 2, "label": "#1694 scene210"},
	{"entity": 1704, "scene": 211, "x": 517, "y": 311, "define": 111673344,
		"flag": 2, "label": "#1704 scene211"},
]

var main
var case_index := 0
var phase := 0
var phase_time := 0.0
var stable_time := 0.0
var diagnostic_printed := false
var checks := 0
var errors: Array[String] = []
var current_map: MapScene
var current_case: Dictionary
var current_entity: EntityRoot

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", str(CASES[0].scene))
	OS.set_environment("SANGUO_X", str(CASES[0].x))
	OS.set_environment("SANGUO_Y", str(CASES[0].y))
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	for case_data: Dictionary in CASES:
		GameState.entity_overrides.erase(int(case_data.entity))
	main = MAIN_SCENE.instantiate()
	add_child(main)

func _process(delta: float) -> void:
	phase_time += delta
	if main == null or not is_instance_valid(main):
		return
	if main.current_map == null or not is_instance_valid(main.current_map):
		return
	current_map = main.current_map
	if phase == 1 and not diagnostic_printed \
			and OS.get_environment("SANGUO_SETNOWDEF_DIAGNOSTICS") == "1" \
			and phase_time >= 12.0:
		diagnostic_printed = true
		print("[setnowdef] wait snapshot ", _vm_snapshot())
	# ChangeScene 是样本脚本的副作用，但本探针只验阶段/PC边界；清掉挂起请求
	# 让三个样本都在各自原始地图内完成状态检查。
	current_map.pending_scene_change.clear()
	if main.dialogue != null and main.dialogue.visible:
		main.dialogue.advance_now()
	if current_map.speech_bubbles != null \
			and current_map.speech_bubbles.is_waiting_for_talk_b():
		current_map.speech_bubbles.confirm_talk_b()
	match phase:
		0:
			_prepare_case()
		1:
			_wait_case_vm()
		2:
			_check_case_finished()
		3:
			_check_case_stable(delta)
		4:
			_mount_case_again()
		5:
			_check_case_reload()
	if phase_time > 100.0 and phase < 6:
		_fail("timeout case=%s phase=%d map=%d vms=%s" % [
			current_case.get("label", "?"), phase, current_map.scene_id,
			current_map.vm_scripts.keys()])
		_finish()

func _prepare_case() -> void:
	current_case = CASES[case_index]
	if current_map.scene_id != int(current_case.scene):
		return
	_abort_all_vms(current_map)
	GameState.player_act = true
	current_map.player_act = true
	# 让原版 War 分支继续执行，不依赖战斗界面的人机输入。
	current_map.battle_ui = null
	GameState.set_entity_stage(int(current_case.entity), 0, 1)
	if int(current_case.flag) >= 0:
		GameState.set_flag(1009, int(current_case.flag))
	else:
		GameState.set_flag(1009, 0)
	# 关闭同图其它 type-5 自动链，避免背景脚本抢占同一拍；目标脚本仍由
	# _start_script 直接按原版 DEFINE 启动。
	for entity in current_map.entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.entity_type == 5 and entity.entity_id != int(current_case.entity):
			entity.set_entity_enabled(false)
		if entity.entity_id == int(current_case.entity):
			entity.set_entity_enabled(true)
	current_entity = current_map.entities.get(int(current_case.entity))
	_expect(current_entity != null, true, "%s entity exists" % current_case.label)
	if current_entity == null:
		_finish()
		return
	_expect(GameState.get_entity_stage(int(current_case.entity), 0, -1), 1,
		"%s starts at A=1" % current_case.label)
	_expect(int(current_entity.record.raw[42]), -1, "%s starts PC=-1" % current_case.label)
	_expect(int(current_entity.record.raw[43]), -1, "%s starts saved PC=-1" % current_case.label)
	current_map._start_script(int(current_case.define), int(current_case.entity), 0)
	phase = 1
	phase_time = 0.0
	stable_time = 0.0
	diagnostic_printed = false

func _vm_snapshot() -> Dictionary:
	var entity_id := int(current_case.get("entity", -1))
	var entity: EntityRoot = current_map.entities.get(entity_id)
	var vm: ScriptVM = current_map.vm_scripts.get(entity_id)
	var pc := vm.script_pc if vm != null and is_instance_valid(vm) else -1
	var ast: Array = ScriptVM._ast_cache.get(int(current_case.get("define", -1)), [])
	var command := _find_command_at_pc(ast, pc)
	var player: EntityRoot = current_map.player
	return {
		"entity": entity_id,
		"pc": pc,
		"command": command,
		"raw_pc": entity.record.script_pc if entity != null else -1,
		"saved_pc": entity.record.script_saved_pc if entity != null else -1,
		"define": entity.record.script_define_id if entity != null else -1,
		"defunit": entity.record.script_defunit_idx if entity != null else -1,
		"wait": entity.record.script_wait_ticks if entity != null else -1,
		"tick": entity.record.script_tick_count if entity != null else -1,
		"tick_max": entity.record.tick_frames if entity != null else -1,
		"busy": entity.record.busy if entity != null else false,
		"moving": entity.moving if entity != null else false,
		"walk_target": entity.record.walk_target if entity != null else Vector2i.ZERO,
		"entity_position": entity.position if entity != null else Vector2.ZERO,
		"player_id": player.entity_id if player != null else -1,
		"player_position": player.position if player != null else Vector2.ZERO,
		"player_moving": player.moving if player != null else false,
		"input_locked": current_map.input_locked,
		"input_locks": current_map.input_locks.size(),
		"talk_b_waiting": current_map.speech_bubbles.is_waiting_for_talk_b(),
		"talk_b_count": current_map.speech_bubbles.talk_b_count(),
		"talk_a_count": current_map.speech_bubbles.active_count(),
		"vm_locked": vm.get("_locked") if vm != null else false,
		"yielded": vm.get("_yielded_command") if vm != null else false,
		"aborted": vm.is_aborted() if vm != null else false,
	}

func _find_command_at_pc(nodes: Array, pc: int) -> Dictionary:
	for statement: Dictionary in nodes:
		if int(statement.get("pc", -1)) == pc:
			return {"name": statement.get("name", ""), "args": statement.get("args", [])}
		var body = statement.get("body", null)
		if body is Array:
			var found := _find_command_at_pc(body, pc)
			if not found.is_empty():
				return found
		var else_body = statement.get("else_body", [])
		if else_body is Array:
			var found_else := _find_command_at_pc(else_body, pc)
			if not found_else.is_empty():
				return found_else
	return {}

func _wait_case_vm() -> void:
	if current_map.vm_scripts.has(int(current_case.entity)):
		return
	print("[setnowdef] VM finished ", current_case.label)
	phase = 2
	phase_time = 0.0

func _check_case_finished() -> void:
	var entity_id := int(current_case.entity)
	_expect(GameState.get_entity_stage(entity_id, 0, -1), 0,
		"%s SetNowDef(-2,1,0) clears A" % current_case.label)
	_expect(current_map.vm_scripts.has(entity_id), false,
		"%s target VM finished" % current_case.label)
	if current_entity != null and is_instance_valid(current_entity):
		_expect(int(current_entity.record.raw[42]), -1, "%s clears raw[42]" % current_case.label)
		_expect(int(current_entity.record.raw[43]), -1, "%s clears raw[43]" % current_case.label)
		_expect(int(current_entity.record.raw[44]), -1, "%s clears raw[44]" % current_case.label)
		_expect(current_entity.record.script_define_id, -1,
			"%s clears runtime DEFINE" % current_case.label)
	phase = 3
	phase_time = 0.0
	stable_time = 0.0

func _check_case_stable(delta: float) -> void:
	stable_time += delta
	# Enable 可合法启动同图其他实体；只禁止已清空 A 阶段的目标重入。
	if current_map.vm_scripts.has(int(current_case.entity)):
		_fail("%s stale VM restarted after A reset: %s" % [current_case.label,
			current_map.vm_scripts.keys()])
		_finish()
		return
	if stable_time < 1.2:
		return
	_expect(GameState.get_entity_stage(int(current_case.entity), 0, -1), 0,
		"%s A remains zero on following ticks" % current_case.label)
	phase = 4
	phase_time = 0.0
	_mount_case_again()

func _mount_case_again() -> void:
	if phase == 4:
		main._mount_scene(int(current_case.scene),
			Vector2(int(current_case.x), int(current_case.y)), 0)
		phase = 5
		phase_time = 0.0

func _check_case_reload() -> void:
	if current_map.scene_id != int(current_case.scene):
		return
	if current_map.vm_scripts.has(int(current_case.entity)):
		return
	_expect(GameState.get_entity_stage(int(current_case.entity), 0, -1), 0,
		"%s A remains zero after scene reload" % current_case.label)
	var reloaded := current_map.entities.get(int(current_case.entity))
	_expect(reloaded != null, true, "%s entity reloads" % current_case.label)
	if reloaded != null:
		_expect(reloaded.record.script_pc, -1, "%s reload PC=-1" % current_case.label)
		_expect(reloaded.record.script_saved_pc, -1, "%s reload saved PC=-1" % current_case.label)
		_expect(reloaded.record.script_define_id, -1, "%s reload DEFINE=-1" % current_case.label)
	case_index += 1
	if case_index >= CASES.size():
		_finish()
		return
	OS.set_environment("SANGUO_SCENE", str(CASES[case_index].scene))
	OS.set_environment("SANGUO_X", str(CASES[case_index].x))
	OS.set_environment("SANGUO_Y", str(CASES[case_index].y))
	current_case = CASES[case_index]
	diagnostic_printed = false
	main._mount_scene(int(current_case.scene),
		Vector2(int(current_case.x), int(current_case.y)), 0)
	phase = 0
	phase_time = 0.0

func _abort_all_vms(map: MapScene) -> void:
	for entity_id in map.vm_scripts.keys().duplicate():
		var vm = map.vm_scripts.get(entity_id)
		if vm != null and is_instance_valid(vm):
			vm.abort()

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _fail(message: String) -> void:
	errors.append(message)

func _finish() -> void:
	phase = 6
	set_process(false)
	for error in errors.slice(0, 30):
		push_error(error)
	print("SETNOWDEF_STAGE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
