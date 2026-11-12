class_name BattleRules
extends RefCounted
## 战斗数值与状态规则：不持有场景或 UI，也不自行创建随机源。
## 原版依据沿用 BattleScene：4302D8 成长、43292C 时序、43E980/4400DC 伤害与状态。
## 只移动既有算法；整数除法、分支顺序、随机调用顺序均保持原样。

const WEATHER_BOOST := {
	1: [70, 33, 41, 136],   # 烈阳变：火箭/火焰术/熔岩术/修罗刀
	2: [42, 34],            # 暴雨变：海啸术/洪水术
	4: [37, 40],            # 冰雪/毒气
}

const SKILL_EXTRA_HITS := {50: 2, 81: 3, 126: 4}   # 连击 / 连续射击 / 龙战于野

const SKILL_DAMAGE_SCALE := {
	101: 1.0, 102: 4.0, 103: 7.0, 104: 10.0, 105: 13.0, 106: 16.0,
	113: 3.0, 114: 10.0, 56: 3.0,
	136: 1.5,             # 修罗刀：43E980:277 "额外 50% 伤害"
}

const SKILL_FLAT_DAMAGE := {118: 3000}

const STATUS_NAMES := [
	"破兵", "碎甲", "昏眩", "封锁", "羁绊", "蓄力", "刚体", "集中",
	"云身", "神行", "无视", "伪装", "御风", "死战", "连计", "连计",
	"误导", "混乱", "禁制", "定身", "诅咒", "封印", "燃烧", "冰冻",
	"虚弱", "麻痹", "沈睡", "中毒", "迷恋", "明镜", "针灸",
]

static func scaled_enemy_stats(record: Dictionary, level: int) -> Dictionary:
	# 原版 4302D8 从 WarPC Lv1 属性起步成长。注意：敌方记录的 *_base 字段为 0，
	# 只有 *_cur 有值（raw[12]/[14]/[16]/[18]/[20]），必须优先取 cur。
	var hp := maxi(1, maxi(int(record.get("hp_max", 0)), int(record.get("cur_hp", 0))))
	var mp := maxi(0, maxi(int(record.get("mp_max", 0)), int(record.get("cur_mp", 0))))
	var atk := maxi(1, int(record.get("atk_cur", 0)))
	var defense := maxi(1, int(record.get("def_cur", 0)))
	var hit := maxi(1, int(record.get("hit_cur", 0)))
	var eva := maxi(1, int(record.get("eva_cur", 0)))
	var spd := maxi(1, int(record.get("spd_cur", 0)))
	var luk := maxi(1, int(record.get("luk_cur", 0)))
	# 原版 4302D8 的成长循环对 Lv1 单位也至少执行一次基础值还原；
	# 记录里 Lv1 的 hp_max 有时为 0（只有 cur），此时直接用 cur_hp。
	if hp <= 1:
		hp = maxi(1, int(record.get("cur_hp", 1)))
	var early := maxi(1, int(record.get("growth_early", 27)))
	var mid := maxi(1, int(record.get("growth_mid", 24)))
	var late := maxi(1, int(record.get("growth_late", 21)))
	for i in range(1, clampi(level, 1, 60)):
		var divisor := early
		if i >= 41:
			divisor = late
		elif i >= 21:
			divisor = mid
		hp += hp / divisor + 1
		mp += mp / divisor + 1
		atk += atk / divisor + 1
		defense += defense / divisor + 1
		hit += hit / divisor + 1
		eva += eva / divisor + 1
		spd += 1
	return {
		"hp": mini(hp, 20000),
		"mp": mini(mp, 20000),
		"atk": mini(atk, 9999),
		"def": mini(defense, 9999),
		"hit": mini(hit, 9999),
		"eva": mini(eva, 9999),
		"spd": mini(spd, 100),
		"luk": mini(luk, 9999),
		"mov": clampi(int(record.get("mov_base", 3)), 1, 10),
	}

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

## 禁制(18) 禁指令技(type0)；封印(21) 禁仙术/方术/异术三页。
static func usable_skills(unit: Dictionary) -> Array:
	var sealed := has_status(unit, 21)
	var forbidden := has_status(unit, 18)
	var result: Array = []
	for skill_id in unit.get("skills", []):
		var record := GameData.skill(int(skill_id))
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
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return 0
	return GameData.character_passive_value(character, kind, "chance", 0)

static func passive_value(unit: Dictionary, kind: String, field: String, fallback: int = 0) -> int:
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return fallback
	return GameData.character_passive_value(character, kind, field, fallback)

static func has_passive(unit: Dictionary, kind: String) -> bool:
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return false
	return GameData.character_has_passive(character, kind)

## 原版 4400DC:case 0xf3（战斗技能243“十八啦”）：
## 452AC0(9) 返回0..8；加3后小于4写入0，否则写入40..110。
## 这里返回的是事务中的临时基础值，不是最终掉血，也不调用赌博小游戏42A690。
static func eighteen_transaction(rng: RandomNumberGenerator, restored_hp_damage: int) -> Dictionary:
	var roll := rng.randi_range(0, 8)
	var rolled_value := roll + 3
	var temporary_hp_damage := 0 if rolled_value < 4 else rolled_value * 10
	return {
		"roll": roll,
		"temporary_hp_damage": temporary_hp_damage,
		"restored_hp_damage": restored_hp_damage,
	}

