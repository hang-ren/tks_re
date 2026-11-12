class_name CharacterStats
extends RefCounted
## 角色构造、装备/被动属性重算和成长。只修改传入角色，不持有全局状态。

var _item_record: Callable
var _catalog: GameSkillCatalog
var _skills: CharacterSkills

func _init(item_record: Callable, catalog: GameSkillCatalog, skills: CharacterSkills) -> void:
	_item_record = item_record
	_catalog = catalog
	_skills = skills

func make_character(character_id: int) -> Dictionary:
	var record := _catalog.warpc(character_id)
	var level := maxi(1, int(record.get("level", 1)))
	var character := {
		"id": character_id,
		"level": level,
		"exp": 0,
		# 原版 43066C：升级所需经验由 8×Lv²+92 计算，记录里的 100 只是初始占位。
		"exp_next": 8 * level * level + 92,
		"base_hp": maxi(1, int(record.get("hp_base", 0)) if int(record.get("hp_base", 0)) > 0 else int(record.get("hp_max", 50))),
		"base_mp": maxi(0, int(record.get("mp_base", 0)) if int(record.get("mp_base", 0)) > 0 else int(record.get("mp_max", 20))),
		"max_hp": int(record.get("hp_max", 50)),
		"hp": int(record.get("hp_max", 50)),
		"max_mp": int(record.get("mp_max", 20)),
		"mp": int(record.get("mp_max", 20)),
		# 原版 *_cur = *_base + 装备加成（42234C），重制版从基础值重新结算，避免装备二次叠加。
		"base_atk": base_stat(record, "atk"),
		"base_def": base_stat(record, "def"),
		"base_hit": base_stat(record, "hit"),
		"base_eva": base_stat(record, "eva"),
		"base_spd": base_stat(record, "spd"),
		"base_luk": base_stat(record, "luk"),
		"base_mov": maxi(1, int(record.get("mov_base", 0)) if int(record.get("mov_base", 0)) > 0 else int(record.get("mov_cur", 2))),
		"base_wis": base_stat(record, "wis"),
		"wisdom": int(record.get("wisdom", 50)),
		"benevolence": int(record.get("benevolence", 50)),
		"courage": int(record.get("courage", 50)),
		"medicine": int(record.get("medicine", 25)),
		"atk": base_stat(record, "atk"),
		"def": base_stat(record, "def"),
		"hit": base_stat(record, "hit"),
		"eva": base_stat(record, "eva"),
		"spd": base_stat(record, "spd"),
		"luk": base_stat(record, "luk"),
		"mov": maxi(1, int(record.get("mov_base", 0)) if int(record.get("mov_base", 0)) > 0 else int(record.get("mov_cur", 2))),
		"wis": base_stat(record, "wis"),
		"equipment": [
			int(record.get("equip_id0", -1)),
			int(record.get("equip_id1", -1)),
			int(record.get("equip_id2", -1)),
			int(record.get("equip_id3", -1)),
		],
		"skills": [],
		"passives": [],
		"skill_levels": {},
		"skill_states": {},
		"skill_slots": [-1, -1, -1, -1, -1, -1],
		"status": 0,
		"jp": 0,
		"growth_early": maxi(1, int(record.get("growth_early", 27))),
		"growth_mid": maxi(1, int(record.get("growth_mid", 24))),
		"growth_late": maxi(1, int(record.get("growth_late", 21))),
		"passive_atk_count": 0,
		"mp_reduce": 0,
		"special_flags": 0,
		"immunity": 0,
		"magic_def": 0,
		"exp_bonus": 0,
		"jp_bonus": 0,
	}
	for i in 4:
		if int(character.equipment[i]) <= 0:
			character.equipment[i] = -1
	for slot in [record.get("equip_skill0", -1), record.get("equip_skill1", -1), record.get("equip_skill2", -1), record.get("equip_skill3", -1)]:
		if int(slot) >= 0:
			_skills.add_character_skill(character, int(slot))
	for slot in [record.get("passive1", -1), record.get("passive2", -1)]:
		if int(slot) >= 0:
			character.passives.append(int(slot))
	_skills.load_base_skills(character, record)
	# WarPC[82..85] 装备技能槽与 [86..87] 被动槽以存档/记录为准，槽内技能也计入已学集合。
	for i in 4:
		var slot_skill := int(character.skill_slots[i]) if i < character.skill_slots.size() else -1
		if slot_skill > 0 and not _catalog.skill(slot_skill).is_empty():
			_skills.add_character_skill(character, slot_skill)
	for i in 2:
		var passive := int(character.skill_slots[4 + i]) if 4 + i < character.skill_slots.size() else -1
		if passive > 0:
			while character.passives.size() <= i:
				character.passives.append(-1)
			character.passives[i] = passive
	apply_equipment_stats(character)
	character.hp = int(character.max_hp)
	character.mp = int(character.max_mp)
	return character

