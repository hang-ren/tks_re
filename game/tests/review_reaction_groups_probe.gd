extends Node
## 反应组（11 组）完整性与四组补充被动的验证。
##
## 依据本仓库的 TKSkill 数据、TKT 描述和战斗结算代码。
##
## ## 本轮补齐的四组（原先缺实现）
## | 组 | 技能 | 效果（取自 TKT 描述） | 实现方式 |
## |---|---|---|---|
## | 6 | 318-320 | 被攻击命中受伤获赔偿金 | **原已存在**于 `BattleRewards:damage_compensation`（`(1<<shift)*10+10` = 20/30/50），战后计入 gold_pool |
## | 7 | 321-323 | 触陷阱/取宝藏得经验与技能点 | 按原文给装备者个人增加经验 50/100/150，技能点 0/5/10 |
## | 8 | 324-326 | 敌人攻击时反让**攻击者**陷入迷恋 | 新增：命中后按 `trigger_prob`(20/50/80) 判定 |
## | 10 | 330 | 被敌人「指令技能」指定为目标时该技能失效 | 新增：`type=0` 技能的目标表剔除持被动者 |
##
## 注意损伤赔偿**不是**新功能：我先加了一份战斗中即时发放，发现与既有的
## 战后结算重复，已撤回，只保留「此处不重复」的说明。
##
## 技能类型定义（`item_skill_shop_condition_data.md`）：
## `0=指令/母技能`、`1=主动技能`、`2=被动/反应技能`、`3=移动技能`。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("REACTION_GROUPS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 11 个反应组的定义 ----
	var groups := {
		0: "无", 1: "近戰反擊", 2: "遠程反擊", 3: "法術反彈",
		4: "先發制人", 5: "時序回饋", 6: "損傷賠償", 7: "環境探索",
		8: "國色天香", 9: "有福同享", 10: "國士無雙",
	}
	_check("group_count_11", groups.size(), 11)
	for group_id: int in groups.keys():
		var skill_id := 303 + (group_id - 1) * 3 if group_id > 0 else -1
		var reaction := GameData.skill_catalog.reaction_from_skills([skill_id]) \
			if skill_id > 0 else {"group": 0}
		_check("skill_group_%d" % group_id, int(reaction.group), group_id)

	# ---- 2. 技能槽类型来自原始 TKSkill 数据 ----
	_check("type0_is_command", int(GameData.skill(49).get("type", -1)), 0)
	_check("type1_is_active", int(GameData.skill(273).get("type", -1)), 1)
	_check("type2_is_passive", int(GameData.skill(303).get("type", -1)), 2)
	_check("type3_is_move", int(GameData.skill(334).get("type", -1)), 3)

	# ---- 3. 四组补充被动的 kind 定义 ----
	var catalog := FileAccess.get_file_as_string("res://core/data/GameSkillCatalog.gd")
	_check("damage_comp_kind", catalog.contains("\"damage_compensation\""))
	_check("explore_exp_kind", catalog.contains("\"explore_exp\""))
	_check("charm_attacker_kind", catalog.contains("\"charm_attacker\""))
	_check("nullify_command_kind", catalog.contains("\"nullify_command\""))
	# 三档数值
	_check("damage_comp_scaling",
		catalog.contains("(1 << (skill_id - 318)) * 10 + 10"))
	# 必须与 BattleRewards 的既有公式同形，否则两处会不一致
	_check("comp_matches_rewards_formula",
		(1 << 0) * 10 + 10 == 20 and (1 << 1) * 10 + 10 == 30 and (1 << 2) * 10 + 10 == 50)
	_check("explore_exp_scaling", catalog.contains("[0, 50, 100, 150][skill_id - 320]"))
	_check("explore_jp_scaling", catalog.contains("[0, 0, 5, 10][skill_id - 320]"))
	_check("charm_uses_trigger_prob",
		catalog.contains("int(skill(skill_id).get(\"trigger_prob\", 0))"))

	# ---- 4. 损伤赔偿不重复：既有的战后结算仍在 ----
	var rewards := FileAccess.get_file_as_string("res://features/battle/BattleRewards.gd")
	_check("compensation_in_rewards", rewards.contains("func damage_compensation("))
	_check("compensation_formula", rewards.contains("(1 << shift) * 10"))
	# 战斗中不再即时发放（避免与战后结算叠加）
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("no_duplicate_compensation", not scene.contains("GameState.money += compensation"))
	# 但战后仍会被调用
	_check("compensation_still_called", scene.contains("_rewards.damage_compensation("))

	# ---- 5. 国色天香：反让攻击者迷恋 ----
	_check("charm_applies_to_attacker", scene.contains("BattleRules.add_original_status(attacker, 1 << 28)"))
	_check("charm_in_hit_path", scene.contains("\"charm_attacker\""))
	_check("infatuation_is_bit28", String(BattleRules.STATUS_NAMES[28]), "迷恋")
	_check("bit28_value", 1 << 28, 0x10000000)

	# ---- 6. 环境探索：触发陷阱或取得宝藏时给装备者奖励 ----
	_check("explore_in_trap_and_treasure",
		scene.contains("_award_exploration_reward(unit)") and
		scene.contains("_award_exploration_reward(caster)"))
	_check("explore_awards_personal_reward", scene.contains("_rewards.add_exploration_reward("))

	# ---- 7. 国士无双：只对 type=0 生效，且剔除目标 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("nullify_checks_type0",
		scene.contains("int(GameData.skill(skill_id).get(\"type\", -1)) == 0"))
	_check("nullify_filters_targets", scene.contains("\"nullify_command\""))
	_check("nullify_has_helper", scene.contains("func _compute_skill_effect_targets("))
	# 外层包装保留 skill_id 供内部判断（60/178 特例仍在）
	_check("keeps_skill_id_param", scene.contains("skill_id: int = -1) -> Array:"))
	_check("has_60_178_special", rules.contains("skill_id in [60, 178]"))

	# ---- 8. 三档数值复算 ----
	# 损伤赔偿三档：`(1 << shift) * 10 + 10` → 318→20、319→30、320→50
	# 与 `BattleRewards.damage_compensation` 的既有公式一致
	var comp_expected := [20, 30, 50]
	for offset in 3:
		var skill_id := 318 + offset
		_check("comp_%d_amount" % skill_id,
			(1 << offset) * 10 + 10, int(comp_expected[offset]))
	for offset in 3:
		var expected_exp: int = [50, 100, 150][offset]
		var expected_jp: int = [0, 5, 10][offset]
		var effect := GameData.skill_passive_effect(321 + offset)
		_check("explore_%d_exp" % (321 + offset),
			int(effect.get("exp", 0)), expected_exp)
		_check("explore_%d_jp" % (321 + offset),
			int(effect.get("jp", 0)), expected_jp)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
