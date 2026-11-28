extends Node
## A12：破兵在 **AI 评分侧** 的系数是 -300%，与效果侧的 -30% 不同。
##
## 台账原先把这条列为「已知差异」并保留开放状态。现在有 corpus 依据：
##
##   43E980 被 4359A4 **唯一调用**，而 4359A4 又被 436678（目标选择）和
##   435D68 调用 —— 也就是说 43E980 属于 AI 评分链，不是伤害结算。
##
##   43E980:163
##     if ((&DAT_009e048e)[param_1 * 0x20] != '\0')
##       DAT_009d6c58 -= (short)((iVar5 * 0x1e) / 10);    ← 0x1E/10 = 300%
##
##   0x9E048E 是按「状态 ID - 1」索引的字节数组（见 4326CC：
##   (&DAT_009e048e)[sVar2 + iVar1]，sVar2 = 状态ID - 1），
##   所以 +0 就是状态 1 = 破兵，与 STATUS_NAMES[0] 对得上。
##
##   同段还有：+0x05 → 0x9E0493 → 状态 6 蓄力 +30%
##             +0x18 → 0x9E04A6 → 状态 25 虚弱 -15%
##   三个系数都基于**同一次快照** iVar5 = DAT_009d6c58（非累加后值）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A12_AI_SCORE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 状态位与 ID 对得上 ----
	_check("status_0_is_break_army", BattleRules.STATUS_NAMES[0], "破兵")
	_check("status_5_is_charge", BattleRules.STATUS_NAMES[5], "蓄力")
	_check("status_24_is_weak", BattleRules.STATUS_NAMES[24], "虚弱")

	# ---- 2. 效果侧仍是 -30%（不能被这次改动带跑）----
	var broken_unit := {"status": 1 << 0, "atk": 1000}
	_check("effect_side_still_minus_30pct", BattleRules.stat(broken_unit, "atk"), 700)

	# ---- 3. AI 评分侧 -300% ----
	# base 1000 -> 1000 - 1000*30/10 = 1000 - 3000 = -2000
	_check("ai_side_break_army_minus_300pct",
		BattleRules.ai_score_status_adjust(broken_unit, 1000), -2000)
	# 与效果侧必须是不同结果（这就是 A12 的核心）
	_check("ai_differs_from_effect",
		BattleRules.ai_score_status_adjust(broken_unit, 1000) != BattleRules.stat(broken_unit, "atk"))

	# ---- 4. 蓄力 +30% ----
	var charged := {"status": 1 << 5, "atk": 1000}
	_check("ai_side_charge_plus_30pct",
		BattleRules.ai_score_status_adjust(charged, 1000), 1300)
	_check("effect_side_charge_plus_30pct", BattleRules.stat(charged, "atk"), 1300)

	# ---- 5. 虚弱 -15%（AI 侧）----
	var weak := {"status": 1 << 24, "atk": 1000}
	_check("ai_side_weak_minus_15pct",
		BattleRules.ai_score_status_adjust(weak, 1000), 850)

	# ---- 6. 无状态不动 ----
	_check("no_status_unchanged",
		BattleRules.ai_score_status_adjust({"status": 0}, 1234), 1234)

	# ---- 7. 基于同一次快照，不是累加后值 ----
	# 破兵+蓄力同时：1000 + 300 - 3000 = -1700（若基于累加值会是别的数）
	var both := {"status": (1 << 0) | (1 << 5), "atk": 1000}
	_check("ai_uses_single_snapshot",
		BattleRules.ai_score_status_adjust(both, 1000), -1700)

	# ---- 8. 接线：choose_skill 必须过这个函数 ----
	var src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("choose_skill_calls_adjust",
		src.contains("BattleRules.ai_score_status_adjust(unit, int(tiered[0]))"))
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("rules_defines_adjust",
		rules.contains("static func ai_score_status_adjust"))
	# 系数常量必须精确（0x1E/10 = 30/10）
	_check("constant_30_for_300pct", rules.contains("snapshot * 30 / 10"))
	_check("constant_3_for_30pct", rules.contains("snapshot * 3 / 10"))
	_check("constant_15_for_15pct", rules.contains("snapshot * 15 / 100"))

	# ---- 9. 彩虹系列评分分支 ----
	_run_rainbow_checks()

	# ---- 10. 其余技能专属评分公式 ----
	_run_skill_branch_checks()

	# ---- 11. 平手 50% 随机替换 ----
	_run_tie_checks()

	# ---- 12. 命中/敌我/状态价值三段 ----
	_run_score_model_checks()

	# ---- 13. 必杀评分与翻倍 ----
	_run_instant_kill_checks()

	# ---- 14. 基础值分级 ----
	_run_base_tier_checks()

	# ---- 15. 基础值 -1 = 读面板 ----
	_run_panel_base_checks()

	# ---- 16. 弱点标记倍率 ----
	_run_weakness_checks()

