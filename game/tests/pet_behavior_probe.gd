extends Node

const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")

var checks := 0
var errors: Array[String] = []
var battle: BattleScene

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.reset_new_game()
	var pet_record := GameState.add_pet(140, 2200, 10, "复核狼")
	_check("pet_fixture_created", not pet_record.is_empty())
	pet_record["learned_skills"] = [
		1001, 1002, 1003, 1004, 1101, 1102, 1103, 1104, 1105,
		1106, 1107, 1108, 1109,
	]
	GameState.set_active_pet(int(pet_record.get("pet_uid", -1)))

	battle = BATTLE_SCENE.instantiate()
	add_child(battle)
	for frame in 4:
		await get_tree().process_frame
	battle._debug_speed = 500.0
	_check("battle_fixture_loads", battle._setup_battle(198))
	battle._start_speed_scale()
	battle.show()
	var hero: Dictionary = battle.allies[0]
	var pet: Dictionary = battle.allies.filter(
		func(unit: Dictionary) -> bool: return bool(unit.get("is_pet", false)))[0]
	var enemy: Dictionary = battle.enemies[0]
	var distant_enemy := battle._make_enemy_unit(105, 10, 20, 0)
	battle.enemies.append(distant_enemy)
	battle.units.append(distant_enemy)
	battle._place_unit(distant_enemy, Vector2i(16, 15), 1)
	_prepare_unit(hero, Vector2i(10, 15), 9999)
	_prepare_unit(pet, Vector2i(11, 15), 1000)
	_prepare_unit(enemy, Vector2i(12, 15), 100000)
	_prepare_unit(distant_enemy, Vector2i(16, 15), 100000)
	battle.active = pet

	var pet_stats := PetRoster.stats(pet_record)
	_check("tough_hide_adds_hp",
		int(pet_stats.get("max_hp", 0)), int(PetRoster.species_stats(140, 10).get("max_hp", 0)) * 11 / 10)
	_check("spirit_leap_adds_move",
		int(pet_stats.get("mov", 0)), int(PetRoster.species_stats(140, 10).get("mov", 0)) + 1)
	_check("exclusive_skill_scope_is_reported", PetSkills.is_exclusive_skill(1101))
	_check("wind_element_uses_weather_key", String(PetSkills.get_skill(1104).get("element", "")), "風")
	_check("water_element_uses_weather_key", String(PetSkills.get_skill(1105).get("element", "")), "水")
	_check("gale_spiral_effect_anchors_to_target",
		battle._pet_skill_effect_cell(1104, pet, enemy), enemy.get("cell"))
	Weather.set_fixed_weather(3)
	var previous_pet_attack := int(pet["atk"])
	pet["atk"] = 500
	var weather_rng := battle._rng.snapshot()
	var neutral_damage := battle._roll_pet_skill_damage(pet, enemy, 1.0, "無", 10)
	battle._rng.restore(weather_rng)
	var wind_damage := battle._roll_pet_skill_damage(pet, enemy, 1.0, "風", 10)
	_check("wind_skill_uses_weather_multiplier",
		wind_damage == roundi(float(neutral_damage) * 1.2))
	pet["atk"] = previous_pet_attack
	Weather.set_fixed_weather(-1)

	var enemy_hp_before := int(enemy["hp"])
	pet["hit"] = 999
	enemy["eva"] = 0
	await _run_pet_skill(1001, pet, enemy)
	_check("claw_rend_spends_mp", int(pet["mp"]), 980)
	_check("claw_rend_damages_target", int(enemy["hp"]) < enemy_hp_before)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	pet["hit"] = 999
	enemy["eva"] = 0
	battle._rng = TksRandom.new(_find_landed_seed(pet, enemy))
	await _run_pet_skill(1002, pet, enemy)
	_check("dread_roar_applies_attack_down", int(enemy.get("pet_attack_down_turns", 0)), 3)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	enemy.erase("pet_attack_down_turns")
	pet["mp"] = 1000
	pet["hit"] = 1
	enemy["eva"] = 999
	battle._rng = TksRandom.new(_find_miss_seed(pet, enemy))
	await _run_pet_skill(1002, pet, enemy)
	_check("dread_roar_miss_skips_attack_down",
		int(enemy.get("pet_attack_down_turns", 0)), 0)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	pet["hit"] = 999
	enemy["eva"] = 0
	var pack_fixture := _find_pack_hunt_fixture(pet, enemy)
	_check("pack_hunt_reaches_follow_up_hit",
		int(pack_fixture.get("hits", 0)) > 1)
	battle._rng = TksRandom.new(int(pack_fixture.get("seed", 1)))
	await _run_pet_skill(1101, pet, enemy)
	_check("pack_hunt_applies_all_triggered_hits",
		100000 - int(enemy["hp"]), int(pack_fixture.get("damage", 0)))

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	enemy["def"] = 100
	await _run_pet_skill(1102, pet, enemy)
	_check("tiger_pounce_applies_shatter",
		BattleRules.has_status(enemy, 1) and int(enemy.get("status_turns", {}).get(1, 0)) == 2)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	_reset_target(distant_enemy, Vector2i(16, 15), 100000)
	pet["mp"] = 1000
	await _run_pet_skill(1106, pet, enemy)
	_check("silken_web_applies_bind_and_poison",
		BattleRules.has_status(enemy, 4) and BattleRules.has_status(enemy, 27)
			and int(enemy.get("status_turns", {}).get(4, 0)) == 3
			and int(enemy.get("status_turns", {}).get(27, 0)) == 3)
	_check("silken_web_stops_at_radius_three",
		int(distant_enemy["hp"]), 100000)
	_check("silken_web_does_not_status_distant_enemy",
		not BattleRules.has_status(distant_enemy, 4)
			and not BattleRules.has_status(distant_enemy, 27))

	_reset_target(enemy, Vector2i(12, 15), 100000)
	_reset_target(distant_enemy, Vector2i(16, 15), 100000)
	pet["mp"] = 1000
	await _run_pet_skill(1107, pet, enemy)
	_check("dragon_advance_applies_defense_down",
		int(enemy.get("pet_defense_down_turns", 0)), 3)
	_check("dragon_advance_reaches_all_enemies",
		int(distant_enemy.get("pet_defense_down_turns", 0)), 3)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	_reset_target(distant_enemy, Vector2i(16, 15), 100000)
	enemy["mp"] = 100
	distant_enemy["mp"] = 100
	pet["mp"] = 1000
	await _run_pet_skill(1109, pet, enemy)
	_check("tidal_fury_drains_ten_percent_mp", int(enemy["mp"]), 90)
	_check("tidal_fury_hits_all_enemies", int(distant_enemy["mp"]), 90)

	_reset_target(enemy, Vector2i(12, 15), 1000)
	enemy["mp"] = 60
	var tidal_events: Array = []
	battle._queue_pet_skill_hit(tidal_events, {}, pet, enemy, 1, 0,
		1 << 4, 3, false, 10)
	tidal_events[0]["callable"].call()
	_check("tidal_fury_drains_mp_after_nonlethal_status_hit", int(enemy["mp"]), 50)
	_check("tidal_fury_applies_status_with_hit", BattleRules.has_status(enemy, 4))

	_reset_target(enemy, Vector2i(12, 15), 1)
	enemy["mp"] = 60
	var lethal_tidal_events: Array = []
	battle._queue_pet_skill_hit(lethal_tidal_events, {}, pet, enemy, 100, 0,
		1 << 4, 3, false, 10)
	lethal_tidal_events[0]["callable"].call()
	_check("lethal_tidal_hit_does_not_apply_followup", int(enemy["mp"]), 60)
	_check("lethal_tidal_hit_kills_target", not bool(enemy["alive"]))

	_reset_target(enemy, Vector2i(12, 15), 1000)
	enemy["mp"] = 5
	var low_mp_tidal_events: Array = []
	battle._queue_pet_skill_hit(low_mp_tidal_events, {}, pet, enemy, 1, 0,
		0, 0, false, 10)
	low_mp_tidal_events[0]["callable"].call()
	_check("tidal_fury_clamps_mp_loss_to_available_mp", int(enemy["mp"]), 0)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	var wing_hp_before := int(enemy["hp"])
	await _run_pet_skill(1108, pet, enemy)
	_check("great_wings_spends_two_segments", int(pet["mp"]), 880)
	_check("great_wings_hits_target", int(enemy["hp"]) < wing_hp_before)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	battle._extra_move_pending = false
	await _run_pet_skill(1104, pet, enemy)
	_check("gale_spiral_requests_extra_move", battle._extra_move_pending)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	hero["hp"] = maxi(1, int(hero["max_hp"]) / 2)
	pet["hp"] = maxi(1, int(pet["max_hp"]) / 2)
	var healing_before := int(hero["hp"]) + int(pet["hp"])
	await _run_pet_skill(1105, pet, pet)
	_check("dew_blessing_heals_or_regens",
		int(hero["hp"]) + int(pet["hp"]) > healing_before
			or int(hero.get("pet_regen_turns", 0)) > 0
			or int(pet.get("pet_regen_turns", 0)) > 0)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["mp"] = 1000
	pet["atk"] = 1
	enemy["atk"] = 1
	var enemy_hp_before_duel := int(enemy["hp"])
	await _run_pet_skill(1103, pet, enemy)
	_check("last_stand_ends_cleanly", not bool(pet.get("pet_last_stand_active", false)))
	_check("last_stand_runs_duel", int(enemy["hp"]) < enemy_hp_before_duel)

	_reset_target(enemy, Vector2i(12, 15), 100000)
	pet["alive"] = true
	pet["dying"] = false
	pet["hp"] = int(pet["max_hp"])
	pet["node"].visible = true
	battle._move_unit_to_cell(hero, Vector2i(10, 15))
	battle._move_unit_to_cell(pet, Vector2i(11, 15))
	battle._remove_unit(pet, false, false)
	battle.active = hero
	hero["mp"] = 9999
	battle._choose_skill(13)
	_check("revive_target_selection_includes_dead_pet",
		battle._targets.any(func(unit: Dictionary) -> bool:
			return unit.get("cell", Vector2i(-1, -1)) == pet.get("cell", Vector2i(-2, -2))))
	await battle._on_board_click(pet.get("cell", Vector2i(-1, -1)))
	_check("revive_reactivates_dead_pet", bool(pet.get("alive", false)))
	_check("revive_restores_twenty_percent_hp", int(pet.get("hp", 0)),
		roundi(float(pet.get("max_hp", 1)) * 0.2))
	_check("revive_shows_pet_node", bool(pet["node"].visible))

	battle._end_speed_scale()
	battle._cleanup()
	battle.queue_free()
	await get_tree().process_frame
	print("PET_BEHAVIOR ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_pet_skill(skill_id: int, caster: Dictionary, target: Dictionary) -> void:
	battle.active = caster
	battle._pending_skill = {
		"id": skill_id,
		"pet_skill": true,
		"pet_data": PetSkills.get_skill(skill_id),
	}
	await battle._execute_pet_skill(target)

func _prepare_unit(unit: Dictionary, cell: Vector2i, hp: int) -> void:
	battle._move_unit_to_cell(unit, cell)
	unit["alive"] = true
	unit["dying"] = false
	unit["hp"] = hp
	unit["max_hp"] = hp
	unit["mp"] = 1000
	unit["status"] = 0
	unit["status_turns"] = {}
	unit["status_slots"] = [-1, -1, -1, -1, -1, -1, -1, -1]
	unit.erase("pet_attack_down_turns")
	unit.erase("pet_defense_down_turns")
	unit.erase("pet_regen_turns")
	unit.erase("pet_regen_amount")
	if unit.get("node") != null:
		unit["node"].visible = true
	battle._update_occupied()

func _reset_target(target: Dictionary, cell: Vector2i, hp: int) -> void:
	_prepare_unit(target, cell, hp)
	target["eva"] = 0
	target["def"] = 1
	target["mp"] = 100
	battle._rng = TksRandom.new(1)

func _find_landed_seed(caster: Dictionary, target: Dictionary) -> int:
	var attack_range := battle._attack_range(caster)
	for candidate in range(1, 10000):
		var rng := TksRandom.new(candidate)
		if BattleRules.normal_attack_lands(caster, target, rng, 0, attack_range, 0, 4):
			return candidate
	return 1

func _find_miss_seed(caster: Dictionary, target: Dictionary) -> int:
	var attack_range := battle._attack_range(caster)
	for candidate in range(1, 10000):
		var rng := TksRandom.new(candidate)
		if not BattleRules.normal_attack_lands(caster, target, rng, 0, attack_range, 0, 4):
			return candidate
	return 1

func _find_pack_hunt_fixture(caster: Dictionary, target: Dictionary) -> Dictionary:
	for candidate in range(1, 10000):
		battle._rng = TksRandom.new(candidate)
		var remaining_hp := int(target["hp"])
		var total_damage := 0
		var hit_count := 0
		var multiplier := 1.0
		for hit in 32:
			if remaining_hp <= 0:
				break
			var damage := battle._roll_pet_skill_damage(
				caster, target, multiplier, "無", battle._attack_range(caster))
			hit_count += 1
			if damage > 0:
				total_damage += damage
				remaining_hp = maxi(0, remaining_hp - damage)
			if remaining_hp <= 0 or battle._rng.randi_range(1, 100) > 15:
				break
			multiplier *= 0.7
		if hit_count > 1 and total_damage > 0:
			return {"seed": candidate, "hits": hit_count, "damage": total_damage}
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
