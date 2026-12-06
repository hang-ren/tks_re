class_name BattleRules
extends RefCounted
## 战斗数值与状态规则：不持有场景或 UI，也不自行创建随机源。
## 原版依据沿用 BattleScene：4302D8 成长、43292C 时序、43E980/4400DC 伤害与状态。
## 只移动既有算法；整数除法、分支顺序、随机调用顺序均保持原样。

## 旧天变倍率表已移到 features/world/weather/LegacyWeatherEvidence.gd：
## 全局有效天气统一由 WeatherClock 提供，运行时不再有第二套「战斗天候」，
## 也不允许把旧 ×2.0 与新元素倍率叠加。历史表只供证据探针与文档核对。

const SKILL_EXTRA_HITS := {50: 2, 81: 3, 126: 4}   # 连击 / 连续射击 / 龙战于野

const SKILL_DAMAGE_SCALE := {
	113: 3.0, 114: 10.0, 56: 3.0,
	136: 1.5,             # 修罗刀：43E980:277 "额外 50% 伤害"
}


## 状态默认持续回合数。**实机实测**（2026-11-16）：原版静态表 `0x4EB790`，
## 每状态 2 字节 WORD，按 `param_2 = 状态索引` 直接寻址。
##
## 施加时的值为 `(&DAT_004eb790)[param_2 * 2]`（`442D44`）。
## **`0xFFFF` 表示无限持续**（诅咒 20、虚弱 24、麻痹 25、中毒 27）。
##
## 索引与 `STATUS_NAMES` 一一对应（同为 0-based）：
##   `STATUS_NAMES[17]` = 混乱，表值 2 —— 实测施加后读到 1，证实已 tick 过一次
##   `STATUS_NAMES[24]` = 虚弱，表值 0xFFFF —— 实测槽内为 `19 FF`，吻合
##   （槽内存的是 `status_id + 1`，故 17 → 0x12）
const STATUS_DURATIONS := [
	# 0..7   破兵/碎甲/昏眩/封锁/羁绊/蓄力/刚体/集中
	5, 5, 5, 5, 5, 5, 5, 5,
	# 8..15  云身/神行/无视/伪装/御风/死战/连计/(空位)
	5, 5, 3, 3, 5, 2, 5, 0,
	# 16..23 误导/混乱/禁制/定身/诅咒/封印/燃烧/冰冻
	2, 2, 2, 2, 0xFFFF, 3, 4, 4,
	# 24..31 虚弱/麻痹/沈睡/中毒/迷恋/明镜/针灸/(未用)
	0xFFFF, 0xFFFF, 4, 0xFFFF, 2, 3, 3, 0,
]

const STATUS_NAMES := [
	"破兵", "碎甲", "昏眩", "封锁", "羁绊", "蓄力", "刚体", "集中",
	"云身", "神行", "无视", "伪装", "御风", "死战", "连计", "（空位）",
	"误导", "混乱", "禁制", "定身", "诅咒", "封印", "燃烧", "冰冻",
	"虚弱", "麻痹", "沈睡", "中毒", "迷恋", "明镜", "针灸",
]

## 430886 将指定角色字节按有符号数扩展，再减一匹配队伍槽。
static func participating_party_slots(party: Array, required: Array) -> Array[int]:
	var slots: Array[int] = []
	var has_restriction := false
	for value in required.slice(0, 6):
		if int(value) != 0:
			has_restriction = true
			break
	for slot in mini(party.size(), 6):
		if int(party[slot]) < 0:
			continue
		if not has_restriction:
			slots.append(slot)
			continue
		for value in required.slice(0, 6):
			var encoded := int(value) & 0xff
			var signed_value := encoded if encoded < 128 else encoded - 256
			if encoded != 0 and int(party[slot]) == signed_value - 1:
				slots.append(slot)
				break
	return slots

## 430C07–430C6A：随机的是扫描槽数，而不是有效敌人数量。
static func enemy_slot_limit(party_size: int, rng: TksRandom) -> int:
	var branch := rng.randi_range(0, 999)
	var bound := party_size + party_size / 2 if branch < 300 else party_size * 2 - 2
	var roll := rng.randi_range(0, bound - 1) if bound > 0 else 0
	return roll + (1 if branch < 300 else 3)

## 430578 将参数按无符号字节计算；上界不大于下界时直接取下界。
static func enemy_level_range(lo: int, hi: int, fallback_lo: int, fallback_hi: int, average: int = 0) -> Vector2i:
	lo &= 0xff
	hi &= 0xff
	if lo == 0:
		lo = fallback_lo & 0xff
		hi = fallback_hi & 0xff
	if average != 0:
		var spread := clampi(hi - lo if lo < hi else 3, 2, 5)
		hi = (average + spread) & 0xff
		lo = (average - spread) & 0xff
		if lo == 0:
			lo = 1
	return Vector2i(lo, hi)

static func random_encounter_level(level: int, hero_level: int) -> int:
	if hero_level >= 6:
		return level
	var reductions := 3
	if hero_level < level:
		level = hero_level
	else:
		reductions = 3 - (hero_level - level)
	for i in maxi(0, reductions):
		if level > 1:
			level -= 1
	return level

static func _signed_word(value: int) -> int:
	return ((value + 32768) & 0xffff) - 32768

static func scaled_enemy_stats(record: Dictionary, level: int, power: int = 0) -> Dictionary:
	# 4302D8 修改 WarPC 的基础字段；422794 才据此生成战斗派生值。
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
	# 4307CC copies the complete WarPC; 422794 overlays, but does not clear, these bytes.
	var resistances: Array = []
	resistances.resize(32)
	resistances.fill(0)
	var raw: Array = record.get("_raw16", [])
	for bit in 32:
		var word_index := 51 + bit / 2
		if word_index < raw.size():
			resistances[bit] = (int(raw[word_index]) >> (8 * (bit % 2))) & 0xff
	# 422794 对 WarPC+0xA8/+0xAA 两槽分别按基础值取整，再写 signed word。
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
		var resistance_mask := (int(skill.get("immunity1", 0)) & 0xffff) | ((int(skill.get("immunity2", 0)) & 0xffff) << 16)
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
	# 430578 在派生计算后将当前 HP/MP 写成成长后的基础值。
	derived["max_hp"] = derived["hp"]
	derived["max_mp"] = derived["mp"]
	derived["hp"] = base["hp"]
	derived["mp"] = base["mp"]
	derived["base_stats"] = base.duplicate()
	derived["status_resistances"] = resistances
	# 4307CC copies these fields; 422794 does not rebuild player reactions.
	derived["reaction_group"] = int(record.get("reaction_group", 0))
	derived["reaction_trigger"] = int(record.get("reaction_trigger", 0))
	var immunity := 0
	for bit in 32:
		if int(resistances[bit]) == 100:
			immunity |= 1 << bit
	derived["immunity"] = immunity
	return derived

## 原版 sub_43292C:52-75：技能对下次行动时序的影响。
## 132/133 额外惩罚、79 提前、121/1/117-119 无额外惩罚、其余 +3。
static func skill_timing_penalty(skill_id: int) -> int:
	match skill_id:
		132:
			return 1          # 天下无敌（吕布）
		133:
			return 2          # 愤怒一击（典韦）
		79:
			return -2         # 快速射击：提前
		121, 1:
			return 0          # 乘时而起 / 七星阵：无惩罚
		_:
			if skill_id >= 117 and skill_id <= 119:
				return 0      # 神并天地 / 腾龙八齐 / 颠动沧溟
			return 3

static func action_interval(unit: Dictionary) -> float:
	return 100.0 / maxf(20.0, float(unit["spd"]))

## 43292C: signed-word action time adjustment and skill-specific additions.
static func original_turn_delta(speed: int, action_time: int, skill_id: int) -> int:
	var adjustment := 0
	if action_time == -50:
		adjustment = -(speed >> 2)
	elif action_time < 0:
		adjustment = -(speed >> 4)
	elif action_time > 100:
		adjustment = action_time - 100
	var interval := 260 - speed
	var extra := 0
	if skill_id in [1, 117, 118, 119, 121]:
		extra = 3 * interval
	elif skill_id == 132:
		extra = interval
	elif skill_id == 133:
		extra = 2 * interval
	elif skill_id == 79:
		extra = -speed
	return _signed_word(interval + adjustment + extra)

## 43207C breaks equal-time ties by speed, level, luck, then active-list order.
static func acts_before(candidate: Dictionary, current: Dictionary) -> bool:
	var candidate_time := float(candidate["next_time"])
	var current_time := float(current["next_time"])
	if candidate_time != current_time:
		return candidate_time < current_time
	for key in ["spd", "level", "luk"]:
		var candidate_value := int(candidate.get(key, 0))
		var current_value := int(current.get(key, 0))
		if candidate_value != current_value:
			return candidate_value > current_value
	return false

## 4458B0：辩才技能阈值按等级计算，非随机遭遇阈值为零。
static func debate_succeeds(skill_id: int, level: int, random_encounter: bool, roll: int) -> bool:
	var threshold := (176 - skill_id) * level + 30 if random_encounter else 0
	return roll < threshold