## 彩虹系列（101..106）在 43E980 里有独立评分分支，倍率 1/4/7/10/13，
## 106 例外：直接把评分替换成 sVar3 << 4（赋值而非累加）。
func _run_rainbow_checks() -> void:
	var R := BattleRules
	_check("rainbow_101_factor_1", R.ai_score_rainbow_bonus(101, 100), 100)
	_check("rainbow_102_factor_4", R.ai_score_rainbow_bonus(102, 100), 400)
	_check("rainbow_103_factor_7", R.ai_score_rainbow_bonus(103, 100), 700)
	_check("rainbow_104_factor_10", R.ai_score_rainbow_bonus(104, 100), 1000)
	_check("rainbow_105_factor_13", R.ai_score_rainbow_bonus(105, 100), 1300)
	# 106 是 << 4 = *16，且语义是"替换"不是"相加"，由调用方处理
	_check("rainbow_106_shift_4", R.ai_score_rainbow_bonus(106, 100), 1600)
	# 非彩虹技能返回 0
	_check("non_rainbow_returns_0", R.ai_score_rainbow_bonus(50, 100), 0)
	# sVar3 == 0 时原版 42F86C 提前返回 0，所有倍率都应为 0
	_check("zero_attack_101", R.ai_score_rainbow_bonus(101, 0), 0)
	_check("zero_attack_106", R.ai_score_rainbow_bonus(106, 0), 0)
	# 等差 +3 的规律
	var ok_arith := true
	for i in range(101, 106):
		if R.ai_score_rainbow_bonus(i, 1) != 1 + (i - 101) * 3:
			ok_arith = false
	_check("rainbow_arithmetic_step_3", ok_arith)
	# 归属判定
	_check("skill_101_is_rainbow", R.is_rainbow_skill(101))
	_check("skill_106_is_rainbow", R.is_rainbow_skill(106))
	_check("skill_100_not_rainbow", R.is_rainbow_skill(100), false)
	_check("skill_107_not_rainbow", R.is_rainbow_skill(107), false)

## 其余技能专属评分公式（sub_43E980_formula_analysis.md §2）。
func _run_skill_branch_checks() -> void:
	var R := BattleRules
	# 56: += 3*STAT
	_check("skill56_plus_3stat", R.ai_score_skill_branch(56, 100, 10, 50, 100, 0, 1, 0), 130)
	# 58: += 属性 + 属性²/10
	# attribute=20 → 20 + 400/10 = 60
	_check("skill58_attr_plus_square", R.ai_score_skill_branch(58, 100, 0, 50, 100, 20, 1, 0), 160)
	# 45: HP 未满 → += 2*base*(max-hp)/max
	# base=100, hp=50, max=100 → 100 + 2*100*50/100 = 200
	_check("skill45_wounded_bonus", R.ai_score_skill_branch(45, 100, 0, 50, 100, 0, 1, 0), 200)
	# HP 满 → 不加
	_check("skill45_full_hp_no_bonus", R.ai_score_skill_branch(45, 100, 0, 100, 100, 0, 1, 0), 100)
	# 53: byte_9537D5 非零 → += byte*base/2
	# byte=2, base=100 → 100 + 2*100/2 = 200
	_check("skill53_flag_bonus", R.ai_score_skill_branch(53, 100, 0, 50, 100, 0, 1, 2), 200)
	_check("skill53_no_flag", R.ai_score_skill_branch(53, 100, 0, 50, 100, 0, 1, 0), 100)
	# 113: *=3 然后 += 目标数*三倍值/3
	# base=100 → 300, targets=2 → 300 + 2*300/3 = 500
	_check("skill113_triple_plus_targets", R.ai_score_skill_branch(113, 100, 0, 50, 100, 0, 2, 0), 500)
	# 114: = 10*STAT（赋值）
	_check("skill114_assign_10stat", R.ai_score_skill_branch(114, 999, 7, 50, 100, 0, 1, 0), 70)
	# 118: = 3000（赋值）
	_check("skill118_assign_3000", R.ai_score_skill_branch(118, 999, 7, 50, 100, 0, 1, 0), 3000)
	# 128: = (属性+1)/2*STAT
	# attribute=9 → (10)/2=5, STAT=7 → 35
	_check("skill128_attr_half_stat", R.ai_score_skill_branch(128, 999, 7, 50, 100, 9, 1, 0), 35)
	# 不适用技能返回 -1
	_check("unlisted_returns_minus1", R.ai_score_skill_branch(50, 100, 10, 50, 100, 0, 1, 0), -1)
	# 接线：choose_skill 必须调用
	var src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("choose_skill_calls_branch", src.contains("BattleRules.ai_score_skill_branch"))

