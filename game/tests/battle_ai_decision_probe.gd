extends Node

var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	GameState.reset_new_game()
	_test_attack_baseline()
	_test_command_skill_pool()
	_test_area_and_movement()
	_test_target_modes()
	_test_healing()
	_test_status_value()
	_test_ties_and_hit_rules()
	for error in _errors:
		push_error(error)
	print("BATTLE_AI_DECISION ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " errors=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _unit(identifier: int, side: bool, cell: Vector2i) -> Dictionary:
	return {
		"id": identifier, "warpc_id": 0, "ally": side,
		"battle_faction": 100 if side else 0, "alive": true, "cell": cell,
		"level": 20, "hp": 1000, "max_hp": 1000, "mp": 1000, "max_mp": 1000,
		"atk": 100, "def": 10, "hit": 100, "eva": 10, "status": 0,
		"skills": [], "character": {}, "battle_record": {}, "immunity": 0,
	}

func _test_attack_baseline() -> void:
	var caster := _unit(1, false, Vector2i(10, 10))
	var target := _unit(2, true, Vector2i(11, 10))
	caster["skills"] = [33]
	caster["atk"] = 1000
	var shape := BattleRules.basic_attack_shape(caster)
	var decision := BattleAI.choose_action(caster, [caster, target], {}, shape, TksRandom.new(5))
	_check(decision.get("kind") == "attack", "a stronger ordinary attack beats a skill")
	caster["skills"] = [197]
	_check(BattleAI.choose_skill(caster, target, [caster, target], TksRandom.new()).is_empty(),
		"zero-value obstacles cannot hide the ordinary attack")
	caster["skills"] = [101]
	caster["warpc_id"] = 16
	_check(BattleAI.skill_reach(caster) == 0, "missing TKKon mappings do not invent a skill range")

func _test_command_skill_pool() -> void:
	var caster := _unit(55, false, Vector2i(10, 10))
	caster["character"] = {"skill_slots": [32, -1]}
	caster["skills"] = [33, 35, 70]
	var candidates := BattleAI._ai_skill_candidates(caster)
	var ids: Array[int] = []
	for candidate: Dictionary in candidates:
		ids.append(int(candidate["id"]))
	_check(ids == [33, 35], "AI expands only children of its two equipped command slots (got %s)" % [ids])
	_check(candidates.size() == 2 and candidates.all(func(candidate: Dictionary) -> bool:
		return bool(candidate.get("grouped", false))),
		"group children retain the original resource-availability path")
	caster["character"]["skill_slots"] = [32, 32]
	candidates = BattleAI._ai_skill_candidates(caster)
	_check(candidates.size() == 4 and int(candidates[0].id) == int(candidates[2].id)
			and int(candidates[1].id) == int(candidates[3].id),
		"repeated command slots are evaluated in their original order")
	caster["character"]["skill_slots"] = [32, -1]
	candidates = BattleAI._ai_skill_candidates(caster)
	caster["character"]["mp_reduce"] = 50
	caster["mp"] = 49
	_check(not BattleAI._can_score_skill(caster, 35, true),
		"group skills compare MP after the equipped reduction")
	caster["mp"] = 50
	_check(BattleAI._can_score_skill(caster, 35, true)
			and int(BattleAI._skill(caster, 35, GameData.skill_kon_shape(55, 35)).cost) == 50,
		"group skill execution spends the same reduced MP amount used in candidate checks")
	caster["mp"] = 0
	_check(not BattleAI._can_score_skill(caster, 35, true),
		"group children require their available-resource check")
	var enemy := _unit(56, false, Vector2i(10, 10))
	enemy["character"] = {}
	enemy["battle_record"] = {"equip_skill0": 32, "equip_skill1": -1, "_raw16": []}
	enemy["skills"] = [33, 35]
	_check(BattleAI._ai_skill_candidates(enemy).is_empty(),
		"enemy group candidates require a learned-state record")
	var learned_raw: Array = []
	learned_raw.resize(200)
	learned_raw.fill(0)
	learned_raw[88 + 33 / 2] = 20 << (8 * (33 & 1))
	enemy["battle_record"]["_raw16"] = learned_raw
	_check(BattleAI._ai_skill_candidates(enemy).size() == 1,
		"enemy group candidates include learned children only")

	caster["character"] = {"skill_slots": [112, -1]}
	caster["skills"] = [112]
	caster["mp"] = 100
	candidates = BattleAI._ai_skill_candidates(caster)
	_check(candidates.size() == 1 and int(candidates[0]["id"]) == 112
			and not bool(candidates[0].get("grouped", true)),
		"zero-child command skills use the direct-skill path")
	_check(BattleAI._can_score_skill(caster, 112, false),
		"direct-skill candidates still require and accept sufficient MP")
	caster["mp"] = 0
	_check(not BattleAI._can_score_skill(caster, 112, false),
		"direct skills cannot be selected when their MP cost is unaffordable")
	var enemy_record := GameData.warpc(36).duplicate(true)
	enemy_record["equip_skill2"] = 276
	enemy_record["equip_skill3"] = 277
	enemy_record["mp_reduce"] = 0
	var enemy_stats := BattleRules.scaled_enemy_stats(enemy_record, 1)
	_check(int(enemy_stats.get("mp_reduce", 0)) == 35,
		"enemy units derive MP reduction from their equipped command skills")
	_check(BattleAI._skill_level_allowed(12, 5), "low numbered command skills unlock at level five")
	_check(not BattleAI._skill_level_allowed(35, 9) and BattleAI._skill_level_allowed(35, 10),
		"skills 13 through 100 unlock at level ten")
	caster["battle_faction"] = 10
	var special_decision := BattleAI.choose_action(caster, [caster], {},
		BattleRules.basic_attack_shape(caster), TksRandom.new(31))
	_check(special_decision.is_empty() and BattleAI.skill_reach(caster) == 0,
		"original faction-10 actors bypass the general action evaluator")
	caster["battle_faction"] = 100
	caster["ally"] = true
	var foe := _unit(56, false, Vector2i(11, 10))
	var player_auto := BattleAI.choose_action(caster, [caster, foe], {},
		BattleRules.basic_attack_shape(caster), TksRandom.new(32))
	_check(player_auto.get("kind", "") == "attack" and BattleAI.skill_reach(caster) == 0,
		"original faction-100 automatic evaluation keeps the selected attack command")

func _test_area_and_movement() -> void:
	var caster := _unit(1, false, Vector2i(5, 5))
	var first := _unit(2, true, Vector2i(9, 4))
	var second := _unit(3, true, Vector2i(9, 6))
	caster["skills"] = [35]
	var roster := [caster, first, second]
	var shape := GameData.skill_kon_shape(0, 35)
	var decision := BattleAI.choose_action(caster, roster, {}, {}, TksRandom.new(8))
	_check(not decision.is_empty(), "area skill finds an empty target cell")
	if not decision.is_empty():
		var affected := BattleRules.skill_effect_targets(caster, decision["victim"], shape,
			false, roster, [], 35)
		_check(affected.has(first) and affected.has(second), "the chosen area covers both distant enemies")
		_check(decision["victim"] != first and decision["victim"] != second,
			"the effect center can be an empty square")
	var fixed_damage_shape := shape.duplicate()
	fixed_damage_shape["hp_damage"] = 100
	fixed_damage_shape["inflict"] = 0
	fixed_damage_shape["cure"] = 0
	first["def"] = 0
	second["def"] = 0
	var single := BattleAI.score_action(caster, [first], fixed_damage_shape, 35, TksRandom.new())
	var multiple := BattleAI.score_action(caster, [first, second], fixed_damage_shape, 35, TksRandom.new())
	_check(multiple > single,
		"area score accumulates every target (single=%d multiple=%d)" % [single, multiple])
	var friend := _unit(4, false, Vector2i(8, 5))
	friend["def"] = 0
	var mixed_score := BattleAI.score_action(caster, [first, friend],
		fixed_damage_shape, 35, TksRandom.new())
	_check(mixed_score < single,
		"friendly fire offsets enemy damage (single=%d mixed=%d)" % [single, mixed_score])
	caster["skills"] = [33]
	first["cell"] = Vector2i(10, 5)
	var destination := Vector2i(7, 5)
	var paths := {destination: [Vector2i(5, 5), Vector2i(6, 5), destination]}
	decision = BattleAI.choose_action(caster, [caster, first], paths,
		BattleRules.basic_attack_shape(caster), TksRandom.new(9))
	_check(decision.get("origin") == destination and decision.get("kind") == "skill",
		"AI scans reachable origins to move into the real TKKon range")
	_check(caster["cell"] == Vector2i(5, 5) and paths.size() == 1,
		"candidate evaluation preserves live positions and navigation paths")

func _test_target_modes() -> void:
	var caster := _unit(1, false, Vector2i(10, 10))
	var target := _unit(2, true, Vector2i(11, 10))
	var roster := [caster, target]
	var single_target_shape := {
		"range": 2, "diamond": false, "cell_type": 1, "faction": 0,
		"aoe_radius": 0, "whole_field": false,
	}
	var centers := BattleAI._target_centers(caster, single_target_shape, roster)
	_check(centers == [target], "non-diamond TKKon selects the in-range unit center")
	var area_shape := single_target_shape.duplicate()
	area_shape["aoe_radius"] = 1
	var second := _unit(3, true, Vector2i(10, 11))
	roster.append(second)
	centers = BattleAI._target_centers(caster, area_shape, roster)
	_check(centers == [caster], "non-diamond area TKKon centers on the caster")
	var affected := BattleRules.skill_effect_targets(
		caster, caster, area_shape, false, roster, [], 35)
	_check(affected == [target, second], "non-diamond area scores every caster-centered target")

func _test_healing() -> void:
	var caster := _unit(1, false, Vector2i(10, 10))
	var friend := _unit(2, false, Vector2i(13, 10))
	var target := _unit(3, true, Vector2i(30, 30))
	caster["warpc_id"] = 10
	caster["skills"] = [11]
	friend["hp"] = 100
	var shape := GameData.skill_kon_shape(10, 11)
	var scores := 0
	for seed_value in range(1, 201):
		var reference := TksRandom.new(seed_value)
		var expected := 300 if reference.randi_range(0, 99) < 50 else 0
		var score := BattleAI.score_action(caster, [friend], shape, 11, TksRandom.new(seed_value))
		_check(score == expected, "healing uses the original half-probability gate seed %d" % seed_value)
		if score > 0:
			scores += 1
	_check(scores > 60 and scores < 140, "healing scores occur approximately half the time")
	friend["hp"] = 250
	_check(BattleAI.score_action(caster, [friend], shape, 11, TksRandom.new(1)) == 0,
		"one-quarter HP is outside the emergency-heal threshold")
	friend["hp"] = 100
	var found := false
	for seed_value in range(1, 20):
		var decision := BattleAI.choose_action(caster, [caster, friend, target], {},
			BattleRules.basic_attack_shape(caster), TksRandom.new(seed_value))
		if decision.is_empty():
			continue
		var affected := BattleRules.skill_effect_targets(caster, decision["victim"], shape,
			true, [caster, friend, target], [], 11)
		found = affected.has(friend) and not affected.has(target)
		if found:
			break
	_check(found, "AI can heal a wounded teammate")
	friend["cell"] = Vector2i(20, 10)
	_check(BattleAI.choose_skill(caster, target, [caster, friend, target], TksRandom.new(1)).is_empty(),
		"healing cannot target an out-of-range teammate")
	var mp_shape := {"mp_restore": 1050}
	friend["mp"] = 100
	_check(_positive_score(caster, friend, mp_shape), "MP restoration has its own emergency score")
	var mana_damage := {"mp_damage": 25, "exec_flags": 0}
	_check(BattleAI.score_action(caster, [target], mana_damage, -1, TksRandom.new()) == 25,
		"mana damage participates in action scoring")

func _test_status_value() -> void:
	var caster := _unit(1, false, Vector2i(10, 10))
	var friend := _unit(2, false, Vector2i(10, 9))
	var target := _unit(3, true, Vector2i(13, 10))
	var buff := {"inflict": 0x2000}
	_check(_positive_score(caster, friend, buff), "beneficial status has value on a teammate")
	friend["status"] = 1 << 13
	_check(_positive_score(caster, friend, buff), "AI status value follows raw original masks")
	friend["status"] = 0
	friend["immunity"] = 1 << 13
	_check(_positive_score(caster, friend, buff), "AI scoring does not invent an immunity filter")
	friend["immunity"] = 0
	caster["status"] = 1 << 6
	caster["skills"] = [22]
	var found := false
	for seed_value in range(1, 20):
		var decision := BattleAI.choose_action(caster, [caster, friend, target], {},
			BattleRules.basic_attack_shape(caster), TksRandom.new(seed_value))
		if not decision.is_empty():
			var chosen_shape: Dictionary = decision.get("skill", {}).get("shape", {})
			if int(decision.get("skill", {}).get("id", -1)) == 22:
				found = BattleRules.skill_effect_targets(caster, decision["victim"], chosen_shape,
					false, [caster, friend, target], [], 22).has(target)
			if found:
				break
	_check(found, "status skill selection scans enemy centers")
	var high_word := {"inflict": 0x20000000}
	var high_word_score := 0
	for seed_value in range(1, 40):
		var gate := TksRandom.new(seed_value)
		if gate.randi_range(0, 999) < 100:
			high_word_score = BattleAI.score_action(
				caster, [target], high_word, -1, TksRandom.new(seed_value))
			break
	_check(high_word_score == 120, "high-word status masks retain their original value")
	friend["status"] = 1
	_check(BattleAI.score_action(caster, [friend], {"cure": 1}, -1,
		TksRandom.new(1)) == 0, "original AI scoring ignores status cure masks")
	var foe := _unit(5, true, Vector2i(11, 9))
	var status_gate_checks := 0
	for seed_value in range(1, 501):
		var rng := TksRandom.new(seed_value)
		var reference := TksRandom.new(seed_value)
		var expected := reference.randi_range(0, 999) < 100
		var status_score := BattleAI.score_action(caster, [foe],
			{"inflict": 0x20}, -1, rng)
		_check((status_score > 0) == expected,
			"nonpositive status score uses the original ten-percent gate")
		if status_score > 0:
			status_gate_checks += 1
	_check(status_gate_checks > 35 and status_gate_checks < 65,
		"status scoring gate stays near ten percent")

func _test_ties_and_hit_rules() -> void:
	var current := Vector2i(10, 10)
	var rng := TksRandom.new(42)
	var reference := TksRandom.new(42)
	var expected_replace := reference.randi_range(0, 999) < 500
	_check(BattleAI.prefer_candidate(50, current,
		{"score": 50, "origin": current}, current, rng) == expected_replace,
		"equal scores use the original half-probability replacement")
	_check(rng.state_value() == reference.state_value(),
		"every equal-score candidate consumes exactly one random roll")
	var counts := [0, 0, 0]
	for seed_value in range(1, 1001):
		rng = TksRandom.new(seed_value)
		var picked := 0
		for candidate in range(1, 3):
			if BattleAI.prefer_candidate(50, current, {"score": 50, "origin": current}, current, rng):
				picked = candidate
		counts[picked] += 1
	_check(counts[2] > counts[0] * 1.4 and counts[2] > counts[1] * 1.4,
		"ties use sequential half-probability replacement")
	var caster := _unit(1, false, current)
	var target := _unit(2, true, current + Vector2i.RIGHT)
	caster["skills"] = [35]
	var same_shape := GameData.skill_kon_shape(0, 35)
	var attack_score := BattleAI.score_action(caster, [target], same_shape,
		-1, TksRandom.new(23))
	var skill_score := BattleAI.score_action(caster, [target], same_shape,
		35, TksRandom.new(23))
	_check(attack_score == skill_score, "the baseline and candidate fixture has an exact tie")
	var saw_attack := false
	var saw_skill := false
	for seed_value in range(1, 101):
		var decision := BattleAI.choose_action(caster, [caster, target], {},
			same_shape, TksRandom.new(seed_value))
		saw_attack = saw_attack or decision.get("kind", "") == "attack"
		saw_skill = saw_skill or decision.get("kind", "") == "skill"
	_check(saw_attack and saw_skill,
		"cross-action score ties allow both attacks and skills to win")
	caster["atk"] = 80
	caster["hit"] = 1
	target["def"] = 50
	target["eva"] = 999
	var checked_shape := {"exec_flags": 4, "range": 1}
	_check(BattleAI._score_hit(caster, target, checked_shape, 0) == 80,
		"AI scoring uses the original attack-versus-defense hit formula")
	caster["atk_count"] = 2
	_check(BattleAI._score_hit(caster, target, checked_shape, 0) == 76,
		"AI scoring uses the original attacker range-type adjustment")
	caster["atk_count"] = 1
	target["status"] = 1 << 6
	_check(BattleAI._score_hit(caster, target, checked_shape, 0) == 65,
		"AI scoring applies the original target defense status adjustment")
	caster["hit"] = 50
	target["eva"] = 50
	_check(BattleRules.five_peaks_hit_chance(caster, target, 0, 1) == 50,
		"ordinary hit threshold is hit plus fifty minus evasion")
	_check(BattleRules.normal_hit_chance(caster, target, 0, 7) == 50,
		"long skill range does not impose a false fifty-percent hit penalty")
	caster["atk_count"] = 3
	_check(BattleRules.normal_hit_chance(caster, target, 0, 1) == 43,
		"three-hit melee attacks use the original fifteen-percent accuracy penalty")
	_check(BattleRules.normal_hit_chance(caster, target, 0, 7) == 62,
		"three-hit ranged attacks use the original twenty-five-percent accuracy bonus")
	caster["atk_count"] = 1
	caster["status"] = 1 << 2
	_check(BattleRules.five_peaks_hit_chance(caster, target, 0, 1) == 35,
		"stun modifies the original hit base by thirty percent")
	caster["status"] = 0
	var misses := 0
	var guaranteed_misses := 0
	rng = TksRandom.new(20261127)
	var guaranteed_rng := TksRandom.new(20261127)
	for attempt in 5000:
		if BattleRules.roll_damage(caster, target, 1.0, rng) < 0:
			misses += 1
		if BattleRules.roll_damage(caster, target, 1.0, guaranteed_rng, 0, 0) < 0:
			guaranteed_misses += 1
	_check(misses > 1400 and misses < 1800, "the original graze check reduces a fifty-threshold miss rate")
	_check(guaranteed_misses == 0, "actions without a hit-check flag always connect")

func _positive_score(caster: Dictionary, target: Dictionary, shape: Dictionary) -> bool:
	for seed_value in range(1, 40):
		if BattleAI.score_action(caster, [target], shape, -1, TksRandom.new(seed_value)) > 0:
			return true
	return false

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors.append(description)