## 技能类别：TKSkill.type==0 且 sub_count>0 的组头，覆盖范围是
## [组头id+1, 组头id+sub_count]。全表共 20 个（兵法/仙术/方术/异术/武术技能/
## 射击技能/辅助技能/飞虹六式/心剑/奇谋/天变/仙云游步…）。
## 独立技能 98「脱离战场」/99「使用物品」不在任何组覆盖范围内、
## 自身也不是组头（TKT 9599/9600 文本写「独立技能」），因此不算类别。
##
## 返回角色**实际拥有**的类别，按组头 id 升序：
##   [{id, name, skills}, ...]
## 装备槽的**类型约束**（实机 + 全量数据核实 2026-11-16）。
##
## 用 143 个角色的装备槽统计「槽位 → 技能 type」，**0 例外**：
##
## | 槽 | 允许的 type | 含义 | 图标 |
## |---|---|---|---|
## | 0 | **0** | 指令 / 类别组头 | 白色 |
## | 1 | **0** | 指令 / 类别组头 | 白色 |
## | 2 | **1** | 主动技能 | 蓝色箭头 |
## | 3 | **1** | 主动技能 | 蓝色箭头 |
## | 4 | **2** | 被动 / 反应（近战反击等）| 黄色 |
## | 5 | **3** | 移动加成 | 绿色 |
##
## 所以 6 个槽**不是任意技能都能放**，各槽接受固定的 type。
const SKILL_SLOT_TYPES := [0, 0, 1, 1, 2, 3]

## 判断某技能能否装进某槽。
static func slot_accepts(slot_index: int, skill_id: int) -> bool:
	if slot_index < 0 or slot_index >= SKILL_SLOT_TYPES.size():
		return false
	if skill_id < 0:
		return false
	var record := GameData.skill(skill_id)
	if record.is_empty():
		return false
	return int(record.get("type", -1)) == int(SKILL_SLOT_TYPES[slot_index])

## 战斗菜单里的技能类别。
##
## **实机核实（2026-11-16）**：`4307CC:163-164` 只把**装备槽 0 和槽 1**搬进战斗结构：
## ```c
## *local_30     = *(short*)(local_2c + 0x29);   // 槽0 ← 存档 word 82
## local_30[1]   = *(short*)((int)local_2c + 0xa6);  // 槽1 ← 存档 word 83
## local_30 += 2;                                // 每单位只写这两项
## ```
## `9D6C9A[2..5]`（槽 2..5）**既无写入者也无读取者** —— 它们不进战斗。
##
## `438AFC:45` 的菜单填充也只遍历 `&9D6C9A + unit*2` 这两项，
## 所以**战斗菜单最多只显示 2 个技能类别**，与实机观察一致
## （6 个槽只生效「兵法」「飞虹」两项）。
##
## 因此这里改为：**只取装备槽的前两位**，而不是按已学技能推导。
static func skill_categories(unit: Dictionary) -> Array:
	# `skill_slots` 挂在 `character` 子字典上，不在 unit 顶层
	var character: Dictionary = unit.get("character", {})
	var equipped: Array = character.get("skill_slots", [])
	var owned: Dictionary = {}
	for skill_id in unit.get("skills", []):
		owned[int(skill_id)] = true
	var result: Array = []
	# 原版只搬槽 0 和槽 1
	for slot_index in mini(2, equipped.size()):
		var head_id := int(equipped[slot_index])
		if head_id < 0:
			continue
		var record := GameData.skill(head_id)
		if record.is_empty():
			continue
		var count := int(record.get("sub_count", 0))
		if count <= 0:
			continue
		var members: Array = []
		for offset in range(1, count + 1):
			var child := int(head_id) + offset
			if owned.has(child):
				members.append(child)
		if members.is_empty():
			continue
		result.append({
			"id": int(head_id),
			"name": GameData.skill_display_name(int(head_id)),
			"skills": members,
		})
	return result

## type==0 且 sub_count>0 的组头 id 列表，按 id 升序。
static func _category_heads() -> Array:
	var heads: Array = []
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		if int(record.get("type", -1)) != 0:
			continue
		if int(record.get("sub_count", -1)) <= 0:
			continue
		heads.append(int(record.get("index", -1)))
	heads.sort()
	return heads

## 禁制(18) 禁指令技(type0)；封印(21) 禁仙术/方术/异术三页。
static func usable_skills(unit: Dictionary) -> Array:
	var sealed := has_status(unit, 21)
	var forbidden := has_status(unit, 18)
	var result: Array = []
	for skill_id in unit.get("skills", []):
		var record := GameData.skill(int(skill_id))
		# 技能 98「脱离战场」与 99「使用物品」是**独立技能**，原版 447DAC
		# 对它们有显式分支（0x62 / 99），不是"不可用技能"。
		# 旧实现在这里把它们排除，导致战斗中无法逃跑、也没有"使用物品"技能项。
		# 它们不出现在技能选择列表里，而是提升为**动作菜单项**，
		# 由 BattleScene._open_action_menu() 依据角色是否拥有该技能来显示。
		if record.is_empty() or int(skill_id) in [98, 99]:
			continue
		if forbidden and int(record.get("type", 0)) == 0:
			continue
		if sealed and GameData.skill_page(int(skill_id)) in [1, 2, 3]:
			continue
		result.append(skill_id)
	return result

static func desc_has_any(desc: String, words: Array) -> bool:
	for word in words:
		if desc.contains(String(word)):
			return true
	return false

static func skill_status_bits(desc: String) -> int:
	var bits := 0
	if desc.contains("中毒"):
		bits |= 1 << 27
	if desc.contains("燃烧") or desc.contains("着火"):
		bits |= 1 << 22
	if desc.contains("冰冻") or desc.contains("冻结"):
		bits |= 1 << 23
	if desc.contains("沉眠") or desc.contains("睡眠"):
		bits |= 1 << 26
	if desc.contains("定身"):
		bits |= 1 << 19
	if desc.contains("麻痹"):
		bits |= 1 << 25
	if desc.contains("昏眩"):
		bits |= 1 << 2
	if desc.contains("混乱"):
		bits |= 1 << 17
	if desc.contains("封印"):
		bits |= 1 << 21
	if desc.contains("诅咒"):
		bits |= 1 << 20
	if desc.contains("禁制"):
		bits |= 1 << 18
	if desc.contains("虚弱"):
		bits |= 1 << 24
	if desc.contains("迷恋"):
		bits |= 1 << 28
	if desc.contains("明镜"):
		bits |= 1 << 29
	if desc.contains("针灸"):
		bits |= 1 << 30
	if desc.contains("死战"):
		bits |= 1 << 13
	if desc.contains("连计"):
		bits |= 1 << 14
	if desc.contains("攻击力") and desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 5
	if desc.contains("防御力") and desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 6
	if desc.contains("命中") and desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 7
	if desc.contains("回避") and desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 8
	if desc.contains("速度") and desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 9
	if desc.contains("减") and desc.contains("攻击力"):
		bits |= 1 << 0
	if desc.contains("减") and desc.contains("防御力"):
		bits |= 1 << 1
	return bits

static func passive_chance(unit: Dictionary, kind: String) -> int:
	var character := _passive_character(unit)
	if character.is_empty():
		return 0
	return GameData.character_passive_value(character, kind, "chance", 0)

static func passive_value(unit: Dictionary, kind: String, field: String, fallback: int = 0) -> int:
	var character := _passive_character(unit)
	if character.is_empty():
		return fallback
	return GameData.character_passive_value(character, kind, field, fallback)

static func has_passive(unit: Dictionary, kind: String) -> bool:
	var character := _passive_character(unit)
	if character.is_empty():
		return false
	return GameData.character_has_passive(character, kind)

static func _passive_character(unit: Dictionary) -> Dictionary:
	var character: Dictionary = unit.get("character", {})
	if not character.is_empty():
		return character
	var record: Dictionary = unit.get("battle_record", {})
	if record.is_empty():
		return {}
	var slots: Array = []
	for key in ["equip_skill0", "equip_skill1", "equip_skill2", "equip_skill3",
			"passive1", "passive2"]:
		slots.append(int(record.get(key, -1)))
	return {
		"skill_slots": slots,
		"passives": slots.slice(4, 6),
	}

static func reaction_profile(unit: Dictionary) -> Dictionary:
	var character: Dictionary = unit.get("character", {})
	if not character.is_empty():
		return GameData.skill_catalog.character_reaction(character)
	var record: Dictionary = unit.get("battle_record", {})
	if not record.is_empty():
		var reaction := GameData.skill_catalog.character_reaction(_passive_character(unit))
		if int(reaction.get("group", 0)) > 0:
			return reaction
	return {
		"group": int(unit.get("reaction_group", record.get("reaction_group", 0))),
		"chance": int(unit.get("reaction_trigger", record.get("reaction_trigger", 0))),
	}

## 4400DC/4458B0 read +AC even when another slot supplied the reaction group.
static func first_passive_slot(unit: Dictionary) -> int:
	var character: Dictionary = unit.get("character", {})
	if not character.is_empty():
		var slots: Array = character.get("skill_slots", [])
		if slots.size() > 4:
			return int(slots[4])
		var passives: Array = character.get("passives", [])
		return int(passives[0]) if not passives.is_empty() else -1
	return int(unit.get("battle_record", {}).get("passive1", -1))

