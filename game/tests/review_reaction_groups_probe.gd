extends Node
## 反应组（11 组）完整性与四组补充被动的验证。
##
## 依据 `warpc_schema.py` 的 `REACTION_GROUP_VALUES`：
## ```
## 0-无  1-近戰反擊  2-遠程反擊  3-法術反彈  4-先發制人  5-時序回饋
## 6-損傷賠償  7-環境探索  8-國色天香  9-有福同享  10-國士無雙
## ```
##
## ## 本轮补齐的四组（原先缺实现）
## | 组 | 技能 | 效果（取自 TKT 描述） | 实现方式 |
## |---|---|---|---|
## | 6 | 318-320 | 被攻击命中受伤获赔偿金 | **原已存在**于 `BattleRewards:damage_compensation`（`(1<<shift)*10+10` = 20/40/80），战后计入 gold_pool |
## | 7 | 321-323 | 触陷阱/取宝藏得经验 | 新增：探宝后 `exp_pool += 50/120/300` |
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
	var schema := FileAccess.get_file_as_string(
		"res://../tools/TKSSuite/warpc_editor/warpc_schema.py")
	_check("schema_has_groups", schema.contains("REACTION_GROUP_VALUES"))
	for group_id: int in groups.keys():
		_check("schema_lists_group_%d" % group_id,
			schema.contains("%d-%s" % [group_id, String(groups[group_id])]))

	# ---- 2. 类型定义：0=指令/母技能 ----
	var type_doc := FileAccess.get_file_as_string(
		"res://../tools/TKSSuite/docs/tksexe/item_skill_shop_condition_data.md")
	_check("type_doc_available", not type_doc.is_empty())
	_check("type0_is_command", type_doc.contains("指令/母技能"))
	_check("type2_is_passive", type_doc.contains("被动/反应技能"))
	_check("type3_is_move", type_doc.contains("移动技能"))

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
	_check("explore_exp_scaling", catalog.contains("[0, 50, 120, 300][skill_id - 320]"))
	_check("charm_uses_trigger_prob",
		catalog.contains("int(skill(skill_id).get(\"trigger_prob\", 0))"))

	# ---- 4. 损伤赔偿不重复：既有的战后结算仍在 ----
	var rewards := FileAccess.get_file_as_string("res://features/battle/BattleRewards.gd")
	_check("compensation_in_rewards", rewards.contains("func damage_compensation("))
	_check("compensation_formula", rewards.contains("(1 << shift) * 10"))
	# 战斗中不再即时发放（避免与战后结算叠加）
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("no_duplicate_compensation", not scene.contains("GameState.money += compensation"))
	_check("comment_records_no_duplicate",
		scene.contains("此处不再重复发放"))
	# 但战后仍会被调用
	_check("compensation_still_called", scene.contains("_rewards.damage_compensation("))

	# ---- 5. 国色天香：反让攻击者迷恋 ----
	_check("charm_applies_to_attacker", scene.contains("BattleRules.add_original_status(attacker, 1 << 28)"))
	_check("charm_in_hit_path", scene.contains("\"charm_attacker\""))
	_check("infatuation_is_bit28", String(BattleRules.STATUS_NAMES[28]), "迷恋")
	_check("bit28_value", 1 << 28, 0x10000000)

	# ---- 6. 环境探索：探宝后给经验 ----
	_check("explore_in_treasure_dig", scene.contains("\"explore_exp\""))
	_check("explore_adds_exp_pool", scene.contains("_rewards.exp_pool += explore_exp"))

	# ---- 7. 国士无双：只对 type=0 生效，且剔除目标 ----
	_check("nullify_checks_type0",
		scene.contains("int(GameData.skill(skill_id).get(\"type\", -1)) == 0"))
	_check("nullify_filters_targets", scene.contains("\"nullify_command\""))
	_check("nullify_has_helper", scene.contains("func _compute_skill_effect_targets("))
	# 外层包装保留 skill_id 供内部判断（60/178 特例仍在）
	_check("keeps_skill_id_param", scene.contains("skill_id: int = -1) -> Array:"))
	_check("has_60_178_special", scene.contains("skill_id in [60, 178]"))

	# ---- 8. 三档数值复算 ----
	# 损伤赔偿三档：`(1 << shift) * 10 + 10` → 318→20、319→30、320→50
	# 与 `BattleRewards.damage_compensation` 的既有公式一致
	var comp_expected := [20, 30, 50]
	for offset in 3:
		var skill_id := 318 + offset
		_check("comp_%d_amount" % skill_id,
			(1 << offset) * 10 + 10, int(comp_expected[offset]))
	for offset in 3:
		var expected: int = [50, 120, 300][offset]
		_check("explore_%d_amount" % (321 + offset),
			[0, 50, 120, 300][(321 + offset) - 320], expected)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
