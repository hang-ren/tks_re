extends Node
## A06 连击攻击（技能 50 → TKKon#590）：命中次数与随机消耗。
##
## 台账保留的「仍待核」：原版随机序列、特殊行动标志、反应/死亡、动画时序。
##
## 现已从 corpus 确认的部分：
##
## `4458B0:132-145` 技能 50 (`0x32`) 分支设 `local_3e = 2`，随后
## `do { FUN_004434BC(...) } while (local_40 < local_3e)`（`:155-187`），
## 即**对一个目标连打 2 次**，每次进 `4434BC` 独立走伤害与命中。
##
## `local_3e` 的其它取值（同一 switch）：`0x51`(81)=3、`0x7E`(126)=4、其余=1。
##
## `TKKon#590` 实测 `hp_damage=2050`、`exec_flags=4`、`accuracy=50`，
## 2050 落在 `43E980` 的 **2001..3000** 分级 → `base = ATK + 2050 - 2000 = ATK + 50`，
## 复刻端注释「基础值先取攻击力+50」与此一致。
##
## 随机消耗：`452AC0` 的实参在汇编里可读（如 `PUSH 0x9` = `452AC0(9)`、
## `PUSH 0x6` = `452AC0(6)`），Hex-Rays 的 `FUN_00452ac0()` 是显示缺陷。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A06_COMBO ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. TKKon#590 的字段 ----
	var kon := _kon(590)
	_check("kon590_present", not kon.is_empty())
	_check("kon590_hp_damage_2050", int(kon.get("hp_damage", -1)), 2050)
	_check("kon590_exec_flags_4", int(kon.get("exec_flags", -1)), 4)
	_check("kon590_accuracy_50", int(kon.get("accuracy", -1)), 50)

	# ---- 2. 2050 落 2001..3000 → base = ATK + 50 ----
	var tier: Array = BattleRules.ai_score_base_tier(2050, 100)
	_check("tier_base_is_atk_plus_50", int(tier[0]), 150)
	_check("tier_no_extra", int(tier[1]), 0)
	# 复刻端 combo_damage 的 base 也应为 atk + 50
	var src := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("combo_base_is_atk_plus_50",
		src.contains("static func combo_damage") and src.contains("var base := int(caster.get(\"atk\", 0)) + 50"))

	# ---- 3. 连击是 2 次命中（local_3e = 2）----
	# 直接读源码确认复刻端也走两次判定
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("combo_dispatched_by_skill_50",
		scene.contains("skill_id == 50 and int(shape.get(\"hp_damage\", 0)) == 2050"))
	_check("combo_requires_flags_4",
		scene.contains("int(shape.get(\"exec_flags\", 0)) == 4"))

	# ---- 4. 多段命中：SKILL_EXTRA_HITS 必须与 4458B0 的 local_3e 一致 ----
	# 原版 local_3e：0x32(50)=2、0x51(81)=3、0x7E(126)=4、其余=1
	_check("extra_hits_50_is_2", int(BattleRules.SKILL_EXTRA_HITS.get(50, 1)), 2)
	_check("extra_hits_81_is_3", int(BattleRules.SKILL_EXTRA_HITS.get(81, 1)), 3)
	_check("extra_hits_126_is_4", int(BattleRules.SKILL_EXTRA_HITS.get(126, 1)), 4)
	_check("other_skills_single_hit", int(BattleRules.SKILL_EXTRA_HITS.get(113, 1)), 1)
	_check("table_size_is_3", BattleRules.SKILL_EXTRA_HITS.size(), 3)

	# ---- 5. 每次命中独立掷骰：同一 rng 连续两次结果应不同步 ----
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var caster := {"atk": 500, "status": 0, "status_source_slot": 0}
	var target := {"hp": 3000, "max_hp": 3000, "def": 20, "status": 0,
		"physical_resist": 0, "reaction_trigger": 0}
	var before := rng.state_value()
	var _d1 := BattleRules.combo_damage(caster, target, 50, 1, rng)
	var mid := rng.state_value()
	_check("combo_consumes_rng", mid != before)
	var _d2 := BattleRules.combo_damage(caster, target, 50, 1, rng)
	var after := rng.state_value()
	_check("combo_consumes_rng_twice", after != mid)

	# ---- 5. 三种连击技的 TKKon 不混淆 ----
	_check("kon51_is_1200", int(_kon(51).get("hp_damage", -1)), 1200)
	_check("kon50_is_2130", int(_kon(50).get("hp_damage", -1)), 2130)
	_check("kon590_is_2050", int(_kon(590).get("hp_damage", -1)), 2050)

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