## 原版 4400DC:case 0xf3（战斗技能243“十八啦”）：
## 452AC0(9) 返回0..8；加3后小于4写入0，否则写入40..110。
## 这里返回的是事务中的临时基础值，不是最终掉血，也不调用赌博小游戏42A690。
static func eighteen_transaction(rng: TksRandom, restored_hp_damage: int) -> Dictionary:
	var roll := rng.randi_range(0, 8)
	var rolled_value := roll + 3
	var temporary_hp_damage := 0 if rolled_value < 4 else rolled_value * 10
	return {
		"roll": roll,
		"temporary_hp_damage": temporary_hp_damage,
		"restored_hp_damage": restored_hp_damage,
	}

## 原版 43D8B0：452AC0(1000) 返回0..999，只检查最低位。
static func odd_even_transaction(rng: TksRandom) -> Dictionary:
	var roll := rng.randi_range(0, 999)
	return {
		"roll": roll,
		"odd": (roll & 1) != 0,
		"hp_damage": 50 if (roll & 1) != 0 else 0,
		"hp_restore": 0 if (roll & 1) != 0 else 50,
	}

## 原版 4400DC:0xf4..0xf7 的0..5临时字段。
static func dice_transaction(skill_id: int, rng: TksRandom) -> Dictionary:
	var roll := rng.randi_range(0, 5)
	var result := {
		"roll": roll,
		"status_lo": 0,
		"status_hi": 0,
		"hp_restore": 0,
		"mp_restore": 0,
	}
	match skill_id:
		244:
			if roll != 0:
				result["status_lo"] = 16 << roll
		245:
			if roll >= 1:
				result["status_hi"] = [0, 2, 16, 64, 128, 2048][roll]
		246:
			if roll >= 1 and roll <= 4:
				result["status_lo"] = 1 << (roll - 1)
			elif roll == 5:
				result["status_hi"] = 8
		247:
			match roll:
				1:
					result["hp_restore"] = 100
				2:
					result["mp_restore"] = 100
				3:
					result["hp_restore"] = 1035
				4:
					result["mp_restore"] = 1035
				5:
					result["hp_restore"] = 1050
					result["mp_restore"] = 1050
	return result

## exec_flags bit2=0 跳过物理命中判定，抗性另按 atk_type 选择。
## bit2=1 才进入物理命中判定。
## hit_bonus 是天气命中修正（百分点），默认 0 时与原版逐位一致。
## exec_flags&4!=0 才进入标准命中公式；&4==0 保持保证命中与一次随机调用。
static func resolve_fixed_effect_damage(
		attacker: Dictionary,
		target: Dictionary,
		base_damage: int,
		rng: TksRandom,
		exec_flags: int = 0,
		hit_bonus: int = 0
	) -> int:
	if base_damage <= 0:
		return 0
	if (exec_flags & 4) != 0:
		var hit_chance := clampi(50 + stat(attacker, "hit") - stat(target, "eva") + hit_bonus, 10, 95)
		if rng.randi_range(1, 100) > hit_chance:
			return -1
	else:
		# 4400DC still rolls when the hit threshold is 100.
		rng.randi_range(0, 99)
	var damage := maxi(1, base_damage)
	if has_status(target, 22):
		damage *= 2
	return damage

## 242/243 use fixed TKKon damage, magical resistance, then burning (4400DC).
static func dice_damage(caster: Dictionary, target: Dictionary, base: int, rng: TksRandom) -> int:
	var reaction := reaction_profile(target)
	if int(reaction.group) == 10:
		return -1
	var damage := base
	if has_status(caster, 5):
		damage += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		damage += base * 3 / 10
	if has_status(caster, 0):
		damage -= base * 3 / 10
	if has_status(caster, 24):
		damage -= base * 15 / 100
	if damage <= 0:
		return 0
	rng.randi_range(0, 99)
	damage -= int(target.get("magic_def", 0)) * damage / 100
	if int(reaction.group) == 3:
		damage = damage * 2 / 3
	if has_status(target, 22):
		damage *= 2
	return damage

static func odd_even_damage(caster: Dictionary, target: Dictionary, base: int, rng: TksRandom) -> int:
	return dice_damage(caster, target, base, rng)

## 4400DC item TKKon 550/551: guaranteed hit, then the item-specific damage path.
static func special_item_damage(caster: Dictionary, target: Dictionary, item_id: int, rng: TksRandom) -> int:
	rng.randi_range(0, 99)
	var base := 500
	var damage := base
	if has_status(caster, 5):
		damage += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		damage += base * 3 / 10
	if has_status(caster, 0):
		damage -= base * 3 / 10
	if has_status(caster, 24):
		damage -= base * 15 / 100
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	if item_id == 8098:
		if (int(target.get("battle_flags", 0)) & 0x4000) == 0:
			return 0
		return base - int(target.get("magic_def", 0)) * base / 100
	return damage

## 4400DC:118 replaces hp_damage=-1 with 3000, then uses the fixed type-1 path.
static func tenglong_damage(caster: Dictionary, target: Dictionary, base: int, rng: TksRandom) -> int:
	var damage := base
	if has_status(caster, 5):
		damage += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		damage += base * 3 / 10
	if has_status(caster, 0):
		damage -= base * 3 / 10
	if has_status(caster, 24):
		damage -= base * 15 / 100
	if damage <= 0:
		return 0
	if int(reaction_profile(target).group) == 10:
		return -1
	rng.randi_range(0, 99)
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	return damage

## hit_bonus 是天气系统的命中修正（百分点），默认 0 时与原版逐位一致。
static func roll_damage(attacker: Dictionary, target: Dictionary, multiplier: float,
		rng: TksRandom, hit_bonus: int = 0, exec_flags: int = 4,
		accuracy: int = 0, attack_range: int = 1, attack_power_bonus: int = 0) -> int:
	var checks_hit := (exec_flags & 4) != 0
	var chance := normal_hit_chance(attacker, target, accuracy, attack_range, hit_bonus) \
		if checks_hit else 100
	var normal_hit := rng.randi_range(0, 99) <= chance
	if not normal_hit and rng.randi_range(0, 99) >= 35:
		return -1
	var power := int(attacker.get("atk", 1))
	var base := power
	if has_status(attacker, 5):
		power += base * 3 / 10
	if int(attacker.get("status_source_slot", -1)) == -3:
		power += base * 3 / 10
	if has_status(attacker, 0):
		power -= base * 3 / 10
	if has_status(attacker, 24):
		power -= base * 15 / 100
	if int(attacker.get("pet_attack_down_turns", 0)) > 0:
		power -= base / 5
	if bool(attacker.get("pet_last_stand_active", false)):
		power += power / 5
	power = maxi(1, int(float(power) * multiplier))
	power += attack_power_bonus
	power -= int(target.get("physical_resist", 0)) * power / 100
	return _physical_defense_damage(target, power, normal_hit, rng)

## 原版 4400DC asm 1372-1567：术法类伤害按目标 magic_def 减免（type>=2 或 TKKon 非法执行标志）。
static func reduce_magic_damage(target: Dictionary, damage: int) -> int:
	var reduce := clampi(int(target.get("magic_def", 0)), 0, 100)
	if reduce <= 0:
		return damage
	return maxi(1, damage * (100 - reduce) / 100)

## 4400DC: rocket's fixed and percentage records skip the physical defense formula.
## 天气倍率不在这里：旧 WEATHER_BOOST 的 ×2 已下线，元素倍率统一在战斗结算层
## 由全局天气乘一次（见 BattleScene._weather_damage_scale）。
static func rocket_damage(caster: Dictionary, target: Dictionary, value: int, rng: TksRandom) -> int:
	rng.randi_range(0, 99)
	var damage: int
	if value == 1005:
		damage = int(target["hp"]) * 5 / 100
	else:
		damage = value
		if has_status(caster, 5):
			damage += value * 3 / 10
		if int(caster.get("status_source_slot", -1)) == -3:
			damage += value * 3 / 10
		if has_status(caster, 0):
			damage -= value * 3 / 10
		if has_status(caster, 24):
			damage -= value * 15 / 100
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	return damage

## 4400DC: skill 112 / TKKon 50 uses attack + 130 and no defense roll.
static func dragon_charge_damage(caster: Dictionary, target: Dictionary, rng: TksRandom) -> int:
	rng.randi_range(0, 99)
	var base := int(caster.get("atk", 0)) + 130
	var damage := base
	if has_status(caster, 5):
		damage += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		damage += base * 3 / 10
	if has_status(caster, 0):
		damage -= base * 3 / 10
	if has_status(caster, 24):
		damage -= base * 15 / 100
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	return damage

## 4400DC: TKKon hp_damage=-1 with exec_flags=0 uses the caster attack
## value, consumes the common hit roll, applies physical resistance, and
## bypasses the ordinary defense transaction. Skill 76 (精准射击) uses this
## path with a guaranteed hit threshold.
static func precise_shot_damage(caster: Dictionary, target: Dictionary, rng: TksRandom) -> int:
	rng.randi_range(0, 99)
	var base := int(caster.get("atk", 0))
	var damage := base
	if has_status(caster, 5):
		damage += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		damage += base * 3 / 10
	if has_status(caster, 0):
		damage -= base * 3 / 10
	if has_status(caster, 24):
		damage -= base * 15 / 100
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	return maxi(0, damage)

