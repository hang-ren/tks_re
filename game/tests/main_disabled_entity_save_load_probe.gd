extends Node
## 真实 Main 跨存档验证禁用实体冻结与启用后的 PC 续播。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const VM_SCENE: PackedScene = preload("res://features/story/script_runtime/ScriptVM.tscn")
const MARK_FLAG := 65431

var checks := 0
var errors: Array[String] = []
var _main: Node
var _define_id := -1
var _defunit_idx := -1
var _original_define: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		_fail("SANGUO_SAVE_ROOT is required", 2)
		return
	OS.set_environment("SANGUO_SCENE", "6")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	await _run_route(7, false)
	if errors.is_empty():
		await _run_route(8, true)
	_restore_define()
	if errors.is_empty():
		await _run_active_context_route(9, false)
	if errors.is_empty():
		await _run_active_context_route(10, true)
	print("MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE ",
		"PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error("MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE " + error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_route(slot: int, native_only: bool) -> void:
	GameState.reset_new_game()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var map := await _wait_for_map()
	if map == null:
		_check("slot_%d_main_map" % slot, false)
		return
	var target := _find_script_entity(map)
	if target == null:
		_check("slot_%d_script_entity" % slot, false)
		await _cleanup_main()
		return
	_define_id = map._current_define_for_chain(target.entity_id, 0)
	if _define_id <= 0:
		_check("slot_%d_define_id" % slot, false)
		await _cleanup_main()
		return
	_defunit_idx = GameData.entity_stage_defunit_index(target.entity_id, 0,
		map._current_stage(target.entity_id, 0))
	if _original_define.is_empty():
		_original_define = GameData.defines.get(_define_id, {}).duplicate(true)
	GameData.defines[_define_id] = {
		"id": _define_id,
		"body": "SetWait(-2,6,6)\nSetFlag(%d,1)\nEnd(4)" % MARK_FLAG,
	}
	ScriptVM._ast_cache.erase(_define_id)

	target.record.tick_frames = 1
	target.record.script_tick_count = 0
	target.record.script_wait_ticks = 0
	target.record.script_pc = -1
	target.record.script_saved_pc = -1
	target.record.script_define_id = -1
	target.record.script_defunit_idx = -1
	target.record.raw[3] = 0
	target.record.raw[4] = 1
	target.record.raw[5] = 0
	target.record.raw[42] = -1
	target.record.raw[43] = -1
	map.set_entity_enabled_state(target.entity_id, true)
	GameState.set_flag(MARK_FLAG, 0)
	map._start_script(_define_id, target.entity_id, 0)

	var started := false
	for _frame in 30:
		await get_tree().process_frame
		if target.record.script_wait_ticks > 0 and target.record.script_pc == 4:
			started = true
			break
	_check("slot_%d_wait_started" % slot, started)
	if not started:
		await _cleanup_main()
		return

	var entity_id := target.entity_id
	var wait_before := target.record.script_wait_ticks
	var tick_before := target.record.script_tick_count
	var pc_before := target.record.script_pc
	var saved_pc_before := target.record.script_saved_pc
	map.set_entity_enabled_state(entity_id, false)
	var revision_before := map.script_dispatch_revision(entity_id)
	for _frame in 12:
		await get_tree().process_frame
	_check("slot_%d_disabled_wait_freezes" % slot,
		target.record.script_wait_ticks == wait_before)
	_check("slot_%d_disabled_tick_freezes" % slot,
		target.record.script_tick_count == tick_before)
	_check("slot_%d_disabled_pc_freezes" % slot,
		target.record.script_pc == pc_before
			and target.record.script_saved_pc == saved_pc_before)
	_check("slot_%d_disabled_dispatch_freezes" % slot,
		map.script_dispatch_revision(entity_id) == revision_before)

	_check("slot_%d_save_ok" % slot, GameState.save_game(slot))
	var json_path := GameState.save_path(slot)
	var native_path := GameState.native_save_path(slot)
	_check("slot_%d_json_written" % slot, FileAccess.file_exists(json_path))
	_check("slot_%d_native_written" % slot, FileAccess.file_exists(native_path))
	_check_saved_disabled_state(slot, entity_id, wait_before, tick_before,
		pc_before, saved_pc_before)
	if native_only and FileAccess.file_exists(json_path):
		var remove_error := DirAccess.remove_absolute(
			ProjectSettings.globalize_path(json_path))
		_check("slot_%d_json_removed" % slot, remove_error == OK)

	GameState.set_flag(MARK_FLAG, 99)
	map.set_entity_enabled_state(entity_id, true)
	target.record.script_wait_ticks = 0
	target.record.script_tick_count = 0
	target.record.script_pc = -1
	target.record.script_saved_pc = -1
	target.record.raw[3] = 0
	target.record.raw[5] = 0
	target.record.raw[42] = -1
	target.record.raw[43] = -1
	var loaded := GameState.load_game(slot)
	_check("slot_%d_load_ok" % slot, loaded)
	if not loaded:
		await _cleanup_main()
		return
	_main._mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
	var restored_map := await _wait_for_map()
	var restored := restored_map.entities.get(entity_id) as EntityRoot \
		if restored_map != null else null
	_check("slot_%d_restored_entity" % slot, restored != null)
	if restored == null:
		await _cleanup_main()
		return

	var restored_wait := restored.record.script_wait_ticks
	var restored_tick := restored.record.script_tick_count
	var restored_pc := restored.record.script_pc
	var restored_saved_pc := restored.record.script_saved_pc
	_check("slot_%d_disabled_restored" % slot, not restored.enabled_state)
	_check("slot_%d_wait_restored" % slot, restored_wait == wait_before)
	_check("slot_%d_tick_restored" % slot, restored_tick == tick_before)
	_check("slot_%d_pc_restored" % slot, restored_pc == pc_before)
	_check("slot_%d_saved_pc_restored" % slot,
		restored_saved_pc == saved_pc_before)
	if native_only:
		_check("slot_%d_native_defunit_guard_restored" % slot,
			restored.record.script_defunit_idx == _defunit_idx
				and restored_map._current_define_for_chain(entity_id, 0) == _define_id)
	else:
		_check("slot_%d_json_define_restored" % slot,
			restored.record.script_define_id == _define_id)
	_check("slot_%d_flag_reset_by_load" % slot, GameState.get_flag(MARK_FLAG) == 0)

	var restored_revision := restored_map.script_dispatch_revision(entity_id)
	for _frame in 12:
		await get_tree().process_frame
	_check("slot_%d_disabled_wait_stays_frozen" % slot,
		restored.record.script_wait_ticks == restored_wait)
	_check("slot_%d_disabled_tick_stays_frozen" % slot,
		restored.record.script_tick_count == restored_tick)
	_check("slot_%d_disabled_pc_stays_frozen" % slot,
		restored.record.script_pc == restored_pc
			and restored.record.script_saved_pc == restored_saved_pc)
	_check("slot_%d_disabled_has_no_vm" % slot,
		not restored_map.vm_scripts.has(entity_id))
	_check("slot_%d_disabled_has_no_dispatch" % slot,
		restored_map.script_dispatch_revision(entity_id) == restored_revision)

	restored_map.set_entity_enabled_state(entity_id, true)
	var resumed := false
	var wait_restarted := false
	var saw_zero_wait := false
	for _frame in 120:
		await get_tree().process_frame
		if restored.record.script_wait_ticks == 0:
			saw_zero_wait = true
		elif saw_zero_wait:
			wait_restarted = true
		if GameState.get_flag(MARK_FLAG) == 1:
			resumed = true
			break
	_check("slot_%d_flag_set_after_enable" % slot, resumed)
	_check("slot_%d_wait_not_replayed" % slot, not wait_restarted)
	_check("slot_%d_pc_finished_after_resume" % slot,
		restored.record.script_pc == -1)
	print("MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE slot=", slot,
		" route=", "native" if native_only else "json",
		" entity=", entity_id, " wait=", wait_before, " pc=", pc_before)
	await _cleanup_main()

func _run_active_context_route(slot: int, native_only: bool) -> void:
	GameState.reset_new_game()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var map := await _wait_for_map()
	if map == null:
		_check("slot_%d_active_context_map" % slot, false)
		return
	map._abort_scripts_and_walks()
	map.set_process(false)
	var target := map.player
	var entity_id := target.entity_id
	var defunit := GameData.entity_stage_defunit_index(entity_id, 1, 1)
	var define_id := GameData.entity_stage_define(entity_id, 1, 1)
	var original: Dictionary = GameData.defines.get(define_id, {}).duplicate(true)
	GameData.defines[define_id] = {
		"id": define_id,
		"body": "AddFlag(%d,10)\nSetWait(-2,3,3)\nSetWait(-2,2,2)\nSetFlag(%d,1)\nEnd(0)" \
			% [MARK_FLAG, MARK_FLAG],
	}
	ScriptVM._ast_cache.erase(define_id)
	GameState.set_entity_stage(entity_id, 0, 0)
	target.record.flags |= 0x10000000
	target.record.script_pc = 7
	target.record.script_saved_pc = -1
	target.record.script_defunit_idx = defunit
	target.record.script_define_id = define_id
	target.record.script_pc_layout = ScriptVM.PC_LAYOUT_ORIGINAL
	target.record.script_wait_ticks = 0
	target.record.script_tick_count = 0
	target.set_tick(1)
	map.set_entity_enabled_state(entity_id, false)
	GameState.set_flag(MARK_FLAG, 0)
	_check("slot_%d_active_context_save_ok" % slot, GameState.save_game(slot))
	if native_only:
		_check("slot_%d_context_json_removed" % slot,
			DirAccess.remove_absolute(ProjectSettings.globalize_path(
				GameState.save_path(slot))) == OK)
	_check("slot_%d_active_context_load_ok" % slot, GameState.load_game(slot))
	_main._mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
	map = await _wait_for_map()
	map.set_process(false)
	target = map.entities.get(entity_id)
	_check("slot_%d_context_restored_without_A" % slot,
		map._current_stage(entity_id, 0) == 0 and target.record.script_pc == 7
			and target.record.script_defunit_idx == defunit)
	map.set_entity_enabled_state(entity_id, true)
	map._run_auto_script_tick(false)
	_check("slot_%d_normal_pass_does_not_start_without_A" % slot,
		not map.vm_scripts.has(entity_id) and GameState.get_flag(MARK_FLAG) == 0)
	var driver: ScriptVM = VM_SCENE.instantiate()
	map.add_child(driver)
	driver.setup(map, null, null)
	await driver._redraw(1)
	_check("slot_%d_redraw_resumes_from_d44" % slot,
		target.record.script_defunit_idx == defunit
			and target.record.script_define_id == define_id
			and target.record.script_pc == 11
			and target.record.script_wait_ticks == 2
			and GameState.get_flag(MARK_FLAG) == 0)
	await driver._redraw(3)
	_check("slot_%d_restored_context_finishes" % slot,
		GameState.get_flag(MARK_FLAG) == 1
			and target.record.script_pc == -1
			and not map.vm_scripts.has(entity_id))
	GameData.defines[define_id] = original
	ScriptVM._ast_cache.erase(define_id)
	print("MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE slot=", slot,
		" route=", "native" if native_only else "json",
		" no_A_context defunit=", defunit, " PC=7")
	await _cleanup_main()

func _find_script_entity(map: MapScene) -> EntityRoot:
	for value in map.entities.values():
		var entity := value as EntityRoot
		if entity == null or entity.record == null or entity.entity_id == 0:
			continue
		if entity.enabled_state and not entity.record.busy \
				and not map.vm_scripts.has(entity.entity_id) \
				and map._current_define_for_chain(entity.entity_id, 0) > 0:
			return entity
	return null

func _wait_for_map() -> MapScene:
	for _frame in 120:
		var map := _main.get("current_map") as MapScene
		if map != null and map.player != null:
			return map
		await get_tree().process_frame
	return null

func _check_saved_disabled_state(slot: int, entity_id: int, wait: int,
		tick: int, pc: int, saved_pc: int) -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(
		GameState.save_path(slot)))
	_check("slot_%d_json_parses" % slot, parsed is Dictionary)
	if parsed is Dictionary:
		var overrides: Dictionary = parsed.get("entity_overrides", {})
		var saved: Dictionary = overrides.get(str(entity_id), {})
		var raw: Array = saved.get("runtime_raw", [])
		_check("slot_%d_json_disabled" % slot,
			not bool(saved.get("enabled", true)) and raw.size() == 96
				and (int(raw[2]) & 1) == 0)
		_check("slot_%d_json_runtime_frozen" % slot,
			raw.size() == 96 and int(raw[3]) == wait
				and int(raw[5]) == tick and int(raw[42]) == pc
				and int(raw[43]) == saved_pc)
	var segments := TKSSaveCodec.load_sav(GameState.native_save_path(slot))
	var mats: PackedByteArray = segments.get("tkmats", PackedByteArray())
	var offset := entity_id * GameState.TKMAT_RECORD_SIZE
	_check("slot_%d_native_runtime_present" % slot,
		mats.size() >= offset + GameState.TKMAT_RECORD_SIZE)
	if mats.size() >= offset + GameState.TKMAT_RECORD_SIZE:
		_check("slot_%d_native_disabled" % slot,
			(mats.decode_s32(offset + 8) & 1) == 0)
		_check("slot_%d_native_runtime_frozen" % slot,
			mats.decode_s32(offset + 12) == wait
				and mats.decode_s32(offset + 20) == tick
				and mats.decode_s32(offset + 42 * 4) == pc
				and mats.decode_s32(offset + 43 * 4) == saved_pc)

func _cleanup_main() -> void:
	GameState.set_active_map(null)
	if is_instance_valid(_main):
		_main.queue_free()
		await get_tree().process_frame
	_main = null

func _restore_define() -> void:
	if _define_id > 0 and not _original_define.is_empty():
		GameData.defines[_define_id] = _original_define
		ScriptVM._ast_cache.erase(_define_id)

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		errors.append(label)

func _fail(message: String, code: int) -> void:
	push_error("MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE " + message)
	get_tree().quit(code)
