extends Node
## 脚本 PC 续播最小探针。
##
## 验证 AST WORD 游标、原版 SetWait/WaitWalk 的目标与 PC 语义、实体逻辑拍门控，
## 以及从保存 PC 进入条件分支时不重新执行条件。它不把 AST 游标
## 冒充原版字节码恢复；原版依据仍记录在 evidence/original_tks_r04_script_timing.md。

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
const ENTITY_SCENE: PackedScene = preload("res://features/world/map/entity/MapEntity.tscn")
const TEST_DEFINE_ID := 2147000000

class ScriptMapStub extends Node:
	var pcs: Array[int] = []
	var waits: Array[int] = []
	var wait_entities: Array[int] = []
	var wait_remaining := 0
	var wait_reads := 0
	var entities: Dictionary = {}
	var player: EntityRoot

	func set_script_pc(_entity_id: int, pc: int, _saved_pc: int = -2) -> void:
		pcs.append(pc)

	func set_script_wait(_entity_id: int, ticks: int) -> void:
		wait_entities.append(_entity_id)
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

class BattleUiStub extends Node:
	var open_count := 0

	func open(_battle_id: int) -> int:
		open_count += 1
		return 1

class MiniGameUiStub extends Node:
	var open_count := 0

	func open(_game_type: int) -> int:
		open_count += 1
		return 1

class EndingUiStub extends Node:
	signal closed
	var opened := false
	var ending_id := -1

	func show_ending(value: int) -> void:
		opened = true
		ending_id = value
		await closed

	func close() -> void:
		closed.emit()

class MenuDialogueStub extends Control:
	signal choice_selected(index: int)

	func show_choice(_text: String, _options: Array) -> int:
		show()
		return await choice_selected

	func choose(index: int) -> void:
		choice_selected.emit(index)

var checks := 0
var errors: Array[String] = []
var talk_command_complete := false
var redraw_draw_count := 0
var redraw_process_count := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not InputMap.has_action("skip_cutscene"):
		InputMap.add_action("skip_cutscene")
	call_deferred("_run")

func _process(_delta: float) -> void:
	redraw_process_count += 1

func _run() -> void:
	await _test_end_restore()
	await _test_linear_resume()
	await _test_branch_resume()
	await _test_original_branch_layout()
	await _test_battle_minigame_resume()
	await _test_abort_dispatch_wait()
	await _test_waitwalk_invalid_target()
	await _test_waitwalk_invalid_dispatch()
	await _test_interpreter_error_returns()
	await _test_the_end_ui_wait()
	await _test_ending_video_playback()
	await _test_ending_video_cancel()
	await _test_logic_wait_resume()
	await _test_redraw_semantics()
	await _test_redraw_dispatch_gates()
	await _test_end_dispatch_boundaries()
	await _test_wait_command_semantics()
	await _test_waitwalk_sync_loop()
	await _test_sync_command_dispatch_return()
	await _test_sync_command_yield_return()
	await _test_busy_tick_gate_order()
	await _test_talk_a_pool()
	await _test_talk_b_pool()
	await _test_menu_talk_nested_refresh()
	await _test_map_chain_resume()
	await _test_native_defunit_guard()
	_test_runtime_save_roundtrip()
	_test_legacy_native_pc_export()
	await get_tree().process_frame
	await get_tree().process_frame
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
	entity.enabled_state = true
	record.enabled = true
	record.tick_frames = 1
	record.script_wait_ticks = 0
	entity.entity_id = record.index
	entity.entity_type = record.type
	map.entity_layer.add_child(entity)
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

func _test_native_defunit_guard() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var entity: EntityRoot = ENTITY_SCENE.instantiate()
	entity.record = EntityRecord.from_dict(GameData.entity(1001).duplicate(true))
	entity.enabled_state = true
	entity.record.enabled = true
	entity.record.tick_frames = 1
	entity.record.script_wait_ticks = 0
	entity.entity_id = 1001
	entity.entity_type = entity.record.type
	map.entity_layer.add_child(entity)
	map.entities[1001] = entity
	GameState.set_entity_stage(1001, 0, 1)
	var defunit := GameData.entity_stage_defunit_index(1001, 0, 1)
	_check("native_guard_uses_real_defunit_mapping", defunit, 116)
	_set_test_define("Nop\nNop\nEnd(0)")
	for matches_current in [true, false]:
		# native-only 没有复刻端 DEFINE 字段，必须靠持久化的 d44 校验 PC。
		entity.record.script_define_id = -1
		entity.record.script_defunit_idx = defunit if matches_current else defunit + 1
		_set_record_pc(entity.record, 1, -1)
		map._start_script(TEST_DEFINE_ID, 1001, 0)
		var context: Dictionary = map.vm_contexts.get(1001, {})
		_check("native_guard_start_pc_matches_%s" % matches_current,
			int(context.get("start_pc", -1)), 1 if matches_current else 0)
		_check("native_guard_saved_pc_matches_%s" % matches_current,
			int(context.get("saved_pc", -2)), -1)
		await _wait_map_vm(map)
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
	entity.record.script_define_id = TEST_DEFINE_ID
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
	_check("native_runtime_pc_layout", native_override.get("script_pc_layout", -1),
		ScriptVM.PC_LAYOUT_ORIGINAL)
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
	_check("json_runtime_script_define", json_override.get("script_define_id", -1),
		TEST_DEFINE_ID)
	_check("json_runtime_pc_layout", json_override.get("script_pc_layout", -1),
		ScriptVM.PC_LAYOUT_ORIGINAL)
	var json_restored_map: MapScene = MAP_SCENE.instantiate()
	add_child(json_restored_map)
	json_restored_map.scene_id = int(json_override.get("runtime_scene", -1))
	var json_restored_entity: EntityRoot = ENTITY_SCENE.instantiate()
	json_restored_map.entity_layer.add_child(json_restored_entity)
	json_restored_entity.setup(EntityRecord.from_dict(GameData.entity(305)),
		json_restored_map, json_restored_map.frame_sequence)
	json_restored_map.entities[305] = json_restored_entity
	json_restored_map._apply_entity_override(json_restored_entity)
	_check("remount_json_script_define",
		json_restored_entity.record.script_define_id, TEST_DEFINE_ID)
	var legacy_override := json_override.duplicate(true)
	legacy_override.erase("script_pc_layout")
	json_restored_map._apply_runtime_override(json_restored_entity, legacy_override)
	_check("unversioned_replica_json_keeps_legacy_pc_layout",
		json_restored_entity.record.script_pc_layout, ScriptVM.PC_LAYOUT_LEGACY)
	legacy_override["script_pc_layout"] = ScriptVM.PC_LAYOUT_ORIGINAL
	json_restored_map._apply_runtime_override(json_restored_entity, legacy_override)
	_check("versioned_json_uses_original_pc_layout",
		json_restored_entity.record.script_pc_layout, ScriptVM.PC_LAYOUT_ORIGINAL)
	json_restored_map.queue_free()
	GameState.set_active_map(null)
	map.queue_free()

func _test_legacy_native_pc_export() -> void:
	GameState.reset_new_game()
	var define_id := TEST_DEFINE_ID + 5
	var saved_define_id := GameData.entity_stage_define(1001, 0, 1)
	_check("legacy_export_saved_a_define_found", saved_define_id > 0, true)
	if saved_define_id <= 0:
		return
	var saved_define: Dictionary = GameData.defines[saved_define_id].duplicate(true)
	var source := "CheckFlag(1,1,0){Nop}Else{Nop}\nEnd(0)"
	GameData.defines[define_id] = {"body": source}
	GameData.defines[saved_define_id] = {"body": source}
	ScriptVM._ast_cache.erase(saved_define_id)
	var raw: Array = GameData.entity(1001).raw.duplicate()
	raw[42] = 6
	raw[43] = 7
	raw[44] = GameData.entity_stage_defunit_index(1001, 0, 1)
	var override := GameState.entity_override(1001)
	override.merge({"runtime_raw": raw, "runtime_scene": int(raw[1]), "pc": 6, "saved_pc": 7,
		"script_define_id": define_id, "script_pc_layout": ScriptVM.PC_LAYOUT_LEGACY,
		"cur_a": 1}, true)
	_check("legacy_pc_to_original_else_body", ScriptVM.original_pc_from_legacy(define_id, 6), 8)
	_check("legacy_pc_to_original_end", ScriptVM.original_pc_from_legacy(define_id, 7), 9)
	_check("legacy_native_export_saved", GameState.save_game(93), true)
	_check("legacy_export_keeps_live_pc", int(override.pc), 6)
	_check("legacy_export_keeps_live_raw", int(override.runtime_raw[42]), 6)
	var segments := TKSSaveCodec.load_sav(GameState.native_save_path(93))
	var mats: PackedByteArray = segments.get("tkmats", PackedByteArray())
	var offset := 1001 * GameState.TKMAT_RECORD_SIZE
	_check("legacy_export_native_current_pc", mats.decode_s32(offset + 42 * 4), 8)
	_check("legacy_export_native_saved_a_pc", mats.decode_s32(offset + 43 * 4), 9)
	_check("legacy_json_reload", GameState.load_game(93), true)
	var restored: Dictionary = GameState.entity_overrides.get(1001, {})
	_check("legacy_json_keeps_old_pc", int(restored.get("pc", -1)), 6)
	_check("legacy_json_keeps_layout_tag", int(restored.get("script_pc_layout", -1)), ScriptVM.PC_LAYOUT_LEGACY)
	_check("legacy_native_reload", GameState.load_native(93), true)
	restored = GameState.entity_overrides.get(1001, {})
	_check("legacy_native_loads_converted_pc", int(restored.get("pc", -1)), 8)
	_check("legacy_native_loads_converted_saved_pc", int(restored.get("saved_pc", -1)), 9)
	_check("legacy_native_loads_original_layout", int(restored.get("script_pc_layout", -1)), ScriptVM.PC_LAYOUT_ORIGINAL)
	GameData.defines.erase(define_id)
	GameData.defines[saved_define_id] = saved_define
	ScriptVM._ast_cache.erase(define_id)
	ScriptVM._ast_cache.erase(saved_define_id)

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
		map._run_auto_script_tick(false)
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
	await vm._set_wait([-2, 2, 2])
	_check("logic_wait_saved_next_pc", map.pcs.has(int(ast[0].next_pc)), true)
	_check("logic_wait_reaches_zero", map.wait_remaining, 0)
	_check("logic_wait_only_writes_requested_count", map.waits, [2])
	vm.queue_free()
	map.queue_free()

