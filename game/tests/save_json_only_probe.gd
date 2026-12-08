extends Node
## JSON 是唯一写入格式；旧版 sav.N 只读导入后立即迁移为 JSON。

var checks := 0
var errors: Array[String] = []
var _root := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = OS.get_environment("SANGUO_SAVE_ROOT").trim_suffix("/")
	if not (_root.begins_with("/tmp/") or _root.begins_with("/private/tmp/")):
		push_error("save_json_only_probe requires SANGUO_SAVE_ROOT under /tmp")
		get_tree().quit(2)
		return
	var err := DirAccess.make_dir_recursive_absolute(_root)
	if err != OK and err != ERR_ALREADY_EXISTS:
		push_error("save_json_only_probe cannot create save root")
		get_tree().quit(2)
		return
	_check("isolated_save_root", GameState.save_root, _root)

	_test_json_is_the_only_writer()
	_test_legacy_sav_import_writes_json()
	_test_direct_legacy_import_writes_json()

	print("SAVE_JSON_ONLY ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	GameState.set_active_map(null)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _test_json_is_the_only_writer() -> void:
	_remove_slot(3)
	GameState.reset_new_game()
	GameState.money = 2468
	GameState.set_flag(77, 3)
	_check("fresh_save_succeeds", GameState.save_game(3))
	_check("fresh_json_written", FileAccess.file_exists(GameState.save_path(3)))
	_check("fresh_native_not_written",
		not FileAccess.file_exists(GameState.native_save_path(3)))
	_check("save_native_api_removed", not GameState.has_method("save_native"))
	var data := _read_json(3)
	_check("fresh_json_money", int(data.get("money", -1)), 2468)
	_check("fresh_json_flag", int(data.get("flags", {}).get("77", -1)), 3)

func _test_legacy_sav_import_writes_json() -> void:
	_remove_slot(1)
	GameState.reset_new_game()
	_check("legacy_fixture_written", _write_legacy_slot(1, 4321, 9))
	_check("legacy_slot_is_visible", GameState.has_save(1))
	_check("legacy_json_absent_before_load", not FileAccess.file_exists(GameState.save_path(1)))

	GameState.money = 0
	GameState.flags.clear()
	_check("legacy_sav_loads", GameState.load_game(1))
	_check("legacy_money_restored", GameState.money, 4321)
	_check("legacy_flag_restored", GameState.get_flag(77), 9)
	_check("legacy_load_migrates_json", FileAccess.file_exists(GameState.save_path(1)))
	var migrated := _read_json(1)
	_check("migrated_json_version", int(migrated.get("version", -1)), 2)
	_check("migrated_json_money", int(migrated.get("money", -1)), 4321)

	var native_path := GameState.native_save_path(1)
	var native_before := FileAccess.get_file_as_bytes(native_path)
	GameState.money = 8765
	_check("json_only_overwrite_succeeds", GameState.save_game(1))
	var native_after := FileAccess.get_file_as_bytes(native_path)
	_check("legacy_sav_is_not_rewritten", native_before == native_after)
	_check("overwrite_json_money", int(_read_json(1).get("money", -1)), 8765)

	GameState.reset_new_game()
	_check("overwritten_json_reloads", GameState.load_game(1))
	_check("overwritten_json_money_restored", GameState.money, 8765)

func _test_direct_legacy_import_writes_json() -> void:
	_remove_slot(2)
	GameState.reset_new_game()
	_check("direct_legacy_fixture_written", _write_legacy_slot(2, 1122, 4))
	_check("direct_legacy_json_absent_before_load",
		not FileAccess.file_exists(GameState.save_path(2)))
	_check("load_native_imports", GameState.load_native(2))
	_check("direct_legacy_json_migrated", FileAccess.file_exists(GameState.save_path(2)))
	_check("direct_legacy_money", GameState.money, 1122)

func _remove_slot(slot: int) -> void:
	for path in [GameState.save_path(slot), GameState.native_save_path(slot)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _read_json(slot: int) -> Dictionary:
	var file := FileAccess.open(GameState.save_path(slot), FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}

func _write_legacy_slot(slot: int, money: int, flag_value: int) -> bool:
	var block_a := PackedByteArray()
	block_a.resize(TKSSaveCodec.SEG1_SIZE)
	var block_b := PackedByteArray()
	block_b.resize(TKSSaveCodec.SEG2_SIZE)
	var warpc := PackedByteArray()
	warpc.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
	for index in mini(GameData.scene_bgm_table.size(), 250):
		TKSSaveCodec.write_u16(block_a, TKSSaveCodec.A_BGM_TABLE + index * 2,
			int(GameData.scene_bgm_table[index]))
	var state := {
		"flags": {"77": flag_value},
		"variables": {"7": 14},
		"switches": {"2": 1},
		"results": {"3": 4},
		"notes": {"38": 1},
		"items": {"8037": 3},
		"money": money,
		"party": [0],
		"characters": {"0": GameState.character(0).duplicate(true)},
		"current_scene": 2,
		"current_char": 0,
		"counters": {"10": 60, "12": 3},
	}
	var built := TKSSaveCodec.from_state(state, block_a, block_b, warpc)
	return TKSSaveCodec.save_sav(
		GameState.native_save_path(slot),
		built["block_a"],
		built["block_b"],
		built["warpc"],
		_static_tkmats()
	)

func _static_tkmats() -> PackedByteArray:
	var mats := PackedByteArray()
	mats.resize(TKSSaveCodec.TKMAT_SIZE)
	for key in GameData.entities.keys():
		var entity_id := int(key)
		var offset := entity_id * GameState.TKMAT_RECORD_SIZE
		if entity_id < 0 or offset + GameState.TKMAT_RECORD_SIZE > mats.size():
			continue
		var raw: Array = GameData.entity(entity_id).get("raw", [])
		for word in mini(raw.size(), 96):
			mats.encode_s32(offset + word * 4, int(raw[word]))
	return mats

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
