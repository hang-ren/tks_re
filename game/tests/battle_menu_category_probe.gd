extends Node
## 战斗指令菜单：类别 + 独立技能 平级结构。
##
## 依据（用户说明 + 数据/源码验证）：
##   1. `TKSkill.type == 0` 且 `sub_count > 0` 的是**技能类别**组头，全表 20 个：
##      兵法(9)/仙术(10)/方术(10)/异术(10)/武术技能(25)/射击技能(13)/辅助技能(14)
##      /飞虹六式(6)/心剑(4)/奇谋(6)/天变(6)/仙云游步(3) …
##      覆盖范围是 [组头+1, 组头+sub_count]。
##   2. **独立技能** 98「脱离战场」、99「使用物品」：
##      TKT 9599/9600 文本明确写「独立技能」；它们不在任何组头的覆盖范围内，
##      自身也不是组头 → 与技能类别**平级**，各占一条菜单项。
##   3. 原版 `447DAC` 对 98 有 `== 0x62` 分支（概率判定 + `951940=0xFFFE`），
##      对 99 有 `== 99` 分支（走 9D6D4A 效果列表）。
##
## 旧实现把 98/99 从 `usable_skills()` 里直接排除，导致战斗中无法逃跑、
## 也没有"使用物品"技能入口。

const RULES := "res://features/battle/BattleRules.gd"
const SCENE := "res://features/battle/BattleScene.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("BATTLE_MENU_CATEGORY ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 类别组头：type==0 且 sub_count>0 ----
	var heads := {}
	var non_zero_type_with_sub := 0
	for key in GameData.skill_records.keys():
		var r = GameData.skill_records[key]
		if not (r is Dictionary):
			continue
		var t := int(r.get("type", -1))
		var sc := int(r.get("sub_count", -1))
		if sc <= 0:
			continue
		if t == 0:
			heads[int(r.get("index", -1))] = sc
		else:
			non_zero_type_with_sub += 1
	_check("category_head_count_is_20", heads.size(), 20)
	# 只有 type==0 的组头算类别（type 1/2/3 是被动技能，不占菜单项）
	_check("no_non_type0_group_heads", non_zero_type_with_sub, 0)

	# 已知类别的 sub_count
	var expect := {0: 9, 10: 10, 21: 10, 32: 10, 43: 25, 69: 13, 83: 14,
		100: 6, 107: 4, 143: 6, 151: 6, 158: 3}
	for head in expect.keys():
		_check("head_%d_sub_count" % int(head),
			int(heads.get(int(head), -1)), int(expect[head]))

	# ---- 2. 98/99 是独立技能：不在任何组覆盖内，也不是组头 ----
	var ids := heads.keys()
	ids.sort()
	for special in [98, 99]:
		_check("skill_%d_not_a_head" % special, heads.has(special), false)
		var covered := false
		for head in ids:
			var lo := int(head) + 1
			var hi := int(head) + int(heads[head])
			if lo <= special and special <= hi:
				covered = true
				break
		_check("skill_%d_not_covered_by_any_head" % special, covered, false)

	# ---- 3. 文本确认「独立技能」----
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	_check("tkt_loaded", tkt is Dictionary)
	if tkt is Dictionary:
		var d98 := str(tkt.get("9599", ""))
		var d99 := str(tkt.get("9600", ""))
		_check("tkt_9599_says_standalone", d98.contains("独立技能"))
		_check("tkt_9600_says_standalone", d99.contains("独立技能"))

	# ---- 4. 实现侧 ----
	var rules := FileAccess.get_file_as_string(RULES)
	var scene := FileAccess.get_file_as_string(SCENE)
	_check("rules_has_skill_categories", rules.contains("static func skill_categories"))
	_check("rules_scans_type0_and_sub_count",
		rules.contains("!= 0") and rules.contains("sub_count"))
	_check("scene_builds_rows_dynamically",
		scene.contains("func _battle_command_rows"))
	# 菜单生成改为「按槽位顺序」：98/99 与组头都在同一次槽位遍历里出现。
	_check("scene_emits_category_rows", scene.contains("sub_count := int(record.get"))
	_check("scene_has_item_standalone", scene.contains("skill_id == 99"))
	_check("scene_has_escape_standalone", scene.contains("skill_id == 98"))
	_check("scene_iterates_slots_in_order", scene.contains("for slot_index in mini(2, slots.size())"))
	_check("scene_escape_before_defend",
		scene.find("rows.append([&\"escape\"") < scene.find("rows.append([&\"defend\""))
	_check("scene_dispatches_category_prefix", scene.contains("skill:"))
	_check("scene_escape_probability",
		scene.contains('int(active.get("luk", 0))')
		and scene.contains("_rng.randi_range(0, 99)"))

func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
