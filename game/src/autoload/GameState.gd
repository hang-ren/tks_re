extends Node
## Runtime state shared by map scripts: flags, variables, switches, inventory.

var flags: Dictionary = {}
var variables: Dictionary = {}
var switches: Dictionary = {}
var notes: Dictionary = {}
## 原版 word_75607E / Block A 0x566：最近获得的物品 TKT ID（金钱则为数量）。
## 文本模板 9/10 用 VARTXT/VARNUM 255 引用它，所以获得提示天然携带具体物品名。
var last_acquired: int = 0
var items: Dictionary = {}
var money: int = 0
var party: Array[int] = []
var characters: Dictionary = {}
var player_name: String = "天翔"
var current_scene: int = 2
## 原版 dword_755B5C：当前受控的 TKMat 实体（sub_40C7CC SetPlayer 写入，41103C 读档据此定位）。
## 绝大多数流程都是 #0（十份原始 sav 全是 0），但化妆后大地图会 SetPlayer(448)、
## 三王回归会 SetPlayer(1758)，之后再由脚本 SetPlayer(0) 切回。
var controlled_entity: int = 0
var player_pos := Vector2i(367, 415)
var player_dir: int = 5
var play_seconds := 0.0
var entity_overrides: Dictionary = {}
var counters: Dictionary = {}
var scene_music: Dictionary = {}
var results: Dictionary = {}
var player_act := true
var intro_stage := 0

## 原版全局计数器编号（CheckTeam case 10/11/12/13/14/15 与存档 Block B 字段对位）。
const COUNTER_QUEST := 10
const COUNTER_SPECIAL := 11
const COUNTER_WINS := 12
const COUNTER_LOSSES := 13
const COUNTER_KILLS := 15
## 灵魂 / 兽元（Block B 0x1684/0x1686，技能 cost_res3/cost_res2 扣除）。
const COUNTER_SOULS := 16
const COUNTER_BEASTS := 17
## 重制版解除原版 30000 上限（Block B +0x02 为 u16），上限改为 100 万。
const MONEY_CAP := 1000000

func reset_new_game() -> void:
	flags.clear()
	variables.clear()
	switches.clear()
	notes.clear()
	items.clear()
	characters.clear()
	entity_overrides.clear()
	counters.clear()
	scene_music.clear()
	results.clear()
	player_act = true
	intro_stage = 0
	money = 0
	party = []
	current_scene = 2
	controlled_entity = 0
	player_pos = Vector2i(367, 415)
	player_dir = 5
	play_seconds = 0.0
	add_character(0)
	items[8037] = 3
	items[8038] = 2
	# 原版开局（DEFINE 2818048「招唤法术」）主角尚未被召唤出来：
	# 该脚本在召唤特效播完后才执行 SetVisible(0,1)（脚本第 31 行）。
	# 实测原版 TKMat.Dat 的 #0 flags=3（可见+启用），所以「初始隐藏」是运行时状态，
	# 由开局脚本显式打开，不能写死在数据里，也不能让重制版默认显示。
	entity_override(0)["visible"] = false
	entity_override(0)["enabled"] = false
	# 仅供调试/录屏：SANGUO_SHOW_HERO=1 时让主角直接可见，绕过「召唤后才现身」。
	# 默认不设置，因此不影响正常流程与原版行为。
	if OS.get_environment("SANGUO_SHOW_HERO") == "1":
		entity_override(0)["visible"] = true
		entity_override(0)["enabled"] = true

func make_character(character_id: int) -> Dictionary:
	var record := GameData.warpc(character_id)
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
		"base_atk": _base_stat(record, "atk"),
		"base_def": _base_stat(record, "def"),
		"base_hit": _base_stat(record, "hit"),
		"base_eva": _base_stat(record, "eva"),
		"base_spd": _base_stat(record, "spd"),
		"base_luk": _base_stat(record, "luk"),
		"base_mov": maxi(1, int(record.get("mov_base", 0)) if int(record.get("mov_base", 0)) > 0 else int(record.get("mov_cur", 2))),
		"base_wis": _base_stat(record, "wis"),
		"wisdom": int(record.get("wisdom", 50)),
		"benevolence": int(record.get("benevolence", 50)),
		"courage": int(record.get("courage", 50)),
		"medicine": int(record.get("medicine", 25)),
		"atk": _base_stat(record, "atk"),
		"def": _base_stat(record, "def"),
		"hit": _base_stat(record, "hit"),
		"eva": _base_stat(record, "eva"),
		"spd": _base_stat(record, "spd"),
		"luk": _base_stat(record, "luk"),
		"mov": maxi(1, int(record.get("mov_base", 0)) if int(record.get("mov_base", 0)) > 0 else int(record.get("mov_cur", 2))),
		"wis": _base_stat(record, "wis"),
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
			add_character_skill(character, int(slot))
	for slot in [record.get("passive1", -1), record.get("passive2", -1)]:
		if int(slot) >= 0:
			character.passives.append(int(slot))
	_load_base_skills(character, record)
	# WarPC[82..85] 装备技能槽与 [86..87] 被动槽以存档/记录为准，槽内技能也计入已学集合。
	for i in 4:
		var slot_skill := int(character.skill_slots[i]) if i < character.skill_slots.size() else -1
		if slot_skill > 0 and not GameData.skill(slot_skill).is_empty():
			add_character_skill(character, slot_skill)
	for i in 2:
		var passive := int(character.skill_slots[4 + i]) if 4 + i < character.skill_slots.size() else -1
		if passive > 0:
			while character.passives.size() <= i:
				character.passives.append(-1)
			character.passives[i] = passive
	_apply_equipment_stats(character)
	character.hp = int(character.max_hp)
	character.mp = int(character.max_mp)
	return character

## WarPC 的 *_base 才是成长基数（*_cur = base + 装备/被动），空记录回落到 *_cur。
func _base_stat(record: Dictionary, short_name: String) -> int:
	var base := int(record.get("%s_base" % short_name, 0))
	if base > 0:
		return base
	return int(record.get("%s_cur" % short_name, 0))