func _test_redraw_semantics() -> void:
	var renders := DisplayServer.get_name() != "headless"
	if renders:
		RenderingServer.frame_post_draw.connect(_count_redraw_draw)
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	map.set_process(false)
	var entity: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(entity)
	var raw: Array = []
	raw.resize(96)
	raw.fill(0)
	raw[0] = 200
	raw[3] = 9
	raw[4] = 20
	raw[5] = 7
	entity.setup(EntityRecord.from_dict({
		"index": 999902, "type": 200, "raw": raw,
	}), map, map.frame_sequence)
	map.entities[999902] = entity
	for frames in [-1, 0, 1, 3]:
		var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
		add_child(vm)
		vm.setup(map, null, null)
		vm.owner_entity_id = 999902
		var ast: Array = [
			{"name": "Redraw", "args": [frames], "body": null, "else_body": []},
			{"name": "Fix", "args": [0], "body": null, "else_body": []},
		]
		vm._annotate_ast(ast, 0)
		var result := {"done": false}
		# A zero timer resumes after node processing, including without a renderer.
		await get_tree().create_timer(0.0).timeout
		var first_process := redraw_process_count
		var first_draw := redraw_draw_count
		if renders:
			# Start after drawing to expose a resume at the next pre-process signal.
			await RenderingServer.frame_post_draw
			first_draw = redraw_draw_count
		var task := func() -> void:
			await vm._exec_nodes(ast)
			result.done = true
			result.draw_count = redraw_draw_count
			result.process_count = redraw_process_count
		var started_at := Time.get_ticks_msec()
		MapScene._logic_frame_stamp_msec = started_at
		task.call()
		_check("redraw_%d_waits_for_update" % frames, result.done, false)
		_check("redraw_%d_keeps_current_pc" % frames, entity.record.script_pc, 0)
		while not result.done and Time.get_ticks_msec() - started_at < 1500:
			await get_tree().process_frame
		var elapsed := Time.get_ticks_msec() - started_at
		if not result.done:
			vm.abort()
			await get_tree().process_frame
		_check("redraw_%d_disabled_owner_completes" % frames, result.done, true)
		_check("redraw_%d_preserves_entity_wait" % frames, entity.record.script_wait_ticks, 9)
		_check("redraw_%d_preserves_entity_tick" % frames, entity.record.script_tick_count, 7)
		_check("redraw_%d_advances_pc_after_return" % frames, entity.record.script_pc, 4)
		_check("redraw_%d_processes_before_next_command" % frames,
			int(result.get("process_count", first_process)) > first_process, true)
		if frames == 3:
			_check("redraw_three_has_two_60ms_gaps", elapsed >= 120, true)
		if renders:
			_check("redraw_%d_draws_before_next_command" % frames,
				int(result.get("draw_count", first_draw)) > first_draw, true)
		vm.queue_free()
	var abort_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(abort_vm)
	abort_vm.setup(map, null, null)
	abort_vm.owner_entity_id = 999902
	var abort_ast: Array = [
		{"name": "Redraw", "args": [70], "body": null, "else_body": []},
		{"name": "Nop", "args": [], "body": null, "else_body": []},
	]
	abort_vm._annotate_ast(abort_ast, 0)
	var aborted_result := {"done": false}
	var abort_task := func() -> void:
		await abort_vm._exec_nodes(abort_ast)
		aborted_result.done = true
	abort_task.call()
	await get_tree().process_frame
	abort_vm.abort()
	for _frame in 3:
		await get_tree().process_frame
	_check("redraw_abort_exits_promptly", aborted_result.done, true)
	_check("redraw_abort_keeps_current_pc", entity.record.script_pc, 0)
	_check("redraw_abort_preserves_wait", entity.record.script_wait_ticks, 9)
	_check("redraw_abort_preserves_tick", entity.record.script_tick_count, 7)
	_check("redraw_abort_releases_dispatch_mode", map._redraw_scripts.is_empty(), true)
	abort_vm.queue_free()
	# A tool host without a MapScene must use the same clock and PC contract.
	var tool_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(tool_vm)
	tool_vm.script_pc = 8
	await tool_vm._redraw(0)
	_check("redraw_without_map_keeps_pc", tool_vm.script_pc, 8)
	tool_vm.queue_free()
	var shared_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(shared_vm)
	shared_vm.setup(map, null, null)
	MapScene._logic_frame_stamp_msec = Time.get_ticks_msec() - 120
	var stale_stamp := MapScene._logic_frame_stamp_msec
	await shared_vm._redraw(1)
	_check("redraw_first_pass_preserves_shared_timestamp",
		MapScene._logic_frame_stamp_msec, stale_stamp)
	await shared_vm._redraw(2)
	_check("redraw_later_pass_updates_shared_timestamp",
		MapScene._logic_frame_stamp_msec > stale_stamp, true)
	_check("redraw_shared_stamp_gates_normal_loop", map.claim_logic_frame(
		MapScene._logic_frame_stamp_msec + 59), false)
	shared_vm.queue_free()
	map.queue_free()
	if renders:
		RenderingServer.frame_post_draw.disconnect(_count_redraw_draw)

func _count_redraw_draw() -> void:
	redraw_draw_count += 1

func _redraw_gate_entity(map: MapScene, id: int, flags: int,
		wait_ticks: int = 0, tick_limit: int = 1, tick_count: int = 0,
		pc: int = 0) -> EntityRoot:
	var entity: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(entity)
	var raw: Array = []
	raw.resize(96)
	raw.fill(0)
	raw[0] = 200
	raw[2] = flags
	raw[3] = wait_ticks
	raw[4] = tick_limit
	raw[5] = tick_count
	raw[42] = pc
	entity.record = EntityRecord.from_dict({
		"index": id, "type": 200, "flags": flags, "raw": raw,
	})
	entity.entity_id = id
	entity.entity_type = 200
	entity.enabled_state = (flags & 1) != 0
	map.entities[id] = entity
	return entity

