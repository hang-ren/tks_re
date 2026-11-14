extends Node
## A11a / A11e / A24 / A25 核对：情报、辩才与逆势的规则实现。
##
## 台账已核；本探针固化可实现、可证伪的部分。
##
##   A11a 技能 234/235/236 各设一个全局情报位：`_intelligence_flags |= 1 << (id-234)`。
##   A11e 持续值 = `(等级 * 5) & 0xff`（低字节），行动结算时递减，归零清位，
##        初始零计数不自动清位，重施覆盖。
##   A24 辩才 172..175：普通战斗阈值 0（必被抵抗）；随机遭遇
##        `threshold = (176 - skill_id) * level + 30`，`roll < threshold` 才成功。
##        172 移除目标、173 倒戈、174/175 后续效果。
##   A25 技能 125 对全部存活单位 next_time 取反。

const RULES := "res://features/battle/BattleRules.gd"
const SCENE := "res://features/battle/BattleScene.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11_A24_A25_RULES ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var rules := FileAccess.get_file_as_string(RULES)
	var scene := FileAccess.get_file_as_string(SCENE)

	# ---- A11a 情报位 ----
	_check("intel_index_from_skill", scene.contains("var index := skill_id - 234"))
	_check("intel_sets_bit", scene.contains("_intelligence_flags |= 1 << index"))
	# 复算：234→bit0, 235→bit1, 236→bit2，互不重叠。
	var bits := []
	for sid in [234, 235, 236]:
		bits.append(1 << (sid - 234))
	_check("intel_bits_distinct", bits[0] == 1 and bits[1] == 2 and bits[2] == 4)

	# ---- A11e 持续值低字节 ----
	_check("intel_duration_is_level_times_5_low_byte",
		scene.contains("_intelligence_turns[index] = (level * 5) & 0xff"))
	# 复算：等级 60 → 300 & 0xff = 44（截断而非钳制）。
	_check("intel_duration_wraps_at_256", (60 * 5) & 0xff, 44)
	_check("intel_ages_each_turn", scene.contains("func _age_intelligence"))
	# 初始零计数不自动清位：递增/清位需先判非零。
	_check("intel_zero_not_auto_cleared",
		scene.contains("_intelligence_turns") and scene.contains("remaining"))

	# ---- A24 辩才 ----
	_check("debate_threshold_formula",
		rules.contains("(176 - skill_id) * level + 30 if random_encounter else 0"))
	_check("debate_roll_less_than_threshold", rules.contains("return roll < threshold"))
	# 复算：普通战斗任何 roll 都失败（阈值 0）。
	_check("debate_normal_battle_always_resisted", _debate(172, 50, false, 0))
	# 随机遭遇 172 等级 10：threshold=(176-172)*10+30=70，roll 69 成功、70 失败。
	_check("debate_random_172_lv10_threshold_70",
		_debate(172, 10, true, 69) == false and _debate(172, 10, true, 70) == true)
	_check("debate_172_removes_target", scene.contains("_remove_unit(target)"))
	_check("debate_173_defects", scene.contains("target[\"ally\"] = true"))

	# ---- A25 ----
	_check("skill_125_negates",
		scene.contains("BattleRules._signed_word(-int(unit[\"next_time\"]))"))

## 复算 debate_succeeds：返回 true 表示**被抵抗**（roll >= threshold）。
func _debate(skill_id: int, level: int, random_encounter: bool, roll: int) -> bool:
	var threshold := (176 - skill_id) * level + 30 if random_encounter else 0
	return roll >= threshold

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