## 4400DC: TKKon 51 uses 200% of current HP, with a physical hit check
## but without the ordinary physical defense formula.
static func five_peaks_hit_chance(caster: Dictionary, target: Dictionary, accuracy: int,
		attack_range: int, hit_bonus: int = 0) -> int:
	var hit_base := int(caster.get("hit", 0)) + accuracy
	var hit := hit_base
	if has_status(caster, 2):
		hit -= hit_base * 3 / 10
	if has_status(caster, 7):
		hit += hit_base * 3 / 10
	if has_status(caster, 25):
		hit -= hit_base * 15 / 100
	var evade_base := int(target.get("eva", 0))
	var evade := evade_base
	if has_status(target, 3):
		evade -= evade_base * 3 / 10
	if has_status(target, 8):
		evade += evade_base * 3 / 10
	if has_status(target, 25):
		evade -= evade * 15 / 100
	var chance := hit + 50 - evade
	var attacks := attack_count(caster)
	if attack_range < 5:
		match attacks:
			2: chance -= chance * 5 / 100
			3: chance -= chance * 15 / 100
			4: chance -= chance / 4
			_:
				if attacks > 4:
					chance -= chance / 2
	elif attacks == 3:
		chance += chance / 4
	elif attacks > 4:
		chance -= chance / 5
	return clampi(chance + hit_bonus, 10, 95)

static func attack_count(unit: Dictionary) -> int:
	if unit.has("atk_count"):
		return int(unit["atk_count"])
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		var record: Dictionary = unit.get("battle_record", {})
		return int(record.get("atk_count", 1))
	return 1 + int(character.get("passive_atk_count", 0))

static func normal_hit_chance(attacker: Dictionary, target: Dictionary, accuracy: int,
		attack_range: int, hit_bonus: int = 0) -> int:
	return five_peaks_hit_chance(attacker, target, accuracy, attack_range, hit_bonus)

static func normal_attack_lands(attacker: Dictionary, target: Dictionary, rng: TksRandom,
		accuracy: int = 0, attack_range: int = 1, hit_bonus: int = 0,
		exec_flags: int = 4) -> bool:
	var chance := normal_hit_chance(attacker, target, accuracy, attack_range, hit_bonus) \
		if (exec_flags & 4) != 0 else 100
	var normal_hit := rng.randi_range(0, 99) <= chance
	if normal_hit:
		return true
	return rng.randi_range(0, 99) < 35

static func five_peaks_damage(caster: Dictionary, target: Dictionary, accuracy: int, attack_range: int, rng: TksRandom) -> int:
	return physical_percentage_damage(caster, target, 1200, accuracy, attack_range, rng)

## 4400DC: values 1001..2000 use current HP and bypass the defense roll.
static func physical_percentage_damage(caster: Dictionary, target: Dictionary, value: int,
		accuracy: int, attack_range: int, rng: TksRandom, hit_bonus: int = 0) -> int:
	var chance := five_peaks_hit_chance(caster, target, accuracy, attack_range, hit_bonus)
	if rng.randi_range(0, 99) > chance and rng.randi_range(0, 99) >= 35:
		return -1
	var damage := int(target["hp"]) * (value - 1000) / 100
	damage -= int(target.get("physical_resist", 0)) * damage / 100
	if has_status(target, 22):
		damage *= 2
	return damage

## 4400DC skill 50 / TKKon 590: attack+50, status adjustments, then +10.
## Each of the two hits runs its own hit and physical-defense transaction.
static func combo_damage(caster: Dictionary, target: Dictionary, accuracy: int,
		attack_range: int, rng: TksRandom, hit_bonus: int = 0) -> int:
	var chance := five_peaks_hit_chance(caster, target, accuracy, attack_range, hit_bonus)
	var normal_hit := rng.randi_range(0, 99) <= chance
	if not normal_hit and rng.randi_range(0, 99) >= 35:
		return -1
	var base := int(caster.get("atk", 0)) + 50
	var power := base
	if has_status(caster, 5):
		power += base * 3 / 10
	if int(caster.get("status_source_slot", -1)) == -3:
		power += base * 3 / 10
	if has_status(caster, 0):
		power -= base * 3 / 10
	if has_status(caster, 24):
		power -= base * 15 / 100
	power += 10
	power -= int(target.get("physical_resist", 0)) * power / 100
	return _physical_defense_damage(target, power, normal_hit, rng)

## 4400DC: 101..105 add weapon attack; 106 replaces character attack.
## -2 skips the damage transaction (nonpositive power or reaction group 10).
static func rainbow_damage(caster: Dictionary, target: Dictionary, skill_id: int,
		weapon_attack: int, accuracy: int, attack_range: int, rng: TksRandom,
		hit_bonus: int = 0) -> int:
	var factor := 1 + (skill_id - 101) * 3
	var base := _signed_word(weapon_attack * factor + (0 if skill_id == 106 else int(caster.get("atk", 0))))
	var power := base
	if has_status(caster, 5):
		power = _signed_word(power + base * 3 / 10)
	if int(caster.get("status_source_slot", -1)) == -3:
		power = _signed_word(power + base * 3 / 10)
	if has_status(caster, 0):
		power = _signed_word(power - base * 3 / 10)
	if has_status(caster, 24):
		power = _signed_word(power - base * 15 / 100)
	if power <= 0 or int(reaction_profile(target).group) == 10:
		return -2
	var chance := 100 if skill_id == 106 else five_peaks_hit_chance(
		caster, target, accuracy, attack_range, hit_bonus)
	var normal_hit := rng.randi_range(0, 99) <= chance
	if not normal_hit and rng.randi_range(0, 99) >= 35:
		return -1
	power -= int(target.get("physical_resist", 0)) * power / 100
	if skill_id != 106:
		return _physical_defense_damage(target, power, normal_hit, rng)
	return power * 2 if has_status(target, 22) else power

static func _physical_defense_damage(target: Dictionary, power: int, normal_hit: bool, rng: TksRandom) -> int:
	var defense_base := int(target.get("def", 0))
	var defense := defense_base
	if int(target.get("pet_defense_down_turns", 0)) > 0:
		defense -= defense_base / 10
	if bool(target.get("pet_last_stand_active", false)):
		defense += defense_base / 5
	if bool(target.get("defending", false)):
		defense += defense_base * 6 / 10
	if has_status(target, 6):
		defense += defense_base * 3 / 10
	if has_status(target, 28):
		defense += defense_base * 4 / 10
	if has_status(target, 1):
		defense -= defense_base * 3 / 10
	if has_status(target, 24):
		defense -= defense_base * 15 / 100
	var denominator := power + defense * 3
	var high_denominator := power + defense * 2
	if denominator <= 0 or high_denominator <= 0:
		return 1
	var square := power * power
	var low := square / denominator
	var damage: int
	if normal_hit:
		var high := square / high_denominator
		damage = low + rng.randi_range(0, maxi(0, high - low))
	else:
		var range_size := low / 2
		damage = rng.randi_range(0, range_size - 1) if range_size > 0 else 0
	damage = maxi(1, damage)
	if has_status(target, 22):
		damage *= 2
	return damage

## 原版 4458B0：最低值从30000起，严格小于才替换；units保留参战/召唤追加顺序。
static func lowest_hp_unit(units: Array) -> Dictionary:
	var lowest: Dictionary = {}
	var lowest_hp := 30000
	for unit: Dictionary in units:
		if not bool(unit.get("alive", false)):
			continue
		if int(unit["hp"]) < lowest_hp:
			lowest = unit
			lowest_hp = int(unit["hp"])
	return lowest

static func skill_scale(skill_id: int) -> float:
	return float(SKILL_DAMAGE_SCALE.get(skill_id, 1.0))

static func skill_attack_power_bonus(caster: Dictionary, target: Dictionary, skill_id: int) -> int:
	if skill_id == 49 and int(caster.get("facing", -1)) == int(target.get("facing", -2)):
		return 100
	return 0

## TKKon hp_damage 参数（kon_editor KON_FIELDS[4]）换算成对“攻击力基础值”的倍率。
static func kon_hp_damage_multiplier(value: int, caster: Dictionary, target: Dictionary, skill_id: int) -> float:
	if value == 0:
		return 1.0
	var atk := maxf(1.0, float(caster.get("atk", 1)))
	if value == -1:
		return 1.0
	if value <= 1000:
		return maxf(0.05, float(value) / atk)
	if value <= 2000:
		return maxf(0.05, float(int(target["hp"]) * (value - 1000) / 100) / atk)
	if value <= 3000:
		return maxf(0.05, (atk + float(value - 2000)) / atk)
	return 1.0 + float(value - 3000) / 100.0

## TKKon hp_restore/mp_restore：1..1000 固定值；>1000 为目标上限的 (值-1000)%。
static func kon_resource_amount(value: int, maximum: int) -> int:
	if value <= 0:
		return 0
	if value > 1000:
		return maximum * (value - 1000) / 100
	return value

