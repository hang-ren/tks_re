extends Node
## Main.tscn 真实菜单存档与地图重挂载集成探针。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var checks: int = 0
var errors: Array[String] = []
var _main: Node
var _saved_pet_fixture: Dictionary = {}

func _ready() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		_fail("SANGUO_SAVE_ROOT is required", 2)
		return
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	for _frame in 120:
		if _main.get("current_map") != null:
			break
		await get_tree().process_frame
	var map := _main.get("current_map") as MapScene
	if map == null or map.player == null:
		_fail("Main.tscn did not mount a playable map", 3)
		return
	var target := _find_runtime_entity(map)
	if target == null:
		_fail("test map has no non-player entity", 4)
		return
	var menu := _main.get_node("%GameMenu") as GameMenu
	if menu == null:
		_fail("Main.tscn has no GameMenu", 5)
		return

	await _roundtrip(_main, menu, map, target, 1, false)
	if errors.is_empty():
		map = _main.get("current_map") as MapScene
		target = _find_runtime_entity(map)
		await _roundtrip(_main, menu, map, target, 2, true)
	await _boat_roundtrip(3, false)
	await _boat_roundtrip(4, true)
	if not _saved_pet_fixture.is_empty():
		_main._on_title_load(1)
		map = _main.get("current_map") as MapScene
		_check("title_load_map_present", map != null)
		if map != null:
			map._abort_scripts_and_walks()
			map.set_process(false)
			_check_loaded_pets("title_load", false, map, _saved_pet_fixture)
	await _finish()

func _boat_roundtrip(slot: int, native_only: bool) -> void:
	GameState.reset_new_game()
	_main._mount_scene(0, Vector2i(2863, 2602), 8)
	var map := _main.get("current_map") as MapScene
	map._abort_scripts_and_walks()
	map.set_process(false)
	await get_tree().create_timer(0.1, true, false, true).timeout
	var hero := map.entities.get(0) as EntityRoot
	var boat := map.entities.get(1758) as EntityRoot
	_check("slot_%d_boat_entities_present" % slot, hero != null and boat != null)
	if hero == null or boat == null:
		return
	hero.set_map_position(Vector2(2863, 2602))
	hero.set_direction_value(8)
	boat.set_map_position(Vector2(3395, 2900))
	boat.set_direction_value(3)
	map.set_player_entity(1758)
	_check("slot_%d_boat_save" % slot, GameState.save_game(slot))
	if native_only:
		var remove_error := DirAccess.remove_absolute(
			ProjectSettings.globalize_path(GameState.save_path(slot)))
		_check("slot_%d_boat_json_removed" % slot, remove_error == OK)
	_main._on_title_load(slot)
	var restored := _main.get("current_map") as MapScene
	restored._abort_scripts_and_walks()
	restored.set_process(false)
	await get_tree().create_timer(0.1, true, false, true).timeout
	hero = restored.entities.get(0) as EntityRoot
	boat = restored.entities.get(1758) as EntityRoot
	_check("slot_%d_boat_controlled" % slot, restored.player == boat)
	_check("slot_%d_boat_position" % slot, boat != null and boat.position == Vector2(3395, 2900))
	_check("slot_%d_boat_direction" % slot, boat != null and boat.direction == 3)
	_check("slot_%d_hidden_hero_position" % slot,
		hero != null and hero.position == Vector2(2863, 2602))
	_check("slot_%d_hidden_hero_direction" % slot, hero != null and hero.direction == 8)
	restored.set_player_entity(0)
	_check("slot_%d_disembark_position" % slot,
		restored.player == hero and hero.position == Vector2(2863, 2602))

func _find_runtime_entity(map: MapScene) -> EntityRoot:
	for value in map.entities.values():
		var entity := value as EntityRoot
		if entity != null and entity != map.player:
			return entity
	return null

