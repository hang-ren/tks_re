extends Node
## 运行时状态与事务入口：保留原有存档及脚本 API。
## 角色属性与技能规则分别由 CharacterStats / CharacterSkills 执行，容器仍由此处持有。

signal pet_roster_changed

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
var pets: Array[Dictionary] = []
var active_pet_uid: int = -1
var next_pet_uid: int = 1
var player_name: String = "天翔"
var current_scene: int = 2
## 原版 dword_755B5C：当前受控的 TKMat 实体（sub_40C7CC SetPlayer 写入，41103C 读档据此定位）。
## 绝大多数流程都是 #0（十份原始 sav 全是 0），但化妆后大地图会 SetPlayer(448)、
## 三王回归会 SetPlayer(1758)，之后再由脚本 SetPlayer(0) 切回。
var controlled_entity: int = 0
var player_pos: Vector2i = Vector2i(367, 415)
var player_dir: int = 5
var play_seconds: float = 0.0
var entity_overrides: Dictionary = {}
var counters: Dictionary = {}
var scene_music: Dictionary = {}
var results: Dictionary = {}
var player_act: bool = true
var intro_stage: int = 0
## 原版 word_951940：TheEnd(id) 写入 100 + id，主循环据此进入结局处理。
var ending_result_code: int = 0

## 全局随机源（原版 `452968`/`452AC0` 的复刻）。
## 脚本 VM 的 `Random` 命令、地图掉落、小游戏、商店判定都从这一个流里取数，
## 与原版"全游戏共用一个 PRNG"一致；战斗内另有 BattleScene._rng，
## 因为原版每次进战斗都会重新播种（4529D8）。
var rng := TksRandom.new()

## 当前挂载的地图实例。存档前由 Main/地图卸载边界捕获 TKMat 运行态；
## GameState 只持有弱语义的 Node 引用，不让存档层反向依赖场景树路径。
var _active_map: Node = null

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

var _character_skills: CharacterSkills
var _character_stats: CharacterStats
var _pet_full_restore_pending := false

func reset_new_game() -> void:
	flags.clear()
	variables.clear()
	switches.clear()
	notes.clear()
	items.clear()
	characters.clear()
	pets.clear()
	active_pet_uid = -1
	next_pet_uid = 1
	_pet_full_restore_pending = false
	pet_roster_changed.emit()
	entity_overrides.clear()
	counters.clear()
	scene_music.clear()
	results.clear()
	player_act = true
	intro_stage = 0
	ending_result_code = 0
	money = 0
	party = []
	current_scene = 2
	controlled_entity = 0
	player_pos = Vector2i(367, 415)
	player_dir = 5
	play_seconds = 0.0
	_active_map = null
	add_character(0)
	_ensure_capture_skill_available()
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

func begin_ending(ending_id: int) -> int:
	ending_result_code = 100 + ending_id
	return ending_result_code

func make_character(character_id: int) -> Dictionary:
	_ensure_character_rules()
	return _character_stats.make_character(character_id)

## WarPC 的 *_base 才是成长基数（*_cur = base + 装备/被动），空记录回落到 *_cur。
func _base_stat(record: Dictionary, short_name: String) -> int:
	_ensure_character_rules()
	return _character_stats.base_stat(record, short_name)

func _load_base_skills(character: Dictionary, record: Dictionary) -> void:
	_ensure_character_rules()
	_character_skills.load_base_skills(character, record)

func add_character_skill(character: Dictionary, skill_id: int) -> void:
	_ensure_character_rules()
	_character_skills.add_character_skill(character, skill_id)

func learn_skill_cost(character_id: int, skill_id: int) -> int:
	if skill_id == 344:
		return 300 if character_id == 0 else 0
	if GameData.skill(skill_id).is_empty():
		return 0
	_ensure_character_rules()
	return _character_skills.learn_skill_cost(character(character_id), skill_id)

func learn_skill(character_id: int, skill_id: int) -> bool:
	_ensure_character_rules()
	var member := character(character_id)
	if skill_id == 344:
		if character_id != 0:
			return false
		var state := int(member.get("skill_states", {}).get(344, 0))
		if state < 10 or state >= 20 or int(member.get("jp", 0)) < 300:
			return false
		member.jp = int(member.jp) - 300
		member.skill_states[344] = 20
		_character_skills.add_character_skill(member, 344)
		return true
	if not _character_skills.learn_skill(member, skill_id):
		return false
	_apply_equipment_stats(member)
	return true

## 原版 sub_41E40C（物品 use_learn1/2）：只把 1..19 的等待技能提升到 10（可学），不从零传授。
func item_unlock_skill(character: Dictionary, skill_id: int) -> bool:
	_ensure_character_rules()
	return _character_skills.item_unlock_skill(character, skill_id)

## 原版 sub_42234C（装备 equip_learn）：40 → 20/30 恢复；1..19 → 10。
func equip_learn_skill(character: Dictionary, skill_id: int) -> bool:
	_ensure_character_rules()
	return _character_skills.equip_learn_skill(character, skill_id)

## 原版 sub_422EF4（卸下装备）：20/30 → 40；10..19 → 1。
func unequip_learn_skill(character: Dictionary, skill_id: int) -> void:
	_ensure_character_rules()
	_character_skills.unequip_learn_skill(character, skill_id)

## 原版 6 槽图标 frame 58/58/59/59/60/61，对应 TKSkill type = 指令0/主动1/被动2/移动3。
## 注意：war_pc[82..83]=type0、[84..85]=type1、[86]=type2、[87]=type3；
## 其中 [84..87] 为“直接生效的装备技能”，可在技能页装卸，[82..83] 是指令槽。
func skill_slot_type(slot: int) -> int:
	_ensure_character_rules()
	return _character_skills.skill_slot_type(slot)

