extends Node
## 脚本 PC 续播最小探针。
##
## 只验证复刻端已经接入的工程边界：AST 节点有稳定 WORD 游标、SetWait 按实体
## 逻辑计数完成、Nop/SetWait 保存下一条 PC、从保存 PC 进入条件分支时不重新执行条件。它不把 AST 游标
## 冒充原版字节码恢复；原版依据仍记录在 evidence/original_tks_r04_script_timing.md。

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
const ENTITY_SCENE: PackedScene = preload("res://features/world/map/entity/MapEntity.tscn")
const TEST_DEFINE_ID := 2147000000

class ScriptMapStub extends Node:
	var pcs: Array[int] = []
	var waits: Array[int] = []
	var wait_remaining := 0
	var wait_reads := 0

	func set_script_pc(_entity_id: int, pc: int, _saved_pc: int = -2) -> void:
		pcs.append(pc)

	func set_script_wait(_entity_id: int, ticks: int) -> void:
		waits.append(ticks)
		wait_remaining = ticks

	func script_wait_remaining(_entity_id: int) -> int:
		wait_reads += 1
		var current := wait_remaining
		# 探针把每次读取视作一个已完成的逻辑拍，避免依赖墙钟。
		wait_remaining = maxi(0, wait_remaining - 1)
		return current

	func lock_input(_source: Object) -> void:
		pass

	func unlock_input(_source: Object) -> void:
		pass

class TickEntityStub extends Node:
	var entity_id: int = -1
	var entity_type: int = 200
	var enabled_state: bool = true
	var record: EntityRecord
	var visible_state: bool = true
	var pickup_taken: bool = false

class RuntimeMapStub extends Node:
	var scene_id: int = 9
	var player: RuntimeEntityStub
	var runtime_entities: Array = []

	func get_runtime_entities() -> Array:
		return runtime_entities