func _load_base_skills(character: Dictionary, record: Dictionary) -> void:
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

func learn_skill_cost(character_id: int, skill_id: int) -> int:
	var record := GameData.skill(skill_id)
	if record.is_empty():
		return 0
	var wis := int(character(character_id).get("wis", 0))
	return maxi(1, int(record.get("jp_cost", 0)) * (250 - wis) / 200)

func learn_skill(character_id: int, skill_id: int) -> bool:
	var character := self.character(character_id)
	var state := int(character.skill_states.get(skill_id, 0))
	if state < 10 or state >= 20 or character.skills.has(skill_id):
		return false
	if not GameData.skill_tree_ready(character, skill_id):
		return false
	var cost := learn_skill_cost(character_id, skill_id)
	if int(character.get("jp", 0)) < cost:
		return false
	character.jp = int(character.jp) - cost
	# 原版 sub_41E248：先写 20；遍历 8 组 (ref, weight)——ref 处于 1..9 时累加 weight，
	# 使下游技能进度达到 10（可学）；weight == 20 表示本技能归入该 ref 的技能组，本技能改记 30。
	var group_member := false
	for entry in GameData.skill_tree_refs(skill_id):
		var ref_id := int(entry["ref"])
		var weight := int(entry["weight"])
		if weight == 20:
			group_member = true
		var ref_state := int(character.skill_states.get(ref_id, 0))
		if ref_state >= 1 and ref_state < 10 and weight > 0:
			character.skill_states[ref_id] = mini(255, ref_state + weight)
	character.skill_states[skill_id] = 30 if group_member else 20
	add_character_skill(character, skill_id)
	_apply_equipment_stats(character)
	return true

## 原版 sub_41E40C（物品 use_learn1/2）：只把 1..19 的等待技能提升到 10（可学），不从零传授。
func item_unlock_skill(character: Dictionary, skill_id: int) -> bool:
	if skill_id <= 0 or GameData.skill(skill_id).is_empty():
		return false
	var state := int(character.skill_states.get(skill_id, 0))
	if state < 1 or state >= 20:
		return false
	character.skill_states[skill_id] = 10
	return true

## 原版 sub_42234C（装备 equip_learn）：40 → 20/30 恢复；1..19 → 10。
func equip_learn_skill(character: Dictionary, skill_id: int) -> bool:
	if skill_id <= 0 or GameData.skill(skill_id).is_empty():
		return false
	var state := int(character.skill_states.get(skill_id, 0))
	if state == 40:
		# 原版 42234C：sub_count == -1 → 30（组员）；sub_count == 0 → 20（组头）；其余保持不变。
		var sub_count := int(GameData.skill(skill_id).get("sub_count", 0))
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

## [84..87] 属于装备技能槽（type1/type2/type3），菜单里可自由装卸。
func user_skill_slot(slot: int) -> bool:
	return clampi(slot, 0, 5) >= 2

func assign_skill_slot(character_id: int, slot: int, skill_id: int) -> bool:
	var character := self.character(character_id)
	if not character.skills.has(skill_id):
		return false
	if GameData.skill(skill_id).is_empty():
		return false
	if int(GameData.skill(skill_id).get("type", 0)) != skill_slot_type(slot):
		return false
	var slots: Array = character.skill_slots
	slots[clampi(slot, 0, 5)] = skill_id
	character.skill_slots = slots
	_sync_passives(character)
	_apply_equipment_stats(character)
	return true

func clear_skill_slot(character_id: int, slot: int) -> void:
	var character := self.character(character_id)
	var slots: Array = character.skill_slots
	slots[clampi(slot, 0, 5)] = -1
	character.skill_slots = slots
	_sync_passives(character)
	_apply_equipment_stats(character)

## WarPC[86..87] 同时是“被动槽”与技能槽 4/5，两者必须保持一致。
func _sync_passives(character: Dictionary) -> void:
	var slots: Array = character.get("skill_slots", [])
	var passives: Array = [-1, -1]
	for i in 2:
		var slot_id := int(slots[4 + i]) if 4 + i < slots.size() else -1
		passives[i] = slot_id if slot_id > 0 else -1
	character.passives = passives

func add_character(character_id: int) -> bool:
	if not characters.has(character_id):
		characters[character_id] = make_character(character_id)
	if party.has(character_id):
		return false
	party.append(character_id)
	return true

func remove_character(character_id: int) -> void:
	if character_id == 0:
		return
	party.erase(character_id)

func add_team_member(character_id: int) -> bool:
	if character_id <= 0 or party.has(character_id):
		return false
	if party.size() >= 6:
		return false
	add_character(character_id)
	return true

func remove_team_member(character_id: int) -> void:
	if character_id == 0:
		for i in range(party.size() - 1, 0, -1):
			party.remove_at(i)
		return
	remove_character(character_id)

func character(character_id: int) -> Dictionary:
	if not characters.has(character_id):
		characters[character_id] = make_character(character_id)
	return characters[character_id]

func _apply_equipment_stats(character: Dictionary) -> void:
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
		var record := GameData.item(int(item_id))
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
		if slot_id > 0 and int(GameData.skill(slot_id).get("type", 0)) == 1:
			passive_ids.append(slot_id)
	for slot_skill in character.get("passives", []):
		if int(slot_skill) >= 0:
			passive_ids.append(int(slot_skill))
	for skill_id in character.get("skills", []):
		var record := GameData.skill(int(skill_id))
		# 原版 42234C/422BBC：type2（反应）常驻；type1 只在装备槽 [82..85] 生效，不随已学自动叠加。
		if int(record.get("type", 0)) == 2:
			passive_ids.append(int(skill_id))

	var applied: Dictionary = {}
	for skill_id in passive_ids:
		if applied.has(skill_id):
			continue
		applied[skill_id] = true
		var bonus := GameData.skill_passive_bonus(skill_id)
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
	var float_eva := GameData.character_passive_value(character, "float_move", "eva_pct", 0)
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

func skill_level(character_id: int, skill_id: int) -> int:
	var character := self.character(character_id)
	var levels: Dictionary = character.get("skill_levels", {})
	return int(levels.get(skill_id, 1))

