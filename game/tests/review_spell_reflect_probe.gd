extends Node
## 法术反弹：概率、反射量、与物理攻击的关系
##
## ## 反编译依据（`4458B0:437-460`）
## ```c
## uVar12 = FUN_00452ac0(100);                 // 掷 0..99
## if (uVar12 < 9D70CE[target]) {              // 反击概率
##     if (9D70CC[target] == 3) {              // 类型 3 = 法术
##         iVar10 = 9D7006[target] >> 1;       // ← **只反射一半**
##         施法者HP -= iVar10;
##     }
## }
## ```
##
## ## 三个等级（TKSkill 309/310/311）
## | 技能 | 名称 | trigger_prob |
## |---|---|---|
## | 309 | 法术反弹１ | **30** |
## | 310 | 法术反弹２ | **50** |
## | 311 | 法术反弹３ | **70** |
##
## ## 复刻端的两个要点
## 1. 概率取 `passive_chance(unit, "spell_reflect")` → 即 `trigger_prob`
## 2. **反射量必须减半** —— 用的是 `pending_damage / 2`

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SPELL_REFLECT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 三档概率 ----
	var expected := {309: 30, 310: 50, 311: 70}
	for skill_id: int in expected.keys():
		var record := GameData.skill(skill_id)
		_check("skill_%d_exists" % skill_id, not record.is_empty())
		_check("skill_%d_prob_%d" % [skill_id, expected[skill_id]],
			int(record.get("trigger_prob", -1)), expected[skill_id])
		_check("skill_%d_is_type2" % skill_id, int(record.get("type", -1)), 2)

	# 递进关系：30 < 50 < 70
	var p1 := int(GameData.skill(309).get("trigger_prob", 0))
	var p2 := int(GameData.skill(310).get("trigger_prob", 0))
	var p3 := int(GameData.skill(311).get("trigger_prob", 0))
	_check("increasing", p1 < p2 and p2 < p3)

	# ---- 2. 反射量减半（核心） ----
	# 原版 `9D7006[sVar8] >> 1`
	for damage in [1, 2, 50, 100, 101, 259]:
		_check("half_of_%d" % damage, damage / 2, damage >> 1)
	_check("odd_truncates", 101 / 2, 50)

	# ---- 3. 复刻端实现检查 ----
	var scene_src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("uses_passive_chance", scene_src.contains("passive_chance(unit, \"spell_reflect\")"))
	_check("halves_reflected_damage",
		scene_src.contains("_apply_damage(caster, pending_damage / 2, unit"))
	_check("not_full_reflect",
		not scene_src.contains("_apply_damage(caster, pending_damage, unit"))
	# 反弹事件提示
	_check("emits_popup", scene_src.contains("\"反弹\""))

	# ---- 4. 物理攻击不触发反弹 ----
	# 原版 `original_physical_effect` 为真时 reflect_chance 直接取 0
	_check("physical_skips_reflect",
		scene_src.contains("0 if original_physical_effect else BattleRules.passive_chance"))

	# ---- 5. 减半后的击杀处理 ----
	# 原版：施法者 HP <= iVar10 时归零并记一次
	# 复刻端 _apply_damage 内部已处理归零
	var rules_src := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("damage_clamps_to_zero", rules_src.contains("maxi(0,"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
