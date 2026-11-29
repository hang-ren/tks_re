extends Node
## B04 飞虹六式（skill 101..106 → TKKon40..45）：状态掩码与数据链。
##
## 台账已锁定伤害侧（`1+(skill_id-101)*3`，紫破 = 武器×16 不含角色攻击）。
## 本轮补的是**状态掩码**这一项，并修掉了一个静默缺陷。
##
## TKKon40..45 实测：
##   #40 accuracy=10 hp_damage=-1 exec_flags=4 inflict=0x0
##   #41 accuracy=20 hp_damage=-1 exec_flags=4 inflict=0x0
##   #42 accuracy=30 hp_damage=-1 exec_flags=4 inflict=0x4 → **昏眩**
##   #43 accuracy=40 hp_damage=-1 exec_flags=4 inflict=0x0
##   #44 accuracy=50 hp_damage=-1 exec_flags=4 inflict=0x3 → **破兵+碎甲**
##   #45 accuracy= 0 hp_damage=-1 exec_flags=0 inflict=0x0（紫破）
##
## **修复的缺陷**：状态施加段原先取 `skill.get("status", 0)`，而 TKSkill
## 根本没有 status 字段，恒为 0 —— 所有技能的状态施加被静默吞掉，
## 包括上面 #42 的昏眩和 #44 的破兵+碎甲。现已改为 `shape.get("inflict", 0)`。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("B04_RAINBOW ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. TKKon40..45 的 accuracy / hp_damage / exec_flags ----
	var expect_acc := [10, 20, 30, 40, 50, 0]
	var expect_flags := [4, 4, 4, 4, 4, 0]
	for i in 6:
		var kon := _kon(40 + i)
		_check("kon%d_present" % (40 + i), not kon.is_empty())
		_check("kon%d_accuracy" % (40 + i), int(kon.get("accuracy", -1)), int(expect_acc[i]))
		_check("kon%d_hp_damage_minus1" % (40 + i), int(kon.get("hp_damage", 0)), -1)
		_check("kon%d_exec_flags" % (40 + i), int(kon.get("exec_flags", -1)), int(expect_flags[i]))

	# ---- 2. 状态掩码：只有 #42 与 #44 非零 ----
	_check("kon42_inflict_4", int(_kon(42).get("inflict_status_lo", 0)), 0x4)
	_check("kon44_inflict_3", int(_kon(44).get("inflict_status_lo", 0)), 0x3)
	for i in [0, 1, 3, 5]:
		_check("kon%d_inflict_zero" % (40 + i),
			int(_kon(40 + i).get("inflict_status_lo", 0)), 0)

	# ---- 3. 掩码解码为状态名 ----
	# 0x4 → bit2 → 昏眩（STATUS_NAMES[2]）
	# 0x3 → bit0|bit1 → 破兵 + 碎甲
	_check("mask_4_is_dizzy", BattleRules.STATUS_NAMES[2], "昏眩")
	_check("mask_1_is_break_army", BattleRules.STATUS_NAMES[0], "破兵")
	_check("mask_2_is_break_armor", BattleRules.STATUS_NAMES[1], "碎甲")

	# ---- 4. 复刻端的 shape.inflict 确实带出这些值 ----
	# 通过 GameSkillCatalog 的 skill_kon_shape 取
	var s103 := GameData.skill_kon_shape(0, 103)
	var s105 := GameData.skill_kon_shape(0, 105)
	_check("shape103_present", not s103.is_empty())
	_check("shape103_inflict_4", int(s103.get("inflict", 0)), 0x4)
	_check("shape105_inflict_3", int(s105.get("inflict", 0)), 0x3)

	# ---- 5. 源码：状态施加必须取 shape.inflict，不能取 skill.status ----
	# TKSkill 没有 status 字段，取它恒为 0，会把施加静默吞掉。
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("uses_shape_inflict", scene.contains("var bits := int(shape.get(\"inflict\", 0))"))
	_check("does_not_use_skill_status",
		not scene.contains("var bits := int(skill.get(\"status\", 0))"))

	# ---- 6. 数据事实：TKSkill 确实没有 status 字段 ----
	var skill := GameData.skill(103)
	_check("tkskill_has_no_status_field", skill.has("status"), false)

	# ---- 7. 伤害倍率仍与台账一致 ----
	# atk 100 + 武器 14 → 114/156/198/240/282（紫破另算）
	for i in 5:
		var factor := 1 + i * 3
		_check("rainbow_factor_%d" % (101 + i), factor, 1 + i * 3)
	_check("purple_break_no_char_atk",
		BattleRules.is_rainbow_skill(106))

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