func _roundtrip(main: Node, menu: GameMenu, map: MapScene, target: EntityRoot,
		slot: int, native_only: bool) -> void:
	if target == null or map.player == null:
		_check("roundtrip_entities_present_slot_%d" % slot, false)
		return
	# 本探针只验证存档编解码与重挂载，不验证剧情脚本时序。场景6的开场DEFINE
	# 65601536 含 SetPos(-1,290,576,*)，读档后第一次逻辑拍会合法地把受控实体
	# 搬回剧情起点。若不隔离，读档断言会把"脚本按原版执行"误判成存档丢失。
	# 因此先中止脚本并停表，再由本探针独占受控实体位置。
	map._abort_scripts_and_walks()
	map.set_process(false)
	var player_id := map.player.entity_id
	var scene_id := map.scene_id
	var player_pos := Vector2i(roundi(map.player.position.x) + slot,
		 roundi(map.player.position.y) + slot * 2)
	var player_dir := posmod(map.player.direction + slot, 8) + 1
	var entity_id := target.entity_id
	var entity_dir := posmod(target.direction + slot + 2, 8) + 1
	var entity_pos := Vector2i(roundi(target.position.x) + 11 + slot,
		 roundi(target.position.y) + 17 + slot)
	var marker := {
		"wait": 5 + slot,
		"tick": 2 + slot,
		"pc": 30 + slot,
		"saved_pc": 10 + slot,
		"defunit": 1 + slot,
	}
	var pet_fixture := _prepare_pet_roster(slot)
	if not native_only:
		_saved_pet_fixture = pet_fixture.duplicate(true)
	menu.open("save")
	await get_tree().create_timer(0.1, true, false, true).timeout
	map.player.set_map_position(player_pos)
	map.player.set_direction_value(player_dir)
	target.set_direction_value(entity_dir)
	_set_runtime_marker(target, entity_pos, marker)
	menu._on_click(Vector2(470, 128 + 150 * (slot - 1)))
	await get_tree().create_timer(0.1, true, false, true).timeout
	var json_path := GameState.save_path(slot)
	var native_path := GameState.native_save_path(slot)
	_check("slot_%d_json_written" % slot, FileAccess.file_exists(json_path))
	_check("slot_%d_native_written" % slot, FileAccess.file_exists(native_path))
	_check("slot_%d_save_indexed" % slot, GameState.has_save(slot))
	if FileAccess.file_exists(json_path) and FileAccess.file_exists(native_path):
		_check_saved_formats(slot, player_id, player_pos, player_dir,
			entity_id, entity_pos, entity_dir, marker)
	if native_only and FileAccess.file_exists(json_path):
		var remove_error := DirAccess.remove_absolute(ProjectSettings.globalize_path(json_path))
		_check("slot_%d_json_removed_for_native_fallback" % slot, remove_error == OK)

	# Diverge the live state so a passing assertion proves the saved values were restored.
	GameState.current_scene = map.scene_id + 1
	GameState.controlled_entity = -99
	map.player.set_map_position(player_pos + Vector2i(9, 9))
	map.player.set_direction_value(posmod(player_dir, 8) + 1)
	_set_runtime_marker(target, entity_pos + Vector2i(13, 7), {
		"wait": 99, "tick": 99, "pc": 999, "saved_pc": 998, "defunit": 997,
	})
	GameState.normalize_pet_state([], -1, 90)
	var replacement := GameState.add_pet(138, 999, 1, "读档前的临时宠物")
	_check("slot_%d_replacement_pet_created" % slot, not replacement.is_empty())
	if not replacement.is_empty():
		GameState.set_active_pet(int(replacement["pet_uid"]))
	menu.close()
	menu._on_click(Vector2(270, 310))
	_check("slot_%d_load_mode_selected" % slot, menu._save_mode == 1)
	menu._on_click(Vector2(470, 128 + 150 * (slot - 1)))
	# 逐帧等待重挂载完成，并在挂载后的第一帧立刻冻结新实例：
	# 开场DEFINE 65601536 的 SetPos(-1,290,576,*) 会在第一次逻辑拍把受控
	# 实体搬回剧情起点（原版正确行为），若放任它跑，本探针就无法区分
	# "存档位置已恢复"与"脚本按剧情覆盖"。这里只读快照值做断言。
	var restored_map: MapScene = null
	var previous_map := map
	for _frame in 120:
		await get_tree().process_frame
		var candidate := main.get("current_map") as MapScene
		if candidate != null and candidate != previous_map:
			candidate._abort_scripts_and_walks()
			candidate.set_process(false)
			restored_map = candidate
			break
	if restored_map == null:
		restored_map = main.get("current_map") as MapScene
		if restored_map != null and is_instance_valid(restored_map):
			restored_map._abort_scripts_and_walks()
			restored_map.set_process(false)
	_check("slot_%d_loaded_scene" % slot, restored_map != null and restored_map.scene_id == scene_id)
	_check("slot_%d_controlled_entity" % slot, GameState.controlled_entity == player_id)
	if restored_map == null:
		return
	_check_loaded_pets("menu_load_slot_%d" % slot, native_only, restored_map, pet_fixture)
	_check("slot_%d_player_spawn" % slot,
		restored_map.player != null and restored_map.player.position == Vector2(player_pos))
	_check("slot_%d_player_direction" % slot,
		restored_map.player != null and restored_map.player.direction == player_dir)
	var restored_entity := restored_map.entities.get(entity_id) as EntityRoot
	_check("slot_%d_runtime_entity_mounted" % slot, restored_entity != null)
	if restored_entity == null:
		return
	_check("slot_%d_entity_position" % slot, restored_entity.position == Vector2(entity_pos))
	_check("slot_%d_entity_direction" % slot, restored_entity.direction == entity_dir)
	_check("slot_%d_entity_wait" % slot, restored_entity.record.script_wait_ticks == int(marker.wait))
	_check("slot_%d_entity_tick" % slot, restored_entity.record.script_tick_count == int(marker.tick))
	_check("slot_%d_entity_pc" % slot, restored_entity.record.script_pc == int(marker.pc))
	_check("slot_%d_entity_saved_pc" % slot, restored_entity.record.script_saved_pc == int(marker.saved_pc))
	_check("slot_%d_entity_defunit" % slot, restored_entity.record.script_defunit_idx == int(marker.defunit))
	print("MAIN_SAVE_LOAD_PROBE slot=", slot,
		" route=", "native" if native_only else "json",
		" scene=", restored_map.scene_id, " player=", player_id,
		" entity=", entity_id, " pos=", entity_pos, " pc=", marker.pc)

