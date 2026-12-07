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
		battle._play_pet_skill_effect(-1, pet_unit.get("cell", Vector2i(-1, -1)))
		battle._play_pet_skill_effect(1001, Vector2i(-1, -1))
		battle._play_pet_skill_effect(1003, pet_unit.get("cell", Vector2i(-1, -1)), 1.0, &"hit")
		battle._play_pet_skill_effect(1004, pet_unit.get("cell", Vector2i(-1, -1)), 1.0, &"hit")
		_check("invalid_pet_effect_requests_create_no_nodes",
			battle.unit_layer.get_child_count(), overlay_before)
		battle._play_pet_skill_effect(1001, pet_unit.get("cell", Vector2i(-1, -1)))
		_check("pet_skill_effect_overlay_created",
			battle.unit_layer.get_child_count(), overlay_before + 1)
		var effect := battle.unit_layer.get_child(-1) as PetEffectOverlay
		_check("pet_skill_effect_uses_pet_scale",
			effect.scale, Vector2.ONE * PetSkills.effect_scale(1001))
		_check("pet_skill_effect_records_attack_phase",
			StringName(effect.get_meta("pet_effect_phase", "")), &"attack")
		_check("pet_skill_effect_records_skill_id", int(effect.get_meta("pet_skill_id", -1)), 1001)
		var effect_cell: Vector2i = pet_unit.get("cell", Vector2i(-1, -1))
		_check("pet_skill_effect_uses_actor_base_z",
			effect.z_index, (effect_cell.x + effect_cell.y) * 10 + 20)
		var unit_sprite := pet_unit.get("sprite") as Sprite2D
		var expected_anchor := battle.cell_to_px(effect_cell.x, effect_cell.y)
		expected_anchor.y += unit_sprite.position.y + unit_sprite.texture.get_height()
		_check("pet_skill_effect_aligns_with_sprite_feet", effect.position, expected_anchor)
		var scheduled_effects: Array = []
		var scheduled_before := battle.unit_layer.get_child_count()
		battle._queue_pet_skill_effect(scheduled_effects, 1001, effect_cell, 6, 0.75)
		_check("scheduled_pet_effect_waits_for_action_event",
			battle.unit_layer.get_child_count(), scheduled_before)
		battle._fire_action_events(scheduled_effects, 5)
		_check("scheduled_pet_effect_skips_earlier_frames",
			battle.unit_layer.get_child_count(), scheduled_before)
		battle._fire_action_events(scheduled_effects, 6)
		_check("scheduled_pet_effect_fires_at_hit_frame",
			battle.unit_layer.get_child_count(), scheduled_before + 1)
		var scheduled_effect := battle.unit_layer.get_child(-1) as PetEffectOverlay
		_check("scheduled_pet_effect_preserves_scale_multiplier",
			scheduled_effect.scale, Vector2.ONE * PetSkills.effect_scale(1001) * 0.75)
		battle._fire_action_events(scheduled_effects, 7)
		battle._fire_action_events(scheduled_effects, 8, true)
		_check("scheduled_pet_effect_fires_once",
			battle.unit_layer.get_child_count(), scheduled_before + 1)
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
		_check_effect_phases(pet_unit, battle.enemies[0])
		pet_unit["hp"] = 0
		battle._rewards.write_back_pets(battle.allies)
		_check("dead_pet_returns_with_one_hp", int(captured_pet.get("hp", 0)), 1)
	battle._play_pet_skill_effect(1106, Vector2i(11, 15))
	battle._play_pet_skill_effect(344, Vector2i(10, 15))
	_check("multiple_pet_effects_exist_before_cleanup",
		battle.unit_layer.get_children().filter(
			func(child: Node) -> bool: return child is PetEffectOverlay).size() >= 2)
	var stale_effects: Array = []
	battle._queue_pet_skill_effect(stale_effects, 1001, Vector2i(11, 15), 1)
	var stale_hit_events: Array = []
	var stale_target := {"alive": true, "hp": 50, "cell": Vector2i(11, 15)}
	battle._queue_pet_skill_hit(stale_hit_events, {}, {}, stale_target,
		10, 1, 0, 0, false, 0, 1001)
	var stale_receive_events: Array = []
	battle._queue_pet_receive_effect(stale_receive_events, 344, {}, stale_target, 1)
	battle._cleanup()
	await get_tree().process_frame
	_check("battle_cleanup_releases_all_pet_effects",
		battle.unit_layer.get_children().filter(
			func(child: Node) -> bool: return child is PetEffectOverlay).size(), 0)
	battle._fire_action_events(stale_effects, 1, true)
	_check("old_battle_action_event_cannot_recreate_pet_effect",
		battle.unit_layer.get_children().filter(
			func(child: Node) -> bool: return child is PetEffectOverlay).size(), 0)
	battle._fire_action_events(stale_hit_events, 1, true)
	_check("old_battle_hit_event_cannot_damage_target", int(stale_target["hp"]), 50)
	_check("old_battle_hit_event_cannot_recreate_pet_effect",
		battle.unit_layer.get_children().filter(
			func(child: Node) -> bool: return child is PetEffectOverlay).size(), 0)
	battle._fire_action_events(stale_receive_events, 1, true)
	_check("old_battle_receive_event_cannot_recreate_pet_effect",
		battle.unit_layer.get_children().filter(
			func(child: Node) -> bool: return child is PetEffectOverlay).size(), 0)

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

