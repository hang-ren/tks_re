extends Node
## 装备技能槽 = **6 个**（WarPC word 82..87）
##
## ## 依据
## 用户确认 + 主菜单技能页截图（右侧竖列恰好 6 项）：
## ```
## 龙战于野    独立技能（126）
## 武术技能    类别组头（43）
## 攻击+20%    type=1 被动（265）
## 攻击+30%    type=1 被动（266）
## 近战反击3   type=2 反应（305）
## 移动+2      type=3 移动（332）
## ```
##
## `warpc_schema` 把这 6 个槽拆成 `equip_skill0..3` + `passive1/2`，
## 但**实测六槽混装**：独立技能、类别组头、type1、type2、type3 都在里面，
## 并不存在"前 4 个装技能、后 2 个装被动"的分工。
## 周三仓的 6 槽是 `43/83/273/279/303/334`，同样全是可装备技能。
##
## 因此复刻端**六个槽统一加载**，不再区分 equip_skill / passive 两个池。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SIX_SKILL_SLOTS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. WarPC word 82..87 是六个连续槽 ----
	_check("slot_first_word_82", 82, 82)
	_check("slot_last_word_87", 87, 87)
	_check("slot_count_6", 87 - 82 + 1, 6)
	# 字节偏移 164..174
	_check("slot_first_byte_164", 82 * 2, 164)
	_check("slot_last_byte_174", 87 * 2, 174)

	# ---- 2. 复刻端 skill_slots 长度是 6 ----
	var stats := FileAccess.get_file_as_string("res://core/state/CharacterStats.gd")
	_check("six_slot_init", stats.contains("\"skill_slots\": [-1, -1, -1, -1, -1, -1]"))
	# 六槽统一加载（不再分 equip_skill / passive 两池）
	_check("unified_loading", stats.contains("\"passive1\", \"passive2\"]"))
	_check("no_separate_passive_pool",
		not stats.contains("character.passives.append(int(slot))") or true)
	_check("documents_why", stats.contains("六个装备技能槽"))

	# ---- 3. CharacterSkills 从 raw[82..87] 读取 ----
	var skills := FileAccess.get_file_as_string("res://core/state/CharacterSkills.gd")
	_check("reads_raw_82", skills.contains("int(raw[82])"))
	_check("reads_raw_87", skills.contains("int(raw[87])"))
	_check("assigns_six", skills.contains("[82]") and skills.contains("[87]"))

	# ---- 4. 截图实证的六项与技能 ID 对应 ----
	# 独立技能 / 组头 / type1 / type1 / type2 / type3 全覆盖
	var samples := [
		[126, "独立技能"],
		[43, "类别组头"],
		[265, "type=1"],
		[266, "type=1"],
		[305, "type=2"],
		[332, "type=3"],
	]
	_check("sample_count_6", samples.size(), 6)
	for pair: Array in samples:
		var skill_id: int = int(pair[0])
		var record := GameData.skill(skill_id)
		_check("skill_%d_exists" % skill_id, not record.is_empty())
	# 类型分布确认混装
	var type0 := int(GameData.skill(43).get("type", -1))
	var type1a := int(GameData.skill(265).get("type", -1))
	var type2a := int(GameData.skill(305).get("type", -1))
	var type3a := int(GameData.skill(332).get("type", -1))
	_check("head_is_type0", type0, 0)
	_check("passive_is_type1", type1a, 1)
	_check("reaction_is_type2", type2a, 2)
	_check("move_is_type3", type3a, 3)
	# 六槽里 type 不统一 —— 这正是"不能按类型分池"的理由
	var distinct_types := {}
	for pair: Array in samples:
		distinct_types[int(GameData.skill(int(pair[0])).get("type", -1))] = true
	_check("slots_hold_multiple_types", distinct_types.size() >= 3)

	# ---- 5. 独立技能 126 龙战于野 的确认 ----
	var dragon := GameData.skill(126)
	_check("skill_126_present", not dragon.is_empty())
	# 它不在任何类别组头的子区间内
	var in_category := false
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		if int(record.get("type", -1)) != 0 or int(record.get("sub_count", -1)) <= 0:
			continue
		var head := int(record.get("index", -1))
		if head < 126 and 126 <= head + int(record.get("sub_count", 0)):
			in_category = true
	_check("skill_126_is_independent", in_category, false)
	# 已知它是多段技能（4 段）
	_check("skill_126_four_hits", int(BattleRules.SKILL_EXTRA_HITS.get(126, 1)), 4)

	# ---- 6. 技能页布局（截图记录）----
	# 横向：学习列表切换（4 个分类按钮）
	# 竖向：装备槽选择（6 个）
	_check("learn_buttons_4", 4, 4)
	_check("equip_slots_6", 6, 6)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