func _prepare_pet_roster(slot: int) -> Dictionary:
	GameState.normalize_pet_state([], -1, 1)
	GameState.add_counter(GameState.COUNTER_BEASTS, 10000)
	for species_id in [129, 140, 133]:
		var pet := GameState.add_pet(species_id, 700 + slot, 10 + slot, "存档灵兽%d" % species_id)
		_check("slot_%d_pet_%d_created" % [slot, species_id], not pet.is_empty())
		if pet.is_empty():
			continue
		var uid := int(pet["pet_uid"])
		for skill_id in [1001, 1003, PetSkills.exclusive_skill_for_species(species_id)]:
			_check("slot_%d_pet_%d_learns_%d" % [slot, species_id, skill_id],
				GameState.learn_pet_skill(uid, skill_id))
		for item_id in [9003, 9006, 9009]:
			GameState.add_item(item_id, 1)
			_check("slot_%d_pet_%d_equips_%d" % [slot, species_id, item_id],
				GameState.equip_pet_item(uid, item_id))
		var stats := GameState.pet_stats(uid)
		pet["hp"] = maxi(1, int(stats["max_hp"]) / 3)
		pet["mp"] = int(stats["max_mp"]) / 2
	if GameState.pets.size() < 2:
		return {}
	var active_uid := int(GameState.pets[1]["pet_uid"])
	_check("slot_%d_pet_selected" % slot, GameState.set_active_pet(active_uid))
	return {
		"pets": GameState.pets.duplicate(true),
		"active_pet_uid": active_uid,
		"next_pet_uid": GameState.next_pet_uid,
		"stats": GameState.pet_stats(active_uid).duplicate(true),
	}

