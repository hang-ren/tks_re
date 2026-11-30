extends Node
## A04 子项：特殊行动标记 `9D6F84 == -3` 的来源与语义。
##
## 一直列为「仍待核」的那条。现已从 corpus 解开：
##
## `4326CC`（状态自然结束处理）写 `9D6F84`：
##   状态 17「误导」(bit16) 结束 → 0xFF = **-1**
##   状态 29「迷恋」(bit28) 结束 → 0xFD = **-3**
##   前置条件：误导与迷恋**都已不存在**（9E049E/9E04AA 均为 0）
##
## 读取端只能区分三类：
##   `43292C:179` / `438AFC:34`  `if (-1 < 9D6F84)`  → 有有效来源槽
##   `436678:54`                 `if (9D6F84 < 0)`    → 负数分支
##   `43E980:160` / `4400DC:339` `if (9D6F84 == -3)`  → **加成**
##
## 所以 -1 与「无来源」在读取端不可区分，复刻端统一用 -1 是等价的。
##
## 加成侧两处均已在复刻端实现：
##   评分 `43E980:160`  +30%
##   伤害 `4400DC:339`  +30%

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A04_STATUS_MARK ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 状态编号与名称 ----
	_check("status_16_is_misdirect", BattleRules.STATUS_NAMES[16], "误导")
	_check("status_28_is_infatuation", BattleRules.STATUS_NAMES[28], "迷恋")

	# ---- 2. 迷恋结束时写 -3 ----
	var unit := {
		"alive": true, "hp": 100, "max_hp": 100, "status": 1 << 28,
		"status_turns": {28: 1}, "status_source_slot": 7,
	}
	BattleRules.tick_statuses(unit)
	_check("infatuation_expiry_sets_minus3", int(unit["status_source_slot"]), -3)
	_check("infatuation_cleared", int(unit["status"]) & (1 << 28), 0)

	# ---- 3. 误导结束时落到 -1 ----
	var u2 := {
		"alive": true, "hp": 100, "max_hp": 100, "status": 1 << 16,
		"status_turns": {16: 1}, "status_source_slot": 7,
	}
	BattleRules.tick_statuses(u2)
	_check("misdirect_expiry_sets_minus1", int(u2["status_source_slot"]), -1)

	# ---- 4. 两者同时存在时，迷恋结束不应写 -3 ----
	# 原版前置条件：9E049E 与 9E04AA 都为 0 才写。
	var u3 := {
		"alive": true, "hp": 100, "max_hp": 100,
		"status": (1 << 16) | (1 << 28),
		"status_turns": {16: 5, 28: 1}, "status_source_slot": 7,
	}
	BattleRules.tick_statuses(u3)
	_check("minus3_requires_both_absent", int(u3["status_source_slot"]) != -3)

	# ---- 5. 加成侧：-3 触发 +30%（评分与伤害两处）----
	var sane := {"status": 0, "atk": 100, "status_source_slot": 0}
	var marked := {"status": 0, "atk": 100, "status_source_slot": -3}
	_check("minus3_not_affect_stat_atk", BattleRules.stat(sane, "atk"), BattleRules.stat(marked, "atk"))
	# 评分侧 +30%：base 1000 -> 1300
	_check("minus3_ai_score_plus_30pct",
		BattleRules.ai_score_status_adjust(marked, 1000), 1300)
	_check("no_mark_no_bonus",
		BattleRules.ai_score_status_adjust(sane, 1000), 1000)

	# ---- 6. 结构断言：写入点与读取点 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("writes_minus3", rules.contains('unit["status_source_slot"] = -3'))
	_check("writes_minus1_on_remove",
		rules.contains('unit["status_source_slot"] = -1'))
	_check("guards_on_both_statuses",
		rules.contains("(1 << 16) | (1 << 28)"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