class RuntimeEntityStub extends Node2D:
	var entity_id: int = -1
	var entity_type: int = 200
	var direction: int = 5
	var enabled_state: bool = true
	var visible_state: bool = true
	var pickup_taken: bool = false
	var record: EntityRecord

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	await _test_end_restore()
	await _test_linear_resume()
	await _test_branch_resume()
	await _test_logic_wait_resume()
	await _test_busy_tick_gate_order()
	await _test_map_chain_resume()
	_test_runtime_save_roundtrip()
	print("SCRIPT_PC_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _test_linear_resume() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 7
	var ast: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
		{"name": "SetWait", "args": [-2, 1, 1], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	vm._annotate_ast(ast, 0)
	_check("linear_pc_first", int(ast[0].pc), 0)
	_check("linear_pc_after_nop", int(ast[0].next_pc), 1)
	_check("linear_pc_after_wait", int(ast[1].next_pc), 5)
	await vm._exec_nodes(ast)
	_check("linear_wait_saved_next_pc", map.pcs.has(5), true)
	_check("linear_wait_written_ticks", map.waits.has(1), true)
	vm.queue_free()
	map.queue_free()

	var resume_map := ScriptMapStub.new()
	add_child(resume_map)
	var resume_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(resume_vm)
	resume_vm.setup(resume_map, null, null)
	resume_vm.owner_entity_id = 7
	resume_vm.script_pc = int(ast[1].pc)
	resume_vm._resume_target_pc = int(ast[1].pc)
	await resume_vm._exec_nodes(ast)
	_check("linear_resume_skips_previous_nop", not resume_map.pcs.has(0), true)
	_check("linear_resume_hits_wait_pc", resume_map.pcs.has(int(ast[1].pc)), true)
	resume_vm.queue_free()
	resume_map.queue_free()

func _test_end_restore() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 11
	vm.script_pc = 42
	vm.script_saved_pc = 7
	await vm._exec_cmd("End", [0])
	_check("end_zero_restores_pc", vm.script_pc, 7)
	_check("end_zero_clears_saved_pc", vm.script_saved_pc, -1)
	_check("end_zero_mirrors_restored_pc", map.pcs[-1], 7)
	vm.queue_free()
	map.queue_free()

func _test_map_chain_resume() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var entity: EntityRoot = ENTITY_SCENE.instantiate()
	var record_data: Dictionary = GameData.entity(305).duplicate(true)
	var record := EntityRecord.from_dict(record_data)
	entity.record = record
	entity.entity_id = record.index
	entity.entity_type = record.type
	map.entities[record.index] = entity

	# A 链从空闲态启动时，saved_PC 必须保持 -1；End(0) 不能把 0
	# 伪造成可续播的旧上下文。
	_set_record_pc(record, -1, -1)
	_set_test_define("Nop\nEnd(0)")
	map._start_script(TEST_DEFINE_ID, 305, 0)
	await _wait_map_vm(map)
	_check("a_chain_end_zero_clears_pc", record.script_pc, -1)
	_check("a_chain_end_zero_clears_saved_pc", record.script_saved_pc, -1)

	# B 链保存当前 A PC，但自身从 0 号 WORD 执行。Nop 会让出一帧，
	# 让探针同时检查启动游标和保存游标，而不是只看最终阶段。
	_set_record_pc(record, 7, -1)
	GameState.set_entity_stage(305, 1, 2)
	_set_test_define("Nop\nEnd(2)")
	map._start_script(TEST_DEFINE_ID, 305, 1)
	var context: Dictionary = map.vm_contexts.get(305, {})
	_check("b_chain_starts_at_zero", int(context.get("start_pc", -1)), 0)
	_check("b_chain_saves_a_pc", record.script_saved_pc, 7)
	await _wait_map_vm(map)
	_check("b_chain_end_restores_a_pc", record.script_pc, 7)
	_check("b_chain_end_clears_saved_pc", record.script_saved_pc, -1)
	_check("b_chain_end_advances_stage", GameState.get_entity_stage(305, 1, -1), 3)

	# B 链的重置模式同样要先恢复 A PC，再清空 B 阶段。
	_set_record_pc(record, 9, -1)
	GameState.set_entity_stage(305, 1, 2)
	_set_test_define("Nop\nEnd(5)")
	map._start_script(TEST_DEFINE_ID, 305, 1)
	await _wait_map_vm(map)
	_check("b_chain_reset_restores_a_pc", record.script_pc, 9)
	_check("b_chain_reset_clears_saved_pc", record.script_saved_pc, -1)
	_check("b_chain_reset_clears_stage", GameState.get_entity_stage(305, 1, -1), 0)

	GameData.defines.erase(TEST_DEFINE_ID)
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)
	map.queue_free()

func _test_runtime_save_roundtrip() -> void:
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		_check("runtime_save_root_required", false, true)
		return
	GameState.reset_new_game()
	var map := RuntimeMapStub.new()
	add_child(map)
	var entity := RuntimeEntityStub.new()
	entity.entity_id = 305
	entity.record = EntityRecord.from_dict(GameData.entity(305))
	entity.record.move_to(Vector2(321, 456))
	entity.record.direction = 7
	entity.direction = 7
	entity.record.script_wait_ticks = 9
	entity.record.script_tick_count = 2
	entity.record.script_pc = 123
	entity.record.script_saved_pc = 50
	entity.record.script_defunit_idx = 8
	entity.record.tick_frames = 4
	entity.record.cha_block = 1
	entity.record.raw[51] = 1
	entity.record.frame_global = GameData.cha_block_base(1) + 2
	GameState.entity_override(305)["cha_pic"] = 1
	entity.position = Vector2(321, 456)
	map.add_child(entity)
	map.player = entity
	map.runtime_entities.append(entity)
	GameState.controlled_entity = 305
	GameState.set_active_map(map)
	GameState.capture_active_map_runtime()
	var save_ok := GameState.save_native(91)
	_check("runtime_native_save", save_ok, true)
	GameState.entity_overrides.clear()
	var native_load_ok := GameState.load_native(91)
	_check("runtime_native_load", native_load_ok, true)
	var native_override: Dictionary = GameState.entity_overrides.get(305, {})
	_check("native_runtime_raw_present", native_override.get("runtime_raw", []).size(), 96)
	_check("native_runtime_wait", native_override.get("wait", -1), 9)
	_check("native_runtime_tick", native_override.get("tick", -1), 2)
	_check("native_runtime_pc", native_override.get("pc", -1), 123)
	_check("native_runtime_saved_pc", native_override.get("saved_pc", -1), 50)
	_check("native_runtime_defunit", native_override.get("defunit", -1), 8)
	_check("native_runtime_x", native_override.get("x", -1), 321)
	_check("native_runtime_y", native_override.get("y", -1), 456)
	_check("native_runtime_direction", native_override.get("dir", -1), 7)
	_check("native_runtime_cha_pic", native_override.get("cha_pic", -1), 1)
	_check("native_controlled_position", GameState.player_pos, Vector2i(321, 456))
	var restored_map: MapScene = MAP_SCENE.instantiate()
	add_child(restored_map)
	restored_map.scene_id = int(native_override.get("runtime_scene", -1))
	var restored_entity: EntityRoot = ENTITY_SCENE.instantiate()
	restored_map.entity_layer.add_child(restored_entity)
	restored_entity.setup(EntityRecord.from_dict(GameData.entity(305)),
		restored_map, restored_map.frame_sequence)
	restored_map.entities[305] = restored_entity
	restored_map._apply_entity_override(restored_entity)
	_check("remount_runtime_pc", restored_entity.record.script_pc, 123)
	_check("remount_runtime_wait", restored_entity.record.script_wait_ticks, 9)
	_check("remount_runtime_position", restored_entity.position, Vector2(321, 456))
	_check("remount_cha_pic_preserves_frame", restored_entity.record.frame_global,
		int(native_override.runtime_raw[14]))
	restored_map.queue_free()
	GameState.set_active_map(map)
	var json_save_ok := GameState.save_game(92)
	_check("runtime_json_save", json_save_ok, true)
	GameState.entity_overrides.clear()
	var json_load_ok := GameState.load_game(92)
	_check("runtime_json_load", json_load_ok, true)
	var json_override: Dictionary = GameState.entity_overrides.get(305, {})
	_check("json_runtime_raw_present", json_override.get("runtime_raw", []).size(), 96)
	_check("json_runtime_pc", json_override.get("pc", -1), 123)
	GameState.set_active_map(null)
	map.queue_free()

func _set_record_pc(record: EntityRecord, pc: int, saved_pc: int) -> void:
	record.script_pc = pc
	record.script_saved_pc = saved_pc
	if record.raw.size() > 43:
		record.raw[42] = pc
		record.raw[43] = saved_pc

func _set_test_define(body: String) -> void:
	GameData.defines[TEST_DEFINE_ID] = {"id": TEST_DEFINE_ID, "body": body}
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

func _wait_map_vm(map: MapScene) -> void:
	for _frame in range(30):
		if map.vm_scripts.is_empty():
			return
		await get_tree().process_frame
	_check("map_vm_finishes", map.vm_scripts.is_empty(), true)

func _test_logic_wait_resume() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 9
	var ast: Array = [
		{"name": "SetWait", "args": [-2, 2, 2], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	vm._annotate_ast(ast, 0)
	# `_exec_nodes()` 会在执行命令前把当前节点的下一条 WORD PC
	# 写入 `_active_next_pc`；直接调用等待函数时显式复现这一宿主状态。
	vm._active_next_pc = int(ast[0].next_pc)
	# 由宿主的逻辑计数读取模拟两个 60ms 拍；若实现错误地依赖墙钟，
	# 此探针不会提前完成或读取 wait_remaining。
	await vm._wait_ticks(2, 2, -2)
	_check("logic_wait_saved_next_pc", map.pcs.has(int(ast[0].next_pc)), true)
	_check("logic_wait_reaches_zero", map.wait_remaining, 0)
	_check("logic_wait_clears_entity", map.waits[-1], 0)
	vm.queue_free()
	map.queue_free()

func _test_busy_tick_gate_order() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var entity := TickEntityStub.new()
	entity.entity_id = 999901
	entity.record = EntityRecord.from_dict({
		"index": entity.entity_id,
		"type": 200,
		"flags": 1 | 0x10,
		"raw": [0, 0, 0, 2, 3, 1],
	})
	map.entities[entity.entity_id] = entity

	# 原版 sub_409618 先递减 d[3]，忙碌位不能冻结等待。
	map._run_auto_script_tick()
	_check("busy_wait_first_tick_decrements", entity.record.script_wait_ticks, 1)
	_check("busy_wait_first_tick_preserves_counter", entity.record.script_tick_count, 1)
	map._run_auto_script_tick()
	_check("busy_wait_reaches_zero", entity.record.script_wait_ticks, 0)
	_check("busy_wait_second_tick_preserves_counter", entity.record.script_tick_count, 1)

	# 等待结束后仍先累计 d[5]；未达到 d[4] 时不进入 busy 分支。
	map._run_auto_script_tick()
	_check("busy_tick_accumulates_before_branch", entity.record.script_tick_count, 2)
	map._run_auto_script_tick()
	_check("busy_tick_resets_at_limit", entity.record.script_tick_count, 0)
	_check("busy_entity_does_not_start_vm", map.vm_scripts.is_empty(), true)

	# 禁用实体不应消耗 wait/tick，也不应启动脚本。
	entity.enabled_state = false
	entity.record.script_wait_ticks = 2
	entity.record.script_tick_count = 0
	map._run_auto_script_tick()
	_check("disabled_entity_preserves_wait", entity.record.script_wait_ticks, 2)
	_check("disabled_entity_preserves_tick", entity.record.script_tick_count, 0)

	map.queue_free()

func _test_branch_resume() -> void:
	GameState.reset_new_game()
	GameState.set_flag(1, 1)
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 8
	var body: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
		{"name": "End", "args": [0], "body": null, "else_body": []},
	]
	var else_body: Array = [
		{"name": "SetWait", "args": [-2, 0, 0], "body": null, "else_body": []},
	]
	var ast: Array = [{
		"name": "CheckFlag", "args": [1, 1, 0],
		"body": body, "else_body": else_body,
	}]
	vm._annotate_ast(ast, 0)
	var saved_pc := int(body[0].pc)
	GameState.set_flag(1, 0)
	vm.script_pc = saved_pc
	vm._resume_target_pc = saved_pc
	await vm._exec_nodes(ast)
	_check("branch_resume_keeps_saved_path", map.pcs.has(saved_pc), true)
	_check("branch_resume_does_not_take_else", not map.waits.has(0), true)
	vm.queue_free()
	map.queue_free()

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