## 原版六槽都可通过技能页选择，槽0/1是指令组或独立指令。
func user_skill_slot(slot: int) -> bool:
	_ensure_character_rules()
	return _character_skills.user_skill_slot(slot)

func assign_skill_slot(character_id: int, slot: int, skill_id: int) -> bool:
	_ensure_character_rules()
	var member := character(character_id)
	if not _character_skills.assign_skill_slot(member, slot, skill_id):
		return false
	_apply_equipment_stats(member)
	return true

func clear_skill_slot(character_id: int, slot: int) -> void:
	_ensure_character_rules()
	var member := character(character_id)
	_character_skills.clear_skill_slot(member, slot)
	_apply_equipment_stats(member)

## WarPC[86..87] 同时是“被动槽”与技能槽 4/5，两者必须保持一致。
func _sync_passives(character: Dictionary) -> void:
	_ensure_character_rules()
	_character_skills.sync_passives(character)

func add_character(character_id: int) -> bool:
	if not characters.has(character_id):
		characters[character_id] = make_character(character_id)
	if party.has(character_id):
		return false
	_ensure_character_rules()
	_character_stats.initialize_team_member(characters[character_id])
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
	_ensure_character_rules()
	_character_stats.apply_equipment_stats(character)

func apply_battle_character_stats(character: Dictionary) -> void:
	_apply_equipment_stats(character)

func skill_level(character_id: int, skill_id: int) -> int:
	_ensure_character_rules()
	return _character_skills.skill_level(character(character_id), skill_id)

func upgrade_skill_cost(character_id: int, skill_id: int) -> int:
	_ensure_character_rules()
	return _character_skills.upgrade_skill_cost(character(character_id), skill_id)

func upgrade_skill(character_id: int, skill_id: int) -> bool:
	_ensure_character_rules()
	return _character_skills.upgrade_skill(character(character_id), skill_id)

## 连击段数：装备附加技能 + type2 被动技能 + 被动槽（原版 WarPC[32] atk_count）。
func combo_extra(character_id: int) -> int:
	_ensure_character_rules()
	return _character_skills.combo_extra(character(character_id))

func skill_mp_cost(character_id: int, skill_id: int) -> int:
	if int(GameData.skill(skill_id).get("mp_cost", 0)) <= 0:
		return 0
	_ensure_character_rules()
	return _character_skills.skill_mp_cost(character(character_id), skill_id)

## 原版 sub_41928C：WarPC 使用/装备权限位与 TKItem.equip_type 按位与。
## 原版 41928C / 42485C 的道具权限均为掩码交集，普通药品不检查权限。
func can_use_item(character_id: int, item_id: int, _in_battle: bool = false) -> bool:
	var record := GameData.item(item_id)
	if record.is_empty():
		return false
	var required := int(record.get("equip_type", 0))
	if int(record.get("tab_code", 0)) == 1:
		var allowed := int(GameData.warpc(character_id).get("use_right_item", 0))
		return (allowed & required) != 0
	if required == 0:
		return true
	match int(record.get("tab_code", 0)):
		2:
			return (int(GameData.warpc(character_id).get("use_right_weapon", 0)) & required) != 0
		3:
			return (int(GameData.warpc(character_id).get("use_right_armor", 0)) & required) != 0
	return true

## 原版 sub_419850: equipment candidates require the complete item mask.
func can_equip_item(character_id: int, item_id: int) -> bool:
	var record := GameData.item(item_id)
	if record.is_empty() or not GameData.item_is_equipment(item_id):
		return false
	var required := int(record.get("equip_type", 0))
	if required == 0:
		return true
	var allowed := 0
	match int(record.get("tab_code", -1)):
		2:
			allowed = int(GameData.warpc(character_id).get("use_right_weapon", 0))
		3:
			allowed = int(GameData.warpc(character_id).get("use_right_armor", 0))
		4:
			allowed = int(GameData.warpc(character_id).get("use_right_accessory", 0))
		_:
			return false
	return (allowed & required) == required

func equip_item(character_id: int, item_id: int, slot: int = -1) -> bool:
	if item_count(item_id) <= 0:
		return false
	# 菜单按物品类别过滤；显式槽位调用同样需要遵守武器、防具和饰品的类别约束。
	var item_record := GameData.item(item_id)
	if item_record.is_empty() or not GameData.item_is_equipment(item_id):
		return false
	if slot >= 0:
		var tab_code := int(item_record.get("tab_code", -1))
		var slot_matches := (slot == 0 and tab_code == 2) \
			or (slot == 1 and tab_code == 3) \
			or (slot >= 2 and slot <= 3 and tab_code == 4)
		if not slot_matches:
			return false
	if not can_equip_item(character_id, item_id):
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

func pet_item_usable(item_id: int) -> bool:
	if item_count(item_id) <= 0 or GameData.item_is_equipment(item_id):
		return false
	var record := GameData.item(item_id)
	return not record.is_empty() \
		and (int(record.get("hp_heal", 0)) > 0 or int(record.get("mp_heal", 0)) > 0)