## 43E980 §3.1：固定值与等级相关特判。返回叠加在通用伤害上的固定值。
## 天气倍率不在这里：旧「烈陽變枭雄刀再翻倍」已移到证据表并下线，
## 元素倍率统一由全局天气在战斗结算层乘一次。
static func skill_flat_damage(caster: Dictionary, target: Dictionary, skill_id: int) -> int:
	var flat := 0
	var level := int(caster.get("level", 1))
	match skill_id:
		128:
			# 断头斩：(等级+1)/2 × 攻击
			flat += (level + 1) / 2 * int(caster.get("atk", 0))
		58:
			# 五禽功：等级 + 等级²/10
			flat += level + level * level / 10
		45:
			# 逆袭：按施法者已损失生命比例追加 2×基础值×损失比（43E980 §3.2）
			var lost := int(caster["max_hp"]) - int(caster["hp"])
			flat += 2 * int(caster.get("atk", 0)) * lost / maxi(1, int(caster["max_hp"]))
		137:
			# 枭雄刀：目标 HP 未满时追加伤害（旧烈阳变再翻倍已下线，见证据表）
			if int(target["hp"]) < int(target["max_hp"]):
				var target_lost := int(target["max_hp"]) - int(target["hp"])
				var extra := 2 * int(caster.get("atk", 0)) * target_lost / maxi(1, int(target["max_hp"]))
				flat += extra
		53:
			# 冲锋：按本次移动距离增加（_moved_this_turn 记录）
			flat += 40 * int(caster.get("moved_steps", 0))
		50:
			flat += 10
	return flat

## 原版 `43E980` 对彩虹系列（101..106）的**评分加成**。
## `FUN_0042f86c(unit)` 读 `unit+0x8A` 指向的 `0x77CBE0` 表（每项 0x40 字节）的
## 首字段——该字段在 `42234C` 里累加进 `param_2+0x18`（攻击力），
## 即「该技能提供的攻击加成」。下面倍率逐条来自反编译：
##
##   0x65 (101 赤血)  += sVar3
##   0x66 (102 幻橙)  += sVar3 * 4
##   0x67 (103 金曦)  += sVar3 * 7
##   0x68 (104 绿杀)  += sVar3 * 10
##   0x69 (105 蓝断)  += sVar3 * 13
##   0x6A (106 紫破)   = sVar3 << 4        ← **赋值**，不是累加
##
## 101..105 是等差 +3（1/4/7/10/13）；106 特殊：直接把评分替换为 sVar3*16。
## `sVar3 == 0`（无该字段）时按原版 `42F86C` 提前返回 0 处理。
static func ai_score_rainbow_bonus(skill_id: int, skill_attack: int) -> int:
	if skill_attack == 0:
		return 0
	if skill_id == 106:
		return skill_attack << 4
	if skill_id >= 101 and skill_id <= 105:
		return skill_attack * (1 + (skill_id - 101) * 3)
	return 0

## 取 `sVar3`：原版 `42F86C(unit)` 读 `unit+0x8A` 指向的 TKItem 记录的**首字段**，
## 该字段在 `42234C` 里累加进 `+0x18`（攻击力），语义是「这件装备提供的攻击」。
## 复刻端对应 `_weapon_attack()`：装备槽 0 的 TKItem.atk。
## 敌方（无 character）时按 battle_record 的 equip_idx0 取，与 `_weapon_attack` 一致。
static func rainbow_skill_attack(unit: Dictionary, _skill_id: int) -> int:
	var character: Dictionary = unit.get("character", {})
	if not character.is_empty():
		var equipment: Array = character.get("equipment", [])
		if equipment.is_empty() or int(equipment[0]) <= 0:
			return 0
		return int(GameData.item(int(equipment[0])).get("atk", 0))
	var record: Dictionary = unit.get("battle_record", {})
	if record.is_empty():
		return 0
	return int(GameData.item_at_index(int(record.get("equip_idx0", -1))).get("atk", 0))

## 原版 `43E980` 的其余技能专属评分公式。
## 全部照 `tools/TKSSuite/docs/tksexe/sub_43E980_formula_analysis.md` §2 实现
## （该文档由反编译 + 实机验证得出，本项目按其结论推进）：
##
##   56  += 3 * STAT
##   58  += 属性 + 属性² / 10
##   45   HP 未满: += 2 * 基础值 * (maxHP - HP) / maxHP
##   53   byte_9537D5 非零: += byte_9537D5 * 基础值 / 2
##   113  *= 3;  += 目标数 * 基础值 / 3
##   114  = 10 * STAT
##   118  = 3000
##   128  = (属性 + 1) / 2 * STAT
##
## `stat_value` 即 STAT（`42F86C` 读出的技能属性字段）。
## `attribute` 是技能 58/128 用到的「属性」值，由调用方给出（缺失按 0 处理）。
## 返回 -1 表示该技能不走这些分支，调用方保留原基础值。
static func ai_score_skill_branch(skill_id: int, base_score: int, stat_value: int,
		hp: int, max_hp: int, attribute: int, target_count: int,
		byte_9537d5: int) -> int:
	match skill_id:
		56:
			return base_score + 3 * stat_value
		58:
			return base_score + attribute + attribute * attribute / 10
		45:
			if max_hp > 0 and hp < max_hp:
				return base_score + 2 * base_score * (max_hp - hp) / max_hp
			return base_score
		53:
			if byte_9537d5 != 0:
				return base_score + byte_9537d5 * base_score / 2
			return base_score
		113:
			# 先 *3，再加「目标数 * 已放大后的基础值 / 3」
			var tripled := base_score * 3
			return tripled + target_count * tripled / 3
		114:
			return 10 * stat_value
		118:
			return 3000
		128:
			return (attribute + 1) / 2 * stat_value
	return -1

## 原版 `43E980` 的**目标标记伤害倍率**。
##
## 汇编实证（两处都 ×2，故 `9DF7C2` 每单位 2 字节）：
##   `TEST byte ptr [EAX*0x2 + 0x9df7c2], 0x1`
##   `TEST byte ptr [EDX*0x2 + 0x9df7c2], 0x2`
## 语义按 `sub_43E980_formula_analysis.md`：
##   bit0 → 伤害 <<= 2（×4）；bit1 → 伤害 <<= 1（×2）
## 互斥判定（bit0 优先），**不是相加** —— 两者同时置位仍是 ×4。
##
## ## 实机结论（2026-11-16）：这是**死代码**，正常游戏中不会命中
##
## 原版 `4307CC` 的数据流（回读反编译确认）：
## ```c
## local_38 = &DAT_009df7c2;      // short*
## *local_38 = 0;                 // ← 先把这个数组清零
## local_38 = local_38 + 1;
## ...
## local_38 = &DAT_009537fa;      // ← 第 219 行指针**被整个改写**
## *local_3c = local_38[0xcc];    // 此时读的是 0x9537FA + 204*2 = 0x953992
## ```
## 也就是说：`9DF7C2[i]` 先被清 0，之后从 `0x953992` 复制，而该处实测也是 0。
##
## **Win11 实机采样**：战斗待机 / 点「攻」/ 选中敌人 / 点选目标框，
## 四个时刻共 13 次采样，`0x9DF7C2[0..63]` **恒为全 0**。
##
## 因此 `43E980` 的两个 `TEST`/`SHL` 分支永远不命中，本函数仅供文档留存，
## **不应接入 `choose_skill`**。此前关于「语义未定论」的悬案到此关闭：
## 不是字段含义不明，是这个数组在运行时根本没有有效值。
## 详见 `docs/evidence/hardware_verification/A12_dead_code.md`。
static func ai_score_weakness_multiplier(damage: int, flag_byte: int) -> int:
	if flag_byte & 1:
		return damage << 2
	if flag_byte & 2:
		return damage << 1
	return damage

## 原版 `43E980:57-58`：基础值为 -1 时改读**施法者面板值**
## （`word_9D7092[attacker]`，WarPC word 157）。
## 注意与 `kon_hp_damage_multiplier` 的 `value == -1 → 1.0` 不同：
## 那个是**伤害结算**的倍率约定，这里是**评分侧**的面板取值。
## 全表 650 条 TKKon 里有 142 条 `hp_damage == -1`，占比不低，不能忽略。
static func ai_score_panel_base(unit: Dictionary) -> int:
	# 复刻端的面板值即该单位的攻击力字段（原版 word 157 与攻击力 161 相邻，
	# 都属面板读数；这里取 atk，与 `_weapon_attack` 的口径一致）。
	return int(unit.get("atk", 0))

## 基础值是否为「读面板」标记。
static func ai_score_uses_panel_base(base_value: int) -> bool:
	return base_value == -1

## 原版 `43E980:141-154` 的**基础值分级修正**（AI 评分侧，非伤害结算）。
##   base >= 3001 : base = ATK * (base - 3000) / 100 + ATK
##   2001..3000   : base = ATK + base - 2000
##   1001..2000   : base 不变，另记 extra = base - 1000（供后续 HP*extra/100 用）
##   <= 1000      : base 不变
## 返回 [修正后的 base, extra]；extra 为 0 表示无额外项。
## 注意别与 `kon_hp_damage_multiplier` 混淆：那个把同一分级换算成**伤害倍率**，
## 供 4458B0 结算用；本函数服务的是 43E980 的 AI 评分。
static func ai_score_base_tier(base_value: int, attack: int) -> Array:
	if base_value >= 3001:
		return [attack * (base_value - 3000) / 100 + attack, 0]
	if base_value >= 2001:
		return [attack + base_value - 2000, 0]
	if base_value > 1000:
		return [base_value, base_value - 1000]
	return [base_value, 0]

## 原版 `43E980:355-358`：技能 200「必杀一击」/219「刺客豫让」在**评分**里
## 直接当作"能打掉目标当前 HP+1"，即 AI 认为这两招必定击杀。
## 注意这是**评分侧的乐观估计**，不是真实伤害（真实结算仍走 4458B0）。
static func ai_score_instant_kill_value(target_hp: int) -> int:
	return target_hp + 1

