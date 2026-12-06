extends Node

const FRAME_SEQUENCE_SCRIPT := preload("res://features/world/map/FrameSequence.gd")
const PET_FOLLOWER_SCENE: PackedScene = preload("res://features/world/map/PetFollower.tscn")
const MAP_ENTITY_SCENE: PackedScene = preload("res://features/world/map/entity/MapEntity.tscn")

var checks := 0
var errors: Array[String] = []
var _pet_roster_events := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.reset_new_game()
	_check("nine_species_catalogued", BeastCatalog.all_species().size(), 9)
	var created: Array[Dictionary] = []
	for species_id in BeastCatalog.species_ids().slice(0, PetRoster.MAX_PETS):
		var pet := GameState.add_pet(species_id, 1200 + species_id, 7)
		_check("pet_created_%d" % species_id, not pet.is_empty())
		if not pet.is_empty():
			created.append(pet)
	_check("pet_capacity_is_three", GameState.pets.size(), PetRoster.MAX_PETS)
	GameState.pet_roster_changed.connect(Callable(self, "_on_pet_roster_changed"))
	var battle_pet: Dictionary = GameState.pets[1]
	var battle_state := {
		"is_pet": true,
		"pet_uid": int(battle_pet["pet_uid"]),
		"hp": 0,
		"mp": -1,
		"max_mp": int(PetRoster.stats(battle_pet)["max_mp"]),
	}
	GameState.write_back_battle_pets([battle_state])
	_check("battle_pet_writeback_restores_dead_unit_to_one_hp",
		int(battle_pet["hp"]), 1)
	_check("battle_pet_writeback_clamps_mp",
		int(battle_pet["mp"]), 0)
	_check("battle_pet_writeback_emits_roster_change", _pet_roster_events, 1)
	GameState.write_back_battle_pets([battle_state])
	_check("unchanged_battle_pet_writeback_skips_roster_signal", _pet_roster_events, 1)
	GameState.pet_roster_changed.disconnect(Callable(self, "_on_pet_roster_changed"))

	var wolf := GameState.pets[0]
	wolf["hp"] = 1
	wolf["mp"] = 1
	GameState.apply_attribute(-1, 5, 10000)
	GameState.apply_attribute(-1, 6, 10000)
	var wolf_stats := PetRoster.stats(wolf)
	_check("inn_rest_restores_pet_hp", int(wolf["hp"]), int(wolf_stats["max_hp"]))
	_check("inn_rest_restores_pet_mp", int(wolf["mp"]), int(wolf_stats["max_mp"]))
	wolf["equipment"]["bracelet"] = 9003
	wolf["equipment"]["armor"] = 9006
	wolf["equipment"]["collar"] = 9009
	var equipped_stats := PetRoster.stats(wolf)
	_check("tier_three_bracelet_special_effect",
		int(equipped_stats["bracelet_double_chance"]), 30)
	_check("tier_three_armor_special_effect",
		bool(equipped_stats["lethal_guard_once"]), true)
	_check("tier_three_collar_special_effect",
		bool(equipped_stats["first_strike"]), true)

	var sequence := FRAME_SEQUENCE_SCRIPT.new()
	add_child(sequence)
	for species_id in BeastCatalog.species_ids():
		var pet := {
			"pet_uid": int(species_id),
			"species_id": int(species_id),
			"level": 7,
			"hp": 1,
			"mp": 1,
		}
		var follower := PET_FOLLOWER_SCENE.instantiate()
		add_child(follower)
		follower.configure(pet, sequence)
		_check("jvg_idle_frames_%d" % int(pet["species_id"]),
			follower.get("_idle_frames").size() > 0)
		_check("jvg_sprite_loaded_%d" % int(pet["species_id"]),
			follower.sprite.texture != null)
		follower.queue_free()
	sequence.queue_free()

	for skill_id in [1001, 1002, 1003, 1004, 1101, 1102, 1103, 1104, 1105,
			1106, 1107, 1108, 1109]:
		var skill := PetSkills.get_skill(skill_id)
		_check("pet_skill_data_%d" % skill_id, not skill.is_empty())
		_check("pet_skill_effect_anchor_%d" % skill_id, skill.has("effect_anchor"))
		if String(skill.get("kind", "")) == "active":
			_check("pet_skill_handler_%d" % skill_id, skill.has("handler"))
			_check("pet_skill_targeting_%d" % skill_id, skill.has("targeting"))
		else:
			_check("pet_passive_stats_%d" % skill_id, skill.has("passive_stats"))
	_check("wolf_exclusive_skill", PetSkills.exclusive_skill_for_species(140), 1101)
	_check("qilin_exclusive_skill", PetSkills.exclusive_skill_for_species(138), 1105)
	for skill_id in [1001, 1002, 1003, 1004, 1101, 1102, 1103, 1104, 1105,
			1106, 1107, 1108, 1109, 344]:
		var effect_path := PetSkills.effect_asset(skill_id)
		var texture := Assets.load_texture(effect_path)
		_check("pet_effect_asset_%d" % skill_id, texture != null)
		if texture != null:
			_check("pet_effect_atlas_width_%d" % skill_id, texture.get_width(), 2048)
			_check("pet_effect_atlas_height_%d" % skill_id, texture.get_height(), 224)

	if not GameState.pets.is_empty():
		GameState.set_active_pet(int(GameState.pets[0]["pet_uid"]))
		var map_scene := load(MapScene.scene_path_for(72)) as PackedScene
		var map := map_scene.instantiate() as MapScene
		add_child(map)
		map.enter()
		map.set_process(false)
		await get_tree().process_frame
		_check("map_binds_active_pet_follower", map.pet_follower != null)
		_check("map_follower_uses_current_player", map.pet_follower == null or map.pet_follower.get("_player") == map.player)
		var alternate_player := MAP_ENTITY_SCENE.instantiate() as EntityRoot
		alternate_player.entity_id = 5999
		alternate_player.entity_type = 200
		map.entity_layer.add_child(alternate_player)
		map.entities[alternate_player.entity_id] = alternate_player
		map.set_player_entity(alternate_player.entity_id)
		_check("set_player_rebinds_pet_follower",
			map.pet_follower == null or map.pet_follower.get("_player") == alternate_player)
		map.queue_free()

	print("PET_RUNTIME ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _on_pet_roster_changed() -> void:
	_pet_roster_events += 1