func use_item_on_pet(pet_uid: int, item_id: int) -> bool:
	if not pet_item_usable(item_id):
		return false
	var pet := pet_by_uid(pet_uid)
	if pet.is_empty():
		return false
	var stats := PetRoster.stats(pet)
	if stats.is_empty():
		return false
	var record := GameData.item(item_id)
	var max_hp := int(stats.get("max_hp", 1))
	var max_mp := int(stats.get("max_mp", 0))
	var hp_heal := _item_amount(int(record.get("hp_heal", 0)), max_hp)
	var mp_heal := _item_amount(int(record.get("mp_heal", 0)), max_mp)
	pet["hp"] = mini(max_hp, int(pet.get("hp", 0)) + maxi(0, hp_heal))
	pet["mp"] = mini(max_mp, int(pet.get("mp", 0)) + maxi(0, mp_heal))
	add_item(item_id, -1)
	pet_roster_changed.emit()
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
	_ensure_character_rules()
	return _character_stats.gain_exp(character(character_id), amount)

func gain_exp_for_character(character: Dictionary, amount: int) -> int:
	_ensure_character_rules()
	return _character_stats.gain_exp(character, amount)

func _level_up(character: Dictionary) -> void:
	_ensure_character_rules()
	_character_stats.level_up(character)

func party_members() -> Array:
	var result: Array = []
	for character_id in party:
		result.append(character(int(character_id)))
	return result

func add_pet(species_id: int, battle_id: int, level: int = 1, display_name: String = "") -> Dictionary:
	var pet := PetRoster.create(pets, next_pet_uid, species_id, battle_id, level, display_name)
	if pet.is_empty():
		return {}
	pets.append(pet)
	next_pet_uid += 1
	pet_roster_changed.emit()
	return pet

func write_back_battle_pets(allies: Array) -> void:
	var changed := false
	for unit in allies:
		if not bool(unit.get("is_pet", false)):
			continue
		var pet := pet_by_uid(int(unit.get("pet_uid", -1)))
		if pet.is_empty():
			continue
		var next_hp := 1 if int(unit.get("hp", 0)) <= 0 else int(unit.get("hp", 0))
		var next_mp := clampi(int(unit.get("mp", 0)), 0, int(unit.get("max_mp", 0)))
		if int(pet.get("hp", 0)) != next_hp or int(pet.get("mp", 0)) != next_mp:
			changed = true
		pet["hp"] = next_hp
		pet["mp"] = next_mp
	if changed:
		pet_roster_changed.emit()

func pet_by_uid(pet_uid: int) -> Dictionary:
	return PetRoster.active_pet(pets, pet_uid)

func set_active_pet(pet_uid: int) -> bool:
	if pet_uid != -1 and PetRoster.find_index(pets, pet_uid) < 0:
		return false
	active_pet_uid = pet_uid
	pet_roster_changed.emit()
	return true

func release_pet(pet_uid: int) -> Dictionary:
	var result := PetRoster.release(pets, pet_uid, active_pet_uid)
	if bool(result.get("released", false)):
		active_pet_uid = int(result["active_pet_uid"])
		var equipment: Dictionary = result["pet"].get("equipment", {})
		for slot in PetEquipment.SLOTS:
			var item_id := int(equipment.get(slot, -1))
			if item_id > 0:
				add_item(item_id, 1)
		pet_roster_changed.emit()
	return result

func pet_stats(pet_uid: int) -> Dictionary:
	var pet := pet_by_uid(pet_uid)
	return PetRoster.stats(pet)

func pet_upgrade_cost(pet_uid: int) -> int:
	var pet := pet_by_uid(pet_uid)
	var level := int(pet.get("level", 0))
	if pet.is_empty() or level >= PetRoster.MAX_LEVEL:
		return -1
	return 3 + level / 5

func upgrade_pet(pet_uid: int) -> bool:
	var result := PetRoster.upgrade(pets, pet_uid, get_counter(COUNTER_BEASTS))
	if result.is_empty():
		return false
	add_counter(COUNTER_BEASTS, -int(result["cost"]))
	pet_roster_changed.emit()
	return true

func pet_skill_learn_cost(pet_uid: int, skill_id: int) -> int:
	var pet := pet_by_uid(pet_uid)
	if pet.is_empty():
		return -1
	return PetSkills.learn_cost(
		pet.get("learned_skills", []),
		int(pet["species_id"]),
		skill_id
	)

func learn_pet_skill(pet_uid: int, skill_id: int) -> bool:
	var result := PetRoster.learn_skill(
		pets,
		pet_uid,
		skill_id,
		get_counter(COUNTER_BEASTS)
	)
	if result.is_empty():
		return false
	add_counter(COUNTER_BEASTS, -int(result["cost"]))
	pet_roster_changed.emit()
	return true

func equip_pet_item(pet_uid: int, item_id: int) -> bool:
	var pet := pet_by_uid(pet_uid)
	var item_record := PetEquipment.item(item_id)
	if pet.is_empty() or item_record.is_empty() or item_count(item_id) <= 0:
		return false
	var slot := String(item_record["slot"])
	var equipment: Dictionary = pet.get("equipment", {})
	var previous_id := int(equipment.get(slot, -1))
	if previous_id == item_id:
		return true
	if previous_id > 0 and item_count(previous_id) >= 99:
		return false
	var before := PetRoster.stats(pet)
	var hp_ratio := float(int(pet.get("hp", 0))) / float(maxi(1, int(before.get("max_hp", 1))))
	var mp_ratio := float(int(pet.get("mp", 0))) / float(maxi(1, int(before.get("max_mp", 1))))
	add_item(item_id, -1)
	if previous_id > 0:
		add_item(previous_id, 1)
	equipment[slot] = item_id
	pet["equipment"] = equipment
	var after := PetRoster.stats(pet)
	pet["hp"] = 0 if int(pet.get("hp", 0)) <= 0 else maxi(1, roundi(float(after["max_hp"]) * hp_ratio))
	pet["mp"] = clampi(roundi(float(after["max_mp"]) * mp_ratio), 0, int(after["max_mp"]))
	pet_roster_changed.emit()
	return true