## 该技能在评分里是否走"必杀"路径。
static func is_ai_instant_kill_skill(skill_id: int) -> bool:
	return skill_id == 200 or skill_id == 219

## 原版 `43E980:351-353`：目标带 `9E04A4` 标记时，评分伤害翻倍。
static func ai_score_damage_doubled(damage: int, target_has_mark: bool) -> int:
	return damage * 2 if target_has_mark else damage

## 原版 `43E980:35` 的阵营判定：
##   `bVar2 = '\t' < faction[attacker]`   → 攻方 >9 即玩家方
##   同阵营 = `(!bVar2 || faction[target] > 9) && (bVar2 || faction[target] < 10)`
## 化简即「两者同时 >9 或同时 <=9」，与复刻端的 `ally` 布尔等价。
## 保留这个函数是为了让"阵营"这件事有单一定义点，而不是散在各处比较布尔。
static func same_faction(attacker_ally: bool, target_ally: bool) -> bool:
	return attacker_ally == target_ally

static func hero_weapon_kon(character: Dictionary) -> int:
	var equipment: Array = character.get("equipment", [])
	var weapon_type := 0
	if not equipment.is_empty() and int(equipment[0]) > 0:
		weapon_type = int(GameData.item(int(equipment[0])).get("equip_type", 0))
	return int({1: 1, 2: 6, 4: 5, 8: 4, 16: 3, 32: 2}.get(weapon_type, 0))

static func basic_attack_kon_index(unit: Dictionary) -> int:
	var warpc_id := int(unit.get("warpc_id", unit.get("id", -1)))
	var raw: Array = GameData.warpc(warpc_id).get("_raw16", [])
	if warpc_id < 0 or raw.size() <= 525:
		return 0
	var index := int(raw[525])
	if index == 0:
		if warpc_id != 0:
			return 0
		var character: Dictionary = unit.get("character", {})
		if character.is_empty():
			character = GameState.character(0)
		index = hero_weapon_kon(character)
	return index

static func basic_attack_shape(unit: Dictionary) -> Dictionary:
	var index := basic_attack_kon_index(unit)
	if index < 0 or index >= GameData.tkkon_records.size():
		return {}
	return GameData.skill_catalog.kon_shape(GameData.tkkon_records[index])

static func grid_distance(first: Vector2i, second: Vector2i) -> int:
	return absi(first.x - second.x) + absi(first.y - second.y)

static func skill_selectable_units(caster: Dictionary, shape: Dictionary, units: Array) -> Array:
	var result: Array = []
	var radius := int(shape.get("range", 0))
	if radius <= 0 or int(shape.get("cell_type", 0)) == 2:
		return result
	var caster_side := int(caster.get("battle_faction", 100 if bool(caster.get("ally", false)) else 0)) >= 10
	if has_status(caster, 17):
		caster_side = not caster_side
	var faction := int(shape.get("faction", -1))
	for unit: Dictionary in units:
		if not bool(unit.get("alive", false)) or grid_distance(caster["cell"], unit["cell"]) > radius:
			continue
		var unit_side := int(unit.get("battle_faction", 100 if bool(unit.get("ally", false)) else 0)) >= 10
		if faction == 2 or (faction == 1 and unit_side == caster_side) or (faction == 0 and unit_side != caster_side):
			result.append(unit)
	return result

static func skill_selectable_empty_cells(caster: Dictionary, shape: Dictionary, units: Array) -> Array:
	var cells: Array = []
	var radius := int(shape.get("range", 0))
	if radius <= 0 or not bool(shape.get("diamond", false)) or int(shape.get("cell_type", -1)) not in [0, 2]:
		return cells
	var occupied: Dictionary = {}
	for unit: Dictionary in units:
		if bool(unit.get("alive", false)):
			occupied[unit["cell"]] = true
	var origin: Vector2i = caster["cell"]
	for row in range(maxi(0, origin.y - radius), mini(32, origin.y + radius + 1)):
		for column in range(maxi(0, origin.x - radius), mini(32, origin.x + radius + 1)):
			var cell := Vector2i(column, row)
			if grid_distance(origin, cell) <= radius and not occupied.has(cell):
				cells.append(cell)
	return cells

static func skill_effect_targets(caster: Dictionary, center: Dictionary, shape: Dictionary,
		heal: bool, units: Array, terrain: Array, skill_id: int = -1) -> Array:
	if shape.is_empty():
		return [center] if not center.is_empty() else []
	var radius := int(shape.get("aoe_radius", 0))
	var whole := bool(shape.get("whole_field", false))
	var exclude_center := bool(shape.get("exclude_center", false))
	var faction := int(shape.get("faction", -1))
	var caster_faction := int(caster.get("battle_faction", 100 if bool(caster.get("ally", false)) else 0))
	var caster_side := caster_faction >= 10
	if has_status(caster, 17):
		caster_side = not caster_side
	var center_cell: Vector2i = center.get("cell", Vector2i(-1, -1))
	var result: Array = []
	for unit: Dictionary in units:
		if not bool(unit.get("alive", false)):
			continue
		var unit_side := int(unit.get("battle_faction", 100 if bool(unit.get("ally", false)) else 0)) >= 10
		var protected := (int(unit.get("status", 0)) & ((1 << 10) | (1 << 11))) != 0
		var matches := (bool(unit.get("ally", false)) == bool(caster.get("ally", false))) == heal
		if faction >= 0:
			matches = (faction == 0 and (caster_faction == 9 \
				or (unit_side != caster_side and not protected))) \
				or (faction == 1 and unit_side == caster_side) \
				or (faction == 2 and not protected)
		if not matches:
			continue
		var cell: Vector2i = unit["cell"]
		var index := cell.y * 32 + cell.x
		var in_area := whole or exclude_center or center_cell == Vector2i.ZERO
		if not in_area:
			in_area = cell == center_cell or (radius > 0 \
				and grid_distance(center_cell, cell) <= radius \
				and cell.x >= 0 and cell.x < 32 and cell.y >= 0 and cell.y < 32 \
				and (terrain.is_empty() or (index < terrain.size() and int(terrain[index]) == 0)))
		if in_area:
			result.append(unit)
	if not whole and not exclude_center and center_cell != Vector2i.ZERO and skill_id in [60, 178]:
		result.erase(center)
	if exclude_center:
		result.erase(center)
	result.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return first["cell"].y < second["cell"].y \
			or (first["cell"].y == second["cell"].y and first["cell"].x < second["cell"].x))
	return result

## 把复刻端的 `ally` 布尔映射回原版 `9DF761` 的数值口径。
##
## **实机实测**（2026-11-16）：玩家方 = **100**、敌方 = **0**。
## 判定统一用 `> 9`（`43D53C:29` 的 `'\t' < value`），所以 0 与 1 行为等价，
## 但数值口径要与实测一致 —— 探针会按原值断言。
##
## 召唤兽例外：`431094:60` 写 `0x14 = 20`，同样 `> 9` 归入我方。
static func faction_value(is_ally: bool) -> int:
	return 100 if is_ally else 0

## 原版 `43E980:185-232` 的**命中段**（AI 评分侧）。
##
##   if ((9D6C76 & 4) == 0)  hit = 100;          ← 无命中判定，直接满值
##   else:
##     def = 9D709E[target]                      ← 目标防御
##     9E0491[target] ? def -= def*3/10          ← 目标防御 -30%
##     9E0496[target] ? def += def*3/10          ← 目标防御 +30%
##     9E04A7[target] ? def -= def*0xF/100       ← 目标防御 -15%
##     hit = (atk + 50) - def
##     按 9D70BA[attacker] 范围类型递减：
##       2: -5%   3: -15%   4: -25%（用 >>2 实现）   5+: -50%（用 >>1 实现）
##     钳制 10..95
##
## 注意 `9D6C76 & 4` 分支**不钳制**，直接 100。
## `def` 的三处百分比都基于**原始防御**（iVar9），不是累加后的值。
static func ai_score_hit_chance(attack: int, target_def: int, range_type: int,
		has_hit_check: bool = true) -> int:
	if not has_hit_check:
		return 100
	var hit := attack + 50 - target_def
	match range_type:
		2:
			hit -= hit * 5 / 100
		3:
			hit -= hit * 15 / 100
		4:
			# 原版用 >>2 实现 -25%
			hit -= hit >> 2
		_:
			if range_type >= 5:
				hit -= hit >> 1
	return clampi(hit, 10, 95)

## 目标防御的三处掩码修正（`43E980:190-200`），都基于原始防御值。
## 复刻端用状态位表达，参数是三个 bool。
static func ai_score_target_defense(base_def: int, def_down: bool, def_up: bool,
		def_weak: bool) -> int:
	var value := base_def
	if def_down:
		value -= base_def * 3 / 10
	if def_up:
		value += base_def * 3 / 10
	if def_weak:
		value -= base_def * 15 / 100
	return value

