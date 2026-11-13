extends Node
## Checks replica behavior against archived original data and restored code; does not execute the original.

const BATTLE_SCENE: PackedScene = preload("res://features/battle/BattleScene.tscn")
const FIXED_SEED := 426
const TIMEOUT_MS := 90000

var _cases: Array[Dictionary] = []
var _failures: Array[String] = []
var _started_at := 0
var _finished := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_at = Time.get_ticks_msec()
	call_deferred("_run")


func _process(_delta: float) -> void:
	if not _finished and Time.get_ticks_msec() - _started_at > TIMEOUT_MS:
		_report("probe_timeout", false, "original logic cases did not finish in 90 seconds")
		_finish()


func _run() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		_report("isolated_save_root", false, "set SANGUO_SAVE_ROOT before starting Godot")
		_finish()
		return
	seed(FIXED_SEED)
	_test_original_text()
	_test_original_item_descriptions()
	_test_original_item_fields()
	_test_original_skill_data_edges()
	_test_a22_equip_slot_guards()
	_test_original_rewards()
	_test_reward_accumulation()
	_test_set_now_def_semantics()
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var battle: BattleScene = BATTLE_SCENE.instantiate()
	add_child(battle)
	if battle._setup_battle(101):
		_check("reward_party_faction_100", battle.allies.map(func(unit: Dictionary) -> int: return int(unit.battle_faction)), [100, 100, 100])
		_check("reward_battle_101_original_factions", battle.enemies.map(func(unit: Dictionary) -> int: return int(unit.battle_faction)), [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		await _test_mulberry(battle)
		await _test_odd_even(battle)
		await _test_eighteen(battle)
		_test_battle_reward_gate(battle)
		battle._cleanup()
		if battle._setup_battle(2):
			_check("reward_battle_2_original_factions", battle.enemies.map(func(unit: Dictionary) -> int: return int(unit.battle_faction)), [20, 0, 0, 0, 0])
			battle._cleanup()
		else:
			_report("reward_battle_2_fixture", false, "cannot set up battle 2")
	else:
		_report("battle_scene_fixture", false, "cannot set up battle 101")
	battle.queue_free()
	await get_tree().process_frame
	_finish()


func _check(name: String, actual: Variant, expected: Variant) -> void:
	_report(name, actual == expected, "actual=%s expected=%s" % [str(actual), str(expected)])


func _test_set_now_def_semantics() -> void:
	# 原版 40B520：SetNowDef 写 cur_A/B/C；超过 max 后归零。
	# 同时覆盖 scene=-1 的全局实体 #0，避免只验证普通地图实体。
	GameState.reset_new_game()
	for entity_id in [0, 1341, 2104, 305]:
		GameState.entity_overrides.erase(entity_id)
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	add_child(vm)
	vm._set_now_def([0, 2, 1])
	_check("setnowdef_global_entity_stage", GameState.get_entity_stage(0, 1, -1), 1)
	vm._set_now_def([1341, 1, 2])
	_check("setnowdef_zero_length_chain_wraps", GameState.get_entity_stage(1341, 0, -1), 0)
	vm._set_now_def([2104, 2, 4])
	_check("setnowdef_over_max_wraps", GameState.get_entity_stage(2104, 1, -1), 0)
	vm._set_now_def([305, 2, 4])
	_check("setnowdef_valid_stage_kept", GameState.get_entity_stage(305, 1, -1), 4)
	vm.queue_free()


func _test_original_text() -> void:
	var texts: Dictionary = Assets.load_json("text/tkt_sc_by_id.json")
	var skills: Array = Assets.load_json("data/tkskill.json")
	var reverse: String = String(texts.get("9626", "")).replace("\n", "")
	var mulberry: String = String(texts.get("9668", "")).replace("\n", "")
	var odd_even: String = String(texts.get("9743", "")).replace("\n", "")
	_check("source_skill_167_description_mapping", int(skills[167].get("skill_desc_id", -1)), 9668)
	_check("source_skill_242_description_mapping", int(skills[242].get("skill_desc_id", -1)), 9743)
	_check("source_text_reverse_sequence", reverse.contains("使战斗的预设时序颠倒执行"), true)
	_check("source_text_mulberry_lowest_hp", mulberry.contains("战场上生命值最少的人物立即死亡"), true)
	_check("source_text_odd_even_effect", odd_even.contains("单数则所有己方人物受到50点伤害") and odd_even.contains("双数则所有己方人物恢复50点生命"), true)


func _test_a22_equip_slot_guards() -> void:
	# A22 regression: explicit ENTER/menu slot calls must reject category mismatches.
	# IDs come from the original TKItem tables: 6001 consumable, 8012 weapon,
	# 4012 armor, 8025 accessory.
	GameState.reset_new_game()
	var character_id := 0
	var cases := [
		[6001, 0, false, "consumable_into_weapon"],
		[8012, 1, false, "weapon_into_armor"],
		[4012, 0, false, "armor_into_weapon"],
		[8025, 0, false, "accessory_into_weapon"],
		[8012, 0, true, "weapon_into_weapon"],
	]
	for entry: Array in cases:
		var item_id := int(entry[0])
		var slot := int(entry[1])
		var expected := bool(entry[2])
		var label := String(entry[3])
		GameState.add_item(item_id, 1)
		var before := GameState.item_count(item_id)
		var actual := GameState.equip_item(character_id, item_id, slot)
		var after := GameState.item_count(item_id)
		_check("a22_%s_result" % label, actual, expected)
		if expected:
			_check("a22_%s_slot" % label, int(GameState.character(character_id).equipment[slot]), item_id)
		else:
			_check("a22_%s_inventory" % label, after, before)
	# Leave the fixture clean for subsequent battle probes.
	GameState.reset_new_game()


func _test_original_item_descriptions() -> void:
	var source_description := GameData.display_text(9353)
	_check("source_fullwidth_percent_text", source_description, "生命＋20％")
	_check("source_fullwidth_percent_not_duplicated", GameData._bonus_items_covered(source_description, "特效：生命+20%"), "")
	var texts: Dictionary = Assets.load_json("text/tkt_sc_by_id.json")
	var firestone_text := String(texts.get("11045", "")).replace("\n", "")
	_check("source_firestone_text_keeps_original_wording", firestone_text.contains("攻击＋5、闪避＋5"), true)
	var rainbow_texts := [9602, 9603, 9604, 9605, 9606]
	var rainbow_accuracy := [10, 20, 30, 30, 40]
	for i in rainbow_texts.size():
		var text := String(texts.get(str(rainbow_texts[i]), "")).replace("\n", "")
		_check("source_rainbow_accuracy_text_%d" % rainbow_texts[i], text.contains("命中值增加%d点" % rainbow_accuracy[i]), true)


func _test_original_item_fields() -> void:
	var items: Array = Assets.load_json("data/tkitem.json")
	var firestone: Dictionary = {}
	for record: Dictionary in items:
		if int(record.get("item_id", -1)) == 536:
			firestone = record
			break
	_check("source_firestone_item_exists", not firestone.is_empty(), true)
	_check("source_firestone_atk_field", int(firestone.get("atk", -1)), 5)
	_check("source_firestone_hit_field", int(firestone.get("hit", -1)), 5)
	_check("source_firestone_dodge_field", int(firestone.get("dodge", -1)), 0)
	_check("source_firestone_mp_inc_field", int(firestone.get("mp_inc", -1)), 0)


func _test_original_skill_data_edges() -> void:
	# A04: the original data intentionally has character-specific Rocket mappings.
	# The protagonist's WarPC entry uses fixed 20 damage, while several other
	# characters use TKKon's 1005 encoding (5% of current target HP).
	var texts: Dictionary = Assets.load_json("text/tkt_sc_by_id.json")
	var rocket_text := String(texts.get("9571", "")).replace("\n", "")
	_check("source_rocket_text_says_five_percent", rocket_text.contains("生命值5％伤害"), true)
	var protagonist_rocket := GameData.skill_kon(0, 70)
	var percentage_rocket := GameData.skill_kon(6, 70)
	_check("source_rocket_protagonist_fixed_20", int(protagonist_rocket.get("hp_damage", -1)), 20)
	_check("source_rocket_other_character_percent_1005", int(percentage_rocket.get("hp_damage", -1)), 1005)
	_check("source_rocket_protagonist_burn", int(protagonist_rocket.get("inflict_status_hi", -1)), 64)

	# A14: the original text says 明镜, but TKKon#582 writes status bit 13
	# (死战) to all same-side targets within radius 2. Preserve this original
	# data/text mismatch instead of applying the 2013 rewrite.
	var battle_order_text := String(texts.get("9598", "")).replace("\n", "")
	var battle_order := GameData.skill_kon(0, 97)
	var battle_order_shape := GameData.skill_kon_shape(0, 97)
	_check("source_battle_order_text_says_mingjing", battle_order_text.contains("明镜"), true)
	_check("source_battle_order_inflicts_death_match", int(battle_order.get("inflict_status_lo", -1)), 8192)
	_check("source_battle_order_radius_two", int(battle_order_shape.get("aoe_radius", -99)), 2)
	_check("source_battle_order_same_side", int(battle_order_shape.get("faction", -1)), 1)

func _reward_fixture() -> Array:
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var units: Array = []
	for id in [0, 1, 11]:
		var character := GameState.character(id)
		character.equipment = [-1, -1, -1, -1]
		character.special_flags = 0
		character.exp_bonus = 0
		character.jp_bonus = 0
		character.level = 59
		character.exp = 0
		character.jp = 0
		character.hp = 20
		character.mp = 10
		character.max_hp = 1000
		character.max_mp = 100
		character.status = 1 << 20
		units.append({
			"id": id, "character": character, "name": str(id), "alive": true,
			"hp": 20, "mp": 10, "max_hp": 1000, "max_mp": 100,
			"status": 1 << 20, "status_turns": {20: 5},
		})
	return units

func _reward_transaction() -> BattleRewards:
	var rewards := BattleRewards.new()
	rewards.exp_pool = 301
	rewards.jp_pool = 7
	rewards.personal_exp = {0: 10, 1: 20, 11: 30}
	return rewards

func _reward_column(units: Array, column: String) -> Array:
	var values: Array = []
	for unit: Dictionary in units:
		values.append(unit.character[column])
	return values

func _test_original_rewards() -> void:
	# Expected values are hand-worked from the archived current-release 43B7FC.
	var rng := RandomNumberGenerator.new()
	rng.seed = FIXED_SEED
	var units := _reward_fixture()
	var rewards := _reward_transaction()
	rewards.gold_pool = 20000
	rewards.grant_rewards(units, rng)
	_check("a03_normal_ceil_exp_share", rewards.shared_exp, 101)
	_check("a03_normal_personal_exp", _reward_column(units, "exp"), [111, 121, 131])
	_check("a03_full_jp_pool_per_survivor", _reward_column(units, "jp"), [7, 7, 7])
	_check("a03_gold_award_cap", [GameState.money, rewards.granted_gold], [9999, 9999])
	_check("a03_no_unrequested_recovery", _reward_column(units, "hp"), [20, 20, 20])

	units = _reward_fixture()
	GameState.add_item(545, 1)
	_check("a03_original_restore_ring_equips", GameState.equip_item(0, 545, 2), true)
	_check("a03_original_restore_ring_flag", int(units[0].character.special_flags) & 2, 2)
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	var recovered_hp := int(units[0].character.max_hp)
	var recovered_mp := int(units[0].character.max_mp)
	_check("a03_restore_only_wearer", _reward_column(units, "hp"), [recovered_hp, 20, 20])
	_check("a03_restore_unit_hp_mp", [units[0].hp, units[0].mp], [recovered_hp, recovered_mp])
	_check("a03_restore_unit_status", [units[0].status, units[0].status_turns], [0, {}])
	_check("a03_other_status_unchanged", [units[1].status, units[1].status_turns], [1 << 20, {20: 5}])
	rewards.write_back_party(units)
	_check("a03_restore_survives_party_writeback", _reward_column(units, "hp"), [recovered_hp, 20, 20])

	units = _reward_fixture()
	units[1].character.special_flags = 8
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_solo_keeps_entire_public_pool", _reward_column(units, "exp"), [0, 321, 0])

	units = _reward_fixture()
	units[0].character.special_flags = 4
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_double_redistributes_and_excludes_wearer", _reward_column(units, "exp"), [0, 231, 241])
	_check("a03_double_shared_pool", rewards.shared_exp, 211)
	rewards = _reward_transaction()
	rewards.exp_pool = 60000
	rewards.grant_rewards(units, rng)
	_check("a03_redistributed_pool_cap_before_division", rewards.shared_exp, 15000)
	_check("a03_double_wearer_receives_zero", int(rewards.granted_exp[0]), 0)

	units = _reward_fixture()
	units[0].character.special_flags = 4
	units[1].character.special_flags = 8
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_double_and_solo_skip_remaining_division", _reward_column(units, "exp"), [0, 442, 0])
	units = _reward_fixture()
	units[0].character.special_flags = 12
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_same_wearer_double_and_solo_zero", _reward_column(units, "exp"), [0, 0, 0])

	units = _reward_fixture()
	units[0].character.special_flags = 4
	rewards = _reward_transaction()
	rewards.grant_rewards([units[0]], rng)
	_check("a03_only_double_survivor_zero_exp", int(units[0].character.exp), 0)
	_check("a03_only_double_survivor_full_jp", int(units[0].character.jp), 7)
	units = _reward_fixture()
	units[0].character.special_flags = 4
	units[1].character.special_flags = 4
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_last_double_wearer_selected", _reward_column(units, "exp"), [231, 0, 251])

	units = _reward_fixture()
	units[0].character.special_flags = 4
	rewards = _reward_transaction()
	rewards.exp_pool = 300
	rewards.personal_exp[0] = 32760
	rewards.grant_rewards(units, rng)
	_check("a03_original_word_intermediate_wrap", _reward_column(units, "exp"), [0, 212, 222])

	units = _reward_fixture()
	units[0].character.exp_bonus = 25
	units[0].character.jp_bonus = 50
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_personal_percent_rounds_up", [units[0].character.exp, units[0].character.jp], [139, 11])

	units = _reward_fixture()
	GameState.add_item(549, 1)
	_check("a03_original_team_stone_equips", GameState.equip_item(1, 549, 2), true)
	units[1].alive = false
	units[1].hp = 0
	units[1].character.hp = 0
	rewards = _reward_transaction()
	rewards.gold_pool = 100
	rewards.grant_rewards([units[0], units[2]], rng)
	_check("a03_dead_wearer_team_flag_exp", _reward_column(units, "exp"), [322, 0, 362])
	_check("a03_dead_wearer_team_flag_jp", _reward_column(units, "jp"), [14, 0, 14])
	_check("a03_team_stone_gold_fivefold", GameState.money, 500)
	_check("a03_team_stone_recovers_survivors", [units[0].hp, units[1].hp, units[2].hp], [1000, 0, 1000])
	_check("a03_team_stone_clears_survivor_status", [units[0].status, units[2].status], [0, 0])
	rewards.write_back_party(units)
	_check("a03_dead_return_one_hp", int(units[1].character.hp), 1)

	units = _reward_fixture()
	GameState.add_item(549, 1)
	GameState.equip_item(1, 549, 2)
	units[0].character.special_flags = 1
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = FIXED_SEED
	var expected_jp := 7 * expected_rng.randi_range(2, 3)
	rng.seed = FIXED_SEED
	rewards = _reward_transaction()
	rewards.grant_rewards(units, rng)
	_check("a03_personal_jp_random_overrides_team_double", int(units[0].character.jp), expected_jp)
	_check("a03_other_jp_still_team_double", int(units[2].character.jp), 14)
	_check("a03_personal_jp_random_draw_count", rng.state, expected_rng.state)

	units = _reward_fixture()
	GameState.add_item(549, 1)
	GameState.add_item(548, 1)
	GameState.equip_item(1, 549, 2)
	GameState.equip_item(0, 548, 3)
	units[0].alive = false
	units[0].hp = 0
	expected_rng.seed = FIXED_SEED
	var expected_gold := 100 * expected_rng.randi_range(2, 5)
	rng.seed = FIXED_SEED
	rewards = _reward_transaction()
	rewards.gold_pool = 100
	rewards.grant_rewards([units[1], units[2]], rng)
	_check("a03_dead_money_ring_overrides_stone_multiplier", GameState.money, expected_gold)
	_check("a03_gold_random_draw_count", rng.state, expected_rng.state)


func _combat_reward_target(power: int = 1) -> Dictionary:
	return {"ally": false, "battle_faction": 0, "level": 59, "enemy_power": power,
		"hp": 0, "max_hp": 30000, "_hp_before_death": 5,
		"jp_reward": 2, "gold_reward": 2, "drops": []}


func _test_reward_accumulation() -> void:
	var rng := RandomNumberGenerator.new()
	var attacker := {"id": 1, "ally": true, "battle_faction": 100}
	# 手算样例：HP5/power1先得B=6，再得k=9，不能合并成5*(1+3)/2。
	for row: Array in [[0, 7, 14, 2, 4], [1, 9, 18, 2, 4], [2, 12, 24, 3, 6],
			[3, 15, 30, 4, 8], [127, 324, 648, 86, 172],
			[128, -312, -624, -83, -166], [255, 6, 12, 2, 4]]:
		var rewards := BattleRewards.new()
		var target := _combat_reward_target(int(row[0]))
		rng.seed = FIXED_SEED
		var rng_before := rng.state
		rewards.accumulate_enemy_reward(target, attacker, rng)
		_check("reward_kill_power_%d" % int(row[0]),
			[int(rewards.personal_exp[1]), rewards.exp_pool, rewards.jp_pool, rewards.gold_pool], row.slice(1))
		_check("reward_no_drop_no_rng_power_%d" % int(row[0]), rng.state, rng_before)
	var rewards := BattleRewards.new()
	var target := _combat_reward_target()
	rewards.hit_exp(attacker, target, 2)
	_check("reward_hit_truncates_before_doubling", rewards.exp_pool, 4)
	_check("reward_hit_only_public_exp", [rewards.personal_exp, rewards.jp_pool, rewards.gold_pool], [{}, 0, 0])
	target.level = 1
	rewards.hit_exp(attacker, target, 2)
	_check("reward_independent_of_character_level", rewards.exp_pool, 8)
	target.enemy_power = 255
	rewards.hit_exp(attacker, target, 2)
	_check("reward_negative_product_truncates_toward_zero", rewards.exp_pool, 12)
	target.enemy_power = 128
	target._hp_before_death = 1
	rewards.reset()
	rewards.accumulate_enemy_reward(target, attacker, rng)
	_check("reward_negative_kill_uses_arithmetic_shift", [rewards.personal_exp[1], rewards.exp_pool], [-62, -124])
	# 阵营门控同时控制经验、JP、银两和随机掉落；缺少施术者也不能领奖。
	for pair: Array in [[20, 0], [0, 0], [99, 0], [100, 10], [100, 20], [100, 100]]:
		rewards.reset()
		var source := attacker.duplicate()
		source.battle_faction = pair[0]
		target = _combat_reward_target()
		target.battle_faction = pair[1]
		target.drops = [6001, 6002, 6003]
		rng.seed = FIXED_SEED
		var rng_before := rng.state
		rewards.hit_exp(source, target, 2)
		rewards.accumulate_enemy_reward(target, source, rng)
		_check("reward_gate_%d_%d" % [pair[0], pair[1]],
			[rewards.exp_pool, rewards.jp_pool, rewards.gold_pool, rewards.personal_exp, rewards.drop_queue, rng.state],
			[0, 0, 0, {}, [], rng_before])
	rewards.accumulate_enemy_reward(target, {}, rng)
	_check("reward_no_killer_no_rewards", [rewards.exp_pool, rewards.drop_queue], [0, []])
	target = _combat_reward_target()
	target.battle_faction = 255
	rewards.hit_exp(attacker, target, 2)
	_check("reward_target_faction_is_signed_byte", rewards.exp_pool, 4)
	# 累积是dword；上限属于战后分配阶段。
	rewards.reset()
	rewards.exp_pool = 2147483646
	rewards.personal_exp[1] = 2147483646
	rewards.jp_pool = 2147483647
	rewards.gold_pool = 2147483646
	target = _combat_reward_target(0)
	target._hp_before_death = 1
	rewards.accumulate_enemy_reward(target, attacker, rng)
	_check("reward_original_dword_accumulation", [rewards.exp_pool, rewards.personal_exp[1], rewards.jp_pool, rewards.gold_pool],
		[-2147483648, 2147483647, -2147483647, -2147483646])
	# 用真实Godot RNG搜索能精确抽到边界的种子，验证0..999及严格小于。
	for boundary: Array in [[1, 0, true], [1, 199, true], [1, 200, false],
			[2, 49, true], [2, 50, false], [2, 999, false]]:
		var found_seed := -1
		for candidate in range(100000):
			rng.seed = candidate
			if rng.randi_range(0, 999) == int(boundary[1]):
				found_seed = candidate
				break
		_check("reward_drop_seed_%d_%d" % [boundary[0], boundary[1]], found_seed >= 0, true)
		rewards.reset()
		target = _combat_reward_target()
		target.drops = [0, 0, 0]
		target.drops[int(boundary[0])] = 6001
		rng.seed = found_seed
		rng.randi_range(0, 999)
		var expected_state := rng.state
		rng.seed = found_seed
		rewards.accumulate_enemy_reward(target, attacker, rng)
		_check("reward_drop_boundary_%d_%d" % [boundary[0], boundary[1]],
			[rewards.drop_queue.size(), rng.state], [1 if bool(boundary[2]) else 0, expected_state])
	rewards.reset()
	GameState.reset_new_game()
	GameState.items.clear()
	rewards.queue_drop(6001, 1)
	rewards.queue_drop(6001, 1)
	_check("reward_duplicate_drops_keep_separate_entries", rewards.drop_queue,
		[{"item_id": 6001, "count": 1}, {"item_id": 6001, "count": 1}])
	rewards.flush_drops()
	_check("reward_duplicate_drops_granted_in_order", [GameState.item_count(6001), rewards.drop_lines.size(), rewards.drop_queue], [2, 2, []])
	rewards.queue_drop(6001, 120)
	rewards.flush_drops()
	_check("reward_entry_count_cap_at_grant", rewards.drop_lines.back(), "获得 %s ×99" % GameData.item_name(6001))
	rewards.reset()
	for i in range(64):
		rewards.queue_drop(6001, 1)
	rewards.queue_drop(6002, 1)
	_check("reward_queue_capacity_counts_duplicates", [rewards.drop_queue.size(), rewards.drop_queue.back().item_id], [64, 6001])
	target = _combat_reward_target()
	target.drops = [6001, 6002, 6003]
	rng.seed = FIXED_SEED
	rng.randi_range(0, 999)
	rng.randi_range(0, 999)
	var expected_state := rng.state
	rng.seed = FIXED_SEED
	rewards.accumulate_enemy_reward(target, attacker, rng)
	_check("reward_full_queue_still_draws_optional_drops", [rewards.drop_queue.size(), rng.state, rewards.exp_pool], [64, expected_state, 18])
	rewards.reset()
	_check("reward_reset_clears_pending_entries", [rewards.drop_queue, rewards.personal_exp, rewards.exp_pool], [[], {}, 0])


func _test_battle_reward_gate(battle: BattleScene) -> void:
	var attacker: Dictionary = battle.allies[0]
	var enemy: Dictionary = battle.enemies[0]
	_reset_mulberry_units(battle)
	enemy.enemy_power = 1
	enemy.jp_reward = 2
	enemy.gold_reward = 2
	enemy.drops = []
	enemy.hp = 7
	battle._rewards.reset()
	battle._apply_damage(enemy, 2, attacker)
	_check("reward_scene_nonlethal_hit", [enemy.hp, battle._rewards.exp_pool], [5, 4])
	battle._apply_damage(enemy, 999, attacker)
	_check("reward_scene_overkill_uses_remaining_hp", [enemy.alive, enemy.hp, battle._rewards.exp_pool,
		battle._rewards.personal_exp[attacker.id], battle._rewards.jp_pool, battle._rewards.gold_pool], [false, 0, 22, 9, 2, 4])
	battle._kill_unit(enemy, attacker)
	_check("reward_scene_repeated_death_does_not_reward", battle._rewards.exp_pool, 22)
	_reset_mulberry_units(battle)
	battle._rewards.reset()
	battle._kill_unit(enemy)
	_check("reward_scene_unowned_death_no_rewards", _mulberry_reward_state(battle), [0, 0, 0, {}, []])
	_reset_mulberry_units(battle)
	var summon: Dictionary = battle._make_summon_unit(40, 1)
	_check("reward_summon_faction_20", summon.battle_faction, 20)
	enemy.hp = 5
	battle._apply_damage(enemy, 999, summon)
	_check("reward_scene_summon_kill_no_rewards", _mulberry_reward_state(battle), [0, 0, 0, {}, []])
	summon.node.queue_free()
	_reset_mulberry_units(battle)
	enemy.battle_faction = 20
	enemy.hp = 5
	battle._apply_damage(enemy, 999, attacker)
	_check("reward_scene_nonhostile_target_no_rewards", _mulberry_reward_state(battle), [0, 0, 0, {}, []])


func _test_mulberry(battle: BattleScene) -> void:
	var powers: Array = []
	for unit: Dictionary in battle.enemies:
		powers.append(int(unit.get("enemy_power", -1)))
	_check("mulberry_original_battle_101_power_bytes", powers, [0, 0, 1, 0, 0, 3, 0, 0, 2, 0, 0, 3, 0, 0, 0])
	var ally_powers: Array = []
	for unit: Dictionary in battle.allies:
		ally_powers.append(int(unit.get("enemy_power", -1)))
	_check("mulberry_party_power_zero", ally_powers, [0, 0, 0])
	_reset_mulberry_units(battle)
	var ally: Dictionary = battle.allies[0]
	var caster: Dictionary = battle.allies[1]
	var enemy: Dictionary = battle.enemies[0]
	var dead_enemy: Dictionary = battle.enemies[1]
	dead_enemy.alive = false
	dead_enemy.hp = 1
	ally.hp = 40
	enemy.hp = 60
	await battle._special_skill(caster, enemy, 167)
	_check("mulberry_kills_lowest_living_hp_across_sides", [ally.alive, ally.hp, enemy.alive, enemy.hp, dead_enemy.alive, dead_enemy.hp], [false, 0, true, 60, false, 1])
	# 447122 的 signed byte >2；等级99不保护power2，等级1也不取消power3保护。
	for power in [0, 2, 3, 127, 128, 255]:
		for hp in [30, 31]:
			_reset_mulberry_units(battle)
			enemy.enemy_power = power
			enemy.level = 99 if power == 2 else 1
			enemy.hp = hp
			var expected_hp: int = (hp + 1) / 2 if power > 2 and power < 128 else 0
			await battle._special_skill(caster, ally, 167)
			_check("mulberry_power_%d_hp_%d" % [power, hp], [enemy.hp, enemy.alive], [expected_hp, expected_hp > 0])
	_reset_mulberry_units(battle)
	var strong_enemy: Dictionary = battle.enemies[5]
	strong_enemy.enemy_power = 3
	strong_enemy.hp = 1
	await battle._special_skill(caster, ally, 167)
	_check("mulberry_halving_one_hp_stays_alive", [strong_enemy.hp, strong_enemy.alive], [1, true])
	# 参战顺序不由下次行动时间重排；删除首个目标后轮到下一个。
	_reset_mulberry_units(battle)
	ally.hp = 40
	enemy.hp = 40
	ally.next_time = 100.0
	enemy.next_time = 0.0
	_check("mulberry_fixture_enemy_acts_first", battle._pick_next_unit() == enemy, true)
	await battle._special_skill(caster, enemy, 167)
	_check("mulberry_equal_hp_uses_entry_order", [ally.alive, enemy.alive], [false, true])
	await battle._special_skill(caster, ally, 167)
	_check("mulberry_skips_removed_first_target", [ally.alive, enemy.alive], [false, false])
	# 两个分支都不调用普通伤害：不解除睡眠、不掷时序回馈、不累计奖励。
	for power in [2, 3]:
		_reset_mulberry_units(battle)
		enemy.enemy_power = power
		enemy.hp = 31
		enemy.status = 1 << 26
		enemy.status_turns = {26: 4}
		enemy.character = {"passives": [316]}
		enemy.next_time = 100.0
		enemy.jp_reward = 10
		enemy.gold_reward = 20
		enemy.drops = [6001, 6002, 6003]
		battle._rewards.exp_pool = 123
		battle._rewards.jp_pool = 5
		battle._rewards.gold_pool = 11
		battle._rewards.personal_exp = {int(caster.id): 7}
		battle._rewards.drop_queue = [{"item_id": 6001, "count": 1}]
		var rewards_before := _mulberry_reward_state(battle)
		var kills_before := battle._kills
		battle._rng.seed = FIXED_SEED
		var rng_before := battle._rng.state
		_check("mulberry_power_%d_timing_passive_fixture" % power, BattleRules.passive_chance(enemy, "timing_gain"), 35)
		await battle._special_skill(caster, enemy, 167)
		_check("mulberry_power_%d_preserves_damage_status" % power, [enemy.status, enemy.status_turns, enemy.next_time], [1 << 26, {26: 4}, 100.0])
		_check("mulberry_power_%d_preserves_reward_pools" % power, _mulberry_reward_state(battle), rewards_before)
		_check("mulberry_power_%d_preserves_combat_rng" % power, battle._rng.state, rng_before)
		_check("mulberry_power_%d_kill_counter" % power, battle._kills - kills_before, 1 if power == 2 else 0)
		enemy.character = {}
	# 真实召唤入口追加的单位power=0，既参与选取也不抢并列的较早参战者。
	_reset_mulberry_units(battle)
	var units_before := battle.units.size()
	battle._summon_units(caster, 224)
	_check("mulberry_summon_added", battle.units.size(), units_before + 1)
	if battle.units.size() == units_before + 1:
		var summon: Dictionary = battle.units.back()
		_check("mulberry_summon_power_zero", int(summon.get("enemy_power", -1)), 0)
		enemy.hp = 20
		summon.hp = 20
		await battle._special_skill(caster, summon, 167)
		_check("mulberry_summon_tie_keeps_earlier_enemy", [enemy.alive, summon.alive], [false, true])
		await battle._special_skill(caster, enemy, 167)
		_check("mulberry_selects_lowest_summon", [summon.alive, summon.hp], [false, 0])
	# 原版从30000起且没有无候选保护；复刻避免无效索引并阻止回落到通用伤害。
	_reset_mulberry_units(battle)
	for unit: Dictionary in battle.units:
		unit.hp = 30000
	var handled: bool = await battle._special_skill(caster, enemy, 167)
	_check("mulberry_no_candidate_is_handled", [handled, enemy.hp, ally.hp], [true, 30000, 30000])
	_reset_mulberry_units(battle)
	strong_enemy.enemy_power = 3
	strong_enemy.hp = 31
	await battle._special_skill(caster, enemy, 167)
	await _capture_mulberry(battle, strong_enemy)
	_reset_mulberry_units(battle)


func _reset_mulberry_units(battle: BattleScene) -> void:
	for unit: Dictionary in battle.units:
		unit.hp = 500
		unit.max_hp = 500
		unit.alive = true
		unit.enemy_power = 0
		unit.status = 0
		unit.status_turns = {}
		unit.next_time = 100.0
	battle._update_occupied()


func _mulberry_reward_state(battle: BattleScene) -> Array:
	var rewards := battle._rewards
	return [rewards.exp_pool, rewards.jp_pool, rewards.gold_pool,
		rewards.personal_exp.duplicate(), rewards.drop_queue.duplicate()]


func _capture_mulberry(battle: BattleScene, selected: Dictionary) -> void:
	var path := OS.get_environment("SANGUO_MULBERRY_SHOT")
	if path.is_empty():
		return
	battle.show()
	battle.active = selected
	battle.battle_hud.refresh_party(selected, battle.units)
	battle.battle_hud.refresh_active(selected)
	battle._refresh_unit_huds()
	battle.hint_label.text = "陌上桑：强化阶级3，生命31 → 16"
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_check("mulberry_window_capture", get_viewport().get_texture().get_image().save_png(path), OK)


func _seed_for_die_value(value: int) -> int:
	var rng := RandomNumberGenerator.new()
	for seed_value in 4096:
		rng.seed = seed_value
		if rng.randi_range(1, 6) == value:
			return seed_value
	return -1


func _seed_for_eighteen_roll(value: int) -> int:
	var rng := RandomNumberGenerator.new()
	for seed_value in 4096:
		rng.seed = seed_value
		if rng.randi_range(0, 8) == value:
			return seed_value
	return -1


func _test_eighteen(battle: BattleScene) -> void:
	# 4400DC: skill243抽0..8并生成0或40..110；不调用42A690四骰规则。
	for roll in range(0, 9):
		var rng := RandomNumberGenerator.new()
		rng.seed = _seed_for_eighteen_roll(roll)
		var transaction := BattleRules.eighteen_transaction(rng, 0)
		var expected_damage := 0 if roll == 0 else (roll + 3) * 10
		_check("eighteen_roll_%d_base_damage" % roll, [transaction.roll, transaction.temporary_hp_damage], [roll, expected_damage])

	_reset_mulberry_units(battle)
	var caster: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	target["magic_def"] = 0
	# 用原版鲁肃映射验证 hp_damage=0 的恢复后反噬条件。
	var caster_id_before := int(caster["id"])
	caster["id"] = 24
	for roll in [0, 1, 8]:
		_reset_mulberry_units(battle)
		caster.hp = 100
		target.hp = 500
		var seed_value := _seed_for_eighteen_roll(roll)
		battle._rng.seed = seed_value
		var target_hp_before := int(target.hp)
		await battle._special_skill(caster, target, 243)
		var expected_target_hp: int = target_hp_before - (0 if roll == 0 else (roll + 3) * 10)
		_check("eighteen_skill_%d_target_damage" % roll, target.hp, expected_target_hp)
		_check("eighteen_skill_%d_recoil" % roll, caster.hp, 40)
	caster["id"] = caster_id_before
	# 战斗结束后不再追加反噬：最后一个敌人被击破时，4458B0直接返回。
	_reset_mulberry_units(battle)
	caster.hp = 100
	target.hp = 40
	for enemy: Dictionary in battle.enemies:
		if enemy != target:
			enemy.alive = false
			enemy.hp = 0
	var kill_seed := _seed_for_eighteen_roll(8)
	battle._rng.seed = kill_seed
	await battle._special_skill(caster, target, 243)
	_check("eighteen_last_enemy_skips_recoil", [target.alive, caster.hp], [false, 100])


func _test_odd_even(battle: BattleScene) -> void:
	var caster: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	var side: Array = battle._side_of_caster(caster, true)
	var opposing: Array = battle._side_of_caster(caster, false)
	if side.size() < 2:
		_report("odd_even_fixture_has_two_allies", false, "battle 101 needs two living allies")
		return
	for value in range(1, 7):
		for unit: Dictionary in battle.units:
			unit.alive = true
			unit.hp = 200
			unit.max_hp = 300
		if value % 2 == 0:
			side[0].hp = 290
			side[1].hp = 20
		else:
			side[0].hp = 40
			side[1].hp = 60
		battle._rng.seed = _seed_for_die_value(value)
		await battle._special_skill(caster, target, 242)
		var opposing_state: Array = []
		for unit: Dictionary in opposing:
			opposing_state.append([int(unit.hp), bool(unit.alive)])
		var expected_opposing: Array = []
		for _unit: Dictionary in opposing:
			expected_opposing.append([200, true])
		var actual := [int(side[0].hp), int(side[1].hp), bool(side[0].alive), bool(side[1].alive), opposing_state]
		var expected := [0, 10, false, true, expected_opposing] if value % 2 == 1 else [300, 70, true, true, expected_opposing]
		_check("odd_even_dice_value_%d_boundaries" % value, actual, expected)


func _report(name: String, passed: bool, detail: String = "") -> void:
	_cases.append({"name": name, "passed": passed, "detail": detail})
	if not passed:
		_failures.append(name)
		print("[original_logic] FAIL ", name, " ", detail)
	else:
		print("[original_logic] PASS ", name)


func _finish() -> void:
	if _finished:
		return
	_finished = true
	var output_path := OS.get_environment("SANGUO_ORIGINAL_LOGIC_OUTPUT")
	if not output_path.is_empty():
		var output := FileAccess.open(output_path, FileAccess.WRITE)
		if output == null:
			_report("probe_report_output", false, "cannot write " + output_path)
		else:
			output.store_string(JSON.stringify({"cases": _cases, "failures": _failures}, "\t") + "\n")
	if _failures.is_empty() and not _cases.is_empty():
		print("ORIGINAL_LOGIC PASS assertions=%d" % _cases.size())
		get_tree().quit(0)
	else:
		print("ORIGINAL_LOGIC FAIL assertions=%d failures=%s" % [_cases.size(), _failures])
		get_tree().quit(1)