## WarPC 的 *_base 才是成长基数（*_cur = base + 装备/被动），空记录回落到 *_cur。
func base_stat(record: Dictionary, short_name: String) -> int:
	var base := int(record.get("%s_base" % short_name, 0))
	if base > 0:
		return base
	return int(record.get("%s_cur" % short_name, 0))

func apply_equipment_stats(character: Dictionary) -> void:
	var atk := int(character.base_atk)
	var defense := int(character.base_def)
	var hit := int(character.base_hit)
	var eva := int(character.base_eva)
	var spd := int(character.base_spd)
	var luk := int(character.base_luk)
	var wis := int(character.base_wis)
	var mov := int(character.base_mov)
	var max_hp := int(character.base_hp)
	var max_mp := int(character.base_mp)
	var pct := {"atk": 0, "def": 0, "hit": 0, "eva": 0, "spd": 0}
	var move_bonus := 0
	var hp_pct := 0
	var mp_pct := 0
	var extra_atk_count := 0
	var mp_reduce := 0
	var special_flags := 0
	var combat_flags := 0
	var immunity := 0
	var magic_def := 0
	var exp_bonus := 0
	var jp_bonus := 0

	# 原版 sub_422BBC：装备附加技能与 passive1/2 都按 TKSkill 加成结算
	var passive_ids: Array = []
	for item_id in character.equipment:
		if int(item_id) <= 0:
			continue
		var record: Dictionary = _item_record.call(int(item_id))
		if record.is_empty():
			continue
		atk += int(record.get("atk", 0))
		defense += int(record.get("def_", 0))
		hit += int(record.get("hit", 0))
		eva += int(record.get("dodge", 0))
		spd += int(record.get("spd", 0))
		luk += int(record.get("luk", 0))
		# 原版 42234C 把 TKItem[0x22] 加到 WarPC wis_base、TKItem[0x24] 加到 mov_base：
		# 这两个字段在数据里叫 spi / vit，但语义是「悟性」与「移动」，不是体质。
		wis += int(record.get("spi", 0))
		mov += int(record.get("vit", 0))
		# 原版 42234C 还把 TKItem[0x0e]/[0x12] 直接加到 hp_base / mp_base。
		# 目前全部装备的这两个字段都是 0，仍按原版实现以免将来数据变化丢失加成。
		max_hp += int(record.get("hp_inc", 0))
		max_mp += int(record.get("mp_inc", 0))
		# 原版 42234C：a2[33] |= TKItem[20]，装备的“战斗结算效果”进入 special_flag。
		combat_flags |= int(record.get("combat_flag", 0))
		var attach := int(record.get("attach_skill", 0))
		if attach > 0:
			passive_ids.append(attach)
	# WarPC[82..85] 装卸的 type1 主动技能同样参与属性加成（422BBC）。
	for slot_index in character.get("skill_slots", []):
		var slot_id := int(slot_index)
		if slot_id > 0 and int(_catalog.skill(slot_id).get("type", 0)) == 1:
			passive_ids.append(slot_id)
	for slot_skill in character.get("passives", []):
		if int(slot_skill) >= 0:
			passive_ids.append(int(slot_skill))
	for skill_id in character.get("skills", []):
		var record := _catalog.skill(int(skill_id))
		# 原版 42234C/422BBC：type2（反应）常驻；type1 只在装备槽 [82..85] 生效，不随已学自动叠加。
		if int(record.get("type", 0)) == 2:
			passive_ids.append(int(skill_id))

	var applied: Dictionary = {}
	for skill_id in passive_ids:
		if applied.has(skill_id):
			continue
		applied[skill_id] = true
		var bonus := _catalog.skill_passive_bonus(skill_id)
		if bonus.is_empty():
			continue
		hp_pct += int(bonus["hp_pct"])
		mp_pct += int(bonus["mp_pct"])
		pct.atk += int(bonus["atk_pct"])
		pct.def += int(bonus["def_pct"])
		pct.hit += int(bonus["hit_pct"])
		pct.eva += int(bonus["eva_pct"])
		pct.spd += int(bonus["spd_pct"])
		move_bonus += int(bonus["move_up"])
		extra_atk_count += int(bonus["atk_count"])
		mp_reduce += int(bonus["mp_reduce"])
		special_flags |= int(bonus["special_flags"])
		immunity |= int(bonus["immunity"])
		magic_def += int(bonus["magic_def"])
		exp_bonus += int(bonus["exp_bonus"])
		jp_bonus += int(bonus["jp_bonus"])

	character.atk = int(atk * (100 + int(pct.atk)) / 100.0)
	character.def = int(defense * (100 + int(pct.def)) / 100.0)
	character.hit = int(hit * (100 + int(pct.hit)) / 100.0)
	var float_eva := _catalog.character_passive_value(character, "float_move", "eva_pct", 0)
	character.eva = int(eva * (100 + int(pct.eva) + float_eva) / 100.0)
	character.spd = mini(100, int(spd * (100 + int(pct.spd)) / 100.0))
	character.luk = luk
	character.wis = wis
	character.mov = clampi(mov + move_bonus, 1, 10)
	character.max_hp = mini(9999, int(max_hp * (100 + hp_pct) / 100.0))
	character.max_mp = mini(9999, int(max_mp * (100 + mp_pct) / 100.0))
	character.hp = mini(int(character.hp), int(character.max_hp))
	character.mp = mini(int(character.mp), int(character.max_mp))
	character.passive_atk_count = extra_atk_count
	character.mp_reduce = mini(100, mp_reduce)
	character.special_flags = special_flags | combat_flags
	character.immunity = immunity
	character.magic_def = mini(100, magic_def)
	character.exp_bonus = exp_bonus
	character.jp_bonus = jp_bonus

