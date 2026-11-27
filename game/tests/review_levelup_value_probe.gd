extends Node
## 升级后属性增量的实际数值验证。
##
## 前面 `review_char_growth_probe` 验证的是**公式形状**（源码里写法对不对），
## 这里验证**实际执行结果**：真的调用 `level_up` / `gain_exp`，
## 看每个字段加了多少。
##
## 用真实角色数据（char0：hp55 mp30 atk24 def18 hit25 eva20 spd52，
## growth_early=25）推导期望值：
##
## ```
## 等级 1 < 21 → divisor = growth_early = 25
## hp  = 55/25 + 55 + 1 = 2 + 56 = 58
## mp  = 30/25 + 30 + 1 = 1 + 31 = 32
## atk = 24/25 + 24 + 1 = 0 + 25 = 25
## def = 18/25 + 18 + 1 = 0 + 19 = 19
## hit = 25/25 + 25 + 1 = 1 + 26 = 27
## eva = 20/25 + 20 + 1 = 0 + 21 = 21
## spd = 52 + 1 = 53
## ```
##
## 注意 int 除法向零截断，所以 24/25 = 0 而不是 1。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("LEVELUP_VALUE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _make_character() -> Dictionary:
	# 注意：level_up 本身不依赖这些字段，但 gain_exp 末尾会调
	# apply_equipment_stats，后者读 base_luk/max_* 等，缺字段会报错。
	# 这里按真实角色结构补全，避免把"缺字段"误判成"成长公式错"。
	return {
		"level": 1,
		"base_hp": 55, "base_mp": 30,
		"base_atk": 24, "base_def": 18, "base_hit": 25,
		"base_eva": 20, "base_spd": 52, "base_luk": 45,
		"base_mov": 2, "base_wis": 50,
		"max_hp": 55, "max_mp": 30, "hp": 55, "mp": 30,
		"max_atk": 24, "max_def": 18, "max_hit": 25,
		"max_eva": 20, "max_spd": 52, "max_luk": 45,
		"max_mov": 2, "max_wis": 50,
		"growth_early": 25, "growth_mid": 25, "growth_late": 30,
		"exp": 0, "exp_next": 100,
		"status": 0, "equipment": [], "passives": [],
	}

func _run() -> void:
	# **关键**：CharacterStats 的 level_up/gain_exp 是**非静态**方法，
	# 且构造函数要 3 个依赖（见 `_init`）。写成 `CharacterStats.level_up(x)`
	# 是解析期错误 —— 脚本加载失败、整个探针不执行，
	# 表现成"卡住"或"静默不生效"，很容易误判成逻辑问题。
	# 正确构造与 GameState:1321 一致。
	var skills := CharacterSkills.new(GameData.skill_catalog, GameData.item)
	var stats := CharacterStats.new(GameData.item, GameData.skill_catalog, skills)
	_check("stats_instance_created", stats != null)

	# ---- 1. 单次升级的实际增量 ----
	var character := _make_character()
	# 诊断：确认 Dictionary 属性读写行为
	stats.level_up(character)
	_check("level_becomes_2", int(character["level"]), 2)
	_check("hp_55_to_58", int(character["base_hp"]), 58)
	_check("mp_30_to_32", int(character["base_mp"]), 32)
	_check("atk_24_to_25", int(character["base_atk"]), 25)
	_check("def_18_to_19", int(character["base_def"]), 19)
	_check("hit_25_to_27", int(character["base_hit"]), 27)
	_check("eva_20_to_21", int(character["base_eva"]), 21)
	_check("spd_52_to_53", int(character["base_spd"]), 53)
	# 经验公式：2*2*8 + 92 = 124
	_check("exp_next_124", int(character["exp_next"]), 124)

	# ---- 2. 逐级升级到 20 级，验证分段边界 ----
	# 19 级时仍用 growth_early，升到 20 级后下一次改用 growth_mid
	var climb := _make_character()
	for i in 19:
		stats.level_up(climb)
	_check("climbed_to_20", int(climb["level"]), 20)
	var hp_at_20 := int(climb["base_hp"])
	# 再升一级：20 < 21，仍用 early
	stats.level_up(climb)
	_check("level_21_after", int(climb["level"]), 21)
	# 21 级这级用的是 early（因为判定在升级前，level=20 时 < 21）
	var expect_21 := hp_at_20 + hp_at_20 / 25 + 1
	_check("level21_uses_early", int(climb["base_hp"]), expect_21)
	# 再升一级：此时 level=21，改用 mid
	var hp_at_21 := int(climb["base_hp"])
	stats.level_up(climb)
	var expect_22 := hp_at_21 + hp_at_21 / 25 + 1   # mid 也是 25，数值相同
	_check("level22_value", int(climb["base_hp"]), expect_22)

	# ---- 3. 速度每级只 +1 ----
	var speed_climb := _make_character()
	for i in 10:
		stats.level_up(speed_climb)
	_check("spd_10_levels", int(speed_climb["base_spd"]), 52 + 10)

	# ---- 4. 速度封顶 100 ----
	var fast := _make_character()
	fast["base_spd"] = 99
	stats.level_up(fast)
	_check("spd_99_to_100", int(fast["base_spd"]), 100)
	stats.level_up(fast)
	_check("spd_capped_at_100", int(fast["base_spd"]), 100)

	# ---- 5. hp/mp 封顶 9999 ----
	var huge := _make_character()
	huge["base_hp"] = 9990
	huge["base_mp"] = 9990
	stats.level_up(huge)
	_check("hp_capped_9999", int(huge["base_hp"]), 9999)
	_check("mp_capped_9999", int(huge["base_mp"]), 9999)

	# ---- 6. gain_exp 多级连升 ----
	var gainer := _make_character()
	# 1 级需要 100，2 级需要 124，合计 224 → 一次给 224 应升 2 级
	var levels: int = stats.gain_exp(gainer, 224)
	_check("two_levels_from_224", int(levels), 2)
	_check("level_3_after", int(gainer["level"]), 3)

	# ---- 7. 60 级上限：给超量经验也只到 60 ----
	var capped := _make_character()
	capped["level"] = 59
	capped["base_hp"] = 1000
	var max_levels: int = stats.gain_exp(capped, 99999999)
	_check("stops_at_60", int(capped["level"]), 60)
	_check("leveled_once", int(max_levels), 1)

	# 已经 60 级时再给经验不再升级
	var at_cap := _make_character()
	at_cap["level"] = 60
	at_cap["base_hp"] = 2000
	var no_levels: int = stats.gain_exp(at_cap, 99999999)
	_check("no_level_at_60", int(no_levels), 0)
	_check("hp_unchanged_at_cap", int(at_cap["base_hp"]), 2000)

	# ---- 8. 装备加成不参与成长（避免复利）----
	# 成长只动 base_*，max_* 由 apply_equipment_stats 重算
	var equipped := _make_character()
	equipped["max_hp"] = 999      # 模拟已有装备加成
	equipped["max_atk"] = 999
	if not equipped.has("max_mp"):
		equipped["max_mp"] = 999
	stats.level_up(equipped)
	# base 按公式走，不会把 max 的 999 吃进来
	_check("base_unaffected_by_max", int(equipped["base_hp"]), 58)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