func unequip_pet_item(pet_uid: int, slot: String) -> bool:
	if not PetEquipment.SLOTS.has(slot):
		return false
	var pet := pet_by_uid(pet_uid)
	if pet.is_empty():
		return false
	var equipment: Dictionary = pet.get("equipment", {})
	var item_id := int(equipment.get(slot, -1))
	if item_id <= 0 or item_count(item_id) >= 99:
		return false
	var before := PetRoster.stats(pet)
	var hp_ratio := float(int(pet.get("hp", 0))) / float(maxi(1, int(before.get("max_hp", 1))))
	var mp_ratio := float(int(pet.get("mp", 0))) / float(maxi(1, int(before.get("max_mp", 1))))
	add_item(item_id, 1)
	equipment[slot] = -1
	pet["equipment"] = equipment
	var after := PetRoster.stats(pet)
	pet["hp"] = 0 if int(pet.get("hp", 0)) <= 0 else maxi(1, roundi(float(after["max_hp"]) * hp_ratio))
	pet["mp"] = clampi(roundi(float(after["max_mp"]) * mp_ratio), 0, int(after["max_mp"]))
	pet_roster_changed.emit()
	return true

func buy_or_equip_pet_item(pet_uid: int, slot: String) -> bool:
	if not PetEquipment.SLOTS.has(slot):
		return false
	var pet := pet_by_uid(pet_uid)
	if pet.is_empty():
		return false
	var equipment: Dictionary = pet.get("equipment", {})
	var current_id := int(equipment.get(slot, -1))
	var current_tier := int(PetEquipment.item(current_id).get("tier", 0))
	var owned_upgrade := -1
	var owned_tier := current_tier
	for item_id in PetEquipment.item_ids():
		var item_record := PetEquipment.item(item_id)
		var tier := int(item_record.get("tier", 0))
		if String(item_record.get("slot", "")) != slot or tier <= current_tier:
			continue
		if item_count(item_id) > 0 and tier > owned_tier:
			owned_upgrade = item_id
			owned_tier = tier
	if owned_upgrade > 0:
		return equip_pet_item(pet_uid, owned_upgrade)
	if current_tier >= 2:
		return false
	var purchase_id := PetEquipment.item_for_slot_tier(slot, maxi(1, current_tier + 1))
	var purchase_record := PetEquipment.item(purchase_id)
	var cost := int(purchase_record.get("cost", 0))
	if purchase_id <= 0 or cost <= 0 or money < cost or item_count(purchase_id) >= 99:
		return false
	if current_id > 0 and item_count(current_id) >= 99:
		return false
	add_money(-cost)
	add_item(purchase_id, 1)
	if equip_pet_item(pet_uid, purchase_id):
		return true
	add_item(purchase_id, -1)
	add_money(cost)
	return false

func restore_pets() -> void:
	var changed := false
	for pet in pets:
		var stats := PetRoster.stats(pet)
		var next_hp := int(stats.get("max_hp", 1))
		var next_mp := int(stats.get("max_mp", 0))
		if int(pet.get("hp", 0)) != next_hp or int(pet.get("mp", 0)) != next_mp:
			changed = true
		pet["hp"] = next_hp
		pet["mp"] = next_mp
	if changed:
		pet_roster_changed.emit()

func normalize_pet_state(raw_pets: Variant, raw_active_uid: Variant = -1,
		raw_next_uid: Variant = 1) -> void:
	var normalized := PetRoster.normalize(raw_pets, raw_active_uid, raw_next_uid)
	pets = normalized["pets"]
	active_pet_uid = int(normalized["active_pet_uid"])
	next_pet_uid = int(normalized["next_pet_uid"])
	pet_roster_changed.emit()

func _ensure_capture_skill_available() -> void:
	var hero := character(0)
	var states: Dictionary = hero.get("skill_states", {})
	if int(states.get(344, 0)) == 0:
		states[344] = 10

func save_game(slot: int) -> bool:
	capture_active_map_runtime()
	var data := {
		"version": 2,
		"flags": flags,
		"variables": variables,
		"switches": switches,
		"notes": notes,
		"items": items,
		"money": money,
		"party": party,
		"characters": characters,
		"pets": pets,
		"active_pet_uid": active_pet_uid,
		"next_pet_uid": next_pet_uid,
		"player_name": player_name,
		"current_scene": current_scene,
		"controlled_entity": controlled_entity,
		"player_pos": [player_pos.x, player_pos.y],
		"player_dir": player_dir,
		"play_seconds": play_seconds,
		"entity_overrides": entity_overrides.duplicate(true),
		"counters": counters,
		"scene_music": scene_music,
		"results": results,
		"player_act": player_act,
		"intro_stage": intro_stage,
	}
	if not GameSaveRepository.write_json(_save_dir(), slot, data):
		return false
	save_native(slot)
	# 天气时间轴跟着存档槽走（非原版扩展，原版存档格式不变）。
	if Weather != null:
		Weather.use_slot(slot)
	return true