## 平手规则（AI_decision_analysis.md §4）：同分候选之间按 50% 随机替换。
## 原版 `sub_4359A4` 用 `452AC0(1000) < 0x1F4` 决定是否替换。
func _run_tie_checks() -> void:
	var src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("has_tie_branch", src.contains("static func prefer_candidate"))
	_check("tie_uses_rng", src.contains("rng.randi_range(0, 999) < 500"))
	_check("tie_compares_equal_scores", src.contains("score != int(best.get(\"score\", 0))"))
	# 单候选时不掷骰（避免无谓消耗随机流，也保证确定性）
	_check("tie_current_cell_priority", src.contains("if at_current != best_at_current:"))
	# 分布检查：两个同分候选各约一半
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var a := 0
	var b := 0
	for i in 200:
		var replace := BattleAI.prefer_candidate(100, Vector2i(3, 3),
			{"score": 100, "origin": Vector2i(3, 3)}, Vector2i(3, 3), rng)
		if replace:
			a += 1
		else:
			b += 1
	# 各 1000 期望，给宽松区间
	_check("tie_pick_covers_both", a > 60 and b > 60)
	_check("tie_pick_roughly_even", absi(a - b) < 60)

## 命中段（§5.2）、敌我正负号段（§5.3）、状态效果价值段（§5.4）。
func _run_score_model_checks() -> void:
	var R := BattleRules
	# ---- 命中段 ----
	# 攻击 80 + 50 - 防御 50 = 80；range_type 1 无递减（低于上限 95）
	_check("hit_type1_no_penalty", R.ai_score_hit_chance(80, 50, 1), 80)
	# type2: -5% → 80-4=76
	_check("hit_type2_minus_5pct", R.ai_score_hit_chance(80, 50, 2), 76)
	# type3: -15% → 80-12=68
	_check("hit_type3_minus_15pct", R.ai_score_hit_chance(80, 50, 3), 68)
	# type4: -25% → 80-20=60
	_check("hit_type4_minus_25pct", R.ai_score_hit_chance(80, 50, 4), 60)
	# type5: -50% → 80-40=40
	_check("hit_type5_minus_50pct", R.ai_score_hit_chance(80, 50, 5), 40)
	# 钳制下限 10
	_check("hit_clamped_low", R.ai_score_hit_chance(0, 500, 1), 10)
	# 钳制上限 95
	_check("hit_clamped_high", R.ai_score_hit_chance(500, 0, 1), 95)
	# 9D6C76 & 4 == 0 时不判定命中，直接 100（且不钳制）
	_check("hit_no_check_returns_100", R.ai_score_hit_chance(0, 999, 1, false), 100)
	# 类型 4 用 >>2（-25%）：80-20=60
	_check("hit_type4_shift2", R.ai_score_hit_chance(80, 50, 4), 60)
	# 类型 5 用 >>1（-50%）：80-40=40
	_check("hit_type5_shift1", R.ai_score_hit_chance(80, 50, 5), 40)
	# 目标防御掩码：破兵 -30%
	_check("def_mask_down", R.ai_score_target_defense(100, true, false, false), 70)
	# 刚体 +30%
	_check("def_mask_up", R.ai_score_target_defense(100, false, true, false), 130)
	# 虚弱 -15%
	_check("def_mask_weak", R.ai_score_target_defense(100, false, false, true), 85)
	# 三者都基于原始值叠加：100 -30 +30 -15 = 85
	_check("def_mask_combined", R.ai_score_target_defense(100, true, true, true), 85)

	# ---- 敌我正负号段 ----
	# 敌对：base 100 + hit 30 + damage 50 = 180
	_check("faction_enemy_nonlethal",
		R.ai_score_faction_sign(100, 30, 50, false, false, false), 180)
	# 敌对致命：100 + 30 + 150 = 280
	_check("faction_enemy_lethal",
		R.ai_score_faction_sign(100, 30, 50, false, false, true), 280)
	# 同阵营：100 - 30 - 50 = 20
	_check("faction_ally_nonlethal",
		R.ai_score_faction_sign(100, 30, 50, true, false, false), 20)
	# 同阵营致命：100 - 30 - 150 = -80
	_check("faction_ally_lethal",
		R.ai_score_faction_sign(100, 30, 50, true, false, true), -80)
	# 目标是自身：额外 -300
	_check("self_target_nonlethal",
		R.ai_score_faction_sign(1000, 0, 0, true, true, false), 700)
	# 目标是自身且致命：额外 -3000
	_check("self_target_lethal",
		R.ai_score_faction_sign(5000, 0, 0, true, true, true), 2000)

	# ---- 状态施加价值段（真实掩码表）----
	# 表内容必须与 game_restored.exe 0x4EB748 起读出的 7 个 word 一致
	_check("mask_table_add", R.AI_STATUS_ADD_TABLE, [0x1, 0x2, 0x4, 0x8, 0x10, 0x0, 0x0])
	_check("mask_table_add_hi_a", R.AI_STATUS_ADD_HI_A, [0x1, 0x10, 0x40, 0x80, 0x100, 0x200, 0x800])
	_check("mask_table_add_hi_b", R.AI_STATUS_ADD_HI_B, [0x2, 0x4, 0x8, 0x20, 0x400, 0x1000, 0x0])
	_check("mask_table_add_neg", R.AI_STATUS_ADD_NEG, [0x20, 0x40, 0x80, 0x100, 0x1000, 0x4000, 0x0])
	# 施加状态位 0x1（TABLE_748[0]）→ +attr*2
	_check("status_add_lo_bit1", R.ai_score_status_value(10, 0x1, 0), 20)
	# 低字节 0x2 是 TABLE_748[1]，高字节的两个掩码在各自权重表中分别计分。
	_check("status_add_lo_bit2", R.ai_score_status_value(10, 0x2, 0), 20)
	_check("status_add_hi_a_bit1", R.ai_score_status_value(10, 0, 0x1), 30)
	_check("status_add_hi_b_bit2", R.ai_score_status_value(10, 0, 0x2), 50)
	# 施加 0x20（TABLE_ADD_NEG[0]）→ -attr*3 = -30
	_check("status_add_lo_negative_bit20", R.ai_score_status_value(10, 0x20, 0), -30)
	# 施加 0x2000 → +attr*5 = 50
	_check("status_add_lo_2000", R.ai_score_status_value(10, 0x2000, 0), 50)
	_check("status_add_hi_2000", R.ai_score_status_value(10, 0, 0x2000), -60)
	_check("status_add_hi_4000", R.ai_score_status_value(10, 0, 0x4000), -80)
	_check("status_cure_mask_not_scored",
		BattleAI.score_action({"level": 10, "atk": 1, "status": 0, "ally": true,
			"battle_faction": 100},
			[{"level": 10, "hp": 100, "max_hp": 100, "mp": 0, "max_mp": 0,
				"atk": 1, "def": 0, "status": 0, "alive": true, "ally": true,
				"battle_faction": 100, "cell": Vector2i.ZERO}],
			{"cure": 0xffff}, -1, TksRandom.new()), 0)
	# 无掩码 → 0
	_check("status_no_mask", R.ai_score_status_value(10, 0, 0), 0)

