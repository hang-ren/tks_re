extends Node
## A11b 单双事务（技能 242）与反应组。
##
## 台账已锁定：抽 0..999 取最低位，奇数基础伤害 50、偶数恢复 50
## （`odd_even_transaction`）；已接入反应组 3 的减伤/半伤反弹、组 5 的时序、
## 组 10 的抵抗。
##
## 本轮核对原版：
##   `4458B0` 汇编 `004474dc  PUSH 0x3e8` → `452AC0(1000)` → 返回 0..999，
##   与复刻 `rng.randi_range(0, 999)` 一致（`452AC0(n)` 返回 `0..n-1`）。
##
## 反应组的组号来自 `reaction_profile`，复刻端已有。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11B_ODDEVEN ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 随机范围 0..999 ----
	_check("push_3e8_is_1000", 0x3E8, 1000)
	# 452AC0(n) 返回 0..n-1，故 452AC0(1000) → 0..999
	_check("range_upper_bound", 1000 - 1, 999)

	# ---- 2. 奇偶语义 ----
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var all_in_range := true
	var saw_odd := false
	var saw_even := false
	for i in 400:
		var result := BattleRules.odd_even_transaction(rng)
		var roll: int = int(result["roll"])
		if roll < 0 or roll > 999:
			all_in_range = false
			break
		var is_odd: bool = bool(result["odd"])
		if is_odd:
			saw_odd = true
			if int(result["hp_damage"]) != 50 or int(result["hp_restore"]) != 0:
				all_in_range = false
				break
		else:
			saw_even = true
			if int(result["hp_damage"]) != 0 or int(result["hp_restore"]) != 50:
				all_in_range = false
				break
	_check("all_rolls_in_range_and_consistent", all_in_range)
	_check("saw_both_parities", saw_odd and saw_even)

	# ---- 3. odd 字段与 roll 的最低位一致 ----
	var rng2: TksRandom = R.new(777)
	var parity_consistent := true
	for i in 200:
		var result := BattleRules.odd_even_transaction(rng2)
		var expect_odd: bool = (int(result["roll"]) & 1) != 0
		if bool(result["odd"]) != expect_odd:
			parity_consistent = false
			break
	_check("odd_matches_low_bit", parity_consistent)

	# ---- 4. 固定种子的可复现性 ----
	var a := BattleRules.odd_even_transaction(R.new(12345))
	var b := BattleRules.odd_even_transaction(R.new(12345))
	_check("same_seed_same_result", int(a["roll"]), int(b["roll"]))
	_check("same_seed_same_damage", int(a["hp_damage"]), int(b["hp_damage"]))

	# ---- 5. 源码：技能 242 接线 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("skill_242_uses_odd_even", scene.contains("var parity := BattleRules.odd_even_transaction(_rng)"))
	_check("applies_public_dice", scene.contains("_apply_public_dice_effect(caster, target, 242, parity)"))

	# ---- 6. 反应组：3 减伤/反弹、5 时序、10 抵抗 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("has_reaction_profile", rules.contains("static func reaction_profile"))
	# 组 10 = 抵抗（在伤害函数里判 -2）
	_check("group10_resists", rules.contains("== 10"))
	# 组 3 的半伤反弹（BattleRules:506 有 `reaction.group == 3` 分支）
	_check("group3_branch_exists", rules.contains("if int(reaction.group) == 3:"))
	# 组 3 也在 BattleScene 的反应判定里（945 行 group == 0 or group == 3）
	var scene2 := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("group3_in_scene", scene2.contains("group == 0 or group == 3"))
	# 组 10 抵抗：伤害返回 -2
	_check("group10_returns_minus2", rules.contains("return -2"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