## 原版 sav.N（LZSS + BlockA/B/WarPC）：与 JSON 同时写，便于与原版存档互通。
func save_native(slot: int) -> bool:
	capture_active_map_runtime()
	var base := native_save_path(slot)
	var existing := TKSSaveCodec.load_sav(base)
	var block_a := PackedByteArray()
	var block_b := PackedByteArray()
	var warpc := PackedByteArray()
	# A slot can belong to another branch. Current overrides are authoritative;
	# unvisited entities must start from static data, not that slot's old Frame1.
	var tkmats := _build_static_tkmats()
	if not existing.is_empty():
		block_a = existing["block_a"]
		block_b = existing["block_b"]
		warpc = existing["warpc"]
	else:
		block_a.resize(TKSSaveCodec.SEG1_SIZE)
		block_b.resize(TKSSaveCodec.SEG2_SIZE)
		warpc.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
		# Block A 的 BGM 表来自原始数据，原版读档据此恢复场景音乐
		for i in mini(GameData.scene_bgm_table.size(), 250):
			TKSSaveCodec.write_u16(block_a, TKSSaveCodec.A_BGM_TABLE + i * 2, int(GameData.scene_bgm_table[i]))
	var state := {
		"flags": flags, "variables": variables, "switches": switches,
		"results": results, "notes": notes, "items": items, "money": money, "party": party,
		"characters": characters, "current_scene": current_scene,
		"current_char": controlled_entity, "counters": counters,
	}
	var built := TKSSaveCodec.from_state(state, block_a, block_b, warpc)
	# 造型只活在 TKMat 帧（原版 SetChaPic 直接改实体表）。不写回的话，
	# 原版存档里的造型会停在换装前的值，读档后就退回现代装束。
	if tkmats.size() < TKSSaveCodec.TKMAT_SIZE or _is_zero_tkmats(tkmats):
		tkmats = _build_static_tkmats()
	tkmats = _apply_runtime_to_tkmats(tkmats)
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

## 将 GameData 中的静态 TKMat 记录铺成原版 Frame1。
## 新存档不能再写全零 Frame1，否则实体的位置、脚本门控和造型都会在
## 原生读档后丢失；缺失的尾部记录保持 0，和原版 6000 条表等长。
func _build_static_tkmats() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(TKSSaveCodec.TKMAT_SIZE)
	for key in GameData.entities.keys():
		var entity_id := int(key)
		var offset := entity_id * TKMAT_RECORD_SIZE
		if entity_id < 0 or offset + TKMAT_RECORD_SIZE > out.size():
			continue
		var values: Array = GameData.entity(entity_id).get("raw", [])
		for word in mini(values.size(), 96):
			out.encode_s32(offset + word * 4, int(values[word]))
	return out

func _is_zero_tkmats(values: PackedByteArray) -> bool:
	if values.size() < TKSSaveCodec.TKMAT_SIZE:
		return true
	for value in values:
		if value != 0:
			return false
	return true

func _runtime_raw_for(entity_id: int) -> Array:
	var override: Dictionary = entity_overrides.get(entity_id, {})
	var values = override.get("runtime_raw", [])
	if not values is Array or values.size() < 96:
		return []
	return values

## 把存档中的运行态快照重新写回 Frame1。快照优先于静态记录，
## 这样当前地图的坐标、脚本 wait/tick/PC、方向和 flags 可跨原生存档保留。
func _apply_runtime_to_tkmats(tkmats: PackedByteArray) -> PackedByteArray:
	var out := tkmats
	if out.size() < TKSSaveCodec.TKMAT_SIZE:
		out.resize(TKSSaveCodec.TKMAT_SIZE)
	for key in entity_overrides.keys():
		var entity_id := int(key)
		var offset := entity_id * TKMAT_RECORD_SIZE
		if entity_id < 0 or offset + TKMAT_RECORD_SIZE > out.size():
			continue
		var override: Dictionary = entity_overrides[key]
		var values := _runtime_raw_for(entity_id)
		if not values.is_empty():
			values = values.duplicate()
			# The named runtime values are canonical when present. Mirror them into
			# the raw record before writing so JSON and native saves agree.
			values[2] = int(override.get("flags", values[2]))
			values[3] = int(override.get("wait", values[3]))
			values[5] = int(override.get("tick", values[5]))
			values[13] = int(override.get("dir", values[13]))
			values[42] = int(override.get("pc", values[42]))
			values[43] = int(override.get("saved_pc", values[43]))
			values[44] = int(override.get("defunit", values[44]))
			var pc_layout := int(override.get("script_pc_layout",
				ScriptVM.PC_LAYOUT_LEGACY if override.has("script_define_id") else ScriptVM.PC_LAYOUT_ORIGINAL))
			if pc_layout == ScriptVM.PC_LAYOUT_LEGACY:
				var active_define := int(override.get("script_define_id", -1))
				if active_define <= 0:
					active_define = int(GameData.defunits.get(int(values[44]), {}).get("define_id", -1))
				values[42] = ScriptVM.original_pc_from_legacy(active_define, int(values[42]))
				var a_stage := int(override.get("cur_a", GameData.entity_raw_value(entity_id, 33)))
				var a_define := GameData.entity_stage_define(entity_id, 0, a_stage)
				values[43] = ScriptVM.original_pc_from_legacy(a_define, int(values[43]))
			if override.has("scene"):
				values[1] = int(override.scene)
			for word in 96:
				out.encode_s32(offset + word * 4, int(values[word]))
		if override.has("x") and override.has("y"):
			out.encode_s32(offset + 40, int(override.x))
			out.encode_s32(offset + 44, int(override.y))
		if override.has("dir"):
			out.encode_s32(offset + TKMAT_D13_OFFSET, int(override.dir))
		if override.has("scene"):
			out.encode_s32(offset + 4, int(override.scene))
		if override.has("enabled") or override.has("visible"):
			var flags := out.decode_s32(offset + 8)
			if override.has("enabled"):
				flags = (flags | 0x1) if bool(override.enabled) else (flags & ~0x1)
			if override.has("visible"):
				flags = (flags | 0x2) if bool(override.visible) else (flags & ~0x2)
			out.encode_s32(offset + 8, flags)
		if override.has("taken") and bool(override.taken):
			out.encode_s32(offset + 8, out.decode_s32(offset + 8) | 0x100)
		for chain in 3:
			var key_name := "cur_%s" % ["a", "b", "c"][chain]
			if override.has(key_name):
				out.encode_s32(offset + (33 + chain) * 4, int(override[key_name]))
	return out

