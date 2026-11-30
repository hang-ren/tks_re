class_name CharacterSkills
extends RefCounted
## 角色技能状态机、槽位与消耗规则；角色字典由调用方持有。

var _catalog: GameSkillCatalog
var _item_record: Callable

func _init(catalog: GameSkillCatalog, item_record: Callable) -> void:
	_catalog = catalog
	_item_record = item_record

func load_base_skills(character: Dictionary, record: Dictionary) -> void:
	var raw: Array = record.get("_raw16", [])
	if raw.size() < 260:
		return
	for skill_id in 344:
		var word := int(raw[88 + skill_id / 2])
		var state := (word >> (8 * (skill_id % 2))) & 0xFF
		if state != 0:
			character.skill_states[skill_id] = state
		if state == 20 or state == 30:
			add_character_skill(character, skill_id)
	character.skill_slots = [
		int(raw[82]), int(raw[83]), int(raw[84]),
		int(raw[85]), int(raw[86]), int(raw[87]),
	]

func add_character_skill(character: Dictionary, skill_id: int) -> void:
	if skill_id < 0 or character.skills.has(skill_id):
		return
	character.skills.append(skill_id)

func learn_skill_cost(character: Dictionary, skill_id: int) -> int:
	var record := _catalog.skill(skill_id)
	if record.is_empty():
		return 0
	var wis := int(character.get("wis", 0))
	return maxi(1, int(record.get("jp_cost", 0)) * (250 - wis) / 200)

## 4189BC: 0 absent, 1..9 pending, 10..19 learnable, 20..39 learned.
## 41E248 propagates outgoing weights only after spending JP on a ready skill.
func learn_skill(character: Dictionary, skill_id: int) -> bool:
	if character.skills.has(skill_id):
		return false
	if not _catalog.skill_tree_ready(character, skill_id):
		return false
	var cost := learn_skill_cost(character, skill_id)
	if int(character.get("jp", 0)) < cost:
		return false
	character.jp = int(character.jp) - cost
	# 原版 sub_41E248：先写 20；遍历 8 组 (ref, weight)——ref 处于 1..9 时累加 weight，
	# 使下游技能进度达到 10（可学）；weight == 20 表示本技能归入该 ref 的技能组，本技能改记 30。
	var group_member := false
	for entry in _catalog.skill_tree_refs(skill_id):
		var ref_id := int(entry["ref"])
		var weight := int(entry["weight"])
		if weight == 20:
			group_member = true
		var ref_state := int(character.skill_states.get(ref_id, 0))
		if ref_state >= 1 and ref_state < 10 and weight > 0:
			character.skill_states[ref_id] = mini(255, ref_state + weight)
	character.skill_states[skill_id] = 30 if group_member else 20
	add_character_skill(character, skill_id)
	return true

## 原版 sub_41E40C（物品 use_learn1/2）：只把 1..19 的等待技能提升到 10（可学），不从零传授。
func item_unlock_skill(character: Dictionary, skill_id: int) -> bool:
	if skill_id <= 0 or _catalog.skill(skill_id).is_empty():
		return false
	var state := int(character.skill_states.get(skill_id, 0))
	if state < 1 or state >= 20:
		return false
	character.skill_states[skill_id] = 10
	return true

## 原版 sub_42234C（装备 equip_learn）：40 → 20/30 恢复；1..19 → 10。
func equip_learn_skill(character: Dictionary, skill_id: int) -> bool:
	if skill_id <= 0 or _catalog.skill(skill_id).is_empty():
		return false
	var state := int(character.skill_states.get(skill_id, 0))
	if state == 40:
		# 原版 42234C：sub_count == -1 → 30（组员）；sub_count == 0 → 20（组头）；其余保持不变。
		var sub_count := int(_catalog.skill(skill_id).get("sub_count", 0))
		if sub_count == -1:
			character.skill_states[skill_id] = 30
		elif sub_count == 0:
			character.skill_states[skill_id] = 20
		else:
			return false
		add_character_skill(character, skill_id)
		return true
	if state >= 1 and state < 20:
		character.skill_states[skill_id] = 10
		return true
	return false

## 原版 sub_422EF4（卸下装备）：20/30 → 40；10..19 → 1。
func unequip_learn_skill(character: Dictionary, skill_id: int) -> void:
	if skill_id <= 0:
		return
	var state := int(character.skill_states.get(skill_id, 0))
	if state == 20 or state == 30:
		character.skill_states[skill_id] = 40
		character.skills.erase(skill_id)
		if character.skill_slots.has(skill_id):
			for i in character.skill_slots.size():
				if int(character.skill_slots[i]) == skill_id:
					character.skill_slots[i] = -1
	elif state >= 10 and state < 20:
		character.skill_states[skill_id] = 1

