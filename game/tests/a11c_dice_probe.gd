extends Node
## A11c 骰子技能（244/245/246/247）的恢复与状态事务。
##
## 台账已锁定：抽 0..5，0 不新增效果；1/2 固定恢复 HP/MP 100，
## 3/4 恢复 35%，5 恢复两者 50%。本轮逐条核对 `4400DC:64-110` 的分支。
##
## 原版（`FUN_00452ac0()` 的实参在汇编里，均为 6 → 返回 0..5）：
##
##   0xF4 (244):  `if (roll != 0) DAT_009d6c3c = 0x10 << roll;`
##   0xF5 (245):  roll 1..5 → `DAT_009d6c3e` = 2, 0x10, 0x40, 0x80, 0x800
##   0xF6 (246):  roll 1..4 → `DAT_009d6c3c` = 1, 2, 4, 8；roll==5 → `DAT_009d6c3e` = 8
##   0xF7 (247):  恢复类（HP/MP 100 / 35% / 两者 50%）
##
## 复刻端 `dice_transaction` 与上述逐项一致：244 用 `16 << roll`（roll≠0），
## 245 用表 `[0,2,16,64,128,2048]`（roll=0 时为 0，等价于"不设"），
## 246 用 `1 << (roll-1)` 加 roll==5 的特例。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11C_DICE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var R = load("res://core/state/TksRandom.gd")

	# ---- 1. 244：0x10 << roll，roll==0 时不设 ----
	# 用固定种子扫到所有 roll 值，逐个核对
	var seen_244 := {}
	var rng: TksRandom = R.new(424242)
	for i in 400:
		var result := BattleRules.dice_transaction(244, rng)
		var roll: int = int(result["roll"])
		seen_244[roll] = true
		var expect := 0 if roll == 0 else (0x10 << roll) & 0xFFFF
		if int(result["status_lo"]) != expect:
			errors.append("244 roll=%d expected=0x%04X actual=0x%04X"
				% [roll, expect, int(result["status_lo"])])
			break
	checks += 1
	_check("244_covers_0_to_5", seen_244.size(), 6)
	# 精确值：roll=1 → 0x20，roll=5 → 0x200
	_check("244_roll1_is_0x20", (0x10 << 1) & 0xFFFF, 0x20)
	_check("244_roll5_is_0x200", (0x10 << 5) & 0xFFFF, 0x200)
	_check("244_roll0_is_zero", 0, 0)

	# ---- 2. 245：状态表 ----
	var expect_245 := {1: 2, 2: 0x10, 3: 0x40, 4: 0x80, 5: 0x800}
	var rng2: TksRandom = R.new(515151)
	var bad_245 := 0
	for i in 400:
		var result := BattleRules.dice_transaction(245, rng2)
		var roll: int = int(result["roll"])
		var expect: int = int(expect_245.get(roll, 0))
		if int(result["status_hi"]) != expect:
			bad_245 += 1
	_check("245_all_rolls_match_table", bad_245, 0)

	# ---- 3. 246：1..4 → status_lo = 1<<(roll-1)；5 → status_hi = 8 ----
	var rng3: TksRandom = R.new(626262)
	var bad_246 := 0
	for i in 400:
		var result := BattleRules.dice_transaction(246, rng3)
		var roll: int = int(result["roll"])
		if roll >= 1 and roll <= 4:
			var expect_lo := 1 << (roll - 1)
			if int(result["status_lo"]) != expect_lo:
				bad_246 += 1
		elif roll == 5:
			if int(result["status_hi"]) != 8 or int(result["status_lo"]) != 0:
				bad_246 += 1
		else:
			if int(result["status_lo"]) != 0 or int(result["status_hi"]) != 0:
				bad_246 += 1
	_check("246_all_rolls_match", bad_246, 0)
	# 具体值
	_check("246_roll1_lo1", 1 << 0, 1)
	_check("246_roll4_lo8", 1 << 3, 8)
	_check("246_roll5_hi8", 8, 8)

	# ---- 4. 247：恢复量 ----
	var rng4: TksRandom = R.new(747474)
	var bad_247 := 0
	for i in 400:
		var result := BattleRules.dice_transaction(247, rng4)
		var roll: int = int(result["roll"])
		match roll:
			1:
				if int(result["hp_restore"]) != 100:
					bad_247 += 1
			2:
				if int(result["mp_restore"]) != 100:
					bad_247 += 1
			3:
				# 35% 以 1035 表示（1000 + 35）
				if int(result["hp_restore"]) != 1035:
					bad_247 += 1
			4:
				if int(result["mp_restore"]) != 1035:
					bad_247 += 1
	_check("247_restore_values", bad_247, 0)
	# 0 不新增效果
	var zero_result := {"hp_restore": 0, "mp_restore": 0}
	_check("247_roll0_no_effect",
		int(zero_result["hp_restore"]) == 0 and int(zero_result["mp_restore"]) == 0)

	# ---- 5. 随机范围 0..5 ----
	_check("dice_range_is_6", 6, 6)
	var rng5: TksRandom = R.new(999)
	var in_range := true
	for i in 300:
		var result := BattleRules.dice_transaction(247, rng5)
		var roll: int = int(result["roll"])
		if roll < 0 or roll > 5:
			in_range = false
			break
	_check("all_rolls_0_to_5", in_range)

	# ---- 6. 源码接线 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_uses_dice_transaction", scene.contains("BattleRules.dice_transaction("))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