## 由 Main 在地图挂载/卸载边界绑定当前实例。
func set_active_map(map_node: Node) -> void:
	_active_map = map_node

## 在存档前把当前地图的 EntityRoot → TKMat 运行态快照。
## 这里故意保存原始 96 DWORD，而不是只存几个便捷字段，避免后续恢复时
## 丢失 Ani 区间、阴影、碰撞框或脚本 DefUnit 等原版字段。
func capture_active_map_runtime(map_node: Node = null) -> void:
	var map := map_node if map_node != null else _active_map
	if map == null or not is_instance_valid(map):
		return
	if not map.has_method("get_runtime_entities"):
		return
	var map_scene := int(map.get("scene_id"))
	for entity in map.get_runtime_entities():
		if entity == null or not is_instance_valid(entity):
			continue
		var record = entity.get("record")
		if record == null or record.raw.size() < 96:
			continue
		var entity_id := int(entity.get("entity_id"))
		var override := entity_override(entity_id)
		record.sync_character_frame()
		var raw: Array = record.raw.duplicate()
		if raw.size() >= 96:
			raw[2] = int(record.flags)
			raw[3] = int(record.script_wait_ticks)
			raw[4] = int(record.tick_frames)
			raw[5] = int(record.script_tick_count)
			raw[10] = int(round(entity.position.x))
			raw[11] = int(round(entity.position.y))
			raw[13] = int(entity.direction)
			raw[42] = int(record.script_pc)
			raw[43] = int(record.script_saved_pc)
			raw[44] = int(record.script_defunit_idx)
			raw[9] = int(record.anim_set)
			raw[14] = int(record.frame_global)
			raw[17] = int(record.ani_current)
			raw[18] = int(record.box.position.x)
			raw[19] = int(record.box.position.y)
			raw[20] = int(record.box.size.x)
			raw[21] = int(record.box.size.y)
			raw[22] = int(record.terrain_depth)
			raw[23] = int(record.hint_id)
			raw[24] = int(record.blend_mode)
			raw[25] = int(record.blend_param)
			raw[26] = int(record.draw_offset.x)
			raw[27] = int(record.draw_offset.y)
			raw[51] = int(record.cha_block)
			raw[53] = int(record.dir_mode)
			raw[55] = int(record.shadow_id)
			raw[64] = int(record.ani_block)
			raw[66] = int(record.cycle_wait)
			raw[67] = int(record.ani_start)
			raw[68] = int(record.ani_end)
			if record.is_character() or record.uses_ani():
				raw[69] = 1 if record.hold_last else 0
			raw[70] = int(record.moving_mode)
			for chain in 3:
				var stage_key := "cur_%s" % ["a", "b", "c"][chain]
				if override.has(stage_key):
					raw[33 + chain] = int(override[stage_key])
		override["runtime_raw"] = raw
		override["runtime_scene"] = int(override.get("scene", map_scene))
		override["x"] = int(round(entity.position.x))
		override["y"] = int(round(entity.position.y))
		override["dir"] = int(entity.direction)
		override["flags"] = int(record.flags)
		override["enabled"] = bool(entity.enabled_state)
		override["visible"] = bool(entity.visible_state)
		override["wait"] = int(record.script_wait_ticks)
		override["tick"] = int(record.script_tick_count)
		override["pc"] = int(record.script_pc)
		override["saved_pc"] = int(record.script_saved_pc)
		override["defunit"] = int(record.script_defunit_idx)
		# 这是复刻端的 DEFINE 守卫字段，不属于原版 raw[44]；
		# JSON 扩展保留它，避免读档后续播失去 DEFINE 一致性检查。
		override["script_define_id"] = int(record.script_define_id)
		override["script_pc_layout"] = int(record.script_pc_layout)
		if entity.entity_type == 110 and entity.pickup_taken:
			override["taken"] = true
	if map.get("player") != null and is_instance_valid(map.player):
		controlled_entity = int(map.player.entity_id)
		player_pos = Vector2i(roundi(map.player.position.x), roundi(map.player.position.y))
		player_dir = int(map.player.direction)
	current_scene = map_scene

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
	_active_map = null
	var state := TKSSaveCodec.to_state(segments)
	flags = _int_keys(state["flags"])
	variables = _int_keys(state["variables"])
	switches = _int_keys(state["switches"])
	results = _int_keys(state["results"])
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
	pets.clear()
	active_pet_uid = -1
	next_pet_uid = 1
	current_scene = int(state["current_scene"])
	controlled_entity = int(state.get("current_char", 0))
	counters = _int_keys(state["counters"])
	var mats: PackedByteArray = segments.get("tkmats", PackedByteArray())
	entity_overrides.clear()
	_decode_tkmat_runtime(mats, true, true)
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
	_ensure_capture_skill_available()
	# 读档后把天气轴切到这个槽，并重新计时（离线不补算）。
	if Weather != null:
		Weather.use_slot(slot)
	return true

## Version 1 snapshots normalized d69 even for portals, where it is a gate-line x.
## Restore only the exact writer signature; all other gate coordinates must match.
func _restore_legacy_portal_line(entity_id: int, values: Array) -> void:
	var source: Dictionary = GameData.entity(entity_id)
	var original: Array = source.get("raw", [])
	if int(source.get("type", 0)) != EntityRecord.TYPE_PORTAL \
		or values.size() < 88 or original.size() < 88:
		return
	var original_x := int(original[69])
	if original_x in [0, 1] or int(values[69]) != (1 if original_x != 0 else 0):
		return
	for word in range(63, 88):
		if word != 69 and int(values[word]) != int(original[word]):
			return
	values[69] = original_x
	print("[save] restored legacy portal gate-line x entity=", entity_id)

