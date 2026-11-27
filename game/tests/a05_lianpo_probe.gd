extends Node
## A05 连破五岳（技能 113 → TKKon#51）：伤害语义与人数倍率边界。
##
## 台账保留的两点「仍待核」：
##   1. 人数倍率是否生效
##   2. 反弹与整场效果
##
## 现已确认（数据 + 反编译）：
##
## `TKKon#51` 实测 `hp_damage=1200`、`exec_flags=4`、`accuracy=20`。
##
## `43E980:142-146` 的分级：
##   1200 落在 **1001..2000** 区间 → 只取「额外项」`local_1c = 1200-1000 = 200`，
##   **基础值本身不被改写**。人数倍率（`case 0x71` 的 `目标数 * 基础值 / 3`）
##   属于**评分侧**，与伤害侧的分级互不影响。
##
## 伤害侧 `4400DC` 走 `local_30 = targetHP * local_1c / 100`，即
## `targetHP * 200 / 100 = targetHP * 2`（目标当前 HP 的 200%）。
## 复刻端 physical_percentage_damage 直接按该百分比结算并跳过防御掷骰。
##
## 因此 A05 的「人数倍率不进入」结论成立：1200 不触发人数分支。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A05_LIANPO ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. TKKon#51 的实际字段 ----
	var kon := _kon(51)
	_check("kon51_present", not kon.is_empty())
	_check("kon51_hp_damage_1200", int(kon.get("hp_damage", -1)), 1200)
	_check("kon51_exec_flags_4", int(kon.get("exec_flags", -1)), 4)
	_check("kon51_accuracy_20", int(kon.get("accuracy", -1)), 20)

	# ---- 2. 1200 落在 1001..2000 区间，只产生额外项 ----
	var tier: Array = BattleRules.ai_score_base_tier(1200, 100)
	_check("tier_base_unchanged", int(tier[0]), 1200)
	_check("tier_extra_is_200", int(tier[1]), 200)

	# ---- 3. 伤害倍率换算：hp*2 ----
	# kon_hp_damage_multiplier 返回的是「相对 atk 的倍率」，
	# 取 atk=100 时 value=1200 应得 (hp*2)/100
	var caster := {"atk": 100}
	var target := {"hp": 500, "max_hp": 800}
	var mult := BattleRules.kon_hp_damage_multiplier(1200, caster, target, 113)
	# (500 * 200 / 100) / 100 = 10.0
	_check("multiplier_matches_hp_ratio", absf(mult - 10.0) < 0.01)

	# ---- 4. 与同系列其它技能不混淆 ----
	# A05=TKKon#51 (1200/flags4)、A06=TKKon#590 (2050/flags4)、A07=TKKon#50 (2130/flags0)
	# 注意 50/51 是 **TKKon 索引**，与技能 ID 113/112/50 不是一回事。
	for pair in [[590, 2050, 4], [50, 2130, 0]]:
		var k := _kon(pair[0])
		_check("kon%d_hp_damage" % int(pair[0]), int(k.get("hp_damage", -1)), int(pair[1]))
		_check("kon%d_exec_flags" % int(pair[0]), int(k.get("exec_flags", -1)), int(pair[2]))
	_check("three_skills_distinct",
		_kon(51).get("hp_damage") != _kon(590).get("hp_damage")
			and _kon(590).get("hp_damage") != _kon(50).get("hp_damage"))

	# ---- 5. 复刻端分派条件精确 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("dispatch_requires_percentage_band",
		scene.contains("hp_damage > 1000 and hp_damage <= 2000")
			and scene.contains("elif physical_percentage_effect:"))
	_check("dispatch_requires_physical_flags4",
		scene.contains("int(skill.get(\"atk_type\", 0)) == 0")
			and scene.contains("(int(shape.get(\"exec_flags\", 0)) & 4) != 0"))

	# ---- 6. 评分侧 113 的人数倍率 ----
	# base 100 → *3 = 300；目标数 2 → 300 + 2*300/3 = 500
	_check("score_113_triple_plus_targets",
		BattleRules.ai_score_skill_branch(113, 100, 0, 50, 100, 0, 2, 0), 500)

## GameData 没有 kon(id) 访问器，直接从 tkkon_records 按 index 找。
func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
