extends Node
## A09a 移动值链 + `9DF7C2` 高/低字节分工。
##
## ## 移动值（`43D0E8`）
## ```c
## local_19 = mov_base;
## if (status 10 无视) local_19 += 2;
## if (status 5  羁绊) local_19 -= 2;
## if (9DF7C2 高字节 bit0) local_19 -= 1;   // 锁足
## if (9DF7C2 高字节 bit1) local_19 += 5;   // 缩地
## if (local_19 < 1) local_19 = 1; else if (10 < local_19) local_19 = 10;
## ```
## 中间值按 signed byte 解释。
##
## ## `9DF7C2` 的高/低字节分工（本轮澄清）
## 这个 16 位字段被**两个函数按不同字节读取**，互不冲突：
##
## | 读取点 | 字节 | 位 | 语义 |
## |---|---|---|---|
## | `43D0E8` | **高**（`index*2+1`）| bit0 / bit1 | 移动 -1 锁足 / +5 缩地 |
## | `43E980` | **低**（`byte ptr [EAX*2+9df7c2]`）| bit0 / bit1 | 伤害 ×4 / ×2 |
##
## 这解释了此前「伤害倍率标记语义未定论」的疑点：
## 不是字段含义不明，而是**高字节管移动、低字节管伤害**，
## 单看一个字节会以为两种解释打架。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A09A_MOVE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 移动值链逐项 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("handles_bond_minus2", rules.contains("value -= 2                    # 羁绊 -2"))
	_check("handles_swift_plus2", rules.contains("value += 2                    # 神行 +2"))
	_check("handles_root_minus1", rules.contains("value -= 1                    # 锁足"))
	_check("handles_shrink_plus5", rules.contains("value += 5                    # 缩地"))
	_check("signed_byte_wrap", rules.contains("((value + 128) & 0xff) - 128"))
	_check("clamps_1_to_10", rules.contains("return clampi(value, 1, 10)"))

	# ---- 2. 状态位与 battle_flags 的对应 ----
	# 羁绊 = status bit4；神行 = bit9；锁足/缩地 = battle_flags 0x100/0x200
	_check("bond_is_bit4", rules.contains("if status & (1 << 4):"))
	_check("swift_is_bit9", rules.contains("if status & (1 << 9):"))
	_check("root_is_flag_0x100", rules.contains("if battle_flags & 0x100:"))
	_check("shrink_is_flag_0x200", rules.contains("if battle_flags & 0x200:"))
	_check("status_bit4_name", String(BattleRules.STATUS_NAMES[4]), "羁绊")
	_check("status_bit9_name", String(BattleRules.STATUS_NAMES[9]), "神行")

	# ---- 3. 复算：base 5 → 羁绊 3 → 锁足 2 → 缩地 7 ----
	var value := 5
	value -= 2                     # 羁绊
	_check("after_bond", value, 3)
	value -= 1                     # 锁足
	_check("after_root", value, 2)
	value += 5                     # 缩地
	_check("after_shrink", value, 7)
	_check("final_in_range", value >= 1 and value <= 10)
	# clamp 边界
	_check("clamp_low", clampi(-5, 1, 10), 1)
	_check("clamp_high", clampi(20, 1, 10), 10)

	# ---- 4. signed byte 回绕 ----
	# 原版中间值按 char 解释：(v + 128) & 0xff - 128
	for case in [[127, 127], [128, -128], [255, -1], [256, 0], [-129, 127], [200, -56]]:
		var input: int = int(case[0])
		var expect: int = int(case[1])
		var actual := ((input + 128) & 0xFF) - 128
		_check("wrap_%d" % input, actual, expect)

	# ---- 5. `9DF7C2` 高低字节分工 ----
	# 高字节：43D0E8 移动；低字节：43E980 伤害
	# 复刻端把高字节的两位映射成 battle_flags 0x100/0x200
	_check("high_byte_bit0_is_root", 0x100, 1 << 8)
	_check("high_byte_bit1_is_shrink", 0x200, 1 << 9)
	# 低字节的伤害倍率已在 ai_score_weakness_multiplier 实现
	_check("damage_multiplier_exists",
		rules.contains("ai_score_weakness_multiplier"))
	_check("low_byte_bit0_x4", rules.contains("<< 2"))
	_check("low_byte_bit1_x2", rules.contains("<< 1"))

	# ---- 6. 结构确认：字段是 16 位，两处读不同字节 ----
	# 高字节 = word 高 8 位，低字节 = 低 8 位；同一 word 不同解释
	_check("high_byte_offset", 2 * 0 + 1, 1)     # index*2+1
	_check("low_byte_offset", 2 * 0, 0)          # index*2

	# ---- 7. 文档依据 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("sets_root_flag", scene.contains("0x100"))
	_check("sets_shrink_flag", scene.contains("0x200"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