## 原版 sub_43066C：exp_to_next = 8×Lv²+92；六维 stat = stat + stat/divisor + 1；
## 速度 +1；上限 60 级、HP/MP 9999。
func gain_exp(character: Dictionary, amount: int) -> int:
	character.exp = int(character.exp) + amount
	var levels := 0
	while int(character.level) < 60:
		var exp_next := 8 * int(character.level) * int(character.level) + 92
		if int(character.exp) < exp_next:
			break
		character.exp = int(character.exp) - exp_next
		level_up(character)
		levels += 1
	if int(character.level) >= 60:
		character.exp = 0
	character.exp_next = 8 * int(character.level) * int(character.level) + 92
	if levels > 0:
		apply_equipment_stats(character)
		character.hp = int(character.max_hp)
		character.mp = int(character.max_mp)
	return levels

func level_up(character: Dictionary) -> void:
	var level := int(character.level)
	var divisor: int
	if level < 21:
		divisor = maxi(1, int(character.get("growth_early", 27)))
	elif level < 41:
		divisor = maxi(1, int(character.get("growth_mid", 24)))
	else:
		divisor = maxi(1, int(character.get("growth_late", 21)))
	# 原版 43066C 成长字段 = WarPC [7][9][11][13][15][17]：HP/MP 基础值与六维基础值，
	# 装备与非基础加成不参与成长，避免 max_hp 反复叠加。
	character.base_hp = mini(9999, int(character.base_hp) + int(character.base_hp) / divisor + 1)
	character.base_mp = mini(9999, int(character.base_mp) + int(character.base_mp) / divisor + 1)
	character.base_atk = int(character.base_atk) + int(character.base_atk) / divisor + 1
	character.base_def = int(character.base_def) + int(character.base_def) / divisor + 1
	character.base_hit = int(character.base_hit) + int(character.base_hit) / divisor + 1
	character.base_eva = int(character.base_eva) + int(character.base_eva) / divisor + 1
	character.base_spd = mini(100, int(character.base_spd) + 1)
	character.level = level + 1
	character.exp_next = 8 * int(character.level) * int(character.level) + 92
