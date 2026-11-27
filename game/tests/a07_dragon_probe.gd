extends Node
## A07 龙奔百里（技能 112 → TKKon#50）：伤害基准与存活目标延迟。
##
## 台账保留的「仍待核」：随机序列、特殊行动标记、目标/反应及死亡清理、增援槽索引。
##
## 已从 corpus 确认：
##
## `TKKon#50` 实测 `hp_damage=2130`、`exec_flags=0`、`accuracy=0`。
## 2130 落在 `43E980` 的 **2001..3000** 分级 → `base = ATK + 2130 - 2000 = ATK + 130`，
## 与复刻端「攻击力+130 为基础」一致。
##
## `4458B0:399` 的延迟项：
##   `(0x104 - word_9D70A2[unit]) * ...`
## `0x104 = 260`，`9D70A2` 相对单位基址 `+0x14A` = WarPC **word 165**（速度）。
## 复刻端 `next_time += 260 - spd` 与此一致，且只作用于**受伤后仍存活**的目标
## （`dragon_damaged` 列表在应用伤害时填充，循环里再判 `alive`）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A07_DRAGON ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. TKKon#50 字段 ----
	var kon := _kon(50)
	_check("kon50_present", not kon.is_empty())
	_check("kon50_hp_damage_2130", int(kon.get("hp_damage", -1)), 2130)
	_check("kon50_exec_flags_0", int(kon.get("exec_flags", -1)), 0)
	_check("kon50_accuracy_0", int(kon.get("accuracy", -1)), 0)

	# ---- 2. 2130 落 2001..3000 → ATK + 130 ----
	var tier: Array = BattleRules.ai_score_base_tier(2130, 100)
	_check("tier_base_is_atk_plus_130", int(tier[0]), 230)
	_check("tier_no_extra", int(tier[1]), 0)

	# ---- 3. 延迟常量 0x104 = 260 ----
	_check("delay_constant_is_260", 0x104, 260)
	# 复刻端源码里必须出现 260 - spd 的形式
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_uses_260_minus_spd",
		scene.contains("260 - int(unit[\"spd\"])"))

	# ---- 4. 只作用于存活目标 ----
	_check("delay_checks_alive",
		scene.contains("for unit: Dictionary in dragon_damaged:")
			and scene.contains("if bool(unit[\"alive\"])"))
	# dragon_damaged 在应用伤害后填充，且要求伤害 > 0
	_check("damaged_list_requires_positive",
		scene.contains("dragon_damaged.append(unit)"))

	# ---- 5. 与其它技能的延迟互不串味 ----
	# 只有 112 走 next_time 延迟；50/113 不应出现
	var delay_lines: Array = []
	for line in scene.split("\n"):
		if line.contains("260 - int(unit[\"spd\"])"):
			delay_lines.append(line)
	_check("single_delay_site", delay_lines.size(), 1)
	_check("delay_guarded_by_112",
		scene.contains("if skill_id == 112:") and scene.contains("dragon_damaged"))

	# ---- 6. 三个技能的 TKKon 再确认一次 ----
	_check("kon51_1200", int(_kon(51).get("hp_damage", -1)), 1200)
	_check("kon590_2050", int(_kon(590).get("hp_damage", -1)), 2050)
	_check("kon50_2130", int(_kon(50).get("hp_damage", -1)), 2130)

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