## 解码存档 Frame1 中与静态 TKMat 不同的记录。旧槽位读入时先清空覆盖，
## JSON 兼容回退则只补缺少 runtime_raw 的实体，不覆盖已有扩展状态。
func _decode_tkmat_runtime(mats: PackedByteArray, replace_existing: bool,
		restore_player: bool = false) -> void:
	var record_count := int(mats.size() / TKMAT_RECORD_SIZE)
	for entity_id in GameData.entities.keys():
		var id := int(entity_id)
		var offset := id * TKMAT_RECORD_SIZE
		if id < 0 or id >= record_count or offset + TKMAT_RECORD_SIZE > mats.size():
			continue
		var static_record: Dictionary = GameData.entity(id)
		var static_raw: Array = static_record.get("raw", [])
		if static_raw.size() < 96:
			continue
		var runtime_raw: Array = []
		var differs := false
		for word in 96:
			var value := mats.decode_s32(offset + word * 4)
			runtime_raw.append(value)
			if value != int(static_raw[word]):
				differs = true
		_restore_legacy_portal_line(id, runtime_raw)
		if not differs:
			continue
		var override: Dictionary = entity_override(id)
		if replace_existing or not override.has("runtime_raw"):
			override["runtime_raw"] = runtime_raw
			var static_scene := int(static_record.get("scene", current_scene))
			var saved_scene := int(runtime_raw[1])
			override["runtime_scene"] = saved_scene
			if saved_scene != static_scene:
				override["scene"] = saved_scene
			override["x"] = int(runtime_raw[10])
			override["y"] = int(runtime_raw[11])
			override["dir"] = int(runtime_raw[13])
			override["flags"] = int(runtime_raw[2])
			override["enabled"] = (int(runtime_raw[2]) & 1) != 0
			override["visible"] = (int(runtime_raw[2]) & 2) != 0
			override["wait"] = int(runtime_raw[3])
			override["tick"] = int(runtime_raw[5])
			override["pc"] = int(runtime_raw[42])
			override["saved_pc"] = int(runtime_raw[43])
			override["defunit"] = int(runtime_raw[44])
			override["script_pc_layout"] = ScriptVM.PC_LAYOUT_ORIGINAL
			for chain in 3:
				var chain_key := "cur_%s" % ["a", "b", "c"][chain]
				var raw_index := 33 + chain
				if int(runtime_raw[raw_index]) != int(static_raw[raw_index]):
					override[chain_key] = int(runtime_raw[raw_index])
		if int(static_record.get("type", 0)) == 200:
			var cha := int(runtime_raw[51])
			var static_cha := int(static_raw[51])
			if cha > 0 and cha != static_cha:
				override["cha_pic"] = cha
		var pickup_flag := (int(runtime_raw[2]) & 0x100) != 0
		if int(static_record.get("type", 0)) == 110 and pickup_flag:
			override["taken"] = true
	var player_offset := controlled_entity * TKMAT_RECORD_SIZE
	var player_static: Dictionary = GameData.entity(controlled_entity)
	if restore_player and controlled_entity >= 0 and player_offset + 48 <= mats.size() \
		and int(player_static.get("type", 0)) > 0 \
		and mats.decode_s32(player_offset) == int(player_static.get("type", 0)):
		player_pos = Vector2i(mats.decode_s32(player_offset + 40), mats.decode_s32(player_offset + 44))
		var saved_dir := mats.decode_s32(player_offset + TKMAT_D13_OFFSET)
		if saved_dir >= 1 and saved_dir <= 8:
			player_dir = saved_dir

func load_game(slot: int) -> bool:
	if not GameSaveRepository.exists(_save_dir(), slot):
		return load_native(slot)
	var parsed := GameSaveRepository.read_json(_save_dir(), slot)
	if parsed.is_empty():
		return false
	_active_map = null
	flags = _int_keys(parsed.get("flags", {}))
	variables = _int_keys(parsed.get("variables", {}))
	switches = _int_keys(parsed.get("switches", {}))
	notes = _int_keys(parsed.get("notes", {}), true)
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
	normalize_pet_state(
		parsed.get("pets", []),
		parsed.get("active_pet_uid", -1),
		parsed.get("next_pet_uid", 1)
	)
	player_name = String(parsed.get("player_name", "天翔"))
	current_scene = int(parsed.get("current_scene", 2))
	controlled_entity = int(parsed.get("controlled_entity", 0))
	var pos: Array = parsed.get("player_pos", [367, 415])
	player_pos = Vector2i(int(pos[0]), int(pos[1]))
	player_dir = int(parsed.get("player_dir", 5))
	play_seconds = float(parsed.get("play_seconds", 0.0))
	entity_overrides = _int_outer_keys(parsed.get("entity_overrides", {}))
	if int(parsed.get("version", 1)) < 2:
		for entity_id in entity_overrides:
			var values := _runtime_raw_for(int(entity_id))
			if not values.is_empty():
				_restore_legacy_portal_line(int(entity_id), values)
	# Only legacy JSON omitted runtime_raw. Version 2 contains the complete branch;
	# filling absent entities from an older native file would import stale stages.
	if int(parsed.get("version", 1)) < 2:
		var native_segments := TKSSaveCodec.load_sav(native_save_path(slot))
		if not native_segments.is_empty():
			_decode_tkmat_runtime(native_segments.get("tkmats", PackedByteArray()), false, false)
	counters = _int_keys(parsed.get("counters", {}))
	scene_music = _int_keys(parsed.get("scene_music", {}))
	results = _int_keys(parsed.get("results", {}))
	player_act = bool(parsed.get("player_act", true))
	intro_stage = int(parsed.get("intro_stage", 2))
	if party.is_empty():
		add_character(0)
	_ensure_capture_skill_available()
	# 读档后把天气轴切到这个槽，并重新计时（离线不补算）。
	if Weather != null:
		Weather.use_slot(slot)
	return true

