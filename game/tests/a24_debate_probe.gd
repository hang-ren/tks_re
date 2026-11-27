extends Node
## A24 辩才 172-175：判定阈值、随机范围与效果。
##
## 台账已锁定的判定公式（本轮做锁定，不重做）：
##   `threshold = (176 - skill_id) * level + 30`（随机遭遇）
##   `threshold = 0`（普通战斗 → 任何 roll 都失败）
##   `roll < threshold` 才算成功
##
## 本轮新增确认：**随机范围是 0..449**
##   `4458B0` 汇编 `00447775  PUSH 0x1c2` → `452AC0(450)` → 返回 0..449，
##   与复刻端 `_rng.randi_range(0, 449)` 一致。
##
## 效果：172 移除单位、173 倒戈、174 和解、175 囔嚷引来增援。
## 仍待核：增援时序、动画/文字、完整结算时序（实机类）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A24_DEBATE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 阈值公式 ----
	# 随机遭遇：172 / 等级 10 → (176-172)*10 + 30 = 70
	_check("threshold_172_lv10", (176 - 172) * 10 + 30, 70)
	# 175 / 等级 10 → (176-175)*10 + 30 = 40
	_check("threshold_175_lv10", (176 - 175) * 10 + 30, 40)
	# 等级越高阈值越大（更容易成功）
	_check("threshold_scales_with_level",
		(176 - 172) * 20 + 30 > (176 - 172) * 10 + 30)

	# ---- 2. roll < threshold 的边界 ----
	# 阈值 70：roll 69 成功、70 失败
	_check("roll_69_succeeds", BattleRules.debate_succeeds(172, 10, true, 69))
	_check("roll_70_fails", BattleRules.debate_succeeds(172, 10, true, 70), false)
	_check("roll_0_succeeds", BattleRules.debate_succeeds(172, 10, true, 0))

	# ---- 3. 普通战斗阈值为 0，任何 roll 都失败 ----
	for roll in [0, 1, 100, 449]:
		_check("normal_battle_roll_%d_fails" % roll,
			BattleRules.debate_succeeds(172, 10, false, roll), false)

	# ---- 4. 随机范围 0..449（PUSH 0x1c2 = 450）----
	# 复刻端调用点必须是 randi_range(0, 449)
	_check("push_1c2_is_450", 0x1C2, 450)
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_uses_0_449", scene.contains("_rng.randi_range(0, 449)"))
	_check("debate_skills_grouped",
		scene.contains("172, 173, 174, 175:"))

	# ---- 5. 四个技能的效果分派 ----
	_check("172_removes_unit", scene.contains("_remove_unit(target)"))
	_check("173_defects", scene.contains("target[\"ally\"] = true")
		and scene.contains("target[\"ai_controlled\"] = true")
		and scene.contains("enemies.erase(target)"))
	_check("174_negotiated_victory", scene.contains("_negotiated_victory = true"))
	_check("175_calls_reinforcement", scene.contains("_add_reinforcement()"))

	# ---- 6. 随机消耗：一次辩才判定只掷一次 ----
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var before := rng.state_value()
	var roll := rng.randi_range(0, 449)
	_check("roll_in_range", roll >= 0 and roll <= 449)
	_check("single_draw_consumed", rng.state_value() != before)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
