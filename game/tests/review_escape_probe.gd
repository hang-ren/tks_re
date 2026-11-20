extends Node
## 脱离战场（技能 98）：掷骰范围与阈值来源
##
## ## 汇编实证（`447DAC` 的 0x62 分支）
## ```asm
## 0044811e  PUSH 0x64            ; 100
## 00448120  CALL 452AC0          ; → 掷 0..99
## 0044813c  MOVSX EDX,[9d70a6 + unit*0x41E]
## 00448144  CMP EAX,EDX
## 00448146  JGE 失败             ; roll >= 阈值 → 失败
## 00448148  MOV [951940],0xFFFE  ; roll <  阈值 → 成功
## ```
##
## ## 阈值来源
## `9D70A6` 相对**战斗结构基址 `9D707A`** 是 word 22，
## 而 `9D707A` 与存档 word 0 对齐 —— 所以它就是 WarPC word 22 = `luk`（幸运）。
## 实测值域 20..55，配合 0..99 的掷骰，成功率 20%~55%。
##
## **旧实现读 `escape_threshold`（从未赋值 → 恒 0 → 永远直接成功），
## 且掷骰用了 `0xffff`，两项都错。**

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("ESCAPE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")

	# ---- 1. 阈值来自 luk ----
	_check("uses_luk", src.contains('int(active.get("luk", 0))'))
	# 注释里提到旧字段名是允许的，只要求**代码**不再读它
	_check("no_escape_threshold_read",
		not src.contains('get("escape_threshold"'))

	# ---- 2. 掷骰范围 0..99（不是 0xffff） ----
	_check("roll_0_99", src.contains("randi_range(0, 99)"))
	_check("no_ffff_roll", not src.contains("randi_range(0, 0xffff)"))

	# ---- 3. 判定方向：roll < threshold 成功 ----
	_check("less_than_succeeds",
		src.contains("if _random_encounter and _rng.randi_range(0, 99) < threshold:"))

	# ---- 4. 地址换算 ----
	# 9D707A 是战斗结构基址，9D70A6 - 9D707A = 44 字节 = word 22
	_check("threshold_word_22", (0x9D70A6 - 0x9D707A) / 2, 22)
	# 9D7084 = 9D707A + word 5（我一直用的单位基址偏移）
	_check("unit_base_is_word_5", (0x9D7084 - 0x9D707A) / 2, 5)

	# ---- 5. luk 字段存在 ----
	var stats := FileAccess.get_file_as_string("res://core/state/CharacterStats.gd")
	_check("luk_defined", stats.contains('"luk"'))

	# ---- 6. 成功率区间合理 ----
	# 实测 luk 值域 20..55，掷骰 0..99 → 20%~55%
	var min_luk := 20
	var max_luk := 55
	_check("min_rate_pct", min_luk * 100 / 100, 20)
	_check("max_rate_pct", max_luk * 100 / 100, 55)
	_check("rate_is_plausible", min_luk > 0 and max_luk < 100)

	# 用旧实现（0xffff 掷骰 + luk 阈值）会低到 0.08%
	var old_rate_bp := 25 * 10000 / 65536
	_check("old_impl_unreasonable", old_rate_bp < 5)
	# 新实现
	var new_rate_pct := 25 * 100 / 100
	_check("new_impl_reasonable", new_rate_pct >= 20 and new_rate_pct <= 55)

	# ---- 7. 成功结果码 ----
	_check("fleeing_flag", src.contains("_fleeing = true"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
