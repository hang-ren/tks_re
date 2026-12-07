extends Node
## Pet JSON persistence through the normal capture, roster and save entry points.
## SANGUO_PET_SAVE_PHASE=write/read supports separate Godot processes.

const BATTLE_SCENE: PackedScene = preload("res://features/battle/BattleScene.tscn")
const EXPECTED_FILE := "pet_save_expected.json"
const PET_FIELDS := [
	"pet_uid", "species_id", "display_name", "level", "hp", "mp",
	"learned_skills", "equipment", "created_from_battle",
]

var checks := 0
var errors: Array[String] = []
var _save_root := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_save_root = OS.get_environment("SANGUO_SAVE_ROOT").trim_suffix("/")
	if not (_save_root.begins_with("/tmp/") or _save_root.begins_with("/private/tmp/")):
		push_error("pet_save_load_probe requires SANGUO_SAVE_ROOT under /tmp")
		get_tree().quit(2)
		return
	var phase := OS.get_environment("SANGUO_PET_SAVE_PHASE")
	if phase.is_empty():
		phase = "full"
	if phase not in ["write", "read", "full"]:
		push_error("SANGUO_PET_SAVE_PHASE must be write, read or full")
		get_tree().quit(2)
		return
	_check("save_root_is_the_isolated_directory", GameState.save_root, _save_root)
	if phase in ["write", "full"]:
		await _write_fixtures()
	if phase in ["read", "full"] and errors.is_empty():
		_read_fixtures()
	print("PET_SAVE_LOAD ", "PASS" if errors.is_empty() else "FAIL",
		" phase=", phase, " checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	GameState.set_active_map(null)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _write_fixtures() -> void:
	GameState.reset_new_game()
	await _capture_wolf()
	if GameState.pets.size() != 1:
		return
	var captured := _snapshot()
	_check("newly_captured_pet_saves", GameState.save_game(7))
	var wolf: Dictionary = GameState.pets[0]
	var wolf_uid := int(wolf["pet_uid"])
	wolf["display_name"] = "霜牙·甲"
	GameState.add_counter(GameState.COUNTER_BEASTS, 5000)
	_check("captured_wolf_can_upgrade", GameState.upgrade_pet(wolf_uid))
	_train_and_equip(wolf_uid, [1003, 1004, 1101], [9003, 9006, 9009])
	var qilin := GameState.add_pet(138, 456, 37, "朝露·乙")
	var discarded := GameState.add_pet(140, 600, 2, "临时兽")
	_check("temporary_pet_releases", not GameState.release_pet(int(discarded.get("pet_uid", -1))).is_empty())
	var duplicate_wolf := GameState.add_pet(140, 789, 4, "追风·丙")
	_check("three_pet_branch_is_full", GameState.pets.size(), 3)
	_train_and_equip(int(qilin.get("pet_uid", -1)), [1001, 1002, 1105], [9002, 9005, 9008])
	_train_and_equip(int(duplicate_wolf.get("pet_uid", -1)), [1001, 1004, 1101], [9001, 9004, 9007])
	for index in range(GameState.pets.size()):
		var pet: Dictionary = GameState.pets[index]
		var stats := PetRoster.stats(pet)
		pet["hp"] = maxi(1, int(stats["max_hp"]) / (index + 2))
		pet["mp"] = maxi(0, int(stats["max_mp"]) / (index + 2))
	GameState.money = 12345
	GameState.add_item(9001, 3)
	GameState.notes["pet_rare_drop_seen"] = true
	GameState.notes[0] = 37
	_check("non_first_pet_selects", GameState.set_active_pet(int(qilin.get("pet_uid", -1))))
	var branch_a := _snapshot()
	_check("full_roster_saves", GameState.save_game(1))
	_check("native_fallback_fixture_saves", GameState.save_game(6))
	_check("native_companion_file_exists", FileAccess.file_exists(GameState.native_save_path(6)))
	_remove_isolated_file(GameState.save_path(6))
	_check("saved_json_contains_all_pets",
		GameSaveRepository.read_json(_save_root, 1).get("pets", []).size(), 3)

	GameState.reset_new_game()
	GameState.add_counter(GameState.COUNTER_BEASTS, 1500)
	var tiger := GameState.add_pet(129, 991, 19, "另一存档的猛虎")
	_train_and_equip(int(tiger.get("pet_uid", -1)), [1001, 1002, 1102], [9001, 9004, 9007])
	tiger["hp"] = 1
	tiger["mp"] = 0
	GameState.money = 9876
	GameState.add_item(9008, 2)
	GameState.notes["pet_rare_drop_seen"] = false
	GameState.notes[0] = 19
	var branch_b := _snapshot()
	_check("independent_branch_saves", GameState.save_game(2))
	_check("minimal_pet_fixture_writes", GameSaveRepository.write_json(_save_root, 3, {
		"version": 2,
		"pets": [{"pet_uid": 12, "species_id": 140}],
		"active_pet_uid": 12, "next_pet_uid": 1,
	}))
	_check("old_json_fixture_writes",
		GameSaveRepository.write_json(_save_root, 4, {"version": 1}))
	_remove_isolated_file(GameState.native_save_path(4))
	_check("invalid_roster_fixture_writes", GameSaveRepository.write_json(_save_root, 8, {
		"version": 2,
		"pets": [
			{"pet_uid": 21, "species_id": 129, "display_name": " ", "level": 99,
				"hp": 999999, "mp": -1, "learned_skills": [1003, 1004, 1102, 1001],
				"equipment": {"bracelet": 9004, "armor": 9006, "collar": 9009}},
			{"pet_uid": 21, "species_id": 140},
			{"pet_uid": 23, "species_id": 999},
			{"pet_uid": 24, "species_id": 138, "hp": 0},
		],
		"active_pet_uid": 999, "next_pet_uid": 1,
	}))
	var broken := FileAccess.open(GameState.save_path(5), FileAccess.WRITE)
	_check("corrupt_json_fixture_opens", broken != null)
	if broken != null:
		broken.store_string("[]")
		broken.close()
	_remove_isolated_file(GameState.save_path(9))
	_remove_isolated_file(GameState.native_save_path(9))
	var species_groups := _write_species_groups()
	var expected := FileAccess.open(_save_root.path_join(EXPECTED_FILE), FileAccess.WRITE)
	_check("cross_process_expectations_open", expected != null)
	if expected != null:
		expected.store_string(JSON.stringify({
			"branch_a": branch_a, "branch_b": branch_b, "captured": captured,
			"species_groups": species_groups,
		}, "\t"))
		expected.close()

func _capture_wolf() -> void:
	var hero := GameState.character(0)
	hero["jp"] = 300
	_check("capture_skill_learns", GameState.learn_skill(0, 344))
	_check("capture_skill_equips", GameState.assign_skill_slot(0, 0, 344))
	var battle := BATTLE_SCENE.instantiate() as BattleScene
	add_child(battle)
	for frame in 4:
		await get_tree().process_frame
	battle._debug_speed = 500.0
	_check("capture_battle_loads", battle._setup_battle(198))
	battle.show()
	if battle.allies.is_empty() or battle.enemies.is_empty():
		_check("capture_fixture_has_units", false)
		battle.queue_free()
		return
	var attacker: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	_check("capture_fixture_is_wolf", int(target.get("id", -1)), 105)
	attacker["hit"] = 999
	target["eva"] = 0
	target["hp"] = 1
	battle._move_unit_to_cell(attacker, Vector2i(10, 15))
	battle._move_unit_to_cell(target, Vector2i(11, 15))
	battle.active = attacker
	battle._choose_capture_skill()
	_check("normal_capture_selection_opens", battle._state, "select_target")
	_check("normal_capture_selection_includes_wolf", battle._targets.has(target))
	var shape := BattleRules.basic_attack_shape(attacker)
	var seed := _capture_seed(attacker, target, shape, battle._weather_hit_bonus())
	_check("capture_success_seed_found", seed > 0)
	battle._rng = TksRandom.new(seed)
	await battle._execute_skill(target)
	_check("capture_creates_pet", GameState.pets.size(), 1)
	_check("capture_leaves_active_slot_empty", GameState.active_pet_uid, -1)
	if GameState.pets.size() == 1:
		var pet: Dictionary = GameState.pets[0]
		var stats := PetRoster.stats(pet)
		_check("capture_hp_is_full", int(pet["hp"]), int(stats["max_hp"]))
		_check("capture_mp_is_full", int(pet["mp"]), int(stats["max_mp"]))
		_check("capture_records_origin_battle", int(pet["created_from_battle"]), 198)
	battle._cleanup()
	battle.queue_free()
	await get_tree().process_frame

func _capture_seed(attacker: Dictionary, target: Dictionary, shape: Dictionary,
		weather_bonus: int) -> int:
	var rate := PetCapture.capture_rate(int(target["hp"]), int(target["max_hp"]))
	for candidate in range(1, 10000):
		var rng := TksRandom.new(candidate)
		var landed := BattleRules.normal_attack_lands(
			attacker, target, rng, int(shape.get("accuracy", 0)),
			int(shape.get("range", 1)), weather_bonus, int(shape.get("exec_flags", 4)))
		if landed and rng.randi_range(0, 99) < rate:
			return candidate
	return 0

func _train_and_equip(pet_uid: int, skills: Array, equipment: Array) -> void:
	for skill_id in skills:
		_check("pet_%d_learns_%d" % [pet_uid, skill_id],
			GameState.learn_pet_skill(pet_uid, int(skill_id)))
	for item_id in equipment:
		GameState.add_item(int(item_id), 1)
		_check("pet_%d_equips_%d" % [pet_uid, item_id],
			GameState.equip_pet_item(pet_uid, int(item_id)))

func _write_species_groups() -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var species_ids := BeastCatalog.species_ids()
	for group in range(3):
		GameState.save_root = _save_root.path_join("species_group_%d" % group)
		GameState.reset_new_game()
		GameState.add_counter(GameState.COUNTER_BEASTS, 5000)
		for index in range(group * 3, group * 3 + 3):
			var species_id: int = species_ids[index]
			var pet := GameState.add_pet(
				species_id, 1500 + index, 5 + index * 6, "存档复核·%d" % species_id)
			var uid := int(pet.get("pet_uid", -1))
			_train_and_equip(uid,
				[1001, 1004, PetSkills.exclusive_skill_for_species(species_id)],
				[9003, 9006, 9009])
			var stats := PetRoster.stats(pet)
			pet["hp"] = maxi(1, int(stats["max_hp"]) / 3)
			pet["mp"] = maxi(0, int(stats["max_mp"]) / 2)
		GameState.set_active_pet(int(GameState.pets[1]["pet_uid"]))
		GameState.notes[0] = 100 + group
		if group < 2:
			GameState.notes["pet_rare_drop_seen"] = group == 0
		var snapshot := _snapshot()
		_check("all_species_group_%d_saves" % group, GameState.save_game(1))
		groups.append(snapshot)
	GameState.save_root = _save_root
	return groups

func _read_fixtures() -> void:
	var expected_path := _save_root.path_join(EXPECTED_FILE)
	_check("cross_process_expectations_exist", FileAccess.file_exists(expected_path))
	if not FileAccess.file_exists(expected_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
	_check("cross_process_expectations_are_dictionary", parsed is Dictionary)
	if not parsed is Dictionary:
		return
	var expected: Dictionary = parsed
	var species_ids := BeastCatalog.species_ids()
	_check("all_species_catalog_count", species_ids.size(), 9)
	for species_id in species_ids:
		var exclusive_id := PetSkills.exclusive_skill_for_species(species_id)
		var raw_skills: Array = JSON.parse_string(
			JSON.stringify([1001, 1004, exclusive_id]))
		_check("json_array_keeps_exclusive_%d" % species_id,
			PetSkills.normalize_learned_skills(species_id, raw_skills),
			[1001, 1004, exclusive_id])
	var species_groups: Array = expected.get("species_groups", [])
	_check("all_species_saved_in_three_groups", species_groups.size(), 3)
	for group in range(species_groups.size()):
		GameState.save_root = _save_root.path_join("species_group_%d" % group)
		GameState.reset_new_game()
		_check("all_species_group_%d_loads" % group, GameState.load_game(1))
		_check_snapshot("all_species_group_%d" % group, species_groups[group])
	GameState.save_root = _save_root
	GameState.reset_new_game()
	_check("captured_pet_loads", GameState.load_game(7))
	_check_snapshot("captured", expected["captured"])
	for slot in [1, 2, 1, 2, 1]:
		_check("branch_%d_loads" % slot, GameState.load_game(slot))
		_check_snapshot("branch_%d" % slot,
			expected["branch_a"] if slot == 1 else expected["branch_b"])
	var before_failed_load := _snapshot()
	_check("missing_slot_returns_false", GameState.load_game(9), false)
	_check_snapshot("missing_slot_preserves_live_state", before_failed_load)
	_check("corrupt_json_returns_false", GameState.load_game(5), false)
	_check_snapshot("corrupt_json_preserves_live_state", before_failed_load)

	_check("minimal_pet_loads", GameState.load_game(3))
	_check("minimal_pet_count", GameState.pets.size(), 1)
	if GameState.pets.size() == 1:
		var pet: Dictionary = GameState.pets[0]
		var stats := PetRoster.species_stats(140, 1)
		_check("minimal_pet_defaults_name", String(pet["display_name"]),
			String(BeastCatalog.species(140)["name"]))
		_check("minimal_pet_defaults_level", int(pet["level"]), 1)
		_check("minimal_pet_defaults_hp", int(pet["hp"]), int(stats["max_hp"]))
		_check("minimal_pet_defaults_mp", int(pet["mp"]), int(stats["max_mp"]))
		_check("minimal_pet_defaults_skills", pet["learned_skills"], [])
		_check("minimal_pet_defaults_equipment", pet["equipment"],
			{"bracelet": -1, "armor": -1, "collar": -1})
		_check("minimal_pet_defaults_origin", int(pet["created_from_battle"]), -1)
	_check("minimal_pet_keeps_active_uid", GameState.active_pet_uid, 12)
	_check("minimal_pet_repairs_next_uid", GameState.next_pet_uid, 13)

	_check("invalid_roster_loads", GameState.load_game(8))
	_check("invalid_roster_drops_duplicate_and_unknown_species", GameState.pets.size(), 2)
	if GameState.pets.size() == 2:
		var pet: Dictionary = GameState.pets[0]
		_check("invalid_pet_level_caps", int(pet["level"]), 60)
		_check("invalid_pet_hp_clamps_with_equipment_and_passives",
			int(pet["hp"]), int(PetRoster.stats(pet)["max_hp"]))
		_check("invalid_pet_mp_clamps", int(pet["mp"]), 0)
		_check("invalid_pet_empty_name_recovers", String(pet["display_name"]),
			String(BeastCatalog.species(129)["name"]))
		_check("invalid_pet_skills_normalize", pet["learned_skills"], [1003, 1004, 1102])
		_check("invalid_pet_wrong_slot_item_clears", int(pet["equipment"]["bracelet"]), -1)
		_check("invalid_pet_valid_armor_survives", int(pet["equipment"]["armor"]), 9006)
		_check("invalid_pet_valid_collar_survives", int(pet["equipment"]["collar"]), 9009)
		_check("stored_zero_hp_survives", int(GameState.pets[1]["hp"]), 0)
	_check("missing_active_uid_clears", GameState.active_pet_uid, -1)
	_check("invalid_roster_repairs_next_uid", GameState.next_pet_uid, 25)
	_check("old_json_without_pets_loads", GameState.load_game(4))
	_check("old_json_clears_previous_roster", GameState.pets.size(), 0)
	_check("old_json_defaults_active_uid", GameState.active_pet_uid, -1)
	_check("old_json_defaults_next_uid", GameState.next_pet_uid, 1)
	_check("old_json_defaults_rare_drop_marker", GameState.notes.has("pet_rare_drop_seen"), false)
	_check("full_roster_restores_after_legacy_load", GameState.load_game(1))
	_check_snapshot("restored_after_old_json", expected["branch_a"])
	_check("native_only_fallback_loads", GameState.load_game(6))
	_check("native_only_fallback_clears_json_pets", GameState.pets.size(), 0)
	_check("native_only_fallback_clears_active_uid", GameState.active_pet_uid, -1)
	_check("native_only_fallback_resets_next_uid", GameState.next_pet_uid, 1)
	_check("json_pets_restore_after_native_fallback", GameState.load_game(1))
	_check_snapshot("restored_after_native", expected["branch_a"])

func _snapshot() -> Dictionary:
	var stats: Dictionary = {}
	for pet in GameState.pets:
		stats[str(pet["pet_uid"])] = PetRoster.stats(pet).duplicate(true)
	return {
		"pets": GameState.pets.duplicate(true),
		"active_pet_uid": GameState.active_pet_uid,
		"next_pet_uid": GameState.next_pet_uid,
		"beasts": GameState.get_counter(GameState.COUNTER_BEASTS),
		"items": GameState.items.duplicate(true), "money": GameState.money,
		"stats": stats, "notes": GameState.notes.duplicate(true),
	}

func _check_snapshot(label: String, expected: Dictionary) -> void:
	var pets: Array = expected.get("pets", [])
	_check(label + "_pet_count", GameState.pets.size(), pets.size())
	for index in range(mini(GameState.pets.size(), pets.size())):
		var actual_pet: Dictionary = GameState.pets[index]
		var expected_pet: Dictionary = pets[index]
		_check(label + "_pet_field_count_%d" % index, actual_pet.size(), PET_FIELDS.size())
		for field in PET_FIELDS:
			_check(label + "_pet_%d_%s" % [index, field],
				JSON.parse_string(JSON.stringify(actual_pet.get(field))),
				JSON.parse_string(JSON.stringify(expected_pet.get(field))))
		_check(label + "_derived_stats_%d" % index,
			JSON.parse_string(JSON.stringify(PetRoster.stats(actual_pet))),
			JSON.parse_string(JSON.stringify(expected["stats"].get(str(actual_pet["pet_uid"]), {}))))
	_check(label + "_active_uid", GameState.active_pet_uid, int(expected["active_pet_uid"]))
	_check(label + "_next_uid", GameState.next_pet_uid, int(expected["next_pet_uid"]))
	_check(label + "_beast_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), int(expected["beasts"]))
	_check(label + "_money", GameState.money, int(expected["money"]))
	# JSON object keys become strings. Canonicalize both sides for inventory parity.
	_check(label + "_inventory", JSON.parse_string(JSON.stringify(GameState.items)),
		JSON.parse_string(JSON.stringify(expected["items"])))
	var expected_notes: Dictionary = expected.get("notes", {})
	_check(label + "_notes", JSON.parse_string(JSON.stringify(GameState.notes)),
		JSON.parse_string(JSON.stringify(expected_notes)))
	_check(label + "_rare_drop_marker_presence",
		GameState.notes.has("pet_rare_drop_seen"), expected_notes.has("pet_rare_drop_seen"))
	if expected_notes.has(0) or expected_notes.has("0"):
		_check(label + "_numeric_note_zero", GameState.notes.get(0),
			int(expected_notes.get(0, expected_notes.get("0"))))

func _remove_isolated_file(path: String) -> void:
	if FileAccess.file_exists(path):
		_check("isolated_fixture_removes_" + path.get_file(),
			DirAccess.remove_absolute(path), OK)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