func upgrade_skill_cost(character_id: int, skill_id: int) -> int:
	return maxi(1, skill_level(character_id, skill_id))

func upgrade_skill(character_id: int, skill_id: int) -> bool:
	var character := self.character(character_id)
	if not character.skills.has(skill_id):
		return false
	var level := skill_level(character_id, skill_id)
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
func combo_extra(character_id: int) -> int:
	var character := self.character(character_id)
	var extra := int(character.get("passive_atk_count", 0))
	return clampi(extra, 0, 6)

func skill_mp_cost(character_id: int, skill_id: int) -> int:
	var record := GameData.skill(skill_id)
	var base := int(record.get("mp_cost", 0))
	if base <= 0:
		return 0
	var character := self.character(character_id)
	var reduce := clampi(int(character.get("mp_reduce", 0)), 0, 100)
	return maxi(1, base * (100 - reduce) / 100)

## 原版 sub_41928C：WarPC 使用/装备权限位与 TKItem.equip_type 按位与。
## 页面 0 药品（WarPC[77] 全 0，原版不限制）、1 道具（bit0 战斗 / bit1 非战斗 / bit2 主角限定）、
## 2 武器类型位、3 衣袍/铠甲位、4/5 通用。
func can_use_item(character_id: int, item_id: int, in_battle: bool = false) -> bool:
	var record := GameData.item(item_id)
	if record.is_empty():
		return false
	var required := int(record.get("equip_type", 0))
	if required == 0:
		return true
	match int(record.get("tab_code", 0)):
		1:
			# 原版道具位：bit0 战斗、bit1 非战斗、bit2 主角限定；三项都在同一掩码里，
			# 所以 3 表示“战斗与非战斗都可用”。
			var allowed := int(GameData.warpc(character_id).get("use_right_item", 0))
			if required & 4 and character_id != 0:
				return false
			var situation := 1 if in_battle else 2
			if (required & situation) == 0:
				return false
			# WarPC[78] 的场合位为空时按“不限”处理（原始记录大量为 0）。
			if allowed == 0:
				return true
			return (allowed & situation) != 0
		2:
			return (int(GameData.warpc(character_id).get("use_right_weapon", 0)) & required) != 0
		3:
			return (int(GameData.warpc(character_id).get("use_right_armor", 0)) & required) != 0
	return true

func equip_item(character_id: int, item_id: int, slot: int = -1) -> bool:
	if item_count(item_id) <= 0:
		return false
	if not can_use_item(character_id, item_id):
		return false
	var character := self.character(character_id)
	if slot < 0:
		slot = GameData.item_equip_slot(item_id)
		if slot == 2 and int(character.equipment[2]) > 0 and int(character.equipment[3]) <= 0:
			slot = 3
	if slot < 0 or slot > 3:
		return false
	var previous := int(character.equipment[slot])
	if previous > 0:
		var prev_learn := int(GameData.item(previous).get("equip_learn", 0))
		if prev_learn > 0:
			unequip_learn_skill(character, prev_learn)
		add_item(previous, 1)
	add_item(item_id, -1)
	character.equipment[slot] = item_id
	var learned := int(GameData.item(item_id).get("equip_learn", 0))
	if learned > 0:
		equip_learn_skill(character, learned)
	_apply_equipment_stats(character)
	return true

func unequip_item(character_id: int, slot: int) -> bool:
	var character := self.character(character_id)
	if slot < 0 or slot > 3:
		return false
	var item_id := int(character.equipment[slot])
	if item_id <= 0:
		return false
	var learn := int(GameData.item(item_id).get("equip_learn", 0))
	if learn > 0:
		unequip_learn_skill(character, learn)
	character.equipment[slot] = -1
	add_item(item_id, 1)
	_apply_equipment_stats(character)
	return true

func use_item_on(character_id: int, item_id: int) -> bool:
	if item_count(item_id) <= 0:
		return false
	if GameData.item_is_equipment(item_id):
		return false
	var record := GameData.item(item_id)
	if record.is_empty() or not _item_has_use_effect(record):
		return false
	if not can_use_item(character_id, item_id):
		return false
	var character := self.character(character_id)
	# 原版 item_editor 字段语义：≤1000 为固定值，>1000 为“超出 1000 的部分”百分比。
	var hp_inc := _item_amount(int(record.get("hp_inc", 0)), int(character.base_hp))
	var mp_inc := _item_amount(int(record.get("mp_inc", 0)), int(character.base_mp))
	var hp_heal := _item_amount(int(record.get("hp_heal", 0)), int(character.max_hp))
	var mp_heal := _item_amount(int(record.get("mp_heal", 0)), int(character.max_mp))
	if hp_inc > 0:
		character.base_hp = mini(9999, int(character.base_hp) + hp_inc)
	if mp_inc > 0:
		character.base_mp = mini(9999, int(character.base_mp) + mp_inc)
	if hp_inc > 0 or mp_inc > 0:
		_apply_equipment_stats(character)
	if hp_heal > 0:
		character.hp = mini(int(character.max_hp), int(character.hp) + hp_heal)
	elif hp_heal < 0:
		character.hp = maxi(0, int(character.hp) + hp_heal)
	if mp_heal > 0:
		character.mp = mini(int(character.max_mp), int(character.mp) + mp_heal)
	elif mp_heal < 0:
		character.mp = maxi(0, int(character.mp) + mp_heal)

	var stat_fields := {
		"atk": "base_atk", "def_": "base_def", "hit": "base_hit",
		"dodge": "base_eva", "spd": "base_spd", "luk": "base_luk",
		"spi": "base_wis", "vit": "base_mov",
	}
	var stats_changed := false
	for key in stat_fields:
		var gain := int(record.get(key, 0))
		if gain == 0:
			continue
		var target: String = stat_fields[key]
		character[target] = int(character[target]) + gain
		stats_changed = true
	character.base_spd = mini(100, int(character.base_spd))
	character.base_mov = clampi(int(character.base_mov), 1, 10)
	if stats_changed:
		_apply_equipment_stats(character)

	var cure_mask := (int(record.get("cure_mask1", 0)) & 0xFFFF) | ((int(record.get("cure_mask2", 0)) & 0xFFFF) << 16)
	if cure_mask != 0:
		character.status = int(character.get("status", 0)) & ~cure_mask
	var cause_mask := (int(record.get("cause_mask1", 0)) & 0xFFFF) | ((int(record.get("cause_mask2", 0)) & 0xFFFF) << 16)
	if cause_mask != 0:
		character.status = int(character.get("status", 0)) | cause_mask
	var medicine := int(record.get("medicine", 0))
	if medicine > 0:
		character.medicine = mini(100, int(character.get("medicine", 0)) + medicine)
	var jp_gain := int(record.get("jp_bonus", 0))
	if jp_gain > 0:
		character.jp = int(character.get("jp", 0)) + jp_gain
	for key in ["use_learn1", "use_learn2"]:
		var learn := int(record.get(key, 0))
		if learn > 0:
			item_unlock_skill(character, learn)
	add_item(item_id, -1)
	return true