## 原版 6 槽图标 frame 58/58/59/59/60/61，对应 TKSkill type = 指令0/主动1/被动2/移动3。
## 注意：war_pc[82..83]=type0、[84..85]=type1、[86]=type2、[87]=type3；
## 其中 [84..87] 为“直接生效的装备技能”，可在技能页装卸，[82..83] 是指令槽。
func skill_slot_type(slot: int) -> int:
	return [0, 0, 1, 1, 2, 3][clampi(slot, 0, 5)]

## 原版 41FAAC / 421F20：六槽都可选择，41F318 处理正常装配。
func user_skill_slot(slot: int) -> bool:
	return slot >= 0 and slot < 6

func _command_weapon_allows(character: Dictionary, skill_id: int) -> bool:
	if int(character.get("id", -1)) != 0:
		return true
	var equipment: Array = character.get("equipment", [])
	var weapon_id := int(equipment[0]) if not equipment.is_empty() else -1
	var weapon: Dictionary = _item_record.call(weapon_id) if weapon_id > 0 else {}
	var weapon_type := int(weapon.get("equip_type", 0))
	# 41F318 compares the protagonist's weapon type by equality.
	if skill_id == 43:
		return weapon_type != 16
	var required_types := {69: 16, 100: 1, 107: 2, 112: 4,
		113: 8, 114: 16, 115: 32, 116: 32}
	return not required_types.has(skill_id) or weapon_type == int(required_types[skill_id])

func assign_skill_slot(character: Dictionary, slot: int, skill_id: int) -> bool:
	if not user_skill_slot(slot):
		return false
	var record := _catalog.skill(skill_id)
	if record.is_empty():
		return false
	# 4189BC allows learned groups such as state 21 even when absent from
	# the member-skills array, but disables state-30 group members.
	var state := int(character.get("skill_states", {}).get(skill_id, 0))
	if state < 20 or state >= 40 or state == 30:
		return false
	if int(record.get("type", 0)) != skill_slot_type(slot):
		return false
	if slot < 2 and not _command_weapon_allows(character, skill_id):
		return false
	var slots: Array = character.skill_slots
	if slot < 4:
		var first := 0 if slot < 2 else 2
		for other in range(first, first + 2):
			if int(slots[other]) == skill_id:
				return false
	slots[slot] = skill_id
	character.skill_slots = slots
	sync_passives(character)
	return true

func clear_skill_slot(character: Dictionary, slot: int) -> void:
	var slots: Array = character.skill_slots
	slots[clampi(slot, 0, 5)] = -1
	character.skill_slots = slots
	sync_passives(character)

## WarPC[86..87] 同时是“被动槽”与技能槽 4/5，两者必须保持一致。
func sync_passives(character: Dictionary) -> void:
	var slots: Array = character.get("skill_slots", [])
	var passives: Array = [-1, -1]
	for i in 2:
		var slot_id := int(slots[4 + i]) if 4 + i < slots.size() else -1
		passives[i] = slot_id if slot_id > 0 else -1
	character.passives = passives

func skill_level(character: Dictionary, skill_id: int) -> int:
	var levels: Dictionary = character.get("skill_levels", {})
	return int(levels.get(skill_id, 1))

func upgrade_skill_cost(character: Dictionary, skill_id: int) -> int:
	return maxi(1, skill_level(character, skill_id))

func upgrade_skill(character: Dictionary, skill_id: int) -> bool:
	if not character.skills.has(skill_id):
		return false
	var level := skill_level(character, skill_id)
	if level >= 10:
		return false
	var cost := maxi(1, level)
	if int(character.get("jp", 0)) < cost:
		return false
	character.jp = int(character.jp) - cost
	if not character.skill_levels is Dictionary:
		character.skill_levels = {}
	character.skill_levels[skill_id] = level + 1
	return true

## 连击段数：装备附加技能 + type2 被动技能 + 被动槽（原版 WarPC[32] atk_count）。
func combo_extra(character: Dictionary) -> int:
	var extra := int(character.get("passive_atk_count", 0))
	return clampi(extra, 0, 6)

func skill_mp_cost(character: Dictionary, skill_id: int) -> int:
	var record := _catalog.skill(skill_id)
	var base := int(record.get("mp_cost", 0))
	if base <= 0:
		return 0
	var reduce := clampi(int(character.get("mp_reduce", 0)), 0, 100)
	return maxi(1, base * (100 - reduce) / 100)