## 200/219 必杀评分与 9E04A4 翻倍（§5.2 / 43E980:351-358）。
func _run_instant_kill_checks() -> void:
	var R := BattleRules
	_check("instant_kill_value_is_hp_plus_1", R.ai_score_instant_kill_value(300), 301)
	_check("instant_kill_value_min", R.ai_score_instant_kill_value(1), 2)
	_check("skill_200_is_instant_kill", R.is_ai_instant_kill_skill(200))
	_check("skill_219_is_instant_kill", R.is_ai_instant_kill_skill(219))
	_check("skill_201_not_instant_kill", R.is_ai_instant_kill_skill(201), false)
	_check("damage_doubled_with_mark", R.ai_score_damage_doubled(50, true), 100)
	_check("damage_single_without_mark", R.ai_score_damage_doubled(50, false), 50)
	var src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("choose_skill_uses_instant_kill",
		src.contains("BattleRules.is_ai_instant_kill_skill(skill_id)"))

## 基础值分级（43E980:141-154）。
func _run_base_tier_checks() -> void:
	var R := BattleRules
	# >= 3001: ATK*(base-3000)/100 + ATK
	# ATK=100, base=3500 → 100*500/100 + 100 = 600
	_check("tier_ge_3001", R.ai_score_base_tier(3500, 100), [600, 0])
	# 3001: ATK*(3001-3000)/100 + ATK = 100*1/100 + 100 = 101
	_check("tier_exactly_3001", R.ai_score_base_tier(3001, 100), [101, 0])
	# 2001..3000: ATK + base - 2000
	_check("tier_2001_3000", R.ai_score_base_tier(2500, 100), [600, 0])
	_check("tier_exactly_2001", R.ai_score_base_tier(2001, 100), [101, 0])
	# 1001..2000: base 不变，extra = base - 1000
	_check("tier_1001_2000", R.ai_score_base_tier(1500, 100), [1500, 500])
	_check("tier_exactly_1001", R.ai_score_base_tier(1001, 100), [1001, 1])
	# <= 1000: 全不变
	_check("tier_le_1000", R.ai_score_base_tier(1000, 100), [1000, 0])
	_check("tier_small", R.ai_score_base_tier(50, 100), [50, 0])
	var src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("choose_skill_uses_tier", src.contains("BattleRules.ai_score_base_tier"))

