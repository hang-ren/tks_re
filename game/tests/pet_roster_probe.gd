extends Node

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("PET_ROSTER ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	_check("species_count", BeastCatalog.species_ids().size(), 9)
	_check("wolf_enemy_mapping", int(BeastCatalog.species(140).get("enemy_id", -1)), 105)
	_check("wolf_common_currency", BeastCatalog.beast_currency_reward(140), 4)
	_check("rare_hunter_currency", BeastCatalog.beast_currency_reward(134, true), 16)
	_check("unknown_species_has_no_reward", BeastCatalog.beast_currency_reward(999), 0)
	_check("capture_rate_full_health", PetCapture.capture_rate(100, 100), 0)
	_check("capture_rate_seventy_five_percent", PetCapture.capture_rate(75, 100), 5)
	_check("capture_rate_half_health", PetCapture.capture_rate(50, 100), 15)
	_check("capture_rate_quarter_health", PetCapture.capture_rate(25, 100), 25)
	_check("capture_rate_ten_percent", PetCapture.capture_rate(10, 100), 40)
	_check("capture_rate_zero_hp", PetCapture.capture_rate(0, 100), 50)
	_check("capture_rate_zero_maximum", PetCapture.capture_rate(1, 0), 0)
	_check("escape_rate_first_failure", PetCapture.escape_rate(1), 10)
	_check("escape_rate_second_failure", PetCapture.escape_rate(2), 20)
	_check("escape_rate_caps_at_fifty", PetCapture.escape_rate(8), 50)
	_check("normal_animal_is_capture_target", PetCapture.is_eligible_target({
		"id": 105, "alive": true, "ally": false, "battle_faction": 0,
	}))
	_check("summoned_animal_is_not_capture_target", PetCapture.is_eligible_target({
		"id": 105, "alive": true, "ally": false, "battle_faction": 0, "is_summon": true,
	}), false)
	_check("allied_animal_is_not_capture_target", PetCapture.is_eligible_target({
		"id": 105, "alive": true, "ally": true, "battle_faction": 100,
	}), false)
	_check("ordinary_human_is_not_capture_target", PetCapture.is_eligible_target({
		"id": 59, "alive": true, "ally": false, "battle_faction": 0,
	}), false)
	_check("wolf_keeps_template_attack_count",
		int(PetRoster.species_stats(140, 1).get("atk_count", -1)), 2)
	_check("tiger_keeps_template_attack_count",
		int(PetRoster.species_stats(129, 1).get("atk_count", -1)), 2)

	GameState.reset_new_game()
	var capture_rows := GameMenuData.new(GameMenuState.new()).learnable_skills(0, 0)
	_check("capture_skill_offered_to_protagonist",
		capture_rows.size() > 0 and int(capture_rows.back()[0]) == 344)
	_check("capture_skill_fixed_jp_cost", GameState.learn_skill_cost(0, 344), 300)
	_check("capture_skill_name", GameData.skill_display_name(344), "万兽亲和")
	_check("capture_skill_has_description", not GameData.skill_description(344).is_empty())
	var hero := GameState.character(0)
	hero.jp = 299
	_check("capture_skill_rejects_insufficient_jp", not GameState.learn_skill(0, 344))
	_check("capture_skill_preserves_jp_on_rejection", int(hero.get("jp", -1)), 299)
	hero.jp = 300
	_check("capture_skill_learns_at_fixed_cost", GameState.learn_skill(0, 344))
	_check("capture_skill_deducts_exact_jp", int(hero.get("jp", -1)), 0)
	_check("capture_skill_assigns_to_command_slot", GameState.assign_skill_slot(0, 0, 344))
	var learned_capture_rows := GameMenuData.new(GameMenuState.new()).learnable_skills(0, 4)
	_check("learned_capture_skill_offered_for_slot",
		learned_capture_rows.size() > 0 and int(learned_capture_rows.back()[0]) == 344)
	_check("capture_skill_restricted_to_protagonist", not GameState.learn_skill(1, 344))
	var capture_battle := BattleScene.new()
	var player_killer := {"battle_faction": 100, "last_skill": -1}
	GameState.counters[GameState.COUNTER_BEASTS] = 0
	capture_battle._award_beast_currency({"id": 105}, player_killer)
	_check("ordinary_animal_kill_awards_four_beast_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), 4)
	GameState.counters[GameState.COUNTER_BEASTS] = 0
	capture_battle._award_beast_currency({"id": 97}, {"battle_faction": 100, "last_skill": 232})
	_check("beast_hunter_rare_kill_awards_sixteen",
		GameState.get_counter(GameState.COUNTER_BEASTS), 16)
	capture_battle._award_beast_currency({"id": 105}, {"battle_faction": 0, "last_skill": -1})
	_check("enemy_kill_does_not_award_beast_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), 16)
	capture_battle.free()

	var first := GameState.add_pet(140, 705, 7)
	var second := GameState.add_pet(140, 705, 8)
	var third := GameState.add_pet(129, 705, 9)
	var rejected := GameState.add_pet(138, 705, 10)
	_check("first_pet_created", not first.is_empty())
	_check("duplicate_species_allowed", not second.is_empty())
	_check("third_pet_created", not third.is_empty())
	_check("fourth_pet_rejected", rejected.is_empty())
	_check("pet_level_preserved", int(GameState.pets[2].get("level", -1)), 9)
	_check("pet_full_hp_on_creation",
		int(first.get("hp", 0)), int(PetRoster.species_stats(140, 7).get("max_hp", 0)))
	_check("pet_not_added_to_party", GameState.party.size(), 1)

	_check("active_pet_can_be_selected", GameState.set_active_pet(int(second["pet_uid"])))
	var released := GameState.release_pet(int(second["pet_uid"]))
	_check("active_pet_can_be_released", bool(released.get("released", false)))
	_check("releasing_active_pet_clears_slot", GameState.active_pet_uid, -1)
	_check("released_pet_removed", GameState.pets.size(), 2)

	var pet_uid := int(first["pet_uid"])
	GameState.counters[GameState.COUNTER_BEASTS] = 1000
	var original_stats := GameState.pet_stats(pet_uid)
	_check("first_common_pet_skill_cost", GameState.pet_skill_learn_cost(pet_uid, 1003), 60)
	_check("first_pet_skill_learns", GameState.learn_pet_skill(pet_uid, 1003))
	var tough_stats := GameState.pet_stats(pet_uid)
	_check("tough_hide_increases_max_hp",
		int(tough_stats["max_hp"]), int(original_stats["max_hp"]) + int(original_stats["max_hp"]) / 10)
	_check("second_common_pet_skill_cost", GameState.pet_skill_learn_cost(pet_uid, 1004), 120)
	_check("second_pet_skill_learns", GameState.learn_pet_skill(pet_uid, 1004))
	_check("exclusive_skill_unlocks_after_two_common",
		GameState.pet_skill_learn_cost(pet_uid, 1101), 240)
	_check("wolf_exclusive_skill_learns", GameState.learn_pet_skill(pet_uid, 1101))
	_check("third_common_skill_is_rejected",
		GameState.pet_skill_learn_cost(pet_uid, 1001), -1)
	_check("wrong_species_exclusive_is_rejected",
		GameState.pet_skill_learn_cost(pet_uid, 1102), -1)
	_check("pet_skill_cap_is_three", first.get("learned_skills", []).size(), 3)
	_check("first_upgrade_cost", GameState.pet_upgrade_cost(pet_uid), 4)
	first["hp"] = int(tough_stats["max_hp"]) / 2
	first["mp"] = int(tough_stats["max_mp"]) / 2
	_check("pet_upgrade_succeeds", GameState.upgrade_pet(pet_uid))
	var upgraded_stats := GameState.pet_stats(pet_uid)
	_check("pet_upgrade_adds_one_level", int(first["level"]), 8)
	_check("pet_upgrade_preserves_hp_ratio",
		absf(float(first["hp"]) / float(upgraded_stats["max_hp"]) - 0.5) < 0.02)
	_check("pet_upgrade_deducts_beast_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), 576)

	GameState.add_item(9001, 1)
	var before_bracelet := GameState.pet_stats(pet_uid)
	_check("pet_bracelet_equips", GameState.equip_pet_item(pet_uid, 9001))
	var with_bracelet := GameState.pet_stats(pet_uid)
	_check("bracelet_adds_attack", int(with_bracelet["atk"]), int(before_bracelet["atk"]) + 8)
	_check("bracelet_consumes_inventory", GameState.item_count(9001), 0)
	GameState.add_item(9002, 1)
	_check("pet_bracelet_swaps", GameState.equip_pet_item(pet_uid, 9002))
	_check("swapped_bracelet_returns_old_item", GameState.item_count(9001), 1)
	_check("swapped_bracelet_consumes_new_item", GameState.item_count(9002), 0)
	_check("pet_bracelet_unequips", GameState.unequip_pet_item(pet_uid, PetEquipment.BRACELET))
	_check("unequipped_bracelet_returns_to_inventory", GameState.item_count(9002), 1)
	GameState.items.erase(9001)
	GameState.items.erase(9002)
	GameState.add_item(9001, 1)
	GameState.add_item(9004, 1)
	GameState.add_item(9007, 1)
	GameState.equip_pet_item(pet_uid, 9001)
	GameState.equip_pet_item(pet_uid, 9004)
	GameState.equip_pet_item(pet_uid, 9007)
	GameState.set_active_pet(pet_uid)
	var released_with_equipment := GameState.release_pet(pet_uid)
	_check("release_returns_equipment", bool(released_with_equipment.get("released", false)))
	_check("release_returns_bracelet", GameState.item_count(9001), 1)
	_check("release_returns_armor", GameState.item_count(9004), 1)
	_check("release_returns_collar", GameState.item_count(9007), 1)
	_check("release_equipped_pet_clears_active_slot", GameState.active_pet_uid, -1)
	for item_id in PetEquipment.item_ids():
		GameState.items.erase(item_id)
	GameState.money = 5000
	var remaining_pet_uid := int(third["pet_uid"])
	_check("pet_equipment_does_not_buy_from_menu",
		not GameState.equip_best_pet_item(remaining_pet_uid, PetEquipment.BRACELET))
	_check("pet_equipment_menu_keeps_money", GameState.money, 5000)
	GameState.add_item(9001, 1)
	_check("pet_equipment_equips_owned_tier",
		GameState.equip_best_pet_item(remaining_pet_uid, PetEquipment.BRACELET))
	_check("pet_equipment_owned_tier_equipped",
		int(third["equipment"][PetEquipment.BRACELET]), 9001)
	_check("pet_equipment_owned_item_consumed", GameState.item_count(9001), 0)
	GameState.add_item(9002, 1)
	_check("pet_equipment_equips_better_owned_tier",
		GameState.equip_best_pet_item(remaining_pet_uid, PetEquipment.BRACELET))
	_check("pet_equipment_second_tier_equipped",
		int(third["equipment"][PetEquipment.BRACELET]), 9002)
	_check("pet_equipment_swap_returns_old_tier", GameState.item_count(9001), 1)

	var normalized := PetRoster.normalize([
		{"pet_uid": 4, "species_id": 140, "level": 90, "hp": 999999, "mp": 999999,
			"learned_skills": [1003, 1004, 1001, 1101, 1102],
			"equipment": {"bracelet": 9004, "armor": 9002, "collar": 9009}},
		{"pet_uid": 4, "species_id": 129, "level": 3},
		{"pet_uid": 7, "species_id": 999, "level": 3},
		{"pet_uid": 8, "species_id": 138, "level": 2, "hp": 0},
	], 4, 2)
	var normalized_pets: Array = normalized["pets"]
	_check("load_drops_duplicate_uid", normalized_pets.size(), 2)
	_check("load_drops_unknown_species",
		int(normalized_pets[1].get("species_id", -1)), 138)
	_check("load_caps_level", int(normalized_pets[0].get("level", -1)), 60)
	_check("load_clamps_hp",
		int(normalized_pets[0].get("hp", 0)),
		int(PetRoster.stats(normalized_pets[0]).get("max_hp", 0)))
	_check("load_caps_skill_count", normalized_pets[0].get("learned_skills", []).size(), 3)
	_check("load_rejects_wrong_slot_equipment",
		int(normalized_pets[0]["equipment"]["bracelet"]), -1)
	_check("load_keeps_matching_slot_equipment",
		int(normalized_pets[0]["equipment"]["collar"]), 9009)
	_check("load_repairs_next_uid", int(normalized.get("next_pet_uid", 0)), 9)
	_check("old_json_defaults_to_no_pets",
		PetRoster.normalize([], 42, 1).get("pets", []).size(), 0)
	_check("old_json_clears_missing_active_uid",
		int(PetRoster.normalize([], 42, 1).get("active_pet_uid", 0)), -1)

	GameState.reset_new_game()
	var saved_pet := GameState.add_pet(133, 808, 22)
	GameState.set_active_pet(int(saved_pet["pet_uid"]))
	_check("json_save_succeeds", GameState.save_game(4))
	var save_data := GameSaveRepository.read_json(GameState.save_root, 4)
	_check("json_contains_pet", save_data.get("pets", []).size(), 1)
	_check("json_contains_active_pet",
		int(save_data.get("active_pet_uid", -1)), int(saved_pet["pet_uid"]))
	GameState.reset_new_game()
	_check("json_load_succeeds", GameState.load_game(4))
	_check("json_round_trip_keeps_pet", GameState.pets.size(), 1)
	_check("json_round_trip_keeps_species",
		int(GameState.pets[0].get("species_id", -1)), 133)
	_check("json_round_trip_keeps_active_pet",
		GameState.active_pet_uid, int(saved_pet["pet_uid"]))

	_check("legacy_json_write_succeeds",
		GameSaveRepository.write_json(GameState.save_root, 5, {"version": 2}))
	_check("legacy_json_load_succeeds", GameState.load_game(5))
	_check("legacy_json_without_pet_field_defaults_empty", GameState.pets.size(), 0)

	GameState.add_pet(140, 909)
	DirAccess.remove_absolute(GameState.save_path(4))
	_check("native_save_fallback_succeeds", GameState.load_game(4))
	_check("native_save_does_not_restore_pets", GameState.pets.size(), 0)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