func _test_redraw_dispatch_gates() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	map.set_process(false)
	var normal := _redraw_gate_entity(map, 999910, 1)
	var allowed := _redraw_gate_entity(map, 999911, 1 | 0x10000000)
	var blocked := _redraw_gate_entity(map, 999912, 1 | 0x10000000 | 0x20)
	var busy := _redraw_gate_entity(map, 999913, 1 | 0x10000000 | 0x10)
	var disabled := _redraw_gate_entity(map, 999914, 0x10000000, 2, 4, 3)
	var waiting := _redraw_gate_entity(map, 999915, 1 | 0x10000000, 2, 1, 3)
	var slow := _redraw_gate_entity(map, 999916, 1 | 0x10000000, 0, 3, 1)
	var no_context := _redraw_gate_entity(map, 999917, 1 | 0x10000000, 0, 1, 0, -1)
	var layer_bit := _redraw_gate_entity(map, 999918, 1 | 0x1000)
	var scripted := _redraw_gate_entity(map, 1001, 1 | 0x10000000, 0, 1, 0, -1)
	var old_stage := map._current_stage(1001, 0)
	GameState.set_entity_stage(1001, 0, 1)
	var define_id := map._current_define_for_chain(1001, 0)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_flag := GameState.get_flag(65431)
	GameState.set_flag(65431, 0)
	GameData.defines[define_id] = {"id": define_id, "body": "AddFlag(65431,1)\nEnd(0)"}
	ScriptVM._ast_cache.erase(define_id)
	var source: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(source)
	source.setup(map, null, null)
	source.owner_entity_id = normal.entity_id
	map.input_locked = true
	var stamp_before := MapScene._logic_frame_stamp_msec
	var state := {"done": false}
	var task := func() -> void:
		await source._redraw(3)
		state.done = true
	task.call()
	_check("redraw_enters_special_dispatch_mode", map._redraw_scripts.has(source), true)
	var wait_after_first_pass := waiting.record.script_wait_ticks
	var revision_after_first_pass := map.script_dispatch_revision(allowed.entity_id)
	map._run_auto_scripts(1.2)
	map._run_auto_script_tick()
	_check("redraw_suppresses_normal_wait_ticks", waiting.record.script_wait_ticks, wait_after_first_pass)
	_check("redraw_suppresses_normal_dispatch", map.script_dispatch_revision(allowed.entity_id),
		revision_after_first_pass)
	_check("redraw_does_not_accumulate_normal_catchup",
		MapScene._logic_frame_stamp_msec, stamp_before)
	var started_at := Time.get_ticks_msec()
	while not state.done and Time.get_ticks_msec() - started_at < 1500:
		await get_tree().process_frame
	if not state.done:
		source.abort()
		for _frame in 3:
			await get_tree().process_frame
	_check("redraw_dispatch_completes", state.done, true)
	_check("redraw_releases_special_dispatch_mode", map._redraw_scripts.is_empty(), true)
	_check("redraw_requires_bit28", map.script_dispatch_revision(normal.entity_id), 0)
	_check("redraw_allows_bit28_with_live_pc", map.script_dispatch_revision(allowed.entity_id), 3)
	_check("redraw_bit12_does_not_substitute_bit28", map.script_dispatch_revision(layer_bit.entity_id), 0)
	_check("redraw_0x20_blocks_dispatch", map.script_dispatch_revision(blocked.entity_id), 0)
	_check("redraw_0x20_consumes_tick_before_blocking", blocked.record.script_tick_count, 0)
	_check("redraw_busy_blocks_dispatch", map.script_dispatch_revision(busy.entity_id), 0)
	_check("redraw_busy_consumes_tick_before_branch", busy.record.script_tick_count, 0)
	_check("redraw_disabled_preserves_wait", disabled.record.script_wait_ticks, 2)
	_check("redraw_disabled_preserves_tick", disabled.record.script_tick_count, 3)
	_check("redraw_wait_decrements_once_per_pass", waiting.record.script_wait_ticks, 0)
	_check("redraw_wait_resumes_on_following_pass", map.script_dispatch_revision(waiting.entity_id), 1)
	_check("redraw_tick_limit_dispatch_count", map.script_dispatch_revision(slow.entity_id), 1)
	_check("redraw_tick_limit_preserves_remainder", slow.record.script_tick_count, 1)
	_check("redraw_negative_pc_without_A_does_not_dispatch",
		map.script_dispatch_revision(no_context.entity_id), 0)
	_check("redraw_starts_real_A_chain_each_pass", GameState.get_flag(65431), 3)
	_check("redraw_A_chain_returns_to_idle_pc", scripted.record.script_pc, -1)
	map._run_auto_script_tick()
	_check("normal_dispatch_resumes_after_redraw", map.script_dispatch_revision(normal.entity_id), 1)
	_check("normal_dispatch_does_not_use_redraw_0x20_gate",
		map.script_dispatch_revision(blocked.entity_id), 1)
	_check("normal_dispatch_executes_A_after_redraw", GameState.get_flag(65431), 4)
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(1001, 0, old_stage)
	GameState.set_flag(65431, old_flag)
	map.queue_free()

func _test_end_dispatch_boundaries() -> void:
	var define_id: int = GameData.entity_stage_define(1001, 0, 1)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_stages := []
	for chain in 3:
		old_stages.append(GameState.get_entity_stage(1001, chain, -1))
	var old_flag := GameState.get_flag(65430)
	for redraw in [false, true]:
		for yielded in [false, true]:
			for mode in [-7, -6, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5, 6, 7]:
				var label := "end_%d_%s_%s" % [mode,
					"redraw" if redraw else "normal", "yield" if yielded else "direct"]
				var map: MapScene = MAP_SCENE.instantiate()
				add_child(map)
				map.set_process(false)
				var owner := _redraw_gate_entity(map, 1001, 1 | 0x10000000,
					0, 1, 0, -1)
				var follower := _redraw_gate_entity(map, 999919, 1 | 0x10000000,
					2, 1, 0, -1)
				for chain in 3:
					GameState.set_entity_stage(1001, chain, 1)
				GameState.set_flag(65430, 0)
				var body := "AddFlag(65430,1)\nEnd(%d)" % mode
				if yielded:
					body = "SetWait(-2,0,0)\n" + body
				GameData.defines[define_id] = {"id": define_id, "body": body}
				ScriptVM._ast_cache.erase(define_id)
				map._run_auto_script_tick(true, redraw)
				if yielded:
					for _frame in 2:
						await get_tree().process_frame
					_check(label + "_waits_for_entity_dispatch", GameState.get_flag(65430), 0)
					_check(label + "_yield_allows_later_entity", follower.record.script_wait_ticks, 1)
					map._run_auto_script_tick(true, redraw)
				var interrupts: bool = mode < 0 or mode > 6
				var expected_wait: int = (1 if yielded else 2) if interrupts \
					else (0 if yielded else 1)
				_check(label + "_later_entity_wait", follower.record.script_wait_ticks, expected_wait)
				_check(label + "_command_runs_once", GameState.get_flag(65430), 1)
				if absi(mode) <= 6:
					_check(label + "_restores_pc", owner.record.script_pc, -1)
					_check(label + "_clears_saved_pc", owner.record.script_saved_pc, -1)
					if mode != 0:
						var decoded := absi(mode)
						var chain := (decoded - 1) % 3
						var maximum := GameData.entity_max_stage(1001, chain)
						var expected_stage := 0 if decoded >= 4 or maximum < 2 else 2
						_check(label + "_stage_update", map._current_stage(1001, chain), expected_stage)
				else:
					_check(label + "_invalid_keeps_current_pc", owner.record.script_pc, 7 if yielded else 3)
				map.queue_free()
				await get_tree().process_frame
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	for chain in 3:
		GameState.set_entity_stage(1001, chain, old_stages[chain])
	GameState.set_flag(65430, old_flag)