func item_usable(item_id: int) -> bool:
	if GameData.item_is_equipment(item_id):
		return false
	var record := GameData.item(item_id)
	return not record.is_empty() and _item_has_use_effect(record)

func _item_has_use_effect(record: Dictionary) -> bool:
	for key in ["hp_inc", "hp_heal", "mp_inc", "mp_heal", "atk", "def_", "hit", "dodge",
			"spd", "luk", "spi", "vit", "jp_bonus", "medicine", "use_learn1", "use_learn2",
			"cure_mask1", "cure_mask2"]:
		if int(record.get(key, 0)) != 0:
			return true
	return false

func _item_amount(value: int, maximum: int) -> int:
	if value == 0:
		return 0
	if value > 1000:
		return maximum * (value - 1000) / 100
	if value < -1000:
		return -maximum * (-value - 1000) / 100
	return value

## 原版 sub_43066C：exp_to_next = 8×Lv²+92；六维 stat = stat + stat/divisor + 1；
## 速度 +1；上限 60 级、HP/MP 9999。
func gain_exp(character_id: int, amount: int) -> int:
	var character := self.character(character_id)
	character.exp = int(character.exp) + amount
	var levels := 0
	while int(character.level) < 60:
		var exp_next := 8 * int(character.level) * int(character.level) + 92
		if int(character.exp) < exp_next:
			break
		character.exp = int(character.exp) - exp_next
		_level_up(character)
		levels += 1
	if int(character.level) >= 60:
		character.exp = 0
	character.exp_next = 8 * int(character.level) * int(character.level) + 92
	if levels > 0:
		_apply_equipment_stats(character)
		character.hp = int(character.max_hp)
		character.mp = int(character.max_mp)
	return levels

func _level_up(character: Dictionary) -> void:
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

func party_members() -> Array:
	var result: Array = []
	for character_id in party:
		result.append(character(int(character_id)))
	return result

func save_game(slot: int) -> bool:
	var data := {
		"version": 1,
		"flags": flags,
		"variables": variables,
		"switches": switches,
		"notes": notes,
		"items": items,
		"money": money,
		"party": party,
		"characters": characters,
		"player_name": player_name,
		"current_scene": current_scene,
		"controlled_entity": controlled_entity,
		"player_pos": [player_pos.x, player_pos.y],
		"player_dir": player_dir,
		"play_seconds": play_seconds,
		"entity_overrides": entity_overrides,
		"counters": counters,
		"scene_music": scene_music,
		"results": results,
		"player_act": player_act,
		"intro_stage": intro_stage,
	}
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_save_dir()))
	if err != OK and err != ERR_ALREADY_EXISTS:
		print("[save] mkdir failed err=", err, " dir=", _save_dir())
		return false
	var file := FileAccess.open(save_path(slot), FileAccess.WRITE)
	if file == null:
		print("[save] open failed slot=", slot, " err=", FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	save_native(slot)
	return true

## 原版 sav.N（LZSS + BlockA/B/WarPC）：与 JSON 同时写，便于与原版存档互通。
func save_native(slot: int) -> bool:
	var base := native_save_path(slot)
	var existing := TKSSaveCodec.load_sav(base)
	var block_a := PackedByteArray()
	var block_b := PackedByteArray()
	var warpc := PackedByteArray()
	var tkmats := PackedByteArray()
	if not existing.is_empty():
		block_a = existing["block_a"]
		block_b = existing["block_b"]
		warpc = existing["warpc"]
		tkmats = existing["tkmats"]
	else:
		block_a.resize(TKSSaveCodec.SEG1_SIZE)
		block_b.resize(TKSSaveCodec.SEG2_SIZE)
		warpc.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
		# Block A 的 BGM 表来自原始数据，原版读档据此恢复场景音乐
		for i in mini(GameData.scene_bgm_table.size(), 250):
			TKSSaveCodec.write_u16(block_a, TKSSaveCodec.A_BGM_TABLE + i * 2, int(GameData.scene_bgm_table[i]))
	var state := {
		"flags": flags, "variables": variables, "switches": switches,
		"notes": notes, "items": items, "money": money, "party": party,
		"characters": characters, "current_scene": current_scene,
		"current_char": controlled_entity, "counters": counters,
	}
	var built := TKSSaveCodec.from_state(state, block_a, block_b, warpc)
	# 造型只活在 TKMat 帧（原版 SetChaPic 直接改实体表）。不写回的话，
	# 原版存档里的造型会停在换装前的值，读档后就退回现代装束。
	tkmats = _apply_cha_pics_to_tkmats(tkmats)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_save_dir()))
	return TKSSaveCodec.save_sav(base, built["block_a"], built["block_b"], built["warpc"], tkmats)

## TKMat 每条 384B（96 × int32），Frame1 第 i 条记录就是实体 #i。
const TKMAT_RECORD_SIZE := 384
const TKMAT_D51_OFFSET := 204
## 记录内字段偏移（字段号 × 4）。
const TKMAT_D13_OFFSET := 52
const TKMAT_D14_OFFSET := 56
const TKMAT_D16_OFFSET := 64
const TKMAT_D17_OFFSET := 68
const TKMAT_D52_OFFSET := 208
const TKMAT_D53_OFFSET := 212