func _check_effect_phases(caster: Dictionary, target: Dictionary) -> void:
	var caster_cell: Vector2i = caster["cell"]
	var target_cell: Vector2i = target["cell"]
	target["alive"] = true
	target["dying"] = false
	target["hp"] = 100
	var cast_before := _pet_effects(1108, &"attack").size()
	var receive_before := _pet_effects(1108, &"hit").size()
	battle._play_pet_cast_effect(1108, caster, target)
	_check("wing_cast_creates_source_effect", _pet_effects(1108, &"attack").size(), cast_before + 1)
	_check("wing_cast_creates_no_target_hit_effect", _pet_effects(1108, &"hit").size(), receive_before)
	var cast_effect := _pet_effects(1108, &"attack").back() as PetEffectOverlay
	var caster_sprite := caster.get("sprite") as Sprite2D
	var caster_anchor := battle.cell_to_px(caster_cell.x, caster_cell.y)
	caster_anchor.y += caster_sprite.position.y + caster_sprite.texture.get_height()
	_check("wing_cast_anchors_to_caster", cast_effect.position, caster_anchor)
	battle._play_pet_receive_effect(1108, caster, target)
	_check("wing_receive_uses_hit_effect", _pet_effects(1108, &"hit").size(), receive_before + 1)
	_check("wing_receive_creates_no_source_wings",
		_pet_effects(1108, &"attack").size(), cast_before + 1)
	var receive_effect := _pet_effects(1108, &"hit").back() as PetEffectOverlay
	_check("wing_receive_has_distinct_texture",
		(receive_effect.get_node("Sprite") as Sprite2D).texture,
		Assets.load_texture(PetSkills.effect_asset(1108, &"hit")))
	_check("wing_receive_has_distinct_layer_z",
		receive_effect.z_index, (target_cell.x + target_cell.y) * 10 + 20)
	var reverse_target := {"cell": caster_cell - Vector2i(1, 0)}
	var reversed_cast := battle._play_pet_cast_effect(1108, caster, reverse_target)
	_check("opposite_pet_attack_directions_are_mirrored",
		signf(reversed_cast.scale.x), -signf(cast_effect.scale.x))
	_check("mirrored_pet_attack_preserves_size",
		absf(reversed_cast.scale.x), absf(cast_effect.scale.x))
	var self_cast := battle._play_pet_cast_effect(1105, caster, caster)
	_check("self_cast_pet_effect_stays_on_caster", self_cast.position, caster_anchor)
	_check("pet_cast_without_action_uses_default_speed", self_cast.playback_speed, 1.0)
	var action := battle._prepare_attack_action(caster)
	var long_cast := battle._play_pet_cast_effect(1107, caster, target, action)
	long_cast.set_process(false)
	_check("after_action_pet_cast_slows_for_full_action",
		long_cast.playback_speed > 0.0 and long_cast.playback_speed < 1.0)
	var base_duration := PetEffectOverlay.FRAME_COUNT * PetEffectOverlay.FRAME_SECONDS
	long_cast._process(base_duration)
	_check("after_action_pet_cast_survives_unstretched_duration",
		long_cast.is_queued_for_deletion(), false)
	var frame_times := battle._action_frame_times(action)
	var action_duration := float(frame_times.back()) / 1000.0
	long_cast._process(action_duration + 0.2 - base_duration + PetEffectOverlay.FRAME_SECONDS)
	_check("after_action_pet_cast_expires_after_full_action",
		long_cast.is_queued_for_deletion())
	cast_effect.set_process(false)
	receive_effect.set_process(false)
	var caster_node := caster.get("node") as Node2D
	var source_shift := Vector2(8, -4)
	var receive_position := receive_effect.position
	caster_node.position += source_shift
	cast_effect._process(0.0)
	receive_effect._process(0.0)
	_check("pet_cast_effect_tracks_source_movement",
		cast_effect.position, caster_anchor + source_shift)
	_check("pet_hit_effect_stays_with_receiver_when_source_moves",
		receive_effect.position, receive_position)
	caster_node.position -= source_shift
	cast_effect._process(0.0)
	var target_node := target.get("node") as Node2D
	var target_shift := Vector2(-6, 3)
	target_node.position += target_shift
	receive_effect._process(0.0)
	_check("pet_hit_effect_tracks_target_movement",
		receive_effect.position, receive_position + target_shift)
	target_node.position -= target_shift
	receive_effect._process(0.0)

	var hit_before := _pet_effects(1001, &"hit").size()
	var missed_events: Array = []
	battle._queue_pet_skill_hit(missed_events, {}, caster, target,
		-1, 4, 0, 0, false, 0, 1001)
	battle._fire_action_events(missed_events, 4)
	_check("missed_pet_hit_has_no_target_effect", _pet_effects(1001, &"hit").size(), hit_before)
	_check("missed_pet_hit_preserves_hp", int(target["hp"]), 100)
	var empty_events: Array = []
	battle._queue_pet_skill_hit(empty_events, {}, caster, target,
		0, 4, 0, 0, false, 0, 1001)
	battle._fire_action_events(empty_events, 4)
	_check("zero_damage_pet_hit_plays_target_effect",
		_pet_effects(1001, &"hit").size(), hit_before + 1)
	_check("zero_damage_pet_hit_preserves_hp", int(target["hp"]), 100)
	var hit_after_zero := hit_before + 1
	target["alive"] = false
	var dead_target_events: Array = []
	battle._queue_pet_skill_hit(dead_target_events, {}, caster, target,
		10, 4, 0, 0, false, 0, 1001)
	battle._fire_action_events(dead_target_events, 4)
	_check("dead_pet_target_has_no_hit_effect", _pet_effects(1001, &"hit").size(), hit_after_zero)
	_check("dead_pet_target_preserves_hp", int(target["hp"]), 100)
	target["alive"] = true
	var live_events: Array = []
	battle._queue_pet_skill_hit(live_events, {}, caster, target,
		10, 4, 0, 0, false, 0, 1001)
	battle._fire_action_events(live_events, 3)
	_check("pet_hit_effect_waits_for_damage_frame",
		_pet_effects(1001, &"hit").size(), hit_after_zero)
	battle._fire_action_events(live_events, 4)
	_check("pet_hit_effect_plays_with_damage", _pet_effects(1001, &"hit").size(), hit_after_zero + 1)
	_check("pet_hit_applies_damage_once", int(target["hp"]), 90)
	battle._fire_action_events(live_events, 5, true)
	_check("pet_hit_effect_fires_once", _pet_effects(1001, &"hit").size(), hit_after_zero + 1)
	_check("pet_hit_does_not_repeat_damage", int(target["hp"]), 90)
	var attack_down_before := _pet_effects(1002, &"hit").size()
	var attack_down_events: Array = []
	battle._queue_pet_attack_down(attack_down_events, target, 4, 1002, caster)
	battle._fire_action_events(attack_down_events, 4)
	_check("pet_status_hit_plays_target_effect",
		_pet_effects(1002, &"hit").size(), attack_down_before + 1)
	_check("pet_status_hit_applies_attack_down", int(target.get("pet_attack_down_turns", 0)), 3)
	var capture_hit_before := _pet_effects(344, &"hit").size()
	var capture_events: Array = []
	battle._queue_pet_receive_effect(capture_events, 344, caster, target, 4)
	battle._fire_action_events(capture_events, 3)
	_check("pet_capture_receive_waits_for_hit_frame",
		_pet_effects(344, &"hit").size(), capture_hit_before)
	battle._fire_action_events(capture_events, 4)
	battle._fire_action_events(capture_events, 5, true)
	_check("pet_capture_receive_fires_once",
		_pet_effects(344, &"hit").size(), capture_hit_before + 1)
	target["hp"] = 1
	var lethal_events: Array = []
	battle._queue_pet_skill_hit(lethal_events, {}, caster, target,
		100, 4, 0, 0, false, 0, 1001)
	battle._fire_action_events(lethal_events, 4)
	_check("lethal_pet_hit_still_plays_target_effect",
		_pet_effects(1001, &"hit").size(), hit_after_zero + 2)
	_check("lethal_pet_hit_finishes_target", bool(target["alive"]), false)
	var dead_receive_events: Array = []
	battle._queue_pet_receive_effect(dead_receive_events, 344, caster, target, 4)
	battle._fire_action_events(dead_receive_events, 4)
	_check("dead_capture_target_has_no_receive_effect",
		_pet_effects(344, &"hit").size(), capture_hit_before + 1)
	target.erase("pet_attack_down_turns")
	var dead_status_events: Array = []
	battle._queue_pet_attack_down(dead_status_events, target, 4, 1002, caster)
	battle._fire_action_events(dead_status_events, 4)
	_check("dead_pet_target_has_no_status_hit_effect",
		_pet_effects(1002, &"hit").size(), attack_down_before + 1)
	_check("dead_pet_target_receives_no_attack_down", target.has("pet_attack_down_turns"), false)

func _pet_effects(skill_id: int, phase: StringName) -> Array:
	return battle.unit_layer.get_children().filter(
		func(child: Node) -> bool:
			return child is PetEffectOverlay \
				and int(child.get_meta("pet_skill_id", -1)) == skill_id \
				and StringName(child.get_meta("pet_effect_phase", "")) == phase)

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