## 基础值 -1 = 读面板（43E980:57-58）。
func _run_panel_base_checks() -> void:
	var R := BattleRules
	_check("minus1_uses_panel", R.ai_score_uses_panel_base(-1))
	_check("zero_not_panel", R.ai_score_uses_panel_base(0), false)
	_check("hundred_not_panel", R.ai_score_uses_panel_base(100), false)
	var unit := {"atk": 777}
	_check("panel_base_reads_attack", R.ai_score_panel_base(unit), 777)
	# 数据分布事实：142/650 条 TKKon 是 -1，这个分支不可省
	var minus_one := 0
	for record in GameData.tkkon_records:
		if int(record.get("hp_damage", 0)) == -1:
			minus_one += 1
	_check("kon_minus1_count_is_142", minus_one, 142)

## 9DF7C2 弱点标记的伤害倍率（43E980:373-382）。
func _run_weakness_checks() -> void:
	var R := BattleRules
	_check("weak_bit0_x4", R.ai_score_weakness_multiplier(100, 0x1), 400)
	_check("weak_bit1_x2", R.ai_score_weakness_multiplier(100, 0x2), 200)
	_check("weak_none", R.ai_score_weakness_multiplier(100, 0x0), 100)
	# 两者同时存在时按 bit0 优先（互斥，不叠加 → 不是 800）
	_check("weak_both_bit0_wins", R.ai_score_weakness_multiplier(100, 0x3), 400)
	# 其他位不影响
	_check("weak_other_bits_ignored", R.ai_score_weakness_multiplier(100, 0x4), 100)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