## 原版 sub_40D0CC(entity, block) 改造型时写的是一整组派生字段，不只是 d51：
##   d51 = block
##   d52 = 该块在 Cha.JVG 的全局首帧                       （45410C）
##   d16 = 该块帧数 / d53(方向组数)                          （4540E8、40/d4）
##   d17 = min(d17, d16-1)
##   d14 = d52 + (d13-1)*d16（d53==8）/(d13-1)>>1 * d16（d53==4）+ d17
## 真实 sav.1 的 #0 记录是 dir=2 per_dir=9 base=3 cur=0 frame=12，与公式一致；
## 只写 d51 会让原版读档后帧号仍落在旧块的帧上。
func _apply_cha_pics_to_tkmats(tkmats: PackedByteArray) -> PackedByteArray:
	var out := tkmats
	if out.size() < TKSSaveCodec.TKMAT_SIZE:
		out.resize(TKSSaveCodec.TKMAT_SIZE)
	for key in entity_overrides.keys():
		var entity_id := int(key)
		if entity_id < 0 or entity_id * TKMAT_RECORD_SIZE >= out.size():
			continue
		var override: Dictionary = entity_overrides[key]
		if not override.has("cha_pic"):
			continue
		# sub_40D0CC 开头要求记录类型 == 0xC8(200)，其它类型的 d51 是方向掩码/帧偏移。
		if int(GameData.entity(entity_id).get("type", 0)) != 200:
			continue
		_write_cha_record(out, entity_id * TKMAT_RECORD_SIZE, int(override["cha_pic"]))
	return out

func _write_cha_record(out: PackedByteArray, record_offset: int, block: int) -> void:
	var groups := out.decode_s32(record_offset + TKMAT_D53_OFFSET)
	var dir := out.decode_s32(record_offset + TKMAT_D13_OFFSET)
	var cur := out.decode_s32(record_offset + TKMAT_D17_OFFSET)
	var frames := GameData.cha_frames(block)
	# 新存档的 TKMat 是空块（d53/d13 都是 0）；原版读到 0 会走非法分支，
	# 这里按 Cha 表补成合法的 8 向。
	var groups_sane := groups if groups in [1, 4, 8] else 8
	var dir_sane := dir if dir >= 1 and dir <= 8 else 1
	var per_dir := int(frames.size() / groups_sane) if not frames.is_empty() else 0
	if per_dir <= 0:
		return
	var base := GameData.cha_block_base(block)
	cur = clampi(cur, 0, per_dir - 1)
	var group_index := 0
	if groups_sane == 8:
		group_index = dir_sane - 1
	elif groups_sane == 4:
		group_index = (dir_sane - 1) >> 1
	out.encode_s32(record_offset + TKMAT_D51_OFFSET, block)
	out.encode_s32(record_offset + TKMAT_D52_OFFSET, base)
	out.encode_s32(record_offset + TKMAT_D16_OFFSET, per_dir)
	out.encode_s32(record_offset + TKMAT_D17_OFFSET, cur)
	out.encode_s32(record_offset + TKMAT_D14_OFFSET, base + group_index * per_dir + cur)
	if groups_sane != groups:
		out.encode_s32(record_offset + TKMAT_D53_OFFSET, groups_sane)
	if dir_sane != dir:
		out.encode_s32(record_offset + TKMAT_D13_OFFSET, dir_sane)

## 实体在静态 TKMat 数据里的 d51；读档时与存档值比对，
## 只有变过造型的实体才写 override（99% 的实体保持原值，不必逐条污染）。
func _static_cha_block(entity_id: int) -> int:
	var record: Dictionary = GameData.entity(entity_id)
	if record.is_empty():
		return -1
	var raw: Array = record.get("raw", [])
	return int(raw[51]) if raw.size() > 51 else -1

func native_save_path(slot: int) -> String:
	return "%s/sav.%d" % [_save_dir(), slot]

## 从原版 sav.N 导入到当前运行时状态（不含只存于 JSON 的扩展字段）。
func load_native(slot: int) -> bool:
	var segments := TKSSaveCodec.load_sav(native_save_path(slot))
	if segments.is_empty():
		return false
	var state := TKSSaveCodec.to_state(segments)
	flags = _int_keys(state["flags"])
	variables = _int_keys(state["variables"])
	switches = _int_keys(state["switches"])
	notes = _int_keys(state["notes"])
	items = _int_keys(state["items"])
	money = int(state["money"])
	party.clear()
	for character_id in state["party"]:
		party.append(int(character_id))
	characters = _int_outer_keys(state["characters"])
	for character_id in characters:
		_normalize_character(characters[character_id])
		_sync_passives(characters[character_id])
		_apply_equipment_stats(characters[character_id])
	current_scene = int(state["current_scene"])
	controlled_entity = int(state.get("current_char", 0))
	counters = _int_keys(state["counters"])
	# 原版造型来自 TKMat 实体表的 d51；重制版不维护 TKMat 运行时态，
	# 这里把每条记录的 d51 折成 entity_overrides[i].cha_pic，切场景/重建实体时恢复。
	# 先清掉残留的 cha_pic：读入换装前的存档时不能被上一次的覆盖留住。
	for key in entity_overrides.keys():
		(entity_overrides[key] as Dictionary).erase("cha_pic")
	var mats: PackedByteArray = segments.get("tkmats", PackedByteArray())
	var record_count := int(mats.size() / TKMAT_RECORD_SIZE)
	for i in record_count:
		if int(GameData.entity(i).get("type", 0)) != 200:
			continue
		var cha := mats.decode_s32(i * TKMAT_RECORD_SIZE + TKMAT_D51_OFFSET)
		if cha <= 0:
			continue
		var static_cha := _static_cha_block(i)
		if static_cha < 0 or static_cha == cha:
			continue
		set_entity_state(i, "cha_pic", cha)
	if party.is_empty():
		add_character(0)
	return true