## 固定基础值经过公共效果事务时，exec_flags bit2=0 表示法术路径：
## 命中率为必中，数值再交给目标的法术减免；bit2=1 才进入物理命中判定。
static func resolve_fixed_effect_damage(
		attacker: Dictionary,
		target: Dictionary,
		base_damage: int,
		rng: RandomNumberGenerator,
		exec_flags: int = 0
	) -> int:
	if base_damage <= 0:
		return 0
	if (exec_flags & 4) != 0:
		var hit_chance := clampi(50 + stat(attacker, "hit") - stat(target, "eva"), 10, 95)
		if rng.randi_range(1, 100) > hit_chance:
			return -1
	var damage := maxi(1, base_damage)
	if has_status(target, 22):
		damage *= 2
	return damage

static func roll_damage(attacker: Dictionary, target: Dictionary, multiplier: float, rng: RandomNumberGenerator) -> int:
	var hit_chance := clampi(50 + stat(attacker, "hit") - stat(target, "eva"), 10, 95)
	if rng.randi_range(1, 100) > hit_chance:
		return -1
	var atk := float(maxi(1, stat(attacker, "atk")))
	var defense := float(maxi(1, stat(target, "def")))
	if bool(target.get("defending", false)):
		defense *= 1.6
	var low := atk * atk / (atk + 3.0 * defense)
	var high := atk * atk / (atk + 2.0 * defense)
	var damage := int(low) + rng.randi_range(0, maxi(1, int(high - low) + 1))
	damage = maxi(1, int(float(damage) * multiplier))
	if has_status(target, 22):
		damage *= 2
	return damage

## 原版 4400DC asm 1372-1567：术法类伤害按目标 magic_def 减免（type>=2 或 TKKon 非法执行标志）。
static func reduce_magic_damage(target: Dictionary, damage: int) -> int:
	var reduce := clampi(int(target.get("magic_def", 0)), 0, 100)
	if reduce <= 0:
		return damage
	return maxi(1, damage * (100 - reduce) / 100)

static func weather_skill_multiplier(skill_id: int, weather_state: int) -> float:
	var boosted: Array = WEATHER_BOOST.get(weather_state, [])
	return 2.0 if boosted.has(skill_id) else 1.0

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
		return maxi(1, maximum * (value - 1000) / 100)
	return value

## 43E980 §3.1：固定值与等级相关特判。返回叠加在通用伤害上的固定值。
static func skill_flat_damage(caster: Dictionary, target: Dictionary, skill_id: int, weather_state: int) -> int:
	var flat := int(SKILL_FLAT_DAMAGE.get(skill_id, 0))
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
		70, 137:
			# 枭雄刀/掌：目标 HP 未满时追加 2×基础值×(maxHP-HP)/maxHP，烈阳变再翻倍（43E980）
			if int(target["hp"]) < int(target["max_hp"]):
				var target_lost := int(target["max_hp"]) - int(target["hp"])
				var extra := 2 * int(caster.get("atk", 0)) * target_lost / maxi(1, int(target["max_hp"]))
				if weather_state == 1:
					extra *= 2
				flat += extra
		49:
			# 背击：从背后命中 +100（facing 相差 2 视为背向）
			if absi(int(caster.get("facing", 0)) - int(target.get("facing", 0))) == 2:
				flat += 100
		53:
			# 冲锋：按本次移动距离增加（_moved_this_turn 记录）
			flat += 40 * int(caster.get("moved_steps", 0))
		50:
			flat += 10
	return flat

static func stat(unit: Dictionary, key: String) -> int:
	var value := int(unit.get(key, 1))
	var status := int(unit.get("status", 0))
	# 状态效果表见 状态系统逆向分析与效果说明.md §2.2
	match key:
		"atk":
			if status & (1 << 0):
				value = int(value * 0.7)     # 破兵 -30%
			if status & (1 << 5):
				value = int(value * 1.3)     # 蓄力 +30%
			if status & (1 << 24):
				value = int(value * 0.7)     # 虚弱 -30%
			if status & (1 << 28):
				value = int(value * 1.3)     # 迷恋解除后 +30%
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
	return maxi(1, value)

static func has_status(unit: Dictionary, bit: int) -> bool:
	return (int(unit["status"]) & (1 << bit)) != 0

static func add_status(unit: Dictionary, bits: int, turns: int) -> void:
	if has_status(unit, 29):
		return
	# TKSkill [34]/[35] 状态抗性掩码：对应 bit 的角色免疫该状态（422BBC）。
	var immunity := int(unit.get("immunity", 0))
	if immunity != 0:
		bits &= ~immunity
		if bits == 0:
			return
	unit["status"] = int(unit["status"]) | bits
	for bit in 31:
		if bits & (1 << bit):
			unit["status_turns"][bit] = turns

static func status_label(bits: int) -> String:
	for bit in 31:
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
		turns[bit] = int(turns[bit]) - 1
		if int(turns[bit]) <= 0:
			expired.append(bit)
	for bit in expired:
		turns.erase(bit)
		unit["status"] = int(unit["status"]) & ~(1 << int(bit))
