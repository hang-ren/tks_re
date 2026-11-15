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
		src.contains("BattleRules.ai_score_status_adjust(unit, base_score)"))
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("rules_defines_adjust",
		rules.contains("static func ai_score_status_adjust"))
	# 系数常量必须精确（0x1E/10 = 30/10）
	_check("constant_30_for_300pct", rules.contains("snapshot * 30 / 10"))
	_check("constant_3_for_30pct", rules.contains("snapshot * 3 / 10"))
	_check("constant_15_for_15pct", rules.contains("snapshot * 15 / 100"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