func _test_wait_command_semantics() -> void:
	# 原版 SetWait：外部实体只写目标 d[3]，当前脚本继续执行；自身目标才让出 PC。
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 7
	vm._active_next_pc = 4
	await vm._set_wait([99, 2, 2])
	_check("setwait_external_writes_target", map.waits[-1], 2)
	_check("setwait_external_resolves_entity", map.wait_entities[-1], 99)
	_check("setwait_external_does_not_yield_pc", not map.pcs.has(4), true)
	vm.queue_free()
	map.queue_free()
	var main_map: MapScene = MAP_SCENE.instantiate()
	add_child(main_map)
	var busy_target: EntityRoot = ENTITY_SCENE.instantiate()
	main_map.entity_layer.add_child(busy_target)
	var raw: Array = []
	raw.resize(96)
	raw.fill(0)
	raw[0] = 200
	raw[2] = 1
	raw[4] = 2
	raw[5] = 1
	raw[9] = 0
	raw[10] = 20
	raw[11] = 20
	raw[13] = 5
	var record := EntityRecord.from_dict({
		"index": 999901, "type": 200, "flags": 1, "raw": raw,
	})
	busy_target.setup(record, main_map, main_map.frame_sequence)
	main_map.entities[999901] = busy_target
	var self_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(self_vm)
	self_vm.setup(main_map, null, null)
	self_vm.owner_entity_id = 999901
	self_vm.script_pc = 0
	self_vm._active_next_pc = 4
	var resumed := {"done": false}
	var wait_task := func() -> void:
		await self_vm._set_wait([-2, 1, 1])
		resumed.done = true
	wait_task.call()
	await get_tree().process_frame
	_check("setwait_self_saves_next_pc", self_vm.script_pc, 4)
	_check("setwait_preserves_tick_accumulator", busy_target.record.script_tick_count, 1)
	_check("setwait_self_not_resumed_during_countdown", not resumed.done, true)
	# 原版 409618 最外层 flags bit0：禁用期间连已经挂起的 VM 也冻结，
	# PC/saved_PC 与 wait/tick 都保留，重新 Enable 后才从原门槛继续。
	busy_target.set_entity_enabled(false)
	var saved_pc_before := busy_target.record.script_saved_pc
	for _tick in 3:
		main_map._run_auto_script_tick()
	await get_tree().process_frame
	_check("disabled_running_vm_preserves_wait", busy_target.record.script_wait_ticks, 1)
	_check("disabled_running_vm_preserves_tick", busy_target.record.script_tick_count, 1)
	_check("disabled_running_vm_preserves_pc", busy_target.record.script_pc, 4)
	_check("disabled_running_vm_preserves_saved_pc", busy_target.record.script_saved_pc, saved_pc_before)
	_check("disabled_running_vm_no_dispatch", main_map.script_dispatch_revision(999901), 0)
	_check("disabled_running_vm_does_not_finish", resumed.done, false)
	busy_target.set_entity_enabled(true)
	main_map._run_auto_script_tick()
	_check("setwait_decrement_does_not_dispatch", main_map.script_dispatch_revision(999901), 0)
	_check("setwait_countdown_preserves_tick", busy_target.record.script_tick_count, 1)
	main_map._run_auto_script_tick()
	_check("setwait_resumes_at_dispatch_gate", main_map.script_dispatch_revision(999901), 1)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("setwait_self_resumed_after_tick_gate", resumed.done, true)
	_check("setwait_self_kept_next_pc", self_vm.script_pc, 4)
	self_vm.queue_free()
	main_map.queue_free()

	# WaitWalk(flag=0) 保存当前命令 PC；busy 清除后才推进到 next_pc。
	var walk_map := ScriptMapStub.new()
	add_child(walk_map)
	var target: EntityRoot = ENTITY_SCENE.instantiate()
	add_child(target)
	var walk_raw: Array = []
	walk_raw.resize(96)
	walk_raw.fill(0)
	walk_raw[0] = 200
	walk_raw[2] = 0x11
	target.record = EntityRecord.from_dict({
		"index": 308, "type": 200, "flags": 0x11, "raw": walk_raw,
	})
	target.entity_id = 308
	target.entity_type = 200
	target.position = Vector2(20, 20)
	target.record.walk_target = Vector2i(30, 20)
	target.moving = true
	walk_map.player = target
	walk_map.entities[308] = target
	var walk_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(walk_vm)
	walk_vm.setup(walk_map, null, null)
	walk_vm.owner_entity_id = 7
	walk_vm.script_pc = 6
	walk_vm._active_next_pc = 9
	var wait_state := {"done": false}
	var walk_task = func() -> void:
		await walk_vm._wait_walk([308, 0])
		wait_state.done = true
	walk_task.call()
	await get_tree().process_frame
	_check("waitwalk_busy_keeps_current_pc", walk_map.pcs.has(6), true)
	_check("waitwalk_busy_not_done", not wait_state.done, true)
	target.record.busy = false
	await get_tree().process_frame
	await get_tree().process_frame
	_check("waitwalk_after_busy_advances_pc", walk_map.pcs.has(9), true)
	_check("waitwalk_after_busy_done", wait_state.done, true)
	await walk_vm._exec_cmd("SetWalk", [-1, 40, 50])
	_check("setwalk_player_sentinel_resolves", target.record.walk_target, Vector2i(40, 50))
	_check("setwalk_sets_busy_flag", target.record.busy, true)
	_check("setwalk_mirrors_busy_to_raw", int(target.record.raw[2]) & 0x10, 0x10)
	_check("setwalk_persists_target_raw", Vector2i(target.record.raw[56], target.record.raw[57]),
		Vector2i(40, 50))
	var flag_one_state := {"done": false}
	var flag_one_task = func() -> void:
		await walk_vm._wait_walk([308, 1])
		flag_one_state.done = true
	flag_one_task.call()
	await get_tree().process_frame
	_check("waitwalk_flag_one_keeps_pc_while_moving", walk_map.pcs.has(6), true)
	target.set_map_position(Vector2(40, 50))
	target.stop_walk()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("waitwalk_flag_one_reached_target", flag_one_state.done, true)
	_check("waitwalk_flag_one_advances_pc", walk_map.pcs.has(9), true)
	target.record.walk_target = Vector2i(30, 20)
	target.position = Vector2(20, 20)
	target.record.busy = true
	target.moving = true
	walk_map.pcs.clear()
	walk_vm.script_pc = 12
	walk_vm._active_next_pc = 15
	var retry_state := {"done": false}
	var retry_task = func() -> void:
		await walk_vm._wait_walk([308, 1])
		retry_state.done = true
	retry_task.call()
	await get_tree().process_frame
	_check("waitwalk_flag_one_stop_keeps_current_pc", walk_map.pcs.has(12), true)
	_check("waitwalk_flag_one_stop_waits_for_busy_clear", not retry_state.done, true)
	target.stop_walk()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("waitwalk_flag_one_stop_releases_off_target", retry_state.done, true)
	_check("waitwalk_flag_one_stop_advances_pc", walk_map.pcs.has(15), true)
	_check("waitwalk_flag_one_stop_keeps_position", target.position, Vector2(20, 20))
	_check("checkteam_word_length_matches_defcmd",
		walk_vm._command_word_length("CheckTeam", [5, 6, -2]), 5)
	var checkteam_ast: Array = [
		{"name": "CheckTeam", "args": [5, 6, -2],
			"body": [{"name": "Nop", "args": [], "body": null, "else_body": []}],
			"else_body": []},
	]
	walk_vm._annotate_ast(checkteam_ast, 0)
	_check("checkteam_body_starts_after_five_words",
		int(checkteam_ast[0].body_start_pc), 5)
	walk_vm.queue_free()
	target.queue_free()
	walk_map.queue_free()

func _test_waitwalk_sync_loop() -> void:
	var renders := DisplayServer.get_name() != "headless"
	if renders:
		RenderingServer.frame_post_draw.connect(_count_redraw_draw)
	for kind in ["idle", "busy", "disabled"]:
		var map: MapScene = MAP_SCENE.instantiate()
		add_child(map)
		map.set_process(false)
		map.map_size = Vector2(640, 480)
		var target := _redraw_gate_entity(map, 5990, 0 if kind == "disabled" else 1,
			1 if kind != "idle" else 0)
		target.map = map
		target.record.raw[50] = 4
		target.set_map_position(Vector2(100, 100))
		if kind != "idle":
			target.walk_to(108, 100)
		var observer := _redraw_gate_entity(map, 5991, 1, 6)
		var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
		map.add_child(vm)
		vm.setup(map, null, null)
		vm.owner_entity_id = target.entity_id
		var ast: Array = [
			{"name": "WaitWalk", "args": [target.entity_id, 1], "body": null, "else_body": []},
			{"name": "Fix", "args": [0], "body": null, "else_body": []},
		]
		vm._annotate_ast(ast, 0)
		var state := {"done": false, "draws": redraw_draw_count, "processes": redraw_process_count}
		var task := func() -> void:
			await vm._exec_nodes(ast)
			state.done = true
			state.draws = redraw_draw_count
			state.processes = redraw_process_count
		if renders:
			await RenderingServer.frame_post_draw
		var first_draw := redraw_draw_count
		var first_process := redraw_process_count
		var started_at := Time.get_ticks_msec()
		MapScene._logic_frame_stamp_msec = started_at
		task.call()
		var label: String = "waitwalk_sync_" + kind
		_check(label + "_enters_special_loop", map._redraw_scripts.has(vm), true)
		_check(label + "_waits_for_draw", state.done, false)
		_check(label + "_keeps_command_pc", target.record.script_pc, 0)
		_check(label + "_first_pass_updates_world", observer.record.script_wait_ticks, 5)
		_check(label + "_first_pass_preserves_stamp", MapScene._logic_frame_stamp_msec, started_at)
		if kind != "idle":
			_check(label + "_first_pass_keeps_position", target.position, Vector2(100, 100))
			_check(label + "_first_pass_wait_gate", target.record.script_wait_ticks,
				1 if kind == "disabled" else 0)
		map._run_auto_script_tick()
		_check(label + "_suppresses_normal_loop", observer.record.script_wait_ticks, 5)
		if kind == "disabled":
			while Time.get_ticks_msec() - started_at < 130:
				await get_tree().process_frame
			_check(label + "_disabled_stays_busy", target.record.busy, true)
			_check(label + "_disabled_preserves_position", target.position, Vector2(100, 100))
			_check(label + "_disabled_preserves_wait", target.record.script_wait_ticks, 1)
			_check(label + "_does_not_return_early", state.done, false)
			vm.abort()
		while not state.done and Time.get_ticks_msec() - started_at < 1500:
			await get_tree().process_frame
		if not state.done:
			vm.abort()
			for _frame in 3:
				await get_tree().process_frame
		_check(label + "_returns", state.done, true)
		_check(label + "_releases_special_loop", map._redraw_scripts.is_empty(), true)
		_check(label + "_pc_after_return", target.record.script_pc, 0 if kind == "disabled" else 5)
		_check(label + "_processes_before_return", int(state.processes) > first_process, true)
		if renders:
			_check(label + "_draws_before_return", int(state.draws) > first_draw, true)
		if kind == "busy":
			_check(label + "_finishes_from_sync_updates", target.record.busy, false)
			_check(label + "_reaches_target", target.position, Vector2(108, 100))
			_check(label + "_shares_60ms_stamp", MapScene._logic_frame_stamp_msec > started_at, true)
			_check(label + "_has_two_tick_gaps", Time.get_ticks_msec() - started_at >= 120, true)
		map.queue_free()
		await get_tree().process_frame
	if renders:
		RenderingServer.frame_post_draw.disconnect(_count_redraw_draw)

