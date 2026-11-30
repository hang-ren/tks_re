extends Node
## 真实 Main 在 SetWait 期间保存，读档后按 saved PC 续播的集成探针。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const MARK_FLAG := 65432

var checks: int = 0
var errors: Array[String] = []
var _main: Node
var _original_define: Dictionary = {}
var _define_id: int = -1

func _ready() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		_fail("SANGUO_SAVE_ROOT is required", 2)
		return
	await _run_route(3, false)
	if errors.is_empty():
		await _run_route(4, true)
	_restore_define()
	if errors.is_empty():
		await _run_frozen_animation_route(5, false)
	if errors.is_empty():
		await _run_frozen_animation_route(6, true)
	print("MAIN_SETWAIT_SAVE_LOAD_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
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
		return
	_define_id = map._current_define_for_chain(target.entity_id, 0)
	if _define_id <= 0:
		_check("slot_%d_define_id" % slot, false)
		return
	if _original_define.is_empty():
		_original_define = GameData.defines.get(_define_id, {}).duplicate(true)
	GameData.defines[_define_id] = {
		"id": _define_id,
		"body": "SetWait(-2,6,6)\nSetFlag(%d,1)\nEnd(4)" % MARK_FLAG,
	}
	ScriptVM._ast_cache.erase(_define_id)

	target.record.script_pc = -1
	target.record.script_saved_pc = -1
	target.record.script_wait_ticks = 0
	target.record.script_tick_count = 0
	map._start_script(_define_id, target.entity_id, 0)
	var started := false
	for _frame in 30:
		await get_tree().process_frame
		if target.record.script_wait_ticks > 0:
			started = true
			break
	_check("slot_%d_wait_started" % slot, started)
	if not started:
		await _cleanup_main()
		return
	var wait_before := target.record.script_wait_ticks
	_check("slot_%d_pc_saved_after_setwait" % slot, target.record.script_pc > 0)
	_check("slot_%d_flag_not_yet_set" % slot, GameState.get_flag(MARK_FLAG) == 0)

	var menu := _main.get_node("%GameMenu") as GameMenu
	menu.open("save")
	menu._save_page = int((slot - 1) / 3)
	menu._on_click(Vector2(470, 128 + 150 * ((slot - 1) % 3)))
	_check("slot_%d_json_written" % slot, FileAccess.file_exists(GameState.save_path(slot)))
	_check("slot_%d_native_written" % slot, FileAccess.file_exists(GameState.native_save_path(slot)))
	var json_data = JSON.parse_string(FileAccess.get_file_as_string(GameState.save_path(slot)))
	var saved_override: Dictionary = {}
	if json_data is Dictionary:
		var overrides: Dictionary = json_data.get("entity_overrides", {})
		saved_override = overrides.get(str(target.entity_id), {})
	_check("slot_%d_saved_wait" % slot, int(saved_override.get("wait", -1)) == wait_before)
	_check("slot_%d_saved_pc" % slot, int(saved_override.get("pc", -1)) == 4)
	if native_only:
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path(slot)))
		_check("slot_%d_json_removed" % slot, remove_error == OK)

	# 破坏内存，确保之后的结果来自读档快照。
	GameState.set_flag(MARK_FLAG, 99)
	target.record.script_wait_ticks = 0
	target.record.script_pc = -1
	menu.close()
	menu._on_click(Vector2(270, 310))
	menu._save_page = int((slot - 1) / 3)
	menu._on_click(Vector2(470, 128 + 150 * ((slot - 1) % 3)))
	var restored_map := await _wait_for_map()
	var restored := restored_map.entities.get(target.entity_id) as EntityRoot if restored_map != null else null
	_check("slot_%d_restored_entity" % slot, restored != null)
	if restored == null:
		await _cleanup_main()
		return
	var restored_entity_id := restored.entity_id
	_check("slot_%d_wait_restored" % slot, restored.record.script_wait_ticks == wait_before)
	_check("slot_%d_pc_restored" % slot, restored.record.script_pc == 4)
	_check("slot_%d_flag_reset_by_load" % slot, GameState.get_flag(MARK_FLAG) == 0)

	# 读档后等待实体逻辑拍自然清零，VM 必须从 PC=4 进入 SetFlag，不能重放 SetWait。
	var resumed := false
	var wait_restarted := false
	var saw_zero_wait := false
	for _frame in 180:
		await get_tree().process_frame
		if restored.record.script_wait_ticks == 0:
			saw_zero_wait = true
		elif saw_zero_wait:
			wait_restarted = true
		if GameState.get_flag(MARK_FLAG) == 1:
			resumed = true
			break
	_check("slot_%d_flag_set_after_resume" % slot, resumed)
	_check("slot_%d_wait_not_replayed" % slot, not wait_restarted)
	_check("slot_%d_wait_cleared_after_resume" % slot, restored.record.script_wait_ticks == 0)
	_check("slot_%d_pc_finished_after_resume" % slot, restored.record.script_pc == -1)
	print("MAIN_SETWAIT_SAVE_LOAD_PROBE slot=", slot,
		" route=", "native" if native_only else "json",
		" entity=", restored_entity_id, " wait=", wait_before)
	await _cleanup_main()

