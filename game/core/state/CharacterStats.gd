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
		"jp": maxi(0, int(record.get("jp_total", 0))),
		"team_initialized": int(record.get("role", 0)) != -1,
		"growth_early": maxi(1, int(record.get("growth_early", 27))),
		"growth_mid": maxi(1, int(record.get("growth_mid", 24))),
		"growth_late": maxi(1, int(record.get("growth_late", 21))),
		"passive_atk_count": 0,
		"mp_reduce": 0,
		"special_flags": 0,
		"immunity": 0,
		"magic_def": 0,
		"physical_resist": int(record.get("physical_resist", 0)),
		"exp_bonus": 0,
		"jp_bonus": 0,
	}
	for i in 4:
		if int(character.equipment[i]) <= 0:
			character.equipment[i] = -1
	# WarPC word 82..87 是**六个装备技能槽**（不是 4 技能 + 2 被动）。
	# `warpc_schema` 把后两个命名为 passive1/passive2，但实测周三仓那 6 个槽
	# 装的是 43/83/273/279/303/334 —— 全是可装备技能，没有纯被动标记。
	# 用户确认「一共 6 个装备技能的槽位」，与此一致。
	# 槽内技能统一计入已学集合；能否施放由战斗菜单按类别判断。
	for slot_name in ["equip_skill0", "equip_skill1", "equip_skill2",
			"equip_skill3", "passive1", "passive2"]:
		var slot := int(record.get(slot_name, -1))
		if slot >= 0:
			_skills.add_character_skill(character, slot)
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

## 原版 sub_410674：首次入队时按 WarPC 的目标等级，从 1 级逐级成长。
func initialize_team_member(character: Dictionary) -> void:
	if bool(character.get("team_initialized", true)):
		return
	var target_level := maxi(1, int(character.get("level", 1)))
	character.level = 1
	while int(character.level) < target_level:
		level_up(character)
	character.level = target_level
	character.exp = 0
	character.exp_next = 8 * target_level * target_level + 92
	character.team_initialized = true
	apply_equipment_stats(character)
	character.hp = int(character.max_hp)
	character.mp = int(character.max_mp)

## WarPC 的 *_base 才是成长基数（*_cur = base + 装备/被动），空记录回落到 *_cur。
func base_stat(record: Dictionary, short_name: String) -> int:
	var base := int(record.get("%s_base" % short_name, 0))
	if base > 0:
		return base
	return int(record.get("%s_cur" % short_name, 0))