func _test_sync_command_dispatch_return() -> void:
	var old_stage := GameState.get_entity_stage(1001, 0, GameData.entity_raw_value(1001, 33))
	var define_id := GameData.entity_stage_define(1001, 0, 1)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_flag := GameState.get_flag(65429)
	for command in ["Redraw(1)", "WaitWalk(-1,1)"]:
		for mode in [0, -1]:
			for resumed in [false, true]:
				var map: MapScene = MAP_SCENE.instantiate()
				add_child(map)
				map.set_process(false)
				var owner := _redraw_gate_entity(map, 1001, 1, 0, 1, 0, -1)
				var follower := _redraw_gate_entity(map, 999932, 1, 5)
				var target := _redraw_gate_entity(map, 999933, 1)
				map.player = target
				GameState.set_entity_stage(1001, 0, 1)
				GameState.set_flag(65429, 0)
				GameData.defines[define_id] = {"id": define_id,
					"body": ("Nop\n" if resumed else "") + command
						+ "\nAddFlag(65429,1)\nEnd(%d)" % mode}
				ScriptVM._ast_cache.erase(define_id)
				var label: String = "sync_return_%s_%d_%s" % [command, mode, resumed]
				if resumed:
					map._run_auto_script_tick()
					_check(label + "_initial_yield_finishes_tick", follower.record.script_wait_ticks, 4)
				var state := {"done": false}
				var task := func() -> void:
					await map._run_auto_script_tick()
					state.done = true
				task.call()
				_check(label + "_outer_waits_for_sync_call", state.done, false)
				_check(label + "_PC_stays_at_sync_command", owner.record.script_pc, 1 if resumed else 0)
				_check(label + "_inner_pass_consumes_one_wait",
					follower.record.script_wait_ticks, 3 if resumed else 4)
				var started_at := Time.get_ticks_msec()
				while (not state.done or not map.vm_scripts.is_empty()) \
						and Time.get_ticks_msec() - started_at < 1500:
					await get_tree().process_frame
				_check(label + "_outer_returns", state.done, true)
				_check(label + "_script_finishes", map.vm_scripts.is_empty(), true)
				_check(label + "_side_effect_runs_once", GameState.get_flag(65429), 1)
				var expected_wait := (3 if resumed else 4) if mode < 0 else (2 if resumed else 3)
				_check(label + "_continues_or_interrupts_remaining_entities",
					follower.record.script_wait_ticks, expected_wait)
				map.queue_free()
				await get_tree().process_frame
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(1001, 0, old_stage)
	GameState.set_flag(65429, old_flag)

func _test_sync_command_yield_return() -> void:
	var old_stage := GameState.get_entity_stage(1001, 0, GameData.entity_raw_value(1001, 33))
	var define_id := GameData.entity_stage_define(1001, 0, 1)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_flag := GameState.get_flag(65429)
	for command in ["Nop", "SetWait(-2,1,1)"]:
		var map: MapScene = MAP_SCENE.instantiate()
		add_child(map)
		map.set_process(false)
		var owner := _redraw_gate_entity(map, 1001, 1, 0, 1, 0, -1)
		var follower := _redraw_gate_entity(map, 999932, 1, 5)
		GameState.set_entity_stage(1001, 0, 1)
		GameState.set_flag(65429, 0)
		GameData.defines[define_id] = {"id": define_id,
			"body": "Redraw(1)\n" + command + "\nAddFlag(65429,1)\nEnd(0)"}
		ScriptVM._ast_cache.erase(define_id)
		var state := {"done": false}
		var task := func() -> void:
			await map._run_auto_script_tick()
			state.done = true
		task.call()
		var label: String = "sync_yield_" + command
		_check(label + "_ordinary_tick_busy", map._normal_script_tick_running, true)
		map._run_auto_script_tick()
		_check(label + "_does_not_reenter", follower.record.script_wait_ticks, 4)
		var started_at := Time.get_ticks_msec()
		while not state.done and Time.get_ticks_msec() - started_at < 1500:
			await get_tree().process_frame
		_check(label + "_returns_at_yield", state.done, true)
		_check(label + "_ordinary_tick_released", map._normal_script_tick_running, false)
		_check(label + "_finishes_remaining_entities", follower.record.script_wait_ticks, 3)
		_check(label + "_keeps_VM_for_next_dispatch", map.vm_scripts.has(1001), true)
		_check(label + "_does_not_execute_after_yield", GameState.get_flag(65429), 0)
		_check(label + "_saves_next_PC", owner.record.script_pc,
			3 if command == "Nop" else 6)
		if command != "Nop":
			map._run_auto_script_tick()
			await get_tree().process_frame
			_check(label + "_countdown_does_not_resume", GameState.get_flag(65429), 0)
			_check(label + "_countdown_keeps_VM", map.vm_scripts.has(1001), true)
		map._run_auto_script_tick()
		for _frame in 2:
			await get_tree().process_frame
		_check(label + "_next_dispatch_executes_once", GameState.get_flag(65429), 1)
		_check(label + "_next_dispatch_finishes_VM", map.vm_scripts.is_empty(), true)
		_check(label + "_next_dispatch_preserves_tail",
			follower.record.script_wait_ticks, 2 if command == "Nop" else 1)
		map.queue_free()
		await get_tree().process_frame
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(1001, 0, old_stage)
	GameState.set_flag(65429, old_flag)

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
	map.add_child(entity)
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

func _test_talk_a_pool() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var speaker: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(speaker)
	speaker.record = EntityRecord.from_dict({"index": 481, "type": 200, "flags": 3})
	speaker.entity_id = 481
	speaker.entity_type = 200
	speaker.direction = 5
	map.entities[481] = speaker
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 481
	# 来自场景75/#484 的真实 TalkA 参数；命令直接返回，气泡独立计时。
	vm._talk_a([481, 25289, 1, -1, 17])
	_check("talka_routes_to_scene_component", map.speech_bubbles.active_count(), 1)
	_check("talka_keeps_script_unlocked", map.input_locked, false)
	var entry := map.speech_bubbles._bubbles[0]
	# 40A220/409F4C + Cur block20: 11 个全角字、16px 字号、32px 尾宽。
	_check("talka_original_style1_size", entry.size, Vector2i(196, 36))
	_check("talka_original_style1_inset", entry.text_offset, Vector2i(10, 10))
	_check("talka_original_cursor_frame_base", entry.frame_base, 106)
	_check("talka_direction_five_selects_side_one", entry.side, 1)
	_check("talka_uses_cursor_tail_width", entry.tail_x, 46)
	# 无角色帧时 454418 返回 -1；pool0 保留负世界坐标，不夹到视口。
	_check("talka_pool0_keeps_world_coordinates", entry.rect,
		Rect2i(-86, -32, 196, 36))
	map.speech_bubbles.advance(0.059)
	_check("talka_preserves_subtick_lifetime", map.speech_bubbles.active_count(), 1)
	map.speech_bubbles.advance(0.06 * 16.0)
	_check("talka_lives_for_seventeen_logic_ticks", map.speech_bubbles.active_count(), 1)
	map.speech_bubbles.advance(0.002)
	_check("talka_expires_at_seventeenth_tick", map.speech_bubbles.active_count(), 0)
	for i in MapSpeechBubbles.MAX_BUBBLES:
		map.show_speech_bubble(speaker, 25289, 1, -1, 2)
	map.show_speech_bubble(speaker, 25289, 1, -1, 100)
	_check("talka_pool_limits_to_original_24_entries", map.speech_bubbles.active_count(), 24)
	map.speech_bubbles.advance(0.12)
	_check("talka_full_pool_rejects_new_entry", map.speech_bubbles.active_count(), 0)
	map.queue_free()
	await get_tree().process_frame