func _check_loaded_pets(label: String, native_only: bool, map: MapScene,
		expected: Dictionary) -> void:
	if native_only:
		_check(label + "_pet_roster_empty", GameState.pets.is_empty())
		_check(label + "_active_pet_cleared", GameState.active_pet_uid == -1)
		_check(label + "_pet_uid_sequence_reset", GameState.next_pet_uid == 1)
		_check(label + "_pet_follower_cleared", map.pet_follower == null)
	else:
		_check(label + "_complete_pet_roster", GameState.pets == expected.get("pets", []))
		_check(label + "_active_pet_uid",
			GameState.active_pet_uid == int(expected.get("active_pet_uid", -1)))
		_check(label + "_next_pet_uid",
			GameState.next_pet_uid == int(expected.get("next_pet_uid", -1)))
		_check(label + "_derived_pet_stats",
			GameState.pet_stats(GameState.active_pet_uid) == expected.get("stats", {}))
		var follower := map.pet_follower
		_check(label + "_pet_follower_created", follower != null)
		if follower != null:
			_check(label + "_pet_follower_uid",
				int(follower.get("_pet_uid")) == GameState.active_pet_uid)
			_check(label + "_pet_follower_player", follower.get("_player") == map.player)
			_check(label + "_pet_follower_texture", follower.sprite.texture != null)

	var battle := _main.get_node("%Battle") as BattleScene
	_check(label + "_battle_loads", battle._setup_battle(198))
	var pet_units := battle.allies.filter(
		func(unit: Dictionary) -> bool: return bool(unit.get("is_pet", false)))
	_check(label + "_battle_pet_count", pet_units.size() == (0 if native_only else 1))
	if not native_only and not pet_units.is_empty():
		var unit: Dictionary = pet_units[0]
		var pet := GameState.pet_by_uid(GameState.active_pet_uid)
		_check(label + "_battle_pet_uid", int(unit["pet_uid"]) == GameState.active_pet_uid)
		_check(label + "_battle_pet_name", String(unit["name"]) == String(pet["display_name"]))
		_check(label + "_battle_pet_hp", int(unit["hp"]) == int(pet["hp"]))
		_check(label + "_battle_pet_mp", int(unit["mp"]) == int(pet["mp"]))
		_check(label + "_battle_pet_skills", unit["pet_skills"] == pet["learned_skills"])
		_check(label + "_battle_pet_equipment", unit["pet_equipment"] == pet["equipment"])
		for field in ["level", "species_id"]:
			_check(label + "_battle_pet_" + field, int(unit[field]) == int(pet[field]))
		for field in ["atk", "def", "hit", "eva", "spd", "mov", "max_hp", "max_mp"]:
			_check(label + "_battle_pet_" + field,
				int(unit[field]) == int(expected.get("stats", {}).get(field, -1)))
	battle._cleanup()

func _set_runtime_marker(entity: EntityRoot, pos: Vector2i, marker: Dictionary) -> void:
	entity.set_map_position(Vector2(pos))
	entity.record.script_wait_ticks = int(marker.wait)
	entity.record.script_tick_count = int(marker.tick)
	entity.record.script_pc = int(marker.pc)
	entity.record.script_saved_pc = int(marker.saved_pc)
	entity.record.script_defunit_idx = int(marker.defunit)