func _run_frozen_animation_route(slot: int, native_only: bool) -> void:
	GameState.reset_new_game()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var map := await _wait_for_map()
	if map == null:
		_check("slot_%d_animation_map" % slot, false)
		return
	map._abort_scripts_and_walks()
	var target := map.player
	var entity_id := target.entity_id
	target.set_ani(60, 2, 4, 3, 1, 0)
	target.set_walk_mode(1)
	target.set_tick(3)
	target.record.script_wait_ticks = -3
	target.record.script_tick_count = 2
	var ani_base := map.frame_sequence.block_base("Ani", 60)
	var expected := [-3, 2, 4, ani_base + 3, 3, 60, ani_base, 1]
	_check("slot_%d_Ani_initial_fields" % slot,
		_animation_fields(target.record.raw) == expected)

	var menu := _main.get_node("%GameMenu") as GameMenu
	menu.open("save")
	menu._save_page = int((slot - 1) / 3)
	menu._on_click(Vector2(470, 128 + 150 * ((slot - 1) % 3)))
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(GameState.save_path(slot)))
	var saved: Dictionary = parsed.get("entity_overrides", {}).get(str(entity_id), {}) \
		if parsed is Dictionary else {}
	_check("slot_%d_json_negative_wait_and_Ani" % slot,
		_animation_fields(saved.get("runtime_raw", [])) == expected)
	var native := TKSSaveCodec.load_sav(GameState.native_save_path(slot))
	var mats: PackedByteArray = native.get("tkmats", PackedByteArray())
	var offset := entity_id * GameState.TKMAT_RECORD_SIZE
	var raw: Array = []
	if mats.size() >= offset + GameState.TKMAT_RECORD_SIZE:
		for index in 96:
			raw.append(mats.decode_s32(offset + index * 4))
	_check("slot_%d_native_negative_wait_and_Ani" % slot,
		_animation_fields(raw) == expected)
	if native_only:
		_check("slot_%d_json_removed" % slot,
			DirAccess.remove_absolute(ProjectSettings.globalize_path(
				GameState.save_path(slot))) == OK)
	target.record.script_wait_ticks = 0
	target.set_walk_mode(0)
	menu.close()
	menu._on_click(Vector2(270, 310))
	menu._save_page = int((slot - 1) / 3)
	menu._on_click(Vector2(470, 128 + 150 * ((slot - 1) % 3)))
	var restored_map := await _wait_for_map()
	var restored: EntityRoot = restored_map.entities.get(entity_id) \
		if restored_map != null else null
	_check("slot_%d_Ani_restored" % slot, restored != null)
	if restored != null:
		_check("slot_%d_restored_negative_wait_and_Ani" % slot,
			_animation_fields(restored.record.raw) == expected)
		_check("slot_%d_restored_sprite_Ani" % slot,
			restored.sprite.animation == &"ani" and restored.sprite.frame == 3)
		for _pass in 5:
			restored_map._run_auto_script_tick(false)
		_check("slot_%d_negative_wait_freezes_after_load" % slot,
			_animation_fields(restored.record.raw) == expected
				and restored.sprite.frame == 3)
	print("MAIN_SETWAIT_SAVE_LOAD_PROBE slot=", slot,
		" route=", "native" if native_only else "json",
		" negative_wait=-3 Ani_frame=3")
	await _cleanup_main()

func _animation_fields(raw: Array) -> Array:
	if raw.size() < 96:
		return []
	var fields: Array = []
	for index in [3, 5, 9, 14, 17, 64, 65, 70]:
		fields.append(int(raw[index]))
	return fields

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
		push_error("MAIN_SETWAIT_SAVE_LOAD_PROBE " + label)

func _fail(message: String, code: int) -> void:
	push_error("MAIN_SETWAIT_SAVE_LOAD_PROBE " + message)
	get_tree().quit(code)