func _test_talk_b_pool() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var speaker: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(speaker)
	speaker.record = EntityRecord.from_dict({"index": 482, "type": 200, "flags": 3})
	speaker.entity_id = 482
	speaker.entity_type = 200
	speaker.enabled_state = true
	speaker.record.tick_frames = 2
	map.entities[482] = speaker
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 482

	await vm._exec_cmd("SetTalkB", [482, 25289, 1, -1])
	await vm._exec_cmd("SetTalkB", [482, 25289, 1, -1])
	_check("settalkb_queues_without_waiting", map.speech_bubbles.talk_b_count(), 2)
	_check("settalkb_does_not_lock_input", map.input_locked, false)
	map.speech_bubbles.advance(12.0)
	_check("talkb_pool_does_not_count_down", map.speech_bubbles.talk_b_count(), 2)
	for _i in 20:
		await vm._exec_cmd("SetTalkB", [482, 25289, 1, -1])
	_check("talkb_pool_caps_at_original_16", map.speech_bubbles.talk_b_count(), 16)
	map.show_speech_bubble(speaker, 25289, 1, -1, 17)

	talk_command_complete = false
	map.vm_scripts[482] = vm
	call_deferred("_run_talk_command", vm, "DoTalkB", [])
	await get_tree().process_frame
	_check("dotalkb_enters_one_confirm_wait", map.speech_bubbles.is_waiting_for_talk_b(), true)
	_check("dotalkb_locks_input_only_during_wait", map.input_locked, true)
	var dispatch_before := map.script_dispatch_revision(482)
	var tick_before := speaker.record.script_tick_count
	var follower: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(follower)
	follower.record = EntityRecord.from_dict({
		"index": 483, "type": 200, "flags": 3 | 0x10000000,
		"raw": [0, 0, 3 | 0x10000000, 0, 2, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
			0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]})
	follower.entity_id = 483
	follower.entity_type = 200
	follower.enabled_state = true
	follower.record.tick_frames = 2
	follower.record.script_pc = 0
	map.entities[483] = follower
	var follower_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(follower_vm)
	follower_vm.setup(map, null, null)
	follower_vm.owner_entity_id = 483
	map.vm_scripts[483] = follower_vm
	var follower_dispatch_before := map.script_dispatch_revision(483)
	var follower_tick_before := follower.record.script_tick_count
	map._normal_script_tick_running = true
	await map._run_talk_b_refresh_tick()
	_check("talkb_vm_marks_confirmation_wait", vm.is_waiting_for_talk_b(), true)
	_check("talkb_wait_does_not_reenter_owner_vm", map.script_dispatch_revision(482),
		dispatch_before)
	_check("talkb_wait_advances_owner_entity_tick",
		speaker.record.script_tick_count, tick_before + 1)
	_check("talkb_wait_advances_follower_tick",
		follower.record.script_tick_count, follower_tick_before + 1)
	await map._run_talk_b_refresh_tick()
	_check("talkb_wait_dispatches_other_entity",
		map.script_dispatch_revision(483), follower_dispatch_before + 1)
	map._normal_script_tick_running = false
	map.speech_bubbles.advance(17.0 * MapSpeechBubbles.TICK_SECONDS)
	_check("talkb_wait_freezes_talka_lifetime", map.speech_bubbles.active_count(), 1)
	map.speech_bubbles.confirm_talk_b()
	await _wait_talk_command()
	_check("dotalkb_clears_pool_after_confirm", map.speech_bubbles.talk_b_count(), 0)
	_check("dotalkb_releases_input_after_confirm", map.input_locked, false)
	map.speech_bubbles.advance(17.0 * MapSpeechBubbles.TICK_SECONDS)
	_check("talka_lifetime_resumes_after_talkb", map.speech_bubbles.active_count(), 0)

	talk_command_complete = false
	call_deferred("_run_talk_command", vm, "TalkB", [482, 25289, 1, -1])
	await get_tree().process_frame
	_check("talkb_enqueues_into_pool1", map.speech_bubbles.talk_b_count(), 1)
	_check("talkb_waits_for_confirmation", map.speech_bubbles.is_waiting_for_talk_b(), true)
	map.speech_bubbles.confirm_talk_b()
	await _wait_talk_command()
	_check("talkb_clears_pool_after_confirm", map.speech_bubbles.talk_b_count(), 0)
	_check("talkb_pc_continues_after_confirm", vm._yielded_command, false)
	var abort_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(abort_vm)
	abort_vm.setup(map, null, null)
	abort_vm.owner_entity_id = 482
	map.vm_scripts[482] = abort_vm
	talk_command_complete = false
	call_deferred("_run_talk_command", abort_vm, "TalkB", [482, 25289, 1, -1])
	await get_tree().process_frame
	_check("talkb_abort_starts_in_confirm_wait",
		map.speech_bubbles.is_waiting_for_talk_b(), true)
	abort_vm.abort()
	await _wait_talk_command()
	_check("talkb_abort_completes_waiting_command", talk_command_complete, true)
	_check("talkb_abort_clears_pool", map.speech_bubbles.talk_b_count(), 0)
	_check("talkb_abort_releases_input", map.input_locked, false)
	map.vm_scripts.erase(482)
	map.vm_scripts.erase(483)
	abort_vm.queue_free()
	follower_vm.queue_free()
	map.queue_free()
	await get_tree().process_frame

func _run_talk_command(vm: ScriptVM, command: String, args: Array) -> void:
	await vm._exec_cmd(command, args)
	talk_command_complete = true

func _wait_talk_command() -> void:
	for _frame in 10:
		if talk_command_complete:
			return
		await get_tree().process_frame

func _test_menu_talk_nested_refresh() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var owner: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(owner)
	owner.record = EntityRecord.from_dict({
		"index": 480, "type": 200, "flags": 3 | 0x10000000,
	})
	owner.entity_id = 480
	owner.entity_type = 200
	owner.enabled_state = true
	owner.record.tick_frames = 1
	owner.record.script_pc = 0
	map.entities[480] = owner
	map.player = owner
	map.show_speech_bubble(owner, 25289, 1, -1, 1)
	_check("menu_talk_fixture_starts_with_talka_bubble",
		map.speech_bubbles.active_count(), 1)

	var follower: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(follower)
	follower.record = EntityRecord.from_dict({
		"index": 479, "type": 200, "flags": 3 | 0x10000000,
	})
	follower.entity_id = 479
	follower.entity_type = 200
	follower.enabled_state = true
	follower.record.tick_frames = 1
	follower.record.script_pc = 0
	map.entities[479] = follower

	var dialogue := MenuDialogueStub.new()
	map.add_child(dialogue)
	map.dialogue = dialogue
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(vm)
	vm.setup(map, dialogue, null)
	vm.owner_entity_id = owner.entity_id
	map.vm_scripts[owner.entity_id] = vm

	talk_command_complete = false
	call_deferred("_run_talk_command", vm, "MenuTalk", [25289, 0])
	await get_tree().process_frame
	_check("menu_talk_enters_choice_wait", dialogue.visible, true)
	_check("menu_talk_wait_has_refresh_owner",
		vm.is_waiting_for_menu_talk_refresh(), true)

	var owner_revision := map.script_dispatch_revision(owner.entity_id)
	var follower_revision := map.script_dispatch_revision(follower.entity_id)
	map._normal_script_tick_running = true
	MapScene._logic_frame_stamp_msec = (Time.get_ticks_msec() - 100) & 0xffffffff
	await map._process(MapScene.ENTITY_TICK_SECONDS)
	_check("menu_talk_refresh_does_not_reenter_owner",
		map.script_dispatch_revision(owner.entity_id), owner_revision)
	_check("menu_talk_refresh_dispatches_follower",
		map.script_dispatch_revision(follower.entity_id), follower_revision + 1)
	_check("menu_talk_refresh_advances_talka_lifetime",
		map.speech_bubbles.active_count(), 0)

	var redraw_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(redraw_vm)
	redraw_vm.setup(map, dialogue, null)
	redraw_vm.owner_entity_id = -1
	map.begin_script_redraw(redraw_vm)
	MapScene._logic_frame_stamp_msec = (Time.get_ticks_msec() - 100) & 0xffffffff
	await map._process(MapScene.ENTITY_TICK_SECONDS)
	_check("menu_talk_redraw_suppresses_normal_nested_dispatch",
		map.script_dispatch_revision(follower.entity_id), follower_revision + 1)
	map.script_redraw_tick(redraw_vm)
	_check("menu_talk_redraw_keeps_waiting_owner_intact",
		map.script_dispatch_revision(owner.entity_id), owner_revision)
	_check("menu_talk_redraw_dispatches_follower",
		map.script_dispatch_revision(follower.entity_id), follower_revision + 2)
	map.end_script_redraw(redraw_vm)
	redraw_vm.queue_free()

	dialogue.choose(0)
	await _wait_talk_command()
	_check("menu_talk_wait_resumes_after_choice", talk_command_complete, true)
	_check("menu_talk_refresh_flag_clears_after_choice",
		vm.is_waiting_for_menu_talk_refresh(), false)
	map._normal_script_tick_running = false
	vm._unlock_input()
	map.vm_scripts.erase(owner.entity_id)
	vm.queue_free()
	map.queue_free()
	await get_tree().process_frame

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