func apply_equipment_stats(character: Dictionary) -> void:
	character.base_spd = mini(100, int(character.base_spd))
	var base := {}
	for key in ["hp", "mp", "atk", "def", "hit", "eva", "spd", "luk", "wis", "mov"]:
		base[key] = int(character["base_" + key])
	var derived := base.duplicate()
	var flat_fields := {
		"hp": "hp_inc", "mp": "mp_inc", "atk": "atk", "def": "def_",
		"hit": "hit", "eva": "dodge", "spd": "spd", "luk": "luk", "wis": "spi", "mov": "vit",
	}
	var extra_atk_count := 0
	var mp_reduce := 0
	var combat_flags := 0
	var move_flags := 0
	var heal_move := 0
	var mp_move := 0
	var effective_skills: Array = []
	var magic_def := 0
	var exp_bonus := 0
	var jp_bonus := 0
	var cause_mask1 := 0
	var cause_mask2 := 0

	# 42234C: equipment flat values, attachments, then slots 2..5.
	for item_id in character.equipment:
		if int(item_id) <= 0:
			continue
		var record: Dictionary = _item_record.call(int(item_id))
		if record.is_empty():
			continue
		for key in flat_fields:
			derived[key] = wrapi(int(derived[key]) + int(record.get(flat_fields[key], 0)), -32768, 32768)
		combat_flags |= int(record.get("combat_flag", 0))
		var attach := int(record.get("attach_skill", 0))
		if attach > 0:
			effective_skills.append(attach)
		cause_mask1 = int(record.get("cause_mask1", 0))
		cause_mask2 = int(record.get("cause_mask2", 0))
	var slots: Array = character.get("skill_slots", [])
	for index in range(2, mini(6, slots.size())):
		effective_skills.append(int(slots[index]))
	var reaction := _catalog.reaction_from_skills(effective_skills, int(character.get("reaction_trigger", 0)))
	character.reaction_group = int(reaction.group)
	character.reaction_trigger = int(reaction.chance)
	character.reaction_skill = int(reaction.skill_id)
	var resistances: Array = []
	resistances.resize(32)
	resistances.fill(0)
	for skill_id in effective_skills:
		var skill := _catalog.skill(int(skill_id))
		var kind := int(skill.get("type", 0))
		if kind == 3:
			derived.mov = wrapi(int(derived.mov) + int(skill.get("move_up", 0)), -32768, 32768)
			var float_evasion_pct := int(GameData.skill_passive_effect(int(skill_id)).get("eva_pct", 0))
			derived.eva = wrapi(
				int(derived.eva) + int(base.eva) * float_evasion_pct / 100,
				-32768, 32768)
			move_flags |= int(skill.get("special_flags", 0))
			heal_move = wrapi(heal_move + int(skill.get("heal_move", 0)), -32768, 32768)
			mp_move = wrapi(mp_move + int(skill.get("mp_move", 0)), -32768, 32768)
			continue
		if kind != 1:
			continue
		# 422BBC uses each unchanged base value; repeated sources each truncate once.
		for key in ["hp", "mp", "atk", "def", "hit", "eva", "spd"]:
			var amount: int = int(base[key]) * int(skill.get(key + "_pct", 0)) / 100
			derived[key] = wrapi(int(derived[key]) + amount, -32768, 32768)
		derived.mov = wrapi(int(derived.mov) + int(skill.get("move_up", 0)), -32768, 32768)
		extra_atk_count = wrapi(extra_atk_count + int(skill.get("atk_count", 0)), -32768, 32768)
		mp_reduce = wrapi(mp_reduce + int(skill.get("mp_reduce", 0)), -32768, 32768)
		magic_def = wrapi(magic_def + int(skill.get("magic_def", 0)), -32768, 32768)
		exp_bonus = wrapi(exp_bonus + int(skill.get("exp_bonus", 0)), -32768, 32768)
		jp_bonus = wrapi(jp_bonus + int(skill.get("jp_bonus", 0)), -32768, 32768)
		var mask := (int(skill.get("immunity1", 0)) & 0xffff) | ((int(skill.get("immunity2", 0)) & 0xffff) << 16)
		for bit in 32:
			if mask & (1 << bit):
				resistances[bit] = int(skill.get("trigger_prob", 0)) & 0xff
	for key in ["atk", "def", "hit", "eva", "spd", "mov"]:
		character[key] = int(derived[key])
	for key in ["luk", "wis"]:
		character["base_" + key] = mini(100, int(base[key]))
		character[key] = mini(100, int(derived[key]))
	character.max_hp = int(derived.hp)
	character.max_mp = int(derived.mp)
	character.hp = mini(int(character.hp), int(character.max_hp))
	character.mp = mini(int(character.mp), int(character.max_mp))
	character.passive_atk_count = extra_atk_count
	character.mp_reduce = mp_reduce
	character.special_flags = combat_flags
	character.move_flags = move_flags
	character.heal_move = heal_move
	character.mp_move = mp_move
	character.cause_mask1 = cause_mask1
	character.cause_mask2 = cause_mask2
	var immunity := 0
	for bit in 32:
		if int(resistances[bit]) == 100:
			immunity |= 1 << bit
	character.status_resistances = resistances
	character.immunity = immunity
	character.magic_def = magic_def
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
