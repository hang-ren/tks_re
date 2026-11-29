class_name BattleAI
extends RefCounted

static func _zero_score_summon(unit: Dictionary, skill_id: int) -> bool:
	if skill_id not in [222, 224, 225, 226, 227, 228, 229, 230, 231, 251]:
		return false
	var kon := GameData.skill_kon(int(unit.get("warpc_id", unit.get("id", -1))), skill_id)
	return int(kon.get("index", -1)) in [55, 311, 392, 407, 638, 636, 252]

static func skill_reach(unit: Dictionary) -> int:
	var reach := 0
	var candidates := _ai_skill_candidates(unit)
	for candidate: Dictionary in candidates:
		var skill_id := int(candidate.get("id", -1))
		if skill_id < 0 or _zero_score_summon(unit, skill_id):
			continue
		if not _skill_resources_available(unit, skill_id):
			continue
		var shape := GameData.skill_kon_shape(
			int(unit.get("warpc_id", unit.get("id", -1))), skill_id)
		if shape.is_empty():
			continue
		if int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0:
			continue
		reach = maxi(reach, maxi(0, int(shape.get("range", 0))))
	return reach

static func _ai_skill_candidates(unit: Dictionary, use_explicit_skill_list: bool = false) -> Array:
	var usable: Dictionary = {}
	var character: Dictionary = unit.get("character", {})
	var battle_record: Dictionary = unit.get("battle_record", {})
	if use_explicit_skill_list:
		var explicit_candidates: Array = []
		for skill_id in BattleRules.usable_skills(unit):
			explicit_candidates.append({"id": int(skill_id), "grouped": false})
		return explicit_candidates
	var use_warpc_mappings := character.is_empty() and not battle_record.is_empty()
	if not use_warpc_mappings:
		for skill_id in BattleRules.usable_skills(unit):
			usable[int(skill_id)] = true

	var command_slots: Array = []
	if character.has("skill_slots"):
		var equipped: Array = character.get("skill_slots", [])
		command_slots = equipped.slice(0, mini(2, equipped.size()))
	elif battle_record.has("equip_skill0") or battle_record.has("equip_skill1"):
		command_slots = [
			int(battle_record.get("equip_skill0", -1)),
			int(battle_record.get("equip_skill1", -1)),
		]
	else:
		# Synthetic callers without WarPC command-slot data retain their explicit
		# skill list. Real battle units always carry either representation.
		var fallback: Array = []
		for skill_id in usable.keys():
			fallback.append({"id": int(skill_id), "grouped": false})
		return fallback

	var candidates: Array = []
	for slot_value in command_slots:
		var head_id := int(slot_value)
		if head_id < 0:
			continue
		var head := GameData.skill(head_id)
		if head.is_empty() or int(head.get("type", -1)) != 0:
			continue
		var sub_count := int(head.get("sub_count", 0))
		if sub_count > 0:
			for offset in range(1, sub_count + 1):
				var skill_id := head_id + offset
				if _ai_skill_is_available(unit, skill_id, usable, use_warpc_mappings, true):
					candidates.append({"id": skill_id, "grouped": true})
		elif sub_count == 0 and _ai_skill_is_available(unit, head_id, usable,
				use_warpc_mappings, false):
			candidates.append({"id": head_id, "grouped": false})
	return candidates

static func _ai_skill_is_available(unit: Dictionary, skill_id: int, usable: Dictionary,
		use_warpc_mappings: bool, grouped: bool) -> bool:
	var record := GameData.skill(skill_id)
	if record.is_empty() or (BattleRules.has_status(unit, 18)
			and int(record.get("type", -1)) == 0):
		return false
	if BattleRules.has_status(unit, 21) and GameData.skill_page(skill_id) in [1, 2, 3]:
		return false
	if not use_warpc_mappings:
		return usable.has(skill_id)
	if grouped and not _ai_skill_learned(unit, skill_id):
		return false
	return not GameData.skill_kon(int(unit.get("warpc_id", unit["id"])), skill_id).is_empty()

static func _ai_skill_learned(unit: Dictionary, skill_id: int) -> bool:
	var record: Dictionary = unit.get("battle_record", {})
	var raw: Array = record.get("_raw16", [])
	var state_index := 88 + skill_id / 2
	if state_index < 0 or state_index >= raw.size():
		return false
	var state := (int(raw[state_index]) >> (8 * (skill_id & 1))) & 0xff
	return state >= 20

