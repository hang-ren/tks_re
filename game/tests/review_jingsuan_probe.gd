extends Node
## 精算（荀彧专属三段式技能 180..192）实现验证。
##
## 原版依据：
##   `447DAC:136`  技能 180 是**选择器**，选中后状态推到 `0x1E` 并调 `447BA8`
##   `447BA8`      `sVar4 = param_1 * 4 + 0xB5` —— 段号 ×4 + 181
##                 段 0 → 181..184（精算目标）、段 1 → 185..188（精算基数）、
##                 段 2 → 189..192（精算结果）
##   `442B48`      命中判定：目标值 ÷ 基数，**余数非 0 即排除**
##                 ```c
##                 if (DAT_009e095c == 0xb5) {
##                     v = HP / base;
##                     if (HP % base != 0) local_12 = -1;
##                 }
##                 ```
##                 183 距离特殊：距离为 0（自身）直接排除
##
## 本探针验证复刻实现与上述语义一致。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("JINGSUAN ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 三段划分：param_1 * 4 + 0xB5 ----
	_check("target_base_is_181", BattleRules.JINGSUAN_TARGET_BASE, 181)
	_check("base_base_is_185", BattleRules.JINGSUAN_BASE_BASE, 185)
	_check("result_base_is_189", BattleRules.JINGSUAN_RESULT_BASE, 189)
	# 0xB5 = 181
	_check("hex_b5_is_181", 0xB5, 181)

	for skill_id in range(181, 185):
		_check("segment0_%d" % skill_id, BattleRules.jingsuan_segment(skill_id), 0)
	for skill_id in range(185, 189):
		_check("segment1_%d" % skill_id, BattleRules.jingsuan_segment(skill_id), 1)
	for skill_id in range(189, 193):
		_check("segment2_%d" % skill_id, BattleRules.jingsuan_segment(skill_id), 2)
	# 非精算技能返回 -1
	for skill_id in [180, 193, 179, 0]:
		_check("not_jingsuan_%d" % skill_id, BattleRules.jingsuan_segment(skill_id), -1)

	# ---- 2. 每段 4 个候选，且与段起点连续 ----
	for segment in 3:
		var choices: Array = BattleRules.jingsuan_choices(segment)
		_check("segment_%d_has_4" % segment, choices.size(), 4)
		var base := BattleRules.JINGSUAN_TARGET_BASE
		if segment == 1:
			base = BattleRules.JINGSUAN_BASE_BASE
		elif segment == 2:
			base = BattleRules.JINGSUAN_RESULT_BASE
		for i in 4:
			_check("segment_%d_choice_%d" % [segment, i], int(choices[i]), base + i)

	# ---- 3. 基数数值：185→3、186→5、187→7、188→11 ----
	_check("base_185_is_3", BattleRules.jingsuan_base_value(185), 3)
	_check("base_186_is_5", BattleRules.jingsuan_base_value(186), 5)
	_check("base_187_is_7", BattleRules.jingsuan_base_value(187), 7)
	_check("base_188_is_11", BattleRules.jingsuan_base_value(188), 11)
	_check("non_base_gives_0", BattleRules.jingsuan_base_value(181), 0)

	# ---- 4. 整除语义：181 生命 ----
	var origin := Vector2i(5, 5)
	# HP 100 / 基数 5 = 20 整除 → 命中
	var hit := BattleRules.jingsuan_matches({"hp": 100}, origin, 181, 5)
	_check("hp100_base5_hits", bool(hit["hit"]))
	_check("hp100_base5_quotient", int(hit["value"]), 20)
	# HP 101 / 5 不能整除 → 不命中
	var miss := BattleRules.jingsuan_matches({"hp": 101}, origin, 181, 5)
	_check("hp101_base5_misses", bool(miss["hit"]), false)
	# HP 0 → 排除（原版余数为 0 但也视为无效）
	var zero := BattleRules.jingsuan_matches({"hp": 0}, origin, 181, 5)
	_check("hp0_misses", bool(zero["hit"]), false)
	# 基数 3
	_check("hp99_base3_hits",
		bool(BattleRules.jingsuan_matches({"hp": 99}, origin, 181, 3)["hit"]))
	_check("hp100_base3_misses",
		bool(BattleRules.jingsuan_matches({"hp": 100}, origin, 181, 3)["hit"]), false)

	# ---- 5. 182 内力 ----
	_check("mp50_base5_hits",
		bool(BattleRules.jingsuan_matches({"mp": 50}, origin, 182, 5)["hit"]))
	_check("mp51_base5_misses",
		bool(BattleRules.jingsuan_matches({"mp": 51}, origin, 182, 5)["hit"]), false)

	# ---- 6. 183 距离：曼哈顿距离，自身排除 ----
	# 单位在 (8,5)，施术者 (5,5) → 距离 3，基数 3 整除 → 命中
	var dist_hit := BattleRules.jingsuan_matches(
		{"cell": Vector2i(8, 5)}, origin, 183, 3)
	_check("distance3_base3_hits", bool(dist_hit["hit"]))
	_check("distance3_quotient", int(dist_hit["value"]), 1)
	# 距离 2，基数 3 不整除 → 不命中
	_check("distance2_base3_misses",
		bool(BattleRules.jingsuan_matches({"cell": Vector2i(7, 5)}, origin, 183, 3)["hit"]),
		false)
	# 对角的曼哈顿距离：(2,1) 到 (5,5) = 3+4 = 7
	var diag := BattleRules.jingsuan_matches({"cell": Vector2i(2, 1)}, origin, 183, 7)
	_check("manhattan7_base7_hits", bool(diag["hit"]))
	# 自身（距离 0）直接排除，即便 0 % 任何数都为 0
	var self_unit := BattleRules.jingsuan_matches(
		{"cell": origin}, origin, 183, 3)
	_check("self_unit_excluded", bool(self_unit["hit"]), false)

	# ---- 7. 184 等级 ----
	_check("level10_base5_hits",
		bool(BattleRules.jingsuan_matches({"level": 10}, origin, 184, 5)["hit"]))
	_check("level11_base5_misses",
		bool(BattleRules.jingsuan_matches({"level": 11}, origin, 184, 5)["hit"]), false)

	# ---- 8. 基数非法时一律不命中 ----
	for bad_base in [0, -1]:
		_check("bad_base_%d_no_hit" % bad_base,
			bool(BattleRules.jingsuan_matches({"hp": 100}, origin, 181, bad_base)["hit"]),
			false)

	# ---- 9. 精算结果的状态位：189 冰冻(bit23)、190 燃烧(bit22) ----
	_check("result_189_is_freeze", int(BattleRules.JINGSUAN_RESULT_STATUS.get(189, 0)), 1 << 23)
	_check("result_190_is_burn", int(BattleRules.JINGSUAN_RESULT_STATUS.get(190, 0)), 1 << 22)
	_check("result_191_no_status", BattleRules.JINGSUAN_RESULT_STATUS.has(191), false)
	_check("result_192_no_status", BattleRules.JINGSUAN_RESULT_STATUS.has(192), false)
	# 状态名核对
	_check("bit22_is_burn", String(BattleRules.STATUS_NAMES[22]), "燃烧")
	_check("bit23_is_freeze", String(BattleRules.STATUS_NAMES[23]), "冰冻")

	# ---- 10. 场景侧接线 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("dispatch_180", scene.contains("180:"))
	_check("dispatch_targets", scene.contains("181, 182, 183, 184:"))
	_check("dispatch_bases", scene.contains("185, 186, 187, 188:"))
	_check("dispatch_results", scene.contains("189, 190, 191, 192:"))
	_check("has_begin", scene.contains("func _jingsuan_begin("))
	_check("has_pick_target", scene.contains("func _jingsuan_pick_target("))
	_check("has_pick_base", scene.contains("func _jingsuan_pick_base("))
	_check("has_apply", scene.contains("func _jingsuan_apply("))
	# 三段都齐了才结算
	_check("requires_all_three",
		scene.contains("if not _jingsuan_active or _jingsuan_target_skill <= 0 or _jingsuan_base_value <= 0:"))

	# ---- 11. 数据事实：精算技能确实无 TKKon 效果 ----
	# 这正是必须靠选择器实现、不能走通用伤害路径的原因
	for skill_id in [181, 182, 183, 184, 186, 187, 188]:
		var record := GameData.skill(skill_id)
		_check("skill_%d_exists" % skill_id, not record.is_empty())
		var no_effect := int(record.get("atk_pct", 0)) == 0 \
			and int(record.get("hp_damage", 0)) == 0 \
			and int(record.get("heal_move", 0)) == 0
		_check("skill_%d_has_no_direct_effect" % skill_id, no_effect)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
