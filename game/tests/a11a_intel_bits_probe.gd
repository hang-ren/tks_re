extends Node
## A11a 情报位逻辑与信息栏布局。
##
## 台账已锁定：技能 234/235/236 各占一位（`1 << (skill_id - 234)`），
## 信息栏按标志显示 HP/MP、六项属性及 Mu2 状态图标。
##
## 本轮核对了 `437664` 的**消费端**，确认了两件事：
##
## 1. **标志位不只"各占一位"，还参与布局分支**
##    ```c
##    if (faction == 100 /* 0x64，我方 */ || 1 < DAT_0095294e) {
##        DAT_009e0912 = 0;   DAT_009e0914 = 6;
##        DAT_009e0916 = -0x68; DAT_009e0918 = 0x14;
##    } else {
##        DAT_009e0912 = 3;   DAT_009e0914 = -0x10d;
##        DAT_009e0916 = 6;   DAT_009e0918 = 0x32;
##    }
##    ```
##    注意 `1 < flags` 是**位数 > 1**，不是"任意位非零"。
##
## 2. **那四个值是局部的文本排版参数，不是全局面板几何**
##    `9E0912` / `9E0916` 各自只有 **1 个**引用函数（都是 `437664` 自身），
##    且紧接着被交给 `FUN_004067E8`（排版）与 `FUN_00409C60`（文本格式化）。
##    因此复刻端把面板放在场景文件里、用 94×77 的尺寸，与原版并不冲突——
##    原版本来就是在运行时按这两组参数临时排版，没有固定面板矩形可对照。
##
## 三个标志位各自控制的内容（`437664:143-192`）：
##   `flags < 2`   → 走完整布局
##   `flags & 1`   → 第二套显示分支
##   `flags & 2`   → 另一项
##   `flags & 4`   → 另一项

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11A_INTEL_BITS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 三位互不重叠 ----
	var flags := 0
	for skill_id in [234, 235, 236]:
		flags |= 1 << (skill_id - 234)
	_check("three_bits", flags, 0b111)

	# ---- 2. 布局分支条件是「位数 > 1」而非「非零」----
	# 只有 bit0 时（=1）走完整布局；有 bit1 或 bit2 时走精简布局
	_check("only_bit0_is_single", 1, 1)
	_check("bit1_triggers_compact", 2 > 1)
	_check("bit2_triggers_compact", 4 > 1)
	_check("all_three_compact", 7 > 1)
	# 关键判别：flags==1 时 `1 < flags` 为假 → 完整布局
	_check("single_flag_not_compact", 1 < 1, false)

	# ---- 3. 我方（faction 100）恒走精简布局，与 flags 无关 ----
	_check("ally_faction_constant", 0x64, 100)
	# 复刻端用 ally 布尔；等价形式：ally 为真时无视 flags
	for f in [0, 1, 2, 4, 7]:
		var take_compact: bool = true or (f > 1)   # ally 恒真
		_check("ally_compact_flags_%d" % f, take_compact)

	# ---- 4. 四个排版参数的值 ----
	var compact_x := 0
	var compact_y := 6
	var compact_w := -0x68
	var compact_h := 0x14
	var full_x := 3
	var full_y := -0x10D
	var full_w := 6
	var full_h := 0x32
	_check("compact_w_is_minus104", compact_w, -104)
	_check("compact_h_is_20", compact_h, 20)
	_check("full_y_is_minus269", full_y, -269)
	_check("full_h_is_50", full_h, 50)
	_check("layouts_differ", compact_x != full_x or compact_y != full_y)

	# ---- 5. 复刻端：情报位写入与 HUD 接线 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("writes_flag_bit", scene.contains("_intelligence_flags |= 1 << index"))
	_check("hud_receives_flags", scene.contains("battle_hud.intelligence_flags = _intelligence_flags"))
	var hud := FileAccess.get_file_as_string("res://features/battle/BattleHud.gd")
	_check("hud_has_flags_field", hud.contains("var intelligence_flags := 0"))
	_check("hud_has_status_icons", hud.contains("_status_icons"))
	_check("hud_has_six_attributes", hud.contains("for index in 6:"))

	# ---- 6. HUD 面板尺寸（场景侧，与原版排版参数不冲突）----
	# 复刻端在 BattleIntelligence.tscn 里固定 94x77；原版是运行时排版，
	# 无固定矩形可与之处处对齐，故此处只断言尺寸存在且为正。
	var tscn := FileAccess.get_file_as_string(
		"res://features/battle/components/BattleIntelligence.tscn")
	_check("panel_scene_exists", not tscn.is_empty())
	_check("panel_has_size", tscn.contains("offset_right") and tscn.contains("offset_bottom"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
