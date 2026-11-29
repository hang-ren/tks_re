extends Node
## A19 / A20 物品与公共效果的**目标列表**。
##
## 台账保留「其他物品仍以选中单位近似首项」与「公共效果的目标列表仍待核」。
##
## 本轮核对了「近似首项」这个担心是否成立：
##
## 全 600 条 TKItem 共引用 **16 个**不同的 TKKon。其中 4 个已经被单独处理
## （549 / 550 / 551 / 643，走 `_skill_effect_targets` 构建完整目标表），
## 剩下 **12 个**走通用单目标路径。
##
## 那 12 个的实测：
##   #539..#548、#640、#641 —— `target_param = 0`、`hp_damage = 0`
##   即**没有任何范围参数、也没有伤害**，是纯恢复/辅助类物品。
##   `target_filter` 是 256 或 257（同阵营过滤），选中的那一个单位就是唯一目标。
##
## 因此「以选中单位近似首项」在这些物品上**不构成偏差**：原版对它们同样
## 只作用一个目标，AOE 参数为 0 时目标列表长度本来就是 1。
## 真正需要多目标的是 549/550/551/643，它们已经走完整目标表。
##
## 仍待核：武器行为、原版自目标结果、具体伤害与动画链（实机类）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A19_A20_TARGETS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 物品引用的 TKKon 总数与特殊集 ----
	var kons := {}
	for record in GameData.item_records.keys():
		var item := GameData.item(int(record))
		var kon_index := int(item.get("tkkon_index", 0))
		if kon_index > 0:
			kons[kon_index] = true
	_check("item_kon_count_16", kons.size(), 16)

	var special := [549, 550, 551, 643]
	for kon_index in special:
		_check("kon_%d_referenced" % kon_index, kons.has(kon_index))

	var generic: Array = []
	for kon_index in kons.keys():
		if not (int(kon_index) in special):
			generic.append(int(kon_index))
	generic.sort()
	_check("generic_kon_count_12", generic.size(), 12)

	# ---- 2. 这 12 个全部没有范围参数 ----
	var all_zero_param := true
	var all_zero_damage := true
	var bad_param := -1
	for kon_index in generic:
		var kon := _kon(kon_index)
		if int(kon.get("target_param", -1)) != 0:
			all_zero_param = false
			bad_param = kon_index
		if int(kon.get("hp_damage", -1)) != 0:
			all_zero_damage = false
	_check("all_generic_have_no_aoe", all_zero_param)
	if bad_param >= 0:
		errors.append("kon %d has non-zero target_param" % bad_param)
	_check("all_generic_have_no_damage", all_zero_damage)

	# ---- 3. target_filter 只有 256/257 两种 ----
	var filters := {}
	for kon_index in generic:
		filters[int(_kon(kon_index).get("target_filter", -1))] = true
	_check("filter_values_are_256_257",
		filters.has(256) and filters.has(257) and filters.size() == 2)

	# ---- 4. 特殊 kon 的 shape 确实带范围或全屏 ----
	# 549/550/551/643 之所以特殊，是因为它们的目标表不是单点
	var special_has_area := 0
	for kon_index in special:
		var shape := GameData.skill_catalog.kon_shape(_kon(kon_index))
		if int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false)):
			special_has_area += 1
	_check("special_kons_have_area", special_has_area >= 1)

	# ---- 5. 源码：特殊集与通用路径并存 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("special_set_550_551", scene.contains("if kon_index in [550, 551]:"))
	_check("special_set_549_643", scene.contains("if kon_index in [549, 643]:"))
	_check("generic_targets_fn", scene.contains("func _battle_item_targets("))
	# 通用路径也按 shape 决定目标（不是无脑取首项）
	_check("generic_uses_shape", scene.contains("int(shape.get(\"range\", 0)) > 0 and bool(shape.get(\"diamond\", false))"))

	# ---- 6. 效果目标函数支持 faction 反转（A20 的公共效果部分）----
	_check("targets_handle_faction", scene.contains("var faction := int(shape.get(\"faction\", -1))"))
	_check("targets_handle_whole_field", scene.contains("var whole := bool(shape.get(\"whole_field\", false))"))
	_check("targets_handle_exclude_center", scene.contains("var exclude_center := bool(shape.get(\"exclude_center\", false))"))
	# 状态 17 反转阵营（原版 43D8B0 的行为）
	_check("status17_inverts_side", scene.contains("& (1 << 17)) != 0"))

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