## 原版 `43E980` 的**敌我正负号段**（同文档 §5.3）。
##   敌对阵营：v42 = v41 + 命中；非致命 v41 = v42 + 伤害；致命 v41 = v42 + 3*伤害
##   同一阵营：v42 = v41 - 命中；非致命 v41 = v42 - 伤害；致命 v41 = v42 - 3*伤害
##   目标是自己：非致命 -300；致命 -3000
## 注意：命中与伤害是**两个独立增减项**，都会叠加到同一个分数上。
static func ai_score_faction_sign(base_value: int, hit: int, damage: int,
		same_side: bool, is_self: bool, lethal: bool) -> int:
	var value := base_value
	if same_side:
		value -= hit
		value -= damage * 3 if lethal else damage
	else:
		value += hit
		value += damage * 3 if lethal else damage
	if is_self:
		value -= 3000 if lethal else 300
	return value

## 原版 `43E980` 的状态价值只读取施加状态的两个 word：
## `9D6C3C` 使用 0x4EB748/0x4EB772，`9D6C3E` 使用 0x4EB756/0x4EB764。
## TKKon 的 remove_status 字段不参与这段 AI 评分。
const AI_STATUS_ADD_TABLE := [0x1, 0x2, 0x4, 0x8, 0x10, 0x0, 0x0]
const AI_STATUS_ADD_HI_A := [0x1, 0x10, 0x40, 0x80, 0x100, 0x200, 0x800]
const AI_STATUS_ADD_HI_B := [0x2, 0x4, 0x8, 0x20, 0x400, 0x1000, 0x0]
const AI_STATUS_ADD_NEG := [0x20, 0x40, 0x80, 0x100, 0x1000, 0x4000, 0x0]

## `attribute` 取目标单位该技能作用的属性值（原版 `word_9D707E[target]`）。
## `add_mask_lo` / `add_mask_hi` 对应原版 `DAT_009d6c3c` / `DAT_009d6c3e`。
static func ai_score_status_value(attribute: int, add_mask_lo: int, add_mask_hi: int) -> int:
	var value := 0
	for i in 7:
		if (AI_STATUS_ADD_TABLE[i] & add_mask_lo) != 0:
			value += attribute * 2
		if (AI_STATUS_ADD_HI_A[i] & add_mask_hi) != 0:
			value += attribute * 3
		if (AI_STATUS_ADD_HI_B[i] & add_mask_hi) != 0:
			value += attribute * 5
		if (AI_STATUS_ADD_NEG[i] & add_mask_lo) != 0:
			value -= attribute * 3
	if add_mask_lo & 0x2000:
		value += attribute * 5
	if add_mask_hi & 0x2000:
		value -= attribute * 6
	if add_mask_hi & 0x4000:
		value -= attribute * 8
	return value

## 该技能是否属于彩虹系列（评分走 `ai_score_rainbow_bonus` 而非通用 atk_pct 路径）。
static func is_rainbow_skill(skill_id: int) -> bool:
	return skill_id >= 101 and skill_id <= 106

## 原版 `43E980` 的**状态修正段**（该函数被 `4359A4` 唯一调用，属 AI 评分）。
## 注意这与 `stat()` 里的效果侧修正是**两套独立规则**：
##   - 效果侧（stat）：破兵 -30%、蓄力 +30%、虚弱 -15%
##   - AI 评分侧（本函数）：破兵 **-300%**、蓄力 +30%、虚弱 -15%
## 破兵两处系数不同是发行版原样行为，不是笔误；已用 corpus 核对：
##   43E980:163  `if ((&DAT_009e048e)[param_1 * 0x20] != '\0')`
##               `DAT_009d6c58 -= (short)((iVar5 * 0x1e) / 10);`   ← 0x1E/10 = 300%
##   状态字节数组下标 = status_id - 1，故 0x9E048E+0 对应状态 1（破兵）。
## 三个系数的取值快照都在同一次调用开始时取（iVar5 = DAT_009d6c58），
## 因此后一项基于**原始分**而非累加后的值。
static func ai_score_status_adjust(unit: Dictionary, base_score: int) -> int:
	var status := int(unit.get("status", 0))
	var score := base_score
	var snapshot := base_score
	# 原版 43E980:160：`9D6F84 == -3`（迷恋刚结束）评分 +30%。
	# 注意这与伤害侧 4400DC:339 的 +30% 是**同一标记的两处独立加成**，都要实现。
	if int(unit.get("status_source_slot", -1)) == -3:
		score += snapshot * 3 / 10
	if status & (1 << 5):                 # 蓄力：0x9E0493+0 = status 6
		score += snapshot * 3 / 10
	if status & (1 << 0):                 # 破兵：0x9E048E+0 = status 1，-300%
		score -= snapshot * 30 / 10
	if status & (1 << 24):                # 虚弱：0x9E04A6+0 = status 25
		score -= snapshot * 15 / 100
	return score

static func stat(unit: Dictionary, key: String) -> int:
	var value := int(unit.get(key, 1))
	var status := int(unit.get("status", 0))
	# 状态效果表见 状态系统逆向分析与效果说明.md §2.2
	match key:
		"atk":
			var base := value
			if status & (1 << 0):
				value -= base * 3 / 10       # 破兵 -30%
			if status & (1 << 5):
				value += base * 3 / 10       # 蓄力 +30%
			if status & (1 << 24):
				value -= base * 15 / 100     # 虚弱 -15%
			if int(unit.get("pet_attack_down_turns", 0)) > 0:
				value -= base / 5
		"def":
			if status & (1 << 1):
				value = int(value * 0.7)     # 碎甲 -30%
			if status & (1 << 6):
				value = int(value * 1.3)     # 刚体 +30%
			if status & (1 << 24):
				value = int(value * 0.7)     # 虚弱 -30%
			if status & (1 << 28):
				value = int(value * 1.4)     # 迷恋 +40%
		"hit":
			if status & (1 << 2):
				value = int(value * 0.5)     # 昏眩 -50%
			if status & (1 << 7):
				value = int(value * 1.5)     # 集中 +50%
			if status & (1 << 25):
				value = int(value * 0.7)     # 麻痹 -30%
		"eva":
			if status & (1 << 3):
				value = int(value * 0.5)     # 封锁 -50%
			if status & (1 << 8):
				value = int(value * 1.5)     # 云身 +50%
			if status & (1 << 12):
				value = int(value * 1.1)     # 御风 +10%
			if status & (1 << 25):
				value = int(value * 0.7)     # 麻痹 -30%
		"mov":
			if status & (1 << 4):
				value -= 2                    # 羁绊 -2
			if status & (1 << 9):
				value += 2                    # 神行 +2
			var battle_flags := int(unit.get("battle_flags", 0))
			if battle_flags & 0x100:
				value -= 1                    # 锁足
			if battle_flags & 0x200:
				value += 5                    # 缩地
			# 43D0E8 uses a signed byte for the intermediate value.
			value = ((value + 128) & 0xff) - 128
			return clampi(value, 1, 10)
	return maxi(1, value)

static func has_status(unit: Dictionary, bit: int) -> bool:
	return (int(unit["status"]) & (1 << bit)) != 0

## 442D44 stores status IDs in eight slots; empty slots are reused without compaction.
static func status_slots(unit: Dictionary) -> Array:
	var bits := int(unit.get("status", 0))
	var slots: Array = unit.get("status_slots", [])
	if slots.size() != 8:
		slots = [-1, -1, -1, -1, -1, -1, -1, -1]
	for index in 8:
		var bit := int(slots[index])
		if bit < 0 or bit >= 32 or (bits & (1 << bit)) == 0:
			slots[index] = -1
	for bit in 32:
		if (bits & (1 << bit)) != 0 and not slots.has(bit):
			var empty := slots.find(-1)
			if empty < 0:
				break
			slots[empty] = bit
	if bits != 0 or unit.has("status_slots"):
		unit["status_slots"] = slots
	return slots

## 单位记录 +0xA8..+0xAE（4 个 WORD，0xFFFF = 空槽）＝「装备技能槽」。
##
## 依据（均为 game_restored.exe 反编译）：
##  * `0042234C`（重算面板数值）先按装备逐件加固定值，然后把这 4 个槽逐个交给
##    `00422BBC` 结算加成：type1 按 hp/mp/攻/防/命/闪/速 的百分比、type3 按移动
##    （回氣系列 mp_move）。槽偏移就是 `param_2 + 0xA8 / +0xAA / +0xAC / +0xAE`。
##  * 同一个 `param_2`（= 单位基址 0x9D707A）下，`00437664` 的 `'d'`（己方）分支
##    从 `&DAT_009d7122` 起按 2 字节步进读 4 条，正是这 4 个槽。
##  * 重制版对应数据：`WarPC[84..87]` → `character.skill_slots[2..5]`，与
##    `CharacterStats.apply_equipment_stats()` 里交给 422BBC 的那 4 个槽完全一致。
##
## 只在显示侧消费：本函数不参与数值结算（结算仍在 CharacterStats）。
## 返回长度固定 4 的数组，空槽为 -1，顺序即原版槽顺序（HUD 的填充顺序）。
static func effect_skills(unit: Dictionary) -> Array:
	if unit.has("effect_skills"):
		var explicit: Array = unit["effect_skills"]
		var listed: Array = []
		for index in 4:
			listed.append(int(explicit[index]) if index < explicit.size() else -1)
		return listed
	var slots: Array = unit.get("character", {}).get("skill_slots", []) if unit.has("character") else []
	var result: Array = []
	for index in range(2, 6):
		result.append(int(slots[index]) if index < slots.size() else -1)
	return result

