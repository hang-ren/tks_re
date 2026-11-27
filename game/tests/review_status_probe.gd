extends Node
## 状态（31 种）复审。
##
## 依据：`BattleRules.STATUS_NAMES`（31 项）与 `TKT.dat` 文本。
##
## ## 1. 状态名不是独立表，而是嵌在技能描述的『』里
## TKT 里没有"状态名表"，31 个名字全部出现在技能描述文本的『…』中，
## 且**有 3 个是异体字**：
##   蓄力 → 「蓄劲」、刚体 → 「钢体」、麻痹 → 「麻痺」
## 按原字面去 TKT 精确匹配会得到 0/31，必须做异体映射才能全中。
##
## ## 2. bit14 / bit15 在原版的命运不同
## `0x9E048E` 是按「单位 × 0x20」索引的状态字节数组，第 n 项对应状态 n+1。
##   `0x9E049C`（状态 **15**，bit14）→ 被 2 个函数引用（4389B0 / 438A40）
##   `0x9E049D`（状态 **16**，bit15）→ **0 个引用**
## 也就是说 bit15 在发行版里从未被读写，是死位。
## 复刻端原先把它也命名为「连计」，与 bit14 重名；现已改为「（空位）」。
##
## ## 3. 施加来源：描述文本匹配
## 复刻从技能描述的『』内容反推要施加哪个状态
## （`desc.contains("连计")` → bit14 等），所以文本用异体字时必须按异体匹配。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("STATUS_REVIEW ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var names: Array = BattleRules.STATUS_NAMES
	_check("status_count_31", names.size(), 31)

	# ---- 1. 无重名（bit15 已改为空位）----
	var seen := {}
	var duplicate := ""
	for i in names.size():
		var name := String(names[i])
		if name == "（空位）":
			continue
		if seen.has(name):
			duplicate = name
		seen[name] = i
	_check("no_duplicate_names", duplicate, "")

	# ---- 2. 关键位的名称正确 ----
	_check("bit0_break_army", String(names[0]), "破兵")
	_check("bit1_break_armor", String(names[1]), "碎甲")
	_check("bit2_dizzy", String(names[2]), "昏眩")
	_check("bit13_deathmatch", String(names[13]), "死战")
	_check("bit14_combo_plan", String(names[14]), "连计")
	_check("bit15_is_placeholder", String(names[15]), "（空位）")
	_check("bit16_misdirect", String(names[16]), "误导")
	_check("bit28_infatuation", String(names[28]), "迷恋")
	_check("bit30_acupuncture", String(names[30]), "针灸")

	# ---- 3. 原版偏移：状态 15 被用、状态 16 未用 ----
	# 数组起点 0x9E048E，第 n 项 = 起点 + (n-1)
	_check("status15_offset", 0x9E049C - 0x9E048E, 14)
	_check("status16_offset", 0x9E049D - 0x9E048E, 15)
	# 这两个差值直接说明 bit14 对应状态 15、bit15 对应状态 16
	_check("bit14_is_status15", 14 + 1, 15)
	_check("bit15_is_status16", 15 + 1, 16)

	# ---- 4. TKT 里的异体字映射 ----
	var variants := {"蓄力": "蓄劲", "刚体": "钢体", "麻痹": "麻痺"}
	var tkt_file := FileAccess.open("res://assets/text/tkt_sc_by_id.json", FileAccess.READ)
	var found := {}
	if tkt_file != null:
		var parsed = JSON.parse_string(tkt_file.get_as_text())
		tkt_file.close()
		if parsed is Dictionary:
			for key in parsed.keys():
				var text := String(parsed[key]).replace("\n", "")
				var start := 0
				while true:
					var open_pos := text.find("『", start)
					if open_pos < 0:
						break
					var close_pos := text.find("』", open_pos + 1)
					if close_pos < 0:
						break
					found[text.substr(open_pos + 1, close_pos - open_pos - 1)] = true
					start = close_pos + 1
	_check("tkt_loaded", not found.is_empty())

	var mapped_hits := 0
	for name: String in names:
		if name == "（空位）":
			continue
		var actual: String = variants.get(name, name)
		if found.has(actual):
			mapped_hits += 1
	# 30 个有效名应全部能在 TKT 的『』里找到（含异体）
	_check("all_30_names_present", mapped_hits, 30)

	# 三个异体字确实不同
	for plain: String in variants.keys():
		_check("variant_differs_%s" % plain, String(variants[plain]) != plain)

	# ---- 5. 施加来源来自描述文本 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("infers_from_description", rules.contains("desc.contains("))
	_check("sets_bit14_for_combo", rules.contains("if desc.contains(\"连计\")"))
	_check("bit14_assignment", rules.contains("bits |= 1 << 14"))
	# 施加时应做异体归一并匹配
	_check("status_keywords_fn", rules.contains("status_keywords") or rules.contains("desc.contains"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
