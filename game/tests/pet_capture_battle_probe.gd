extends Node

const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")

var checks := 0
var errors: Array[String] = []
var battle: BattleScene

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("pet_capture_battle_probe requires isolated saves")
		get_tree().quit(2)
		return
	GameState.reset_new_game()
	var hero := GameState.character(0)
	hero.jp = 300
	_check("capture_skill_learns", GameState.learn_skill(0, 344))
	_check("capture_skill_equips", GameState.assign_skill_slot(0, 0, 344))
	battle = BATTLE_SCENE.instantiate()
	add_child(battle)
	for frame in 4:
		await get_tree().process_frame
	battle._debug_speed = 500.0
	_check("wolf_battle_loads", battle._setup_battle(198))
	battle.show()
	var attacker: Dictionary = battle.allies[0]
	var wolf: Dictionary = battle.enemies[0]
	_check("fixture_is_wolf", int(wolf.get("id", -1)), 105)
	attacker.hit = 999
	wolf.eva = 0
	wolf.hp = 1
	battle._move_unit_to_cell(attacker, Vector2i(10, 15))
	battle._move_unit_to_cell(wolf, Vector2i(11, 15))
	battle.active = attacker
	var commands := battle._battle_command_rows(attacker)
	_check("capture_command_is_visible",
		commands.any(func(row: Array) -> bool: return String(row[0]) == "skill:344"))
	battle._choose_capture_skill()
	_check("capture_target_selection_opens", battle._state == "select_target")
	_check("wolf_is_selectable", battle._targets.has(wolf))
	var attack_shape := BattleRules.basic_attack_shape(attacker)
	var seed := _success_seed(attacker, wolf, attack_shape)
	_check("deterministic_capture_seed_found", seed > 0)
	battle._rng = TksRandom.new(seed)
	await battle._execute_skill(wolf)
	_check("capture_creates_one_pet", GameState.pets.size(), 1)
	if not GameState.pets.is_empty():
		var pet: Dictionary = GameState.pets[0]
		var stats := PetRoster.species_stats(140, int(pet.get("level", 1)))
		_check("captured_species_is_wolf", int(pet.get("species_id", -1)), 140)
		_check("captured_pet_starts_at_full_hp",
			int(pet.get("hp", -1)), int(stats.get("max_hp", -2)))
		_check("captured_pet_starts_at_full_mp",
			int(pet.get("mp", -1)), int(stats.get("max_mp", -2)))
		_check("capture_does_not_auto_select",
			GameState.active_pet_uid, -1)
	_check("captured_enemy_counts_as_kill", battle._kills, 1)
	_check("captured_enemy_awards_common_beast_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), 4)
	_check("captured_enemy_enters_normal_reward_pool", battle._rewards.exp_pool > 0)
	_check("captured_enemy_removed", not bool(wolf.get("alive", true)))
	battle._cleanup()

	var captured_pet: Dictionary = GameState.pets[0]
	captured_pet["learned_skills"] = [1001]
	GameState.set_active_pet(int(captured_pet["pet_uid"]))
	_check("battle_with_active_pet_loads", battle._setup_battle(198))
	var pet_units: Array = battle.allies.filter(
		func(unit: Dictionary) -> bool: return bool(unit.get("is_pet", false)))
	_check("active_pet_joins_allies", pet_units.size(), 1)
	var pet_unit: Dictionary = pet_units[0] if not pet_units.is_empty() else {}
	if not pet_unit.is_empty():
		_check("pet_uses_player_faction", int(pet_unit.get("battle_faction", -1)), 100)
		_check("pet_uses_warpc_jvg_idle_block",
			int(pet_unit.get("block_idle", -1)), int(pet_unit.get("warpc_id", -1)) + 12)
		_check("pet_keeps_warpc_attack_count",
			int(pet_unit.get("atk_count", 0)),
			int(PetRoster.species_stats(140, int(captured_pet["level"])).get("atk_count", 1)))
		var pet_commands := battle._battle_command_rows(pet_unit)
		_check("pet_has_beast_strike_command",
			pet_commands.any(func(row: Array) -> bool: return String(row[0]) == "pet_skills"))
		_check("pet_cannot_use_items",
			not pet_commands.any(func(row: Array) -> bool: return String(row[0]) == "item"))
		_check("pet_lists_learned_active_skill",
			battle._pet_active_skill_ids(pet_unit).has(1001))
		var overlay_before := battle.unit_layer.get_child_count()
		battle._play_pet_skill_effect(1001, pet_unit.get("cell", Vector2i(-1, -1)))
		_check("pet_skill_effect_overlay_created",
			battle.unit_layer.get_child_count(), overlay_before + 1)
		var wolf_before_skill := int(battle.enemies[0].get("hp", 0))
		pet_unit["mp"] = 100
		pet_unit["hit"] = 999
		battle.enemies[0]["eva"] = 0
		battle.enemies[0]["hp"] = maxi(1, wolf_before_skill)
		battle._move_unit_to_cell(pet_unit, Vector2i(10, 15))
		battle._move_unit_to_cell(battle.enemies[0], Vector2i(11, 15))
		battle.active = pet_unit
		battle._pending_skill = {
			"id": 1001,
			"pet_skill": true,
			"pet_data": PetSkills.get_skill(1001),
		}
		await battle._execute_pet_skill(battle.enemies[0])
		_check("pet_skill_consumes_mp", int(pet_unit.get("mp", 0)), 80)
		_check("pet_skill_applies_damage",
			int(battle.enemies[0].get("hp", 0)) < wolf_before_skill
				or not bool(battle.enemies[0].get("alive", true)))
		pet_unit["hp"] = 0
		battle._rewards.write_back_pets(battle.allies)
		_check("dead_pet_returns_with_one_hp", int(captured_pet.get("hp", 0)), 1)
	battle._cleanup()

	GameState.pets.clear()
	GameState.active_pet_uid = -1
	GameState.counters[GameState.COUNTER_BEASTS] = 0
	_check("second_wolf_battle_loads", battle._setup_battle(198))
	var second_attacker: Dictionary = battle.allies[0]
	var second_wolf: Dictionary = battle.enemies[0]
	battle.active = second_attacker
	second_wolf.hp = int(second_wolf.max_hp)
	second_wolf.slot = 0
	for enemy in battle.enemies.slice(1):
		enemy.alive = false
	battle._rng = TksRandom.new(_escape_seed(10, false))
	battle._resolve_capture_hit(second_attacker, second_wolf)
	_check("first_failed_capture_is_retained", bool(second_wolf.get("alive", false)))
	_check("first_failed_capture_increments_count",
		int(battle._capture_failures.get(int(second_wolf.slot), 0)), 1)
	_check("failed_capture_gives_no_reward",
		battle._rewards.exp_pool == 0 and GameState.get_counter(GameState.COUNTER_BEASTS) == 0)
	battle._rng = TksRandom.new(_escape_seed(20, true))
	battle._resolve_capture_hit(second_attacker, second_wolf)
	_check("second_failure_can_escape", not bool(second_wolf.get("alive", true)))
	_check("escaped_animal_does_not_count_as_kill", battle._kills, 0)
	_check("escaped_animal_does_not_give_rewards",
		battle._rewards.exp_pool == 0 and battle._rewards.gold_pool == 0
			and GameState.get_counter(GameState.COUNTER_BEASTS) == 0)
	_check("escaped_animal_does_not_complete_objective", battle._objective_result, 0)
	_check("last_enemy_escape_is_victory", battle._battle_outcome(), 1)
	GameState.notes.erase("pet_rare_drop_seen")
	battle._rewards.reset()
	battle._award_pet_equipment_drop({"id": 97}, {"battle_faction": 100})
	_check("first_rare_drop_is_queued", battle._pet_rare_drop_pending)
	_check("first_rare_drop_not_committed_before_victory",
		not GameState.notes.has("pet_rare_drop_seen"))
	battle._cleanup()
	_check("lost_battle_resets_pending_drop", not battle._pet_rare_drop_pending)
	_check("lost_battle_keeps_first_drop_available",
		not GameState.notes.has("pet_rare_drop_seen"))
	_check("rare_retry_battle_loads", battle._setup_battle(198))
	battle._award_pet_equipment_drop({"id": 97}, {"battle_faction": 100})
	_check("rare_retry_queues_guaranteed_drop", battle._pet_rare_drop_pending)
	battle._rewards.grant_rewards([
		{"is_pet": false, "id": 0, "character": GameState.character(0)},
	], battle._rng)
	_check("rare_retry_grants_tier_three_item",
		battle._rewards.granted_drops.any(func(entry: Dictionary) -> bool:
			return int(PetEquipment.item(int(entry.get("item_id", -1))).get("tier", 0)) == 3))
	_check("rare_retry_commits_after_grant", battle._commit_first_rare_pet_drop())
	_check("granted_rare_drop_persists_flag",
		bool(GameState.notes.get("pet_rare_drop_seen", false)))
	battle._cleanup()
	battle.queue_free()
	await get_tree().process_frame
	print("PET_CAPTURE_BATTLE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _success_seed(attacker: Dictionary, target: Dictionary, shape: Dictionary) -> int:
	for candidate in range(1, 10000):
		var rng := TksRandom.new(candidate)
		var landed := BattleRules.normal_attack_lands(
			attacker,
			target,
			rng,
			int(shape.get("accuracy", 0)),
			int(shape.get("range", 1)),
			0,
			int(shape.get("exec_flags", 4))
		)
		if landed and rng.randi_range(0, 99) < 50:
			return candidate
	return 0

func _escape_seed(threshold: int, should_escape: bool) -> int:
	for candidate in range(1, 10000):
		var rng := TksRandom.new(candidate)
		rng.randi_range(0, 99)
		var escape_roll := rng.randi_range(0, 99)
		if (escape_roll < threshold) == should_escape:
			return candidate
	return 0

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