static func _skill_mp_cost(unit: Dictionary, skill_id: int) -> int:
	var cost := GameData.skill_cost(int(unit.get("warpc_id", unit.get("id", -1))), skill_id)
	var mp_cost := int(cost.get("mp", 0))
	var character: Dictionary = unit.get("character", {})
	var battle_record: Dictionary = unit.get("battle_record", {})
	var mp_reduce := int(character.get("mp_reduce",
		unit.get("mp_reduce", battle_record.get("mp_reduce", 0))))
	if mp_cost > 0 and mp_reduce > 0:
		mp_cost = maxi(1, mp_cost * (100 - clampi(mp_reduce, 0, 100)) / 100)
	return mp_cost

static func _skill_resources_available(unit: Dictionary, skill_id: int) -> bool:
	var cost := GameData.skill_cost(int(unit.get("warpc_id", unit.get("id", -1))), skill_id)
	if int(unit.get("mp", 0)) < _skill_mp_cost(unit, skill_id):
		return false
	if GameState.money < int(cost.get("gold", 0)):
		return false
	if GameState.get_counter(GameState.COUNTER_BEASTS) < int(cost.get("res2", 0)):
		return false
	if GameState.get_counter(GameState.COUNTER_SOULS) < int(cost.get("res3", 0)):
		return false
	return true

static func _skill_level_allowed(skill_id: int, level: int) -> bool:
	if skill_id < 0:
		return true
	return level >= 5 and (skill_id < 13 or skill_id > 100 or level >= 10)

static func _can_score_skill(unit: Dictionary, skill_id: int, _grouped: bool = false) -> bool:
	var record := GameData.skill(skill_id)
	if record.is_empty():
		return false
	if GameData.skill_kon(int(unit.get("warpc_id", unit["id"])), skill_id).is_empty():
		return false
	return _skill_resources_available(unit, skill_id)

static func heal_target(unit: Dictionary, units: Array) -> Dictionary:
	var best: Dictionary = unit
	var best_ratio := 1.0
	for other in same_side(unit, units):
		var ratio := float(int(other["hp"])) / float(maxi(1, int(other["max_hp"])))
		if ratio < best_ratio:
			best_ratio = ratio
			best = other
	return best

static func nearest_foe(unit: Dictionary, units: Array) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := 99999
	for other in units:
		if not bool(other["alive"]) or bool(other["ally"]) == bool(unit["ally"]):
			continue
		var distance := grid_distance(unit["cell"], other["cell"])
		if distance < best_dist:
			best_dist = distance
			best = other
	return best

static func choose_skill(unit: Dictionary, _target: Dictionary, units: Array, rng: TksRandom) -> Dictionary:
	var decision := choose_action(unit, units, {}, {}, rng, [], 0, [], true)
	return decision if decision.get("kind", "") == "skill" else {}

static func choose_action(unit: Dictionary, units: Array, reachable: Dictionary,
		attack_shape: Dictionary, rng: TksRandom, terrain: Array = [], weather: int = 0,
		empty_target_cells: Array = [], use_explicit_skill_list: bool = false) -> Dictionary:
	if BattleRules.skip_turn(unit):
		return {}
	if BattleRules.has_status(unit, 20) and rng.randi_range(0, 99) < 50:
		return {}
	var paths := reachable.duplicate()
	paths[unit["cell"]] = [unit["cell"]]
	var origins := paths.keys()
	origins.sort_custom(_cell_before)
	var actions: Array = []
	var special_unit := int(unit.get("battle_faction", 0)) == 10
	if not special_unit and not attack_shape.is_empty():
		actions.append({"id": -1, "shape": attack_shape})
	if not special_unit and (int(unit.get("battle_faction", 0)) != 100
			or use_explicit_skill_list):
		for candidate: Dictionary in _ai_skill_candidates(unit, use_explicit_skill_list):
			var skill_id := int(candidate["id"])
			if _can_score_skill(unit, skill_id, bool(candidate.get("grouped", false))):
				var shape := GameData.skill_kon_shape(
					int(unit.get("warpc_id", unit["id"])), skill_id)
				actions.append({"id": skill_id, "shape": shape})
	var best: Dictionary = {}
	for action: Dictionary in actions:
		var shape: Dictionary = action["shape"]
		var skill_id := int(action["id"])
		for origin: Vector2i in origins:
			var caster := unit.duplicate()
			caster["cell"] = origin
			var projected := units.duplicate()
			var caster_index := units.find(unit)
			if caster_index >= 0:
				projected[caster_index] = caster
			else:
				projected.append(caster)
			var centers := _target_centers(caster, shape, projected)
			for center: Dictionary in centers:
				if bool(center.get("empty_cell", false)) and not empty_target_cells.is_empty() \
						and not empty_target_cells.has(center["cell"]):
					continue
				var targets := BattleRules.skill_effect_targets(
					caster, center, shape, false, projected, terrain, skill_id)
				if targets.is_empty():
					continue
				var score := score_action(caster, targets, shape, skill_id, rng, weather)
				if OS.get_environment("SANGUO_AI_DEBUG") == "1":
					print("[ai] unit=", unit.get("name", ""), " skill=", skill_id,
						" origin=", origin, " center=", center.get("cell", Vector2i.ZERO),
						" targets=", targets.size(), " score=", score)
				if score <= 0:
					continue
				if not prefer_candidate(score, origin, best, unit["cell"], rng):
					continue
				best = {
					"kind": "attack" if skill_id < 0 else "skill",
					"score": score, "origin": origin, "path": paths[origin],
					"victim": unit if center == caster else center,
					"skill": _skill(unit, skill_id, shape),
				}
	return best

static func prefer_candidate(score: int, origin: Vector2i, best: Dictionary,
		current_cell: Vector2i, rng: TksRandom) -> bool:
	if best.is_empty():
		return true
	if score != int(best.get("score", 0)):
		return score > int(best.get("score", 0))
	var at_current := origin == current_cell
	var best_at_current := Vector2i(best.get("origin", current_cell)) == current_cell
	if at_current != best_at_current:
		return at_current
	return rng.randi_range(0, 999) < 500

static func _target_centers(caster: Dictionary, shape: Dictionary, units: Array) -> Array:
	if int(shape.get("range", 0)) <= 0:
		return [caster]
	if not bool(shape.get("diamond", false)) \
			and (bool(shape.get("whole_field", false)) or int(shape.get("aoe_radius", 0)) > 0):
		return [caster]
	var centers := BattleRules.skill_selectable_units(caster, shape, units)
	for cell: Vector2i in BattleRules.skill_selectable_empty_cells(caster, shape, units):
		centers.append({"cell": cell, "empty_cell": true})
	centers.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return _cell_before(first["cell"], second["cell"]))
	return centers

static func _skill(unit: Dictionary, skill_id: int, shape: Dictionary) -> Dictionary:
	if skill_id < 0:
		return {}
	var record := GameData.skill(skill_id)
	return {
		"id": skill_id, "name": GameData.skill_name(skill_id),
		"cost": _skill_mp_cost(unit, skill_id),
		"heal": int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0,
		"damage": int(shape.get("hp_damage", 0)) != 0,
		"aoe": int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false)),
		"range": maxi(0, int(shape.get("range", 0))), "shape": shape,
		"status": int(shape.get("inflict", 0)), "atk_type": int(record.get("atk_type", 0)),
		"caster": unit,
	}

static func score_action(unit: Dictionary, targets: Array, shape: Dictionary,
		skill_id: int, rng: TksRandom, _weather: int = 0) -> int:
	var score := 0
	var raw_base := int(shape.get("hp_damage", 0))
	var base_score := raw_base
	if BattleRules.ai_score_uses_panel_base(raw_base):
		base_score = BattleRules.ai_score_panel_base(unit)
		var weapon_attack := BattleRules.rainbow_skill_attack(unit, skill_id)
		if BattleRules.is_rainbow_skill(skill_id):
			base_score = weapon_attack << 4 if skill_id == 106 else \
				base_score + BattleRules.ai_score_rainbow_bonus(skill_id, weapon_attack)
		else:
			var branch := BattleRules.ai_score_skill_branch(skill_id, base_score,
				weapon_attack, int(unit.get("hp", 0)), int(unit.get("max_hp", 0)),
				int(unit.get("level", 1)), targets.size(), 0)
			if branch >= 0:
				base_score = branch
	var tiered := BattleRules.ai_score_base_tier(base_score, int(unit.get("atk", 0)))
	base_score = BattleRules.ai_score_status_adjust(unit, int(tiered[0]))
	if raw_base != 0 and base_score > 0:
		for target: Dictionary in targets:
			var damage := base_score if int(tiered[1]) == 0 else \
				int(target.get("hp", 0)) * int(tiered[1]) / 100
			if skill_id == 136:
				damage += damage / 2
			if skill_id == 50:
				damage += 10
			if skill_id == 137:
				damage += 2 * base_score * (int(target["max_hp"]) - int(target["hp"])) \
					/ maxi(1, int(target["max_hp"]))
			var hit := _score_hit(unit, target, shape)
			if int(tiered[1]) == 0:
				var defense := BattleRules.stat(target, "def")
				if bool(target.get("defending", false)):
					defense += int(target.get("def", 0)) * 6 / 10
				var square := damage * damage
				var low := square / maxi(1, damage + defense * 3)
				var high := square / maxi(1, damage + defense * 2)
				damage = low + rng.randi_range(0, maxi(0, high - low))
			if BattleRules.is_ai_instant_kill_skill(skill_id):
				damage = BattleRules.ai_score_instant_kill_value(int(target.get("hp", 1)))
				hit = 0
				if int(target.get("level", 1)) <= 2:
					hit = 50
					if skill_id == 200:
						hit = 5 * (int(unit.get("level", 1)) - int(target.get("level", 1)))
						hit = 20 if hit < 5 else mini(95, hit)
			if BattleRules.has_status(target, 22):
				damage *= 2
			score = BattleRules.ai_score_faction_sign(score, hit, damage,
				_same_scored_faction(unit, target), target == unit,
				damage >= int(target.get("hp", 1)))
	var mp_damage := int(shape.get("mp_damage", 0))
	if mp_damage > 0:
		for target: Dictionary in targets:
			var amount := mp_damage if mp_damage <= 1000 else \
				int(target.get("mp", 0)) * (mp_damage - 1000) / 100
			score += -amount if _same_scored_faction(unit, target) else amount
	var restore_fields := {"hp": int(shape.get("hp_restore", 0)), "mp": int(shape.get("mp_restore", 0))}
	for resource: String in restore_fields:
		var restore := int(restore_fields[resource])
		if restore <= 0 or rng.randi_range(0, 99) >= 50:
			continue
		for target: Dictionary in targets:
			var current := int(target.get(resource, 0))
			var maximum := int(target.get("max_" + resource, 0))
			if current >= int(ceil(float(maximum) / 4.0)):
				continue
			var amount := BattleRules.kon_resource_amount(restore, maximum)
			amount = mini(amount, maximum - current)
			score += amount if _same_scored_faction(unit, target) else -amount
	var inflict := int(shape.get("inflict", 0))
	if inflict != 0 and (score > 0 or rng.randi_range(0, 999) < 100):
		for target: Dictionary in targets:
			var attribute := int(target.get("level", 0))
			var value := BattleRules.ai_score_status_value(attribute,
				inflict & 0xffff, (inflict >> 16) & 0xffff)
			score += value if _same_scored_faction(unit, target) else -value
	return BattleRules._signed_word(score)

static func _same_scored_faction(caster: Dictionary, target: Dictionary) -> bool:
	var caster_side := int(caster.get("battle_faction",
		100 if bool(caster.get("ally", false)) else 0)) > 9
	if BattleRules.has_status(caster, 17):
		caster_side = not caster_side
	var target_side := int(target.get("battle_faction",
		100 if bool(target.get("ally", false)) else 0)) > 9
	return caster_side == target_side

static func _score_hit(unit: Dictionary, target: Dictionary, shape: Dictionary,
		_weather: int = 0) -> int:
	var checks_hit := (int(shape.get("exec_flags", 0)) & 4) != 0
	if not checks_hit:
		return 100
	var target_defense := BattleRules.ai_score_target_defense(int(target.get("def", 0)),
		BattleRules.has_status(target, 1), BattleRules.has_status(target, 6),
		BattleRules.has_status(target, 24))
	return BattleRules.ai_score_hit_chance(
		int(unit.get("atk", 0)), target_defense, BattleRules.attack_count(unit), true)

static func _cell_before(first: Vector2i, second: Vector2i) -> bool:
	return first.y < second.y or (first.y == second.y and first.x < second.x)

static func grid_distance(first: Vector2i, second: Vector2i) -> int:
	return absi(first.x - second.x) + absi(first.y - second.y)

static func same_side(unit: Dictionary, units: Array) -> Array:
	var result: Array = []
	for other in units:
		if bool(other["alive"]) and bool(other["ally"]) == bool(unit["ally"]):
			result.append(other)
	return result

static func movement_path(reachable: Dictionary, field: Dictionary,
		_ignored_skill_reach: int = 0) -> Array:
	var best_cell := Vector2i(-1, -1)
	var best_path: Array = []
	var best_dist := 99999
	for cell in reachable.keys():
		var path: Array = reachable[cell]
		var distance := int(field.get(cell, 99999))
		if distance < best_dist or (distance == best_dist and path.size() < best_path.size()):
			best_cell = cell
			best_path = path
			best_dist = distance
	return best_path if best_cell != Vector2i(-1, -1) else []