func _test_original_branch_layout() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 8
	var ast := vm._get_ast(TEST_DEFINE_ID + 1, "CheckFlag(1,1,0){Nop}Else{Nop}\nEnd(0)")
	_check("compiled_condition_header_five_words", int(ast[0].body[0].pc), 5)
	_check("compiled_else_header_pc", int(ast[0].get("else_pc", -1)), 6)
	_check("compiled_else_body_after_two_words", int(ast[0].else_body[0].pc), 8)
	_check("compiled_end_after_both_blocks", int(ast[1].pc), 9)
	_check("compiled_program_length_before_ffff", int(ast[1].next_pc), 11)
	var no_else := vm._get_ast(TEST_DEFINE_ID + 2, "CheckFlag(1,1,0){Nop}\nEnd(0)")
	_check("compiled_no_else_adds_no_header", int(no_else[1].pc), 6)
	var empty_else := vm._get_ast(TEST_DEFINE_ID + 3, "CheckFlag(1,1,0){Nop}Else{}\nEnd(0)")
	_check("compiled_empty_else_keeps_header", int(empty_else[1].pc), 8)
	var nested := vm._get_ast(TEST_DEFINE_ID + 4, "CheckFlag(1,1,0){War(1){Nop}Else{Nop}}Else{Nop}\nEnd(0)")
	_check("compiled_nested_war_else_body", int(nested[0].body[0].else_body[0].pc), 11)
	_check("compiled_nested_outer_else_body", int(nested[0].else_body[0].pc), 14)
	_check("compiled_nested_end", int(nested[1].pc), 15)
	GameState.set_flag(1, 0)
	vm.script_pc = 6
	vm._resume_target_pc = 6
	await vm._exec_nodes(ast)
	_check("resume_at_else_opcode_skips_else_body", not map.pcs.has(8), true)
	_check("resume_at_else_opcode_reaches_end", map.pcs.has(9), true)
	vm.queue_free()
	map.queue_free()
	var legacy_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(legacy_vm)
	var legacy_ast := legacy_vm._get_ast(TEST_DEFINE_ID + 1,
		"CheckFlag(1,1,0){Nop}Else{Nop}\nEnd(0)", ScriptVM.PC_LAYOUT_LEGACY)
	_check("legacy_ast_keeps_previous_else_pc", int(legacy_ast[0].else_body[0].pc), 6)
	_check("legacy_ast_keeps_previous_end_pc", int(legacy_ast[1].pc), 7)
	_check("legacy_ast_does_not_replace_current_cache", int(ast[1].pc), 9)
	legacy_vm.queue_free()
	for offset in range(1, 5):
		ScriptVM._ast_cache.erase(TEST_DEFINE_ID + offset)

func _test_battle_minigame_resume() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var battle_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(battle_vm)
	battle_vm.setup(map, null, null)
	var battle_ui := BattleUiStub.new()
	add_child(battle_ui)
	battle_vm.battle_ui = battle_ui
	var war_body: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
	]
	var war_else: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
	]
	var war_ast: Array = [{
		"name": "War", "args": [1], "body": war_body, "else_body": war_else,
	}]
	battle_vm._annotate_ast(war_ast, 0)
	battle_vm._resume_target_pc = int(war_body[0].pc)
	battle_vm.script_pc = battle_vm._resume_target_pc
	await battle_vm._exec_nodes(war_ast)
	_check("war_resume_inside_branch_does_not_reopen_battle", battle_ui.open_count, 0)
	_check("war_resume_executes_saved_branch_command",
		map.pcs.has(int(war_body[0].pc)), true)
	battle_vm._resume_target_pc = int(war_else[0].pc)
	battle_vm.script_pc = battle_vm._resume_target_pc
	await battle_vm._exec_nodes(war_ast)
	_check("war_resume_inside_else_does_not_reopen_battle", battle_ui.open_count, 0)
	_check("war_resume_executes_saved_else_command",
		map.pcs.has(int(war_else[0].pc)), true)

	var mini_vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(mini_vm)
	mini_vm.setup(map, null, null)
	var mini_ui := MiniGameUiStub.new()
	add_child(mini_ui)
	mini_vm.minigame_ui = mini_ui
	var mini_body: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
	]
	var mini_else: Array = [
		{"name": "Nop", "args": [], "body": null, "else_body": []},
	]
	var mini_ast: Array = [{
		"name": "MiniGame", "args": [2, 1, 1], "body": mini_body, "else_body": mini_else,
	}]
	mini_vm._annotate_ast(mini_ast, 0)
	mini_vm._resume_target_pc = int(mini_body[0].pc)
	mini_vm.script_pc = mini_vm._resume_target_pc
	GameState.results[23] = 0
	await mini_vm._exec_nodes(mini_ast)
	_check("minigame_resume_inside_branch_does_not_reopen", mini_ui.open_count, 0)
	_check("minigame_resume_does_not_rewrite_completed_result",
		int(GameState.results.get(23, -1)), 0)
	_check("minigame_resume_executes_saved_branch_command",
		map.pcs.has(int(mini_body[0].pc)), true)
	mini_vm._resume_target_pc = int(mini_else[0].pc)
	mini_vm.script_pc = mini_vm._resume_target_pc
	await mini_vm._exec_nodes(mini_ast)
	_check("minigame_resume_inside_else_does_not_reopen", mini_ui.open_count, 0)
	_check("minigame_resume_executes_saved_else_command",
		map.pcs.has(int(mini_else[0].pc)), true)
	battle_vm.queue_free()
	battle_ui.queue_free()
	mini_vm.queue_free()
	mini_ui.queue_free()
	map.queue_free()

func _test_abort_dispatch_wait() -> void:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 999902
	var state := {"done": false}
	var wait_task := func() -> void:
		await vm._await_script_dispatch(0)
		state.done = true
	wait_task.call()
	await get_tree().process_frame
	_check("dispatch_wait_stays_pending_without_revision", state.done, false)
	vm.prepare_abort()
	await get_tree().process_frame
	_check("dispatch_wait_releases_on_abort", state.done, true)
	vm.queue_free()
	map.queue_free()

func _test_waitwalk_invalid_target() -> void:
	var map := ScriptMapStub.new()
	add_child(map)
	var target: EntityRoot = ENTITY_SCENE.instantiate()
	add_child(target)
	target.entity_id = 309
	target.entity_type = 110
	target.record = EntityRecord.from_dict({
		"index": 309, "type": 110, "flags": 1,
	})
	map.entities[309] = target
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 7
	vm.script_pc = 6
	vm._active_next_pc = 9
	var state := {"done": false}
	var wait_task := func() -> void:
		await vm._wait_walk([309, 1])
		state.done = true
	wait_task.call()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("waitwalk_non_character_keeps_current_pc", map.pcs.has(6), true)
	_check("waitwalk_non_character_does_not_complete", state.done, false)
	vm.abort()
	await get_tree().process_frame
	_check("waitwalk_non_character_releases_on_abort", state.done, true)
	vm.queue_free()
	target.queue_free()
	map.queue_free()

func _test_waitwalk_invalid_dispatch() -> void:
	var old_stage := GameState.get_entity_stage(1001, 0, GameData.entity_raw_value(1001, 33))
	var define_id := GameData.entity_stage_define(1001, 0, 1)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_flag := GameState.get_flag(65428)
	for flag in [0, 1]:
		for kind in ["wrong_type", "missing", "out_of_range"]:
			var map: MapScene = MAP_SCENE.instantiate()
			add_child(map)
			map.set_process(false)
			var owner := _redraw_gate_entity(map, 1001, 1, 0, 1, 0, -1)
			var target_id := 6000 if kind == "out_of_range" else 999
			var target: EntityRoot
			if kind != "missing":
				target = _redraw_gate_entity(map, target_id, 1)
				if kind == "wrong_type":
					target.entity_type = 110
					target.record.type = 110
			GameState.set_entity_stage(1001, 0, 1)
			GameState.set_flag(65428, 0)
			GameData.defines[define_id] = {"id": define_id,
				"body": "WaitWalk(%d,%d)\nAddFlag(65428,1)\nEnd(0)" % [target_id, flag]}
			ScriptVM._ast_cache.erase(define_id)
			map._run_auto_script_tick()
			for _frame in 3:
				await get_tree().process_frame
			var label: String = "waitwalk_invalid_%s_%d" % [kind, flag]
			_check(label + "_keeps_current_PC", owner.record.script_pc, 0)
			_check(label + "_keeps_VM", map.vm_scripts.has(1001), true)
			_check(label + "_does_not_run_next_command", GameState.get_flag(65428), 0)
			map._run_auto_script_tick()
			for _frame in 3:
				await get_tree().process_frame
			_check(label + "_retry_stays_at_command", owner.record.script_pc, 0)
			_check(label + "_retry_does_not_run_next_command", GameState.get_flag(65428), 0)
			if kind == "out_of_range":
				map._abort_scripts_and_walks()
				for _frame in 3:
					await get_tree().process_frame
				_check(label + "_abort_releases_VM", map.vm_scripts.is_empty(), true)
				_check(label + "_abort_skips_next_command", GameState.get_flag(65428), 0)
			else:
				if target == null:
					target = _redraw_gate_entity(map, target_id, 1)
				target.entity_type = 200
				target.record.type = 200
				var state := {"done": false}
				var task := func() -> void:
					await map._run_auto_script_tick()
					state.done = true
				task.call()
				var started_at := Time.get_ticks_msec()
				while not state.done and Time.get_ticks_msec() - started_at < 1500:
					await get_tree().process_frame
				_check(label + "_rechecks_target_after_dispatch", state.done, true)
				_check(label + "_recovery_executes_once", GameState.get_flag(65428), 1)
				_check(label + "_recovery_finishes_VM", map.vm_scripts.is_empty(), true)
			map.queue_free()
			await get_tree().process_frame
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(1001, 0, old_stage)
	GameState.set_flag(65428, old_flag)

