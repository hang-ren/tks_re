extends Node
## A08 神并天地（技能 117 → TKKon#37）的恢复溢出处理。
##
## 台账保留「原版恢复溢出、邻格连带、时序、动画与实机行为仍待核」。
##
## 原版 `435240`（恢复处理）对 HP 与 MP 各做一次钳制：
##   ```c
##   if (max_hp < cur_hp + heal)          // 会溢出
##       heal = max_hp - cur_hp;          // 截到刚好满
##   cur_hp += heal;
##   FUN_0043339c();                       // 回写原始 hp_damage
##   ```
## 复刻端 `unit["hp"] = mini(max_hp, before + hp_heal)` 是同一件事：
## 加法后取上限，等价于"溢出时截断"，且不会出现负数溢出。
##
## 恢复量换算 `kon_resource_amount`：
##   value <= 0    → 0
##   value > 1000  → maximum * (value - 1000) / 100     ← 百分比
##   其它          → value                              ← 固定值
##   与文档「1..1000 固定值；>1000 为上限的 (值-1000)%」一致。
##
## 仍待核：邻格连带、时序、动画与实机行为。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A08_RESTORE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 恢复量换算 ----
	_check("zero_gives_zero", BattleRules.kon_resource_amount(0, 100), 0)
	_check("negative_gives_zero", BattleRules.kon_resource_amount(-5, 100), 0)
	_check("fixed_50", BattleRules.kon_resource_amount(50, 200), 50)
	# 1000 仍是固定值（边界：>1000 才转百分比）
	_check("exactly_1000_is_fixed", BattleRules.kon_resource_amount(1000, 200), 1000)
	# 1001 → maximum * 1 / 100
	_check("1001_is_one_percent", BattleRules.kon_resource_amount(1001, 200), 2)
	# 1100 → 200 * 100 / 100 = 200（满血）
	_check("1100_is_full", BattleRules.kon_resource_amount(1100, 200), 200)
	# 1050 → 200 * 50 / 100 = 100
	_check("1050_is_half", BattleRules.kon_resource_amount(1050, 200), 100)

	# ---- 2. 溢出钳制：等价于原版的 max_hp < cur+heal 分支 ----
	# (current, heal, max) → expected
	var cases := [
		[50, 30, 100, 80],     # 不溢出
		[80, 30, 100, 100],    # 溢出 → 截到满
		[100, 30, 100, 100],   # 已满 → 不变
		[0, 200, 100, 100],    # 大量恢复 → 满
		[99, 1, 100, 100],     # 刚好满
		[99, 2, 100, 100],     # 溢出 1 点
	]
	for c in cases:
		var cur: int = int(c[0])
		var heal: int = int(c[1])
		var mx: int = int(c[2])
		var expect: int = int(c[3])
		# 复刻端写法
		var replica: int = mini(mx, cur + heal)
		# 原版写法：先判是否溢出再截
		var original_heal := heal
		if mx < cur + heal:
			original_heal = mx - cur
		var original: int = cur + original_heal
		_check("clamp_%d_%d_%d_replica" % [cur, heal, mx], replica, expect)
		_check("clamp_%d_%d_%d_original" % [cur, heal, mx], original, expect)

	# ---- 3. 两种写法在所有组合下等价 ----
	var mismatches := 0
	for cur in [0, 1, 50, 99, 100]:
		for heal in [0, 1, 30, 100, 200]:
			var mx := 100
			var replica: int = mini(mx, cur + heal)
			var o_heal: int = heal
			if mx < cur + heal:
				o_heal = mx - cur
			var original: int = cur + o_heal
			if replica != original:
				mismatches += 1
	_check("formulations_equivalent", mismatches, 0)

	# ---- 4. 源码：确实用了钳制 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("hp_clamped", scene.contains("unit[\"hp\"] = mini(int(unit[\"max_hp\"]), before + hp_heal)"))
	_check("mp_clamped", scene.contains("unit[\"mp\"] = mini(int(unit[\"max_mp\"]), before_mp + mp_heal)"))
	_check("shares_restore", scene.contains("_share_resource_restore(unit, \"hp\", hp_heal)"))

	# ---- 5. 神并天地映射确认（台账既有结论）----
	var kon := {}
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == 37:
			kon = record
	_check("kon37_present", not kon.is_empty())
	_check("kon37_hp_damage_zero", int(kon.get("hp_damage", -1)), 0)
	_check("kon37_hp_restore_1100", int(kon.get("hp_restore", 0)), 1100)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