func _normalize_character(character) -> void:
	if not character is Dictionary:
		return
	if not character.has("team_initialized"):
		# Legacy save entries already contain live character state. Preserve them
		# instead of replaying first-join growth when they rejoin the party.
		character["team_initialized"] = true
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
	# JSON numbers are floats; ID membership checks require the runtime's int IDs.
	for key in ["equipment", "skills", "passives", "skill_slots"]:
		var values: Array = character[key]
		for i in values.size():
			values[i] = int(values[i])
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

func _int_keys(source, preserve_named_keys: bool = false) -> Dictionary:
	var result: Dictionary = {}
	if not source is Dictionary:
		return result
	for key in source:
		var value = source[key]
		# 宠物扩展记录使用命名键，保留它们以免覆盖原版编号 0。
		if preserve_named_keys and not str(key).is_valid_int():
			result[key] = value
			continue
		var int_key := int(key)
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
var save_root: String = "user://saves"

func _init() -> void:
	var override := OS.get_environment("SANGUO_SAVE_ROOT")
	if not override.is_empty():
		save_root = override.trim_suffix("/")
		DirAccess.make_dir_recursive_absolute(save_root)

func _save_dir() -> String:
	return save_root

func save_path(slot: int) -> String:
	return GameSaveRepository.json_path(_save_dir(), slot)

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

## 原版 40CF69：背包没有物品且 qty == -1 时，弃置队伍中的首件匹配装备。
func remove_equipped_from_party(item_id: int) -> void:
	for character_id in party.slice(0, 6):
		if int(character_id) < 0:
			continue
		var member := character(int(character_id))
		var equipment: Array = member.get("equipment", [])
		for slot in mini(4, equipment.size()):
			if int(equipment[slot]) != item_id:
				continue
			var learn := int(GameData.item(item_id).get("equip_learn", 0))
			if learn > 0:
				unequip_learn_skill(member, learn)
			equipment[slot] = -1
			member["equipment"] = equipment
			_apply_equipment_stats(member)
			return

## 原版 40CED5 先加减背包数量；40CF4E 仅在背包无此物品时回退到卸装。
func grant_item(item_id: int, count: int) -> void:
	if count == -1 and item_id != 10000 and item_count(item_id) == 0:
		remove_equipped_from_party(item_id)
		return
	add_item(item_id, count)

func add_counter(id: int, delta: int) -> void:
	counters[id] = get_counter(id) + delta

func add_counter_clamped(id: int, delta: int, minimum: int, maximum: int) -> void:
	counters[id] = clampi(get_counter(id) + delta, minimum, maximum)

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
				if int(character_id) < 0:
					continue
				var member := character(int(character_id))
				if stat == 5:
					member.hp = clampi(int(member.hp) + delta, 0, int(member.max_hp))
				else:
					member.mp = clampi(int(member.mp) + delta, 0, int(member.max_mp))
			if target < 0 and stat == 5:
				_pet_full_restore_pending = _party_resource_is_full("hp")
			elif target < 0 and stat == 6:
				if _pet_full_restore_pending and _party_resource_is_full("mp"):
					restore_pets()
				_pet_full_restore_pending = false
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

func _party_resource_is_full(resource: String) -> bool:
	var maximum := "max_" + resource
	for character_id in party:
		if int(character_id) < 0:
			continue
		var member := character(int(character_id))
		if int(member.get(resource, 0)) < int(member.get(maximum, 0)):
			return false
	return true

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

## 原版 0040E4E4：CheckItem 合计背包及前六名队员的四个装备槽。
func check_item(item_id: int, value: int, compare_mode: int) -> bool:
	var count := money if item_id == 10000 else item_count(item_id)
	if item_id >= 0 and item_id != 10000:
		for character_id in party.slice(0, 6):
			if character_id < 0:
				continue
			var equipment: Array = character(character_id).get("equipment", [])
			count += equipment.slice(0, 4).count(item_id)
	return _compare(count, value, compare_mode)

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
	# 原版 #0 是 scene=-1 的全局实体，SetNowDef(0,...) 同样会改写
	# cur_A/B/C；它不能沿用旧的“跳过 #0”保护，否则桃源乡结尾
	# DEFINE 65601536 的 SetNowDef(0,2,1) 会被静默丢弃。
	var key := "cur_" + str(["a", "b", "c"][clampi(chain, 0, 2)])
	entity_override(id)[key] = value

func advance_entity_stage(id: int, chain: int, max_stage: int, base_stage: int) -> int:
	var current := get_entity_stage(id, chain, base_stage)
	current += 1
	if max_stage <= 0 or current > max_stage:
		current = 0
	set_entity_stage(id, chain, current)
	return current
## GameData 在 autoload 顺序中先于 GameState 装载；首次使用时绑定纯规则对象。
## 物品查询使用入口 Callable，保留外部替换 item_records 容器后的即时读取语义。
func _ensure_character_rules() -> void:
	if _character_skills != null:
		return
	_character_skills = CharacterSkills.new(GameData.skill_catalog, GameData.item)
	_character_stats = CharacterStats.new(GameData.item, GameData.skill_catalog, _character_skills)