func _test_interpreter_error_returns() -> void:
	var old_stage := GameState.get_entity_stage(1001, 0, GameData.entity_raw_value(1001, 33))
	var define_id := GameData.entity_stage_define(1001, 0, 1)
	var old_define: Dictionary = GameData.defines[define_id].duplicate(true)
	var old_flags := GameState.flags.duplicate(true)
	var old_vars := GameState.variables.duplicate(true)
	var old_switches := GameState.switches.duplicate(true)
	var cases: Array = [
		["SetVar(-1,9)", false], ["SetVar(250,9)", false], ["SetVar(249,9)", true],
		["Random(-1,2,3)", false], ["Random(256,2,3)", false],
		["Random(255,2,2)", false], ["Random(255,3,2)", false], ["Random(255,2,3)", true],
		["SetFlagVar(65427,-1)", false], ["SetFlagVar(65427,256)", false],
		["SetFlagVar(65427,255)", true],
		["AddFlagVar(65427,-1)", false], ["AddFlagVar(65427,256)", false],
		["AddFlagVar(65427,255)", true],
		["SetSwitch(-1,9)", false], ["SetSwitch(32,9)", false], ["SetSwitch(31,9)", true],
		["CheckResult(-1,0){Fix(0)}", false], ["CheckResult(24,0){Fix(0)}", false],
		["CheckResult(23,0){Fix(0)}", true],
		["TheEnd(0)", false],
		["UnknownCommand(1)", false],
		["UnknownCondition(1){AddFlag(65429,1)}", false],
	]
	for redraw in [false, true]:
		for sample in cases:
			var command := String(sample[0])
			var succeeds := bool(sample[1])
			var map: MapScene = MAP_SCENE.instantiate()
			add_child(map)
			map.set_process(false)
			var owner := _redraw_gate_entity(map, 1001, 1 | (0x10000000 if redraw else 0),
				0, 1, 0, 0)
			var follower := _redraw_gate_entity(map, 5991, 1, 5)
			owner.record.script_saved_pc = 9
			owner.record.script_define_id = define_id
			owner.record.script_defunit_idx = GameData.entity_stage_defunit_index(1001, 0, 1)
			owner.record.raw[43] = 9
			owner.record.raw[44] = owner.record.script_defunit_idx
			GameState.set_entity_stage(1001, 0, 1)
			GameState.set_var(255, 0)
			GameState.set_flag(65427, 0)
			GameState.set_flag(65428, 0)
			GameState.set_flag(65429, 0)
			var flags_before := GameState.flags.duplicate(true)
			var vars_before := GameState.variables.duplicate(true)
			var switches_before := GameState.switches.duplicate(true)
			GameData.defines[define_id] = {"id": define_id,
				"body": command + "\nAddFlag(65428,1)\nEnd(0)"}
			ScriptVM._ast_cache.erase(define_id)
			map._run_auto_script_tick(true, redraw)
			for _frame in 2:
				await get_tree().process_frame
			var label := "interpreter_guard_%s_%s" % [redraw, command]
			_check(label + "_command_does_not_leak_to_next",
				GameState.get_flag(65428), 1 if succeeds else 0)
			_check(label + "_normal_or_negative_host_return",
				follower.record.script_wait_ticks, 4 if succeeds else 5)
			_check(label + "_current_PC", owner.record.script_pc, 9 if succeeds else 0)
			_check(label + "_saved_PC", owner.record.script_saved_pc, -1 if succeeds else 9)
			_check(label + "_VM_returns", map.vm_scripts.is_empty(), true)
			_check(label + "_stage_preserved", map._current_stage(1001, 0), 1)
			if not succeeds:
				_check(label + "_rejects_before_flags_change", GameState.flags == flags_before, true)
				_check(label + "_rejects_before_vars_change", GameState.variables == vars_before, true)
				_check(label + "_rejects_before_switches_change",
					GameState.switches == switches_before, true)
			map.queue_free()
			await get_tree().process_frame
	GameData.defines[define_id] = old_define
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(1001, 0, old_stage)
	GameState.flags = old_flags
	GameState.variables = old_vars
	GameState.switches = old_switches

func _test_the_end_ui_wait() -> void:
	var had_define := GameData.defines.has(TEST_DEFINE_ID)
	var old_define: Dictionary = GameData.defines[TEST_DEFINE_ID].duplicate(true) \
		if had_define else {}
	var old_flag := GameState.get_flag(65426)
	var old_ending_result_code := GameState.ending_result_code
	for ending_id in range(3):
		var result_code := GameState.begin_ending(ending_id)
		_check("the_end_result_code_%d" % ending_id, result_code, 100 + ending_id)
	GameState.ending_result_code = 0
	GameState.set_flag(65426, 0)
	GameData.defines[TEST_DEFINE_ID] = {
		"id": TEST_DEFINE_ID,
		"body": "TheEnd(1)\nAddFlag(65426,1)",
	}
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

	var map := ScriptMapStub.new()
	add_child(map)
	var ending := EndingUiStub.new()
	add_child(ending)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm.setup(map, null, null, null, null, null, ending)
	var state := {"done": false, "dispatch_returns": 0}
	vm.dispatch_returned.connect(func() -> void:
		state.dispatch_returns += 1
	)
	var task := func() -> void:
		await vm.run(TEST_DEFINE_ID, 11, 0, 7)
		state.done = true
	task.call()

	_check("the_end_ui_opens_for_requested_ending", ending.opened, true)
	_check("the_end_ui_uses_requested_id", ending.ending_id, 1)
	_check("the_end_ui_holds_command_pc", vm.script_pc, 0)
	_check("the_end_ui_preserves_saved_pc", vm.script_saved_pc, 7)
	_check("the_end_ui_sets_original_result_code", GameState.ending_result_code, 101)
	_check("the_end_ui_sets_negative_dispatch", vm.dispatch_result, -1)
	_check("the_end_ui_does_not_run_following_command", GameState.get_flag(65426), 0)
	_check("the_end_ui_waits_before_host_return", state.done, false)
	_check("the_end_ui_waits_before_dispatch_signal", state.dispatch_returns, 0)

	ending.close()
	var started_at := Time.get_ticks_msec()
	while not state.done and Time.get_ticks_msec() - started_at < 1000:
		await get_tree().process_frame
	_check("the_end_ui_completes_after_close", state.done, true)
	_check("the_end_ui_keeps_command_pc_after_close", vm.script_pc, 0)
	_check("the_end_ui_keeps_saved_pc_after_close", vm.script_saved_pc, 7)
	_check("the_end_ui_keeps_original_result_code", GameState.ending_result_code, 101)
	_check("the_end_ui_emits_host_return_once", state.dispatch_returns, 1)
	_check("the_end_ui_still_skips_following_command", GameState.get_flag(65426), 0)

	vm.queue_free()
	ending.queue_free()
	map.queue_free()
	GameState.set_flag(65426, old_flag)
	GameState.ending_result_code = old_ending_result_code
	if had_define:
		GameData.defines[TEST_DEFINE_ID] = old_define
	else:
		GameData.defines.erase(TEST_DEFINE_ID)
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

func _test_ending_video_playback() -> void:
	var screen: EndingScreen = preload("res://features/ui/EndingScreen.tscn").instantiate()
	add_child(screen)
	var stream := screen._load_video()
	_check("ending_video_loads_as_theora", stream is VideoStreamTheora, true)
	if stream != null:
		screen._video.speed_scale = 64.0
		var state := {"done": false}
		var ending_task := func() -> void:
			await screen.show_ending(2)
			state.done = true
		ending_task.call()

		var started_at := Time.get_ticks_msec()
		while screen._bg.texture == null and Time.get_ticks_msec() - started_at < 20000:
			await get_tree().process_frame
		_check("ending_video_finishes_and_shows_art", screen._bg.texture != null, true)
		_check("ending_video_selects_sun_shangxiang_art",
			screen._bg.texture == Assets.load_texture("gxp/05.png"), true)
		screen._close()
		started_at = Time.get_ticks_msec()
		while not state.done and Time.get_ticks_msec() - started_at < 1000:
			await get_tree().process_frame
		_check("ending_video_flow_returns_after_close", state.done, true)
	screen.queue_free()

func _test_ending_video_cancel() -> void:
	var screen: EndingScreen = preload("res://features/ui/EndingScreen.tscn").instantiate()
	add_child(screen)
	var stream := screen._load_video()
	_check("ending_video_cancel_loads_as_theora", stream is VideoStreamTheora, true)
	if stream == null:
		screen.queue_free()
		return
	screen._video.speed_scale = 1.0
	var state := {"done": false}
	var ending_task := func() -> void:
		await screen.show_ending(1)
		state.done = true
	ending_task.call()

	var started_at := Time.get_ticks_msec()
	while not screen._video.is_playing() and Time.get_ticks_msec() - started_at < 3000:
		await get_tree().process_frame
	_check("ending_video_cancel_starts_playback", screen._video.is_playing(), true)
	screen._close()
	started_at = Time.get_ticks_msec()
	while not state.done and Time.get_ticks_msec() - started_at < 1000:
		await get_tree().process_frame
	_check("ending_video_cancel_completes_show", state.done, true)
	_check("ending_video_cancel_hides_screen", screen.visible, false)
	_check("ending_video_cancel_clears_wait", screen.get("_waiting_video"), false)
	_check("ending_video_cancel_stops_player", screen._video.is_playing(), false)
	screen.queue_free()

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