func load_game(slot: int) -> bool:
	if not FileAccess.file_exists(save_path(slot)):
		return load_native(slot)
	var file := FileAccess.open(save_path(slot), FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return false
	flags = _int_keys(parsed.get("flags", {}))
	variables = _int_keys(parsed.get("variables", {}))
	switches = _int_keys(parsed.get("switches", {}))
	notes = _int_keys(parsed.get("notes", {}))
	items = _int_keys(parsed.get("items", {}))
	money = int(parsed.get("money", 0))
	party.clear()
	for character_id in parsed.get("party", []):
		party.append(int(character_id))
	characters = _int_outer_keys(parsed.get("characters", {}))
	for character_id in characters:
		_normalize_character(characters[character_id])
		_sync_passives(characters[character_id])
		_apply_equipment_stats(characters[character_id])
	player_name = String(parsed.get("player_name", "天翔"))
	current_scene = int(parsed.get("current_scene", 2))
	controlled_entity = int(parsed.get("controlled_entity", 0))
	var pos: Array = parsed.get("player_pos", [367, 415])
	player_pos = Vector2i(int(pos[0]), int(pos[1]))
	player_dir = int(parsed.get("player_dir", 5))
	play_seconds = float(parsed.get("play_seconds", 0.0))
	entity_overrides = _int_outer_keys(parsed.get("entity_overrides", {}))
	counters = _int_keys(parsed.get("counters", {}))
	scene_music = _int_keys(parsed.get("scene_music", {}))
	results = _int_keys(parsed.get("results", {}))
	player_act = bool(parsed.get("player_act", true))
	intro_stage = int(parsed.get("intro_stage", 2))
	if party.is_empty():
		add_character(0)
	return true

func _normalize_character(character) -> void:
	if not character is Dictionary:
		return
	for key in ["equipment", "skills", "passives"]:
		if not character.has(key):
			character[key] = [] if key != "equipment" else [-1, -1, -1, -1]
	if not character.has("skill_levels") or not character["skill_levels"] is Dictionary:
		character["skill_levels"] = {}
	if not character.has("skill_states") or not character["skill_states"] is Dictionary:
		character["skill_states"] = {}
	else:
		character["skill_states"] = _int_keys(character["skill_states"])
	if not character.has("skill_slots") or not character["skill_slots"] is Array:
		character["skill_slots"] = [-1, -1, -1, -1, -1, -1]
	for key in ["level", "exp", "exp_next", "base_hp", "base_mp", "max_hp", "hp", "max_mp", "mp", "base_atk", "base_def", "base_hit", "base_eva", "base_spd", "base_luk", "base_mov", "base_wis", "wisdom", "benevolence", "courage", "medicine", "atk", "def", "hit", "eva", "spd", "luk", "mov", "wis", "growth_early", "growth_mid", "growth_late", "passive_atk_count", "mp_reduce", "special_flags", "immunity", "magic_def", "exp_bonus", "jp_bonus", "jp"]:
		if character.has(key):
			character[key] = int(character[key])
	if not character.has("growth_early"):
		var record := GameData.warpc(int(character.get("id", 0)))
		character["growth_early"] = maxi(1, int(record.get("growth_early", 27)))
		character["growth_mid"] = maxi(1, int(record.get("growth_mid", 24)))
		character["growth_late"] = maxi(1, int(record.get("growth_late", 21)))
	# 原版 43066C：升级所需经验恒为 8×Lv²+92，旧档里的 100 只是占位值。
	character["exp_next"] = 8 * int(character.get("level", 1)) * int(character.get("level", 1)) + 92
	# 旧存档没有独立的基础值：按 WarPC 基础字段 + 已升级次数回推，避免把装备加成当成长基数。
	if not character.has("base_hp"):
		var record := GameData.warpc(int(character.get("id", 0)))
		var base := maxi(1, int(record.get("hp_base", 0)) if int(record.get("hp_base", 0)) > 0 else int(record.get("hp_max", 1)))
		var levels := maxi(0, int(character.get("level", 1)) - maxi(1, int(record.get("level", 1))))
		for i in levels:
			var divisor: int = int(character.get("growth_early", 27))
			if i >= 41:
				divisor = int(character.get("growth_late", 21))
			elif i >= 21:
				divisor = int(character.get("growth_mid", 24))
			base = mini(9999, base + base / maxi(1, divisor) + 1)
		character["base_hp"] = base
	if not character.has("base_mp"):
		var record_mp := GameData.warpc(int(character.get("id", 0)))
		var base := maxi(0, int(record_mp.get("mp_base", 0)) if int(record_mp.get("mp_base", 0)) > 0 else int(record_mp.get("mp_max", 0)))
		var levels := maxi(0, int(character.get("level", 1)) - maxi(1, int(record_mp.get("level", 1))))
		for i in levels:
			var divisor: int = int(character.get("growth_early", 27))
			if i >= 41:
				divisor = int(character.get("growth_late", 21))
			elif i >= 21:
				divisor = int(character.get("growth_mid", 24))
			base = mini(9999, base + base / maxi(1, divisor) + 1)
		character["base_mp"] = base

func _int_keys(source) -> Dictionary:
	var result: Dictionary = {}
	if not source is Dictionary:
		return result
	for key in source:
		var int_key := int(key)
		var value = source[key]
		if value is Dictionary:
			result[int_key] = _int_keys(value)
		elif value is Array:
			result[int_key] = value
		elif value is String:
			result[int_key] = value
		else:
			result[int_key] = int(value)
	return result

func _int_outer_keys(source) -> Dictionary:
	var result: Dictionary = {}
	if not source is Dictionary:
		return result
	for key in source:
		var value = source[key]
		result[int(key)] = _coerce_values(value) if value is Dictionary else value
	return result

func _coerce_values(source: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key in source:
		var value = source[key]
		if value is Dictionary:
			result[key] = _coerce_values(value)
		elif value is Array:
			result[key] = value
		elif value is String:
			result[key] = value
		elif value is bool:
			result[key] = value
		else:
			result[key] = int(value)
	return result

## 存档根目录。默认 `user://saves`（原版 9 槽行为不变）。
## 验收/CI 用 `SANGUO_SAVE_ROOT=/abs/path` 把存档落到指定目录（例如工程内的临时目录），
## 读写仍走同一个 save_game/load_game，不改变任何存档格式或槽位语义。
var save_root := "user://saves"

func _init() -> void:
	var override := OS.get_environment("SANGUO_SAVE_ROOT")
	if not override.is_empty():
		save_root = override.trim_suffix("/")
		DirAccess.make_dir_recursive_absolute(save_root)

func _save_dir() -> String:
	return save_root

func save_path(slot: int) -> String:
	return "%s/slot_%d.json" % [_save_dir(), slot]

func has_save(slot: int) -> bool:
	return FileAccess.file_exists(save_path(slot)) or FileAccess.file_exists(native_save_path(slot))

func save_summary(slot: int) -> Dictionary:
	if not FileAccess.file_exists(save_path(slot)):
		return _native_summary(slot)
	var file := FileAccess.open(save_path(slot), FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return {}
	var scene_id := int(parsed.get("current_scene", 2))
	var party_ids: Array = parsed.get("party", [0])
	var names: Array = []
	var parsed_characters: Dictionary = parsed.get("characters", {})
	for character_id in party_ids.slice(0, 3):
		if int(character_id) == 0:
			names.append(String(parsed.get("player_name", "天翔")))
		else:
			var record := GameData.warpc(int(character_id))
			names.append(GameData.display_text(int(record.get("name_id", 9000))))
	var protagonist: Dictionary = parsed_characters.get("0", {})
	return {
		"time": float(parsed.get("play_seconds", 0.0)),
		"scene": GameData.scene_name(scene_id),
		"party": names,
		"level": int(protagonist.get("level", 1)),
	}

## 原版 sav.N 的槽位摘要（无 JSON 时使用）。索引文件 N.sav 的 28B 摘要此处按 BlockA/B 现算。
func _native_summary(slot: int) -> Dictionary:
	var segments := TKSSaveCodec.load_sav(native_save_path(slot))
	if segments.is_empty():
		return {}
	var block_a: PackedByteArray = segments["block_a"]
	var block_b: PackedByteArray = segments["block_b"]
	var warpc: PackedByteArray = segments["warpc"]
	var scene_id := TKSSaveCodec.read_u32(block_a, TKSSaveCodec.A_MAP_ID)
	var party_ids: Array = []
	for i in 6:
		var member := TKSSaveCodec.read_i16(block_b, TKSSaveCodec.B_TEAM + i * 2)
		if member >= 0:
			party_ids.append(member)
	var names: Array = []
	for character_id in party_ids.slice(0, 3):
		if int(character_id) == 0:
			names.append(player_name)
		else:
			var record := GameData.warpc(int(character_id))
			names.append(GameData.display_text(int(record.get("name_id", 9000))))
	var level := 1
	if not party_ids.is_empty():
		var first := int(party_ids[0])
		level = maxi(1, TKSSaveCodec.read_i16(warpc, first * TKSSaveCodec.WARPC_REC + 4))
	return {
		"time": float(FileAccess.get_modified_time(native_save_path(slot))),
		"scene": GameData.scene_name(scene_id),
		"party": names,
		"level": level,
	}

func get_flag(id: int) -> int:
	return int(flags.get(id, 0))

func set_flag(id: int, value: int) -> void:
	flags[id] = value

func add_flag(id: int, delta: int) -> void:
	flags[id] = get_flag(id) + delta

func get_var(slot: int) -> int:
	return int(variables.get(slot, 0))

func set_var(slot: int, value: int) -> void:
	variables[slot] = value

func get_switch(slot: int) -> int:
	return int(switches.get(slot, 0))

func set_switch(slot: int, value: int) -> void:
	switches[slot] = value

func add_money(delta: int) -> void:
	money = clampi(money + delta, 0, MONEY_CAP)

## 全队技点（重制版新增的脚本指令 AddTeamJP 使用）。
func grant_team_jp(delta: int) -> void:
	for character_id in party:
		var member := character(int(character_id))
		member.jp = mini(30000, int(member.get("jp", 0)) + delta)

func add_item(item_id: int, count: int) -> void:
	if item_id == 10000:
		# 原版 40CE96：word_75607E = 数量（金钱走模板 9 打印金额）
		last_acquired = count
		add_money(count)
		return
	if count > 0:
		# 原版 40D0A5：word_75607E = 物品名 TKT ID（模板 10 用 VARTXT 255 展开）
		last_acquired = int(GameData.item(item_id).get("name_id", 0))
	items[item_id] = clampi(int(items.get(item_id, 0)) + count, 0, 99)
	if int(items[item_id]) <= 0:
		items.erase(item_id)

## 原版 sub_40CE30 的 qty == -1 分支：从队伍成员身上卸下该装备并弃置，
## 而不是扣库存 —— 脚本用 GetItem(装备,-1) 表示「剧情没收装备」。
## 全库 82 个这样用的 ID 全是装备（equip_type >= 1），381 处调用。
func remove_equipped_from_party(item_id: int) -> void:
	# 原版 40CF69 遍历 WarPC[6] 的 6 个队伍槽；重制版队伍是动态表，
	# 因此遍历已建好的角色（含刚建好但尚未入队的那个）。
	for character_id in characters.keys():
		var member := character(int(character_id))
		var equipment: Array = member.get("equipment", [])
		var changed := false
		for slot in equipment.size():
			if int(equipment[slot]) != item_id:
				continue
			var learn := int(GameData.item(item_id).get("equip_learn", 0))
			if learn > 0:
				unequip_learn_skill(member, learn)
			equipment[slot] = -1
			changed = true
		if changed:
			# 字典里的数组是值拷贝，必须整段写回才会生效。
			member["equipment"] = equipment
			_apply_equipment_stats(member)

## 脚本 GetItem 的入口：区分「获得」与「没收装备」两种语义。
func grant_item(item_id: int, count: int) -> void:
	if count == -1 and item_id != 10000 and GameData.item_is_equipment(item_id):
		remove_equipped_from_party(item_id)
		return
	add_item(item_id, count)

func add_counter(id: int, delta: int) -> void:
	counters[id] = get_counter(id) + delta

func get_counter(id: int) -> int:
	return int(counters.get(id, 0))

## 原版 sub_40E11C（Attribute，opcode 48）：1..4 = WarPC[27..30]（智慧/仁德/勇气/医术），
## 5/6 = 当前 HP/MP（钳位到上限），10/11 = 全局计数器（任务完成度/特殊物品收集度），
## 12/13/15 及 14 为战后统计计数（与 CheckTeam 共用编号）。
func apply_attribute(target: int, stat: int, delta: int) -> void:
	match stat:
		10, 11, 12, 13, 14, 15:
			add_counter(stat, delta)
			return
		5, 6:
			var ids: Array = party.duplicate() if target < 0 else [target]
			for character_id in ids:
				var member := character(int(character_id))
				if stat == 5:
					member.hp = clampi(int(member.hp) + delta, 0, int(member.max_hp))
				else:
					member.mp = clampi(int(member.mp) + delta, 0, int(member.max_mp))
			return
	var ids2: Array = party.duplicate() if target < 0 else [target]
	for character_id in ids2:
		var member := character(int(character_id))
		match stat:
			1:
				member.wisdom = maxi(0, int(member.get("wisdom", 50)) + delta)
			2:
				member.benevolence = maxi(0, int(member.get("benevolence", 50)) + delta)
			3:
				member.courage = maxi(0, int(member.get("courage", 50)) + delta)
			4:
				member.medicine = maxi(0, int(member.get("medicine", 25)) + delta)

func character_attribute(character_id: int, stat: int) -> int:
	var member := character(character_id)
	match stat:
		1:
			return int(member.get("wisdom", 50))
		2:
			return int(member.get("benevolence", 50))
		3:
			return int(member.get("courage", 50))
		4:
			return int(member.get("medicine", 25))
	return 0

func check_team(type: int, value: int, compare: int) -> bool:
	var current := 0
	match type:
		1:
			# CheckTeam(1,id,cmp)：数据全部写作 cmp=0（74 处），语义就是“该角色是否在队伍中”。
			return party.has(value)
		2, 3, 4, 6:
			# 原版 sub_422A5C 的团队聚合：Σ队员 WarPC[27/28/29/30]，
			# 前三项钳 ≥0、医术封顶 100（CheckTeam(2,150,1) 这类门槛只有聚合值才可能达成）。
			var field: String = ["wisdom", "benevolence", "courage", "medicine"][[2, 3, 4, 6].find(type)]
			var total := 0
			for character_id in party:
				total += int(character(int(character_id)).get(field, 0))
			current = mini(100, total) if type == 6 else maxi(0, total)
		5:
			current = party.size()
		10:
			current = get_counter(COUNTER_QUEST)
		11:
			current = get_counter(COUNTER_SPECIAL)
		12:
			current = get_counter(COUNTER_WINS)
		13:
			current = get_counter(COUNTER_LOSSES)
		14:
			current = get_counter(COUNTER_WINS) + get_counter(COUNTER_LOSSES)
		15:
			current = get_counter(COUNTER_KILLS)
		_:
			return false
	return _compare(current, value, compare)

## 原版 sub_40E88C：a2 是 WarPC 字段偏移（0=等级），a3 为值，a4 为比较符。
func check_member(character_id: int, offset: int, value: int, compare: int) -> bool:
	var member := character(character_id)
	var current := int(member.get("level", 1))
	match offset:
		0:
			current = int(member.get("level", 1))
		1:
			current = int(member.get("exp", 0))
		2:
			current = int(member.get("hp", 0))
		3:
			current = int(member.get("max_hp", 0))
		4:
			current = int(member.get("mp", 0))
		5:
			current = int(member.get("max_mp", 0))
		_:
			current = int(member.get("level", 1))
	return _compare(current, value, compare)

func set_scene_music(scene_id: int, music_id: int) -> void:
	scene_music[scene_id] = music_id

func music_for_scene(scene_id: int) -> int:
	return int(scene_music.get(scene_id, -1))

func item_count(item_id: int) -> int:
	return int(items.get(item_id, 0))

func check_flag(flag_id: int, value: int, compare: int) -> bool:
	var current := get_flag(flag_id)
	return _compare(current, value, compare)

func compare(current: int, value: int, compare_mode: int) -> bool:
	return _compare(current, value, compare_mode)

func _compare(current: int, value: int, compare: int) -> bool:
	match compare:
		-2:
			return current < value
		-1:
			return current <= value
		0:
			return current == value
		1:
			return current >= value
		2:
			return current > value
		3:
			return current != value
		_:
			return current == value

func entity_override(id: int) -> Dictionary:
	if not entity_overrides.has(id):
		entity_overrides[id] = {}
	return entity_overrides[id]

func set_entity_state(id: int, key: String, value: Variant) -> void:
	# 原版 #0 是全局实体（TKMat scene=-1），其可见/启用状态同样由脚本
	# SetVisible(0,0/1)、Disable(0)、Enable(0) 改写，必须能跨场景持久化。
	entity_override(id)[key] = value

func get_entity_stage(id: int, chain: int, fallback: int) -> int:
	var key := "cur_" + str(["a", "b", "c"][clampi(chain, 0, 2)])
	var override: Dictionary = entity_overrides.get(id, {})
	return int(override.get(key, fallback))

func set_entity_stage(id: int, chain: int, value: int) -> void:
	if id == 0:
		return
	var key := "cur_" + str(["a", "b", "c"][clampi(chain, 0, 2)])
	entity_override(id)[key] = value

func advance_entity_stage(id: int, chain: int, max_stage: int, base_stage: int) -> int:
	var current := get_entity_stage(id, chain, base_stage)
	current += 1
	if max_stage <= 0 or current > max_stage:
		current = 0
	set_entity_stage(id, chain, current)
	return current