class_name CombatStats
extends RefCounted
## 共享战斗单位属性派生，不依赖战斗场景或 UI。

static func scaled_enemy_stats(record: Dictionary, level: int, power: int = 0) -> Dictionary:
	var hp := int(record.get("hp_base", 0))
	var mp := int(record.get("mp_base", 0))
	var atk := int(record.get("atk_base", 0))
	var defense := int(record.get("def_base", 0))
	var hit := int(record.get("hit_base", 0))
	var eva := int(record.get("eva_base", 0))
	var spd := int(record.get("spd_base", 0))
	var luk := int(record.get("luk_base", 0))
	var early := maxi(1, int(record.get("growth_early", 27)))
	var mid := maxi(1, int(record.get("growth_mid", 24)))
	var late := maxi(1, int(record.get("growth_late", 21)))
	level &= 0xff
	power &= 0xff
	for i in range(1, level):
		var divisor := early
		if i >= 41:
			divisor = late
		elif i >= 21:
			divisor = mid
		hp = _signed_word(hp + hp / divisor + 1)
		mp = _signed_word(mp + mp / divisor + 1)
		atk = _signed_word(atk + atk / divisor + 1)
		defense = _signed_word(defense + defense / divisor + 1)
		hit = _signed_word(hit + hit / divisor + 1)
		eva = _signed_word(eva + eva / divisor + 1)
		spd = _signed_word(spd + 1)
	hp = _signed_word(hp + hp * power)
	mp = _signed_word(mp + mp * power / 4)
	atk = _signed_word(atk + atk * power / 8)
	defense = _signed_word(defense + defense * power / 8)
	hit = _signed_word(hit + hit * power / 12)
	eva = _signed_word(eva + eva * power / 12)
	spd = _signed_word(spd + level * power / 10)
	var base := {
		"hp": mini(hp, 20000),
		"mp": mini(mp, 20000),
		"atk": atk,
		"def": defense,
		"hit": hit,
		"eva": eva,
		"spd": spd,
		"luk": luk,
		"mov": int(record.get("mov_base", 3)),
	}
	var derived := base.duplicate()
	var resistances: Array = []
	resistances.resize(32)
	resistances.fill(0)
	var raw: Array = record.get("_raw16", [])
	for bit in 32:
		var word_index := 51 + bit / 2
		if word_index < raw.size():
			resistances[bit] = (int(raw[word_index]) >> (8 * (bit % 2))) & 0xff
	var mp_reduce := 0
	var extra_atk_count := 0
	var magic_def := int(record.get("magic_def", 0))
	var exp_bonus := int(record.get("exp_bonus", 0))
	var jp_bonus := int(record.get("jp_bonus", 0))
	for key in ["equip_skill2", "equip_skill3"]:
		var skill_id := int(record.get(key, -1))
		if skill_id < 0:
			continue
		var skill := GameData.skill(skill_id)
		var resistance_mask := (int(skill.get("immunity1", 0)) & 0xffff) \
			| ((int(skill.get("immunity2", 0)) & 0xffff) << 16)
		for bit in 32:
			if resistance_mask & (1 << bit):
				resistances[bit] = int(skill.get("trigger_prob", 0)) & 0xff
		for stat in ["hp", "mp", "atk", "def", "hit", "eva", "spd"]:
			var bonus := int(base[stat]) * int(skill.get(stat + "_pct", 0)) / 100
			derived[stat] = _signed_word(int(derived[stat]) + bonus)
		derived.mov = _signed_word(int(derived.mov) + int(skill.get("move_up", 0)))
		if int(skill.get("type", 0)) == 1:
			mp_reduce = _signed_word(mp_reduce + int(skill.get("mp_reduce", 0)))
			extra_atk_count = _signed_word(extra_atk_count + int(skill.get("atk_count", 0)))
			magic_def = _signed_word(magic_def + int(skill.get("magic_def", 0)))
			exp_bonus = _signed_word(exp_bonus + int(skill.get("exp_bonus", 0)))
			jp_bonus = _signed_word(jp_bonus + int(skill.get("jp_bonus", 0)))
	var move_skill := int(record.get("passive2", -1))
	if move_skill >= 0:
		var move_record := GameData.skill(move_skill)
		derived.mov = _signed_word(int(derived.mov) + int(move_record.get("move_up", 0)))
		var move_effect := GameData.skill_passive_effect(move_skill)
		var float_evasion_pct := int(move_effect.get("eva_pct", 0))
		derived.eva = _signed_word(
			int(derived.eva) + int(base.eva) * float_evasion_pct / 100)
	derived["mp_reduce"] = mp_reduce
	derived["atk_count"] = maxi(1, int(record.get("atk_count", 1)) + extra_atk_count)
	derived["magic_def"] = magic_def
	derived["exp_bonus"] = exp_bonus
	derived["jp_bonus"] = jp_bonus
	derived["max_hp"] = derived["hp"]
	derived["max_mp"] = derived["mp"]
	derived["hp"] = base["hp"]
	derived["mp"] = base["mp"]
	derived["base_stats"] = base.duplicate()
	derived["status_resistances"] = resistances
	derived["reaction_group"] = int(record.get("reaction_group", 0))
	derived["reaction_trigger"] = int(record.get("reaction_trigger", 0))
	var immunity := 0
	for bit in 32:
		if int(resistances[bit]) == 100:
			immunity |= 1 << bit
	derived["immunity"] = immunity
	return derived

static func _signed_word(value: int) -> int:
	return ((value + 32768) & 0xffff) - 32768