func _check_saved_formats(slot: int, player_id: int, player_pos: Vector2i, player_dir: int,
		entity_id: int, entity_pos: Vector2i, entity_dir: int, marker: Dictionary) -> void:
	var json_data = JSON.parse_string(FileAccess.get_file_as_string(GameState.save_path(slot)))
	_check("slot_%d_json_parses" % slot, json_data is Dictionary)
	if json_data is Dictionary:
		_check("slot_%d_json_scene" % slot, int(json_data.get("current_scene", -1)) == GameState.current_scene)
		_check("slot_%d_json_controlled_entity" % slot,
			int(json_data.get("controlled_entity", -1)) == player_id)
		var saved_pos: Array = json_data.get("player_pos", [])
		_check("slot_%d_json_player_position" % slot,
			saved_pos.size() >= 2 and Vector2i(int(saved_pos[0]), int(saved_pos[1])) == player_pos)
		_check("slot_%d_json_player_direction" % slot,
			int(json_data.get("player_dir", -1)) == player_dir)
		var overrides: Dictionary = json_data.get("entity_overrides", {})
		var saved_entity: Dictionary = overrides.get(str(entity_id), {})
		var raw: Array = saved_entity.get("runtime_raw", [])
		_check("slot_%d_json_runtime_words" % slot, raw.size() == 96)
		if raw.size() == 96:
			_check("slot_%d_json_runtime_position" % slot,
				int(raw[10]) == entity_pos.x and int(raw[11]) == entity_pos.y)
			_check("slot_%d_json_runtime_wait" % slot, int(raw[3]) == int(marker.wait))
			_check("slot_%d_json_runtime_tick" % slot, int(raw[5]) == int(marker.tick))
			_check("slot_%d_json_runtime_direction" % slot, int(raw[13]) == entity_dir)
			_check("slot_%d_json_runtime_pc" % slot, int(raw[42]) == int(marker.pc))
			_check("slot_%d_json_runtime_saved_pc" % slot, int(raw[43]) == int(marker.saved_pc))
			_check("slot_%d_json_runtime_defunit" % slot, int(raw[44]) == int(marker.defunit))
	var segments := TKSSaveCodec.load_sav(GameState.native_save_path(slot))
	var mats: PackedByteArray = segments.get("tkmats", PackedByteArray())
	var offset := entity_id * GameState.TKMAT_RECORD_SIZE
	_check("slot_%d_native_runtime_frame" % slot, mats.size() >= offset + 96 * 4)
	if mats.size() >= offset + 96 * 4:
		_check("slot_%d_native_runtime_position" % slot,
			mats.decode_s32(offset + 40) == entity_pos.x and mats.decode_s32(offset + 44) == entity_pos.y)
		_check("slot_%d_native_runtime_wait" % slot,
			mats.decode_s32(offset + 12) == int(marker.wait))
		_check("slot_%d_native_runtime_tick" % slot,
			mats.decode_s32(offset + 20) == int(marker.tick))
		_check("slot_%d_native_runtime_direction" % slot,
			mats.decode_s32(offset + 13 * 4) == entity_dir)
		_check("slot_%d_native_runtime_pc" % slot,
			mats.decode_s32(offset + 42 * 4) == int(marker.pc))
		_check("slot_%d_native_runtime_saved_pc" % slot,
			mats.decode_s32(offset + 43 * 4) == int(marker.saved_pc))
		_check("slot_%d_native_runtime_defunit" % slot,
			mats.decode_s32(offset + 44 * 4) == int(marker.defunit))

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		errors.append(label)
		push_error("MAIN_SAVE_LOAD_PROBE " + label)

func _finish() -> void:
	print("MAIN_SAVE_LOAD_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	GameState.set_active_map(null)
	if is_instance_valid(_main):
		_main.queue_free()
		await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _fail(message: String, code: int) -> void:
	push_error("MAIN_SAVE_LOAD_PROBE " + message)
	get_tree().quit(code)
