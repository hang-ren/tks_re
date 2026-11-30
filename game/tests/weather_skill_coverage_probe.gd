extends Node
## 350 条技能逐行覆盖矩阵的审查探针（只读审查数据，运行时不用它做 gate）。
##
## 目的：证明天气覆盖不是只看 18 条 damaging=true：
##   · 350 行齐全，43 条元素标签全覆盖；
##   · 25 条 damaging=false 逐条有执行路径判定；
##   · 307 条无元素里 41 条物理/特殊伤害、11 条治疗、其余状态/被动/无效果都有记录；
##   · 运行时唯一元素来源仍是 SkillElements.gd，不存在第二份 18 条名单 gate。
const COVERAGE_PATH := "res://assets/data/weather_skill_coverage.json"
const ELEMENTS_PATH := "res://assets/data/tkskill_elements.json"
const BALANCE := preload("res://features/world/weather/WeatherBalance.gd")
const ELEMENTS := preload("res://features/world/weather/SkillElements.gd")

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	_run()

func _run() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(COVERAGE_PATH))
	_expect("覆盖矩阵可读", raw is Dictionary)
	if not raw is Dictionary:
		_finish()
		return
	var rows: Array = raw.get("rows", [])
	var counts: Dictionary = raw.get("counts", {})
	_expect("350 条齐全", rows.size() == 350)
	_expect("计数 total=350", int(counts.get("total", 0)) == 350)
	_expect("元素标签 43 条", int(counts.get("element_tagged", 0)) == 43)
	_expect("元素+damaging 18 条", int(counts.get("element_damaging", 0)) == 18)
	_expect("元素+非damaging 25 条", int(counts.get("element_nondamaging", 0)) == 25)
	_expect("无元素 307 条", int(counts.get("no_element", 0)) == 307)

	var seen := {}
	var element_rows: Array = []
	var nondamaging_element := 0
	var no_element := 0
	for row: Dictionary in rows:
		var index := int(row.get("index", -1))
		_expect("索引唯一 %d" % index, not seen.has(index))
		seen[index] = true
		var element := str(row.get("element", "无"))
		var damaging := bool(row.get("damaging", false))
		var path := str(row.get("execution_path", ""))
		_expect("第 %d 条有执行路径" % index, path != "")
		_expect("第 %d 条元素与运行时一致" % index, ELEMENTS.element(index) == element)
		_expect("第 %d 条天气适性标识与元素伤害一致" % index,
			ELEMENTS.has_weather_damage(index) == (element != "无" and damaging))
		if element != "无":
			element_rows.append(row)
			if not damaging:
				nondamaging_element += 1
			if damaging:
				_expect("damaging 元素技能 %d 有伤害路径" % index,
					path in ["direct_damage", "direct_damage_shape", "delayed_trap"])
			else:
				_expect("非 damaging 元素技能 %d 有明确去向" % index,
					path in ["delayed_trap", "weather_state_cure", "weather_state_inflict",
						"weather_state_no_action", "heal", "status_only", "summon", "passive", "skill_catalog"])
		else:
			no_element += 1
			# 无元素不代表完全无天气：HP 治疗仍受 heal 乘区影响；这里只排除伤害乘区。
			_expect("无元素技能 %d 不进入元素伤害乘区" % index,
				not _text(row.get("weather_effect")).begins_with("damage_scale"))
		# damaging=false 一律要给出判定（路径或 pending 说明），不能留空。
		if not damaging:
			_expect("non-damaging %d 有判定" % index,
				path != "none" or _text(row.get("pending")).length() > 0 or element == "无")

	_expect("逐行统计元素 43", element_rows.size() == 43)
	_expect("逐行统计元素非damaging 25", nondamaging_element == 25)
	_expect("逐行统计无元素 307", no_element == 307)

	# 25 条 damaging=false 里，陷阱 4 条、天变状态 3 条必须显式出现。
	var paths := {}
	for row: Dictionary in rows:
		var p := str(row.get("execution_path", ""))
		paths[p] = int(paths.get(p, 0)) + 1
	_expect("4 个延迟陷阱", int(paths.get("delayed_trap", 0)) == 4)
	_expect("152/153 解状态=2", int(paths.get("weather_state_cure", 0)) == 2)
	_expect("156 施加明镜=1", int(paths.get("weather_state_inflict", 0)) == 1)
	_expect("154/157 形状伤害=2", int(paths.get("direct_damage_shape", 0)) == 2)
	_expect("18 条直接伤害 = 16+2", int(paths.get("direct_damage", 0)) + int(paths.get("direct_damage_shape", 0)) == 18)
	_expect("物理/特殊无元素伤害 41", int(paths.get("physical_damage_no_element", 0)) == 41)
	_expect("治疗 11", int(paths.get("heal", 0)) == 11)

	# 待决记录必须落在无元素伤害或明确未决条目上，且内容非空。
	var pending := 0
	for row: Dictionary in rows:
		var pending_text := _text(row.get("pending"))
		if pending_text.length() > 0:
			pending += 1
			_expect("pending 条目 %d 有说明" % int(row["index"]), pending_text.length() > 8)
	_expect("待决记录 >= 41 条物理伤害", pending >= 41)

	# 13.4 陷阱映射：键必须是技能 ID 字符串 4/6/7/9；5/8 无元素；skill 9=kind 6。
	var traps: Dictionary = raw.get("traps", {})
	var trap_keys: Array = traps.keys()
	trap_keys.sort()
	_expect("陷阱键是 4/6/7/9", trap_keys == ["4", "6", "7", "9"])
	_expect("陷阱元素 4=土 6=水 7=火 9=毒",
		str(traps.get("4")) == "土" and str(traps.get("6")) == "水"
		and str(traps.get("7")) == "火" and str(traps.get("9")) == "毒")
	_expect("5/8 明确无元素", _ints(raw.get("trap_no_element", [])) == [5, 8])
	_expect("skill 9 对应 kind 6", int(raw.get("trap_kind", {}).get("9", -1)) == 6)
	_expect("不存在 kind 9 映射", not raw.get("trap_kind", {}).has("kind9"))
	_expect("陷阱行 9 的 kind 不是 9", int(raw.get("trap_kind", {}).get("9", 0)) != 9)

	# 11.3 逐行字段：验收状态与 WarPC 关联 TKKon 变体必须存在。
	var acceptance := {"verified": 0, "pending_evidence": 0, "not_applicable": 0}
	for row: Dictionary in rows:
		var status := str(row.get("acceptance", ""))
		if acceptance.has(status):
			acceptance[status] += 1
		else:
			_expect("条目 %d 验收状态合法" % int(row["index"]), false)
		_expect("条目 %d 有 skill_type/atk_type" % int(row["index"]),
			row.has("skill_type") and row.has("atk_type"))
	_expect("已验证入口 41 条", int(acceptance["verified"]) == 41)
	_expect("两种无元素陷阱有触发入口", int(paths.get("delayed_trap_no_element", 0)) == 2)
	_expect("三种移动自愈有恢复入口", int(paths.get("move_regen", 0)) == 3)
	_expect("待证据 41 条", int(acceptance["pending_evidence"]) == 41)

	# 运行时不得引用覆盖矩阵或第二份 18 条 gate。
	var scene_src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_expect("运行时不用覆盖矩阵", not scene_src.contains("weather_skill_coverage"))
	_expect("运行时无 18 条 gate", not scene_src.contains("is_direct_damage_skill"))
	_expect("运行时元素来源仍是 SkillElements", scene_src.contains("SkillElements.element(skill_id)"))

	# 数据化统计：每种天气影响多少条元素技能、倍率范围（条目等权诊断，不代表平衡）。
	for weather in [1, 2, 3, 4, 5, 6]:
		var affected := 0
		var low := 999.0
		var high := -999.0
		for row: Dictionary in element_rows:
			var scale := BALANCE.damage_scale(String(row["element"]), weather)
			if not is_equal_approx(scale, 1.0):
				affected += 1
				low = minf(low, scale)
				high = maxf(high, scale)
		_expect("天气 %d 至少影响一条元素技能" % weather, affected > 0)
		print("COVERAGE weather=%d affected=%d scale=[%.2f..%.2f]" % [weather, affected, low, high])

	_finish()

func _finish() -> void:
	for error in _errors:
		push_error(error)
	print("WEATHER_COVERAGE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _ints(values: Variant) -> Array[int]:
	var out: Array[int] = []
	if values is Array:
		for value in values:
			out.append(int(value))
	return out

func _text(value: Variant) -> String:
	return "" if value == null else str(value)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