static func add_status(unit: Dictionary, bits: int, turns: int, allow_mirror: bool = false) -> int:
	if not allow_mirror and has_status(unit, 29):
		return 0
	# 兼容直接施加状态的调用；概率判定由 apply_skill_status 处理。
	var immunity := int(unit.get("immunity", 0))
	if immunity != 0:
		bits &= ~immunity
		if bits == 0:
			return 0
	var slots := status_slots(unit)
	var accepted := 0
	for bit in 32:
		if bits & (1 << bit):
			if not slots.has(bit):
				var empty := slots.find(-1)
				if empty < 0:
					continue
				slots[empty] = bit
			accepted |= 1 << bit
			unit["status"] = int(unit["status"]) | (1 << bit)
			unit["status_turns"][bit] = turns
	unit["status_slots"] = slots
	return accepted

## 442D44 loads the duration byte for each status from 4EB790.
static func add_original_status(unit: Dictionary, bits: int, allow_mirror: bool = false) -> int:
	var accepted := add_status(unit, bits, 0, allow_mirror)
	for bit in STATUS_DURATIONS.size():
		if accepted & (1 << bit):
			# 统一表用 0xFFFF 表示无限；复刻端内部沿用 -1 语义
			var duration := int(STATUS_DURATIONS[bit])
			unit["status_turns"][bit] = -1 if duration == 0xFFFF else duration
	return accepted

## 442D44, as called by the 4400DC status queue (param_3=0, param_5=1).
static func apply_skill_status(unit: Dictionary, bits: int, rng: TksRandom, source_slot: int, item_id: int = -1, explicit_probability: int = 0) -> int:
	var allow_mirror := item_id == 115
	if int(unit.get("hp", 0)) <= 0 or (has_status(unit, 29) and not allow_mirror):
		return 0
	var resistances: Array = unit.get("status_resistances", [])
	var power := int(unit.get("enemy_power", 0)) & 0xff
	if power >= 128:
		power -= 256
	var accepted := 0
	for bit in 32:
		if (bits & (1 << bit)) == 0:
			continue
		var resistance := int(resistances[bit]) if bit < resistances.size() else (100 if int(unit.get("immunity", 0)) & (1 << bit) else 0)
		if resistance == 100:
			continue
		var item_index := int(GameData.item(item_id).get("index", -1)) if item_id >= 0 else -1
		var item_path := item_index > 0 and item_id not in [8071, 8089]
		var threshold := (20 if resistance == 75 else (40 if resistance == 50 else 85)) if item_path else (25 if resistance == 75 else (50 if resistance == 50 else 100))
		if explicit_probability > 0:
			threshold = explicit_probability
		if power > 1 and bit in [13, 16, 17, 19, 28]:
			if power == 2:
				threshold = 15
			elif power == 3:
				threshold = 5
			else:
				continue
		if bit in [16, 28] and explicit_probability == 0 and int(unit.get("status_source_slot", -1)) <= -2:
			continue
		if rng.randi_range(0, 99) <= threshold:
			var applied := add_original_status(unit, 1 << bit, allow_mirror)
			accepted |= applied
			if applied != 0 and bit in [16, 28] and source_slot >= 0:
				unit["status_source_slot"] = source_slot
	return accepted

static func remove_status(unit: Dictionary, bits: int) -> void:
	var removed := int(unit.get("status", 0)) & bits
	unit["status"] = int(unit.get("status", 0)) & ~bits
	var turns: Dictionary = unit.get("status_turns", {})
	for bit in 32:
		if bits & (1 << bit):
			turns.erase(bit)
	if removed & ((1 << 16) | (1 << 28)) and (int(unit["status"]) & ((1 << 16) | (1 << 28))) == 0:
		unit["status_source_slot"] = -1
	if unit.has("status_slots"):
		status_slots(unit)

## ===== 精算（荀彧专属三段式技能，180..192）=====
##
## 原版 447DAC:136 把技能 180 当作**选择器**：选中后进入 `FUN_00447BA8`，
## 该函数按段号取技能区间：
##    段 0 → 181..184（精算目标）
##    段 1 → 185..188（精算基数：3 / 5 / 7 / 11）
##    段 2 → 189..192（精算结果：冰冻 / 燃烧 / 治愈 / 解除状态）
## 即 `sVar4 = param_1 * 4 + 0xB5`，四选一推进三段。
##
## 命中判定在 `442B48`：把每个单位的**精算目标值**除以**基数**，
## **只有整除的才命中**（余数非 0 直接排除）：
##   ```c
##   if (DAT_009e095c == 0xb5) {            // 181 生命
##       v = HP / base;
##       if (HP % base != 0) local_12 = -1; // 排除
##   }
##   ```
## 四种目标：
##   181 生命 `HP / base`、182 内力 `MP / base`、
##   183 距离 `|dx|+|dy| / base`（距离 0 即自身，直接排除）、
##   184 等级 `level / base`
##
## 命中的单位依次写入目标列表（`9D6FA4`），再执行所选「精算结果」。

## 三段的技能区间起点与长度（每段 4 个）
const JINGSUAN_TARGET_BASE := 181   # 精算目标 181..184
const JINGSUAN_BASE_BASE := 185     # 精算基数 185..188
const JINGSUAN_RESULT_BASE := 189   # 精算结果 189..192

## 精算基数的实际数值（185→3、186→5、187→7、188→11）
const JINGSUAN_BASE_VALUES := {185: 3, 186: 5, 187: 7, 188: 11}

## 精算结果对应的状态位（189 冰冻 bit23、190 燃烧 bit22、192 解除状态）
const JINGSUAN_RESULT_STATUS := {189: 1 << 23, 190: 1 << 22}

## 把技能 ID 归到三段中的哪一段；不是精算技能返回 -1。
static func jingsuan_segment(skill_id: int) -> int:
	if skill_id >= JINGSUAN_TARGET_BASE and skill_id <= JINGSUAN_TARGET_BASE + 3:
		return 0
	if skill_id >= JINGSUAN_BASE_BASE and skill_id <= JINGSUAN_BASE_BASE + 3:
		return 1
	if skill_id >= JINGSUAN_RESULT_BASE and skill_id <= JINGSUAN_RESULT_BASE + 3:
		return 2
	return -1

## 取精算基数数值；非基数技能返回 0。
static func jingsuan_base_value(skill_id: int) -> int:
	return int(JINGSUAN_BASE_VALUES.get(skill_id, 0))

## 判定某单位是否命中精算（原版 442B48 的整除语义）。
##
## `target_skill` 是 181..184 之一，`base_value` 是 3/5/7/11。
## 返回 `{"hit": bool, "value": int}`，`value` 是除出来的商
## （原版会把它写进 `pcVar1`，但后续主要用 hit/排除）。
static func jingsuan_matches(
		unit: Dictionary,
		caster_cell: Vector2i,
		target_skill: int,
		base_value: int
	) -> Dictionary:
	if base_value <= 0:
		return {"hit": false, "value": 0}
	var raw := 0
	match target_skill:
		JINGSUAN_TARGET_BASE:                 # 181 生命
			raw = int(unit.get("hp", 0))
		JINGSUAN_TARGET_BASE + 1:             # 182 内力
			raw = int(unit.get("mp", 0))
		JINGSUAN_TARGET_BASE + 2:             # 183 距离
			var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
			raw = absi(cell.x - caster_cell.x) + absi(cell.y - caster_cell.y)
			# 原版：距离为 0 直接排除（自己不算命中）
			if raw == 0:
				return {"hit": false, "value": 0}
		JINGSUAN_TARGET_BASE + 3:             # 184 等级
			raw = int(unit.get("level", 0))
		_:
			return {"hit": false, "value": 0}
	# 整除才命中：余数非 0（含 raw 为 0）全部排除
	if raw == 0 or raw % base_value != 0:
		return {"hit": false, "value": 0}
	return {"hit": true, "value": raw / base_value}

## 把一段精算选择展开成 4 个候选技能 ID。
static func jingsuan_choices(segment: int) -> Array:
	var base := JINGSUAN_TARGET_BASE
	if segment == 1:
		base = JINGSUAN_BASE_BASE
	elif segment == 2:
		base = JINGSUAN_RESULT_BASE
	elif segment != 0:
		return []
	var result: Array = []
	for offset in 4:
		result.append(base + offset)
	return result

static func status_label(bits: int) -> String:
	for bit in STATUS_NAMES.size():
		if bits & (1 << bit) != 0:
			return STATUS_NAMES[bit]
	return "状态"

static func skip_turn(unit: Dictionary) -> bool:
	# 定身 19 / 冰冻 23 / 沈睡 26 完全无法行动
	return has_status(unit, 19) or has_status(unit, 23) or has_status(unit, 26)

static func tick_statuses(unit: Dictionary) -> void:
	if not bool(unit["alive"]):
		return
	var turns: Dictionary = unit["status_turns"]
	var expired: Array = []
	for bit in turns.keys():
		var remaining := int(turns[bit])
		if remaining > 0:
			remaining -= 1
			turns[bit] = remaining
		if remaining == 0:
			expired.append(bit)
	for bit in expired:
		remove_status(unit, 1 << int(bit))
		if int(bit) == 28 and (int(unit["status"]) & ((1 << 16) | (1 << 28))) == 0:
			unit["status_source_slot"] = -3
