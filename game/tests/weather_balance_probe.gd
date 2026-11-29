extends Node
## 属性平衡校验机制：表结构、覆盖度、边界钳制、单调性、以及"每种天气都有得有失"。
##
## 这不是"跑一遍不报错"的冒烟测试，而是把平衡表的**语义约束**写死：
##   1. 六种天候齐全，图标 id 0..5 不重复
##   2. 元素名必须在声明的元素表里（防止简体/繁体写混后静默失效）
##   3. 技能元素表里出现过的元素，至少有一种天候会影响它（否则该元素对天气免疫）
##   4. 每种天候都必须同时有增益与减益
##   5. 系数在 ±50% 内，移动/命中在合理区间
##   6. 方向性：烈陽强化火、暴雨强化水、風雲加移动、雷霆削移动
const BALANCE := preload("res://features/world/weather/WeatherBalance.gd")
const ELEMENTS_PATH := "res://assets/data/tkskill_elements.json"

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var raw: Dictionary = Assets.load_json("data/weather_balance.json")
	_expect("平衡表可读", not raw.is_empty())
	var declared: Array = raw.get("elements", [])
	var weathers: Dictionary = raw.get("weathers", {})
	_expect("六种天候齐全", weathers.size() == 6)

	var icon_ids: Array = []
	for key in weathers.keys():
		var w: Dictionary = weathers[key]
		icon_ids.append(int(w.get("icon", -1)))
		_expect("天气 %s 有名称" % key, String(w.get("name", "")) != "")
		_expect("天气 %s 有效果文案" % key, String(w.get("summary", "")).length() > 4)
		_expect("天气 %s 图标 id 在 0..5" % key, int(w.get("icon", -1)) >= 0 and int(w.get("icon", -1)) <= 5)
	icon_ids.sort()
	_expect("六个图标 id 互不重复", icon_ids == [0, 1, 2, 3, 4, 5])

	# 元素名一致性 + 每种天候都要有得有失
	var touched := {}
	for key in weathers.keys():
		var w: Dictionary = weathers[key]
		var mods: Dictionary = w.get("damage", {})
		var has_buff := false
		var has_debuff := false
		for element in mods.keys():
			_expect("天气 %s 的元素『%s』在声明表内" % [key, element], declared.has(element))
			var value := float(mods[element])
			_expect("天气 %s 的 %s 系数在 ±50%% 内" % [key, element], absf(value) <= 0.5)
			if value > 0.0:
				has_buff = true
			if value < 0.0:
				has_debuff = true
			if not touched.has(element):
				touched[element] = 0
			touched[element] += 1
		if int(w.get("move", 0)) > 0:
			has_buff = true
		if int(w.get("move", 0)) < 0:
			has_debuff = true
		if int(w.get("hit", 0)) < 0:
			has_debuff = true
		if int(w.get("hit", 0)) > 0:
			has_buff = true
		if float(w.get("heal", 0.0)) > 0.0:
			has_buff = true
		if float(w.get("heal", 0.0)) < 0.0:
			has_debuff = true
		_expect("天气 %s 有增益" % key, has_buff)
		_expect("天气 %s 有减益" % key, has_debuff)
		_expect("天气 %s 移动加减在 ±3 内" % key, absi(int(w.get("move", 0))) <= 3)
		_expect("天气 %s 命中修正在 ±20 内" % key, absi(int(w.get("hit", 0))) <= 20)

	# 技能元素表里出现过的元素，必须被至少一种天气影响
	var skill_elements: Array = _skill_elements()
	for element in skill_elements:
		_expect("元素『%s』至少被一种天候影响" % element, touched.has(element))

	# 方向性
	_expect("烈陽强化火系", BALANCE.damage_scale("火", 1) > 1.0)
	_expect("烈陽削弱水系", BALANCE.damage_scale("水", 1) < 1.0)
	_expect("暴雨强化水系", BALANCE.damage_scale("水", 2) > 1.0)
	_expect("暴雨削弱火系", BALANCE.damage_scale("火", 2) < 1.0)
	_expect("風雲加移动力", BALANCE.move_delta(3) > 0)
	_expect("雷霆削移动力", BALANCE.move_delta(6) < 0)
	_expect("未声明元素不改变伤害", is_equal_approx(BALANCE.damage_scale("無", 1), 1.0))

	# 影响面：用固定种子抽样，确认每种天候的平均倍率都不等于 1（真在起作用）
	var mc := _monte_carlo(skill_elements)
	for id in [1, 2, 3, 4, 5, 6]:
		var recorded: float = mc[id]
		_expect("天气 %d 平均倍率偏离 1.0（%.4f）" % [id, recorded], absf(recorded - 1.0) > 0.0005)

	report(mc)
	_report_impact(skill_elements)
	# 对称性/叠加边界：乘区只按天气+元素，不接收阵营；旧倍率不参与运行时。
	var balance_src := FileAccess.get_file_as_string("res://features/world/weather/WeatherBalance.gd")
	_expect("伤害乘区不接收阵营参数", balance_src.contains("func damage_scale(element: String, id: int)"))
	var scene_src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_expect("运行时无旧倍率引用", not scene_src.contains("LegacyEvidence."))
	_expect("运行时只读 WeatherClock", scene_src.contains("Weather.current_weather()"))
	for error in _errors:
		push_error(error)
	print("WEATHER_BALANCE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _skill_elements() -> Array:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(ELEMENTS_PATH))
	if not raw is Dictionary:
		return []
	var seen := {}
	for row in raw.get("rows", []):
		var element := String(row.get("element", "无"))
		if element != "无":
			seen[element] = true
	var out: Array = seen.keys()
	out.sort()
	return out

## 固定种子的抽样：按技能元素分布，估计每种天气的平均伤害倍率。
func _monte_carlo(skill_elements: Array) -> Dictionary:
	var seed_value := 20261127
	var counts := {}
	var totals := {}
	for id in [1, 2, 3, 4, 5, 6]:
		counts[id] = 0
		totals[id] = 0.0
	for i in 1500:
		seed_value = (seed_value * 1103515245 + 12345) & 0x7FFFFFFF
		if skill_elements.is_empty():
			break
		var element: String = skill_elements[(seed_value >> 16) % skill_elements.size()]
		for id in [1, 2, 3, 4, 5, 6]:
			totals[id] += BALANCE.damage_scale(element, id)
			counts[id] += 1
	var out := {}
	for id in [1, 2, 3, 4, 5, 6]:
		out[id] = float(totals[id]) / maxf(1.0, float(counts[id]))
	return out

func report(mc: Dictionary) -> void:
	var parts: Array[String] = []
	for id in [1, 2, 3, 4, 5, 6]:
		parts.append("%s=%.3f" % [BALANCE.display_name(id), mc[id]])
	print("WEATHER_BALANCE 平均倍率 ", ", ".join(parts))

## 13.5 诊断：按天气/元素/入口统计影响面与倍率范围（条目等权，不代表平衡）。
func _report_impact(elements: Array) -> void:
	var raw: Dictionary = Assets.load_json("data/tkskill_elements.json")
	var counts := {}
	for row in raw.get("rows", []):
		var element := String(row.get("element", "无"))
		if element != "无":
			counts[element] = int(counts.get(element, 0)) + 1
	for id in [1, 2, 3, 4, 5, 6]:
		var affected := 0
		var low := 99.0
		var high := -99.0
		var parts: Array[String] = []
		for element in elements:
			var scale := BALANCE.damage_scale(String(element), id)
			if not is_equal_approx(scale, 1.0):
				affected += int(counts.get(element, 0))
				low = minf(low, scale)
				high = maxf(high, scale)
				parts.append("%s:%d×%.2f" % [element, int(counts.get(element, 0)), scale])
		print("WEATHER_BALANCE_IMPACT %s affected_skills=%d range=[%.2f..%.2f] %s" % [
			BALANCE.display_name(id), affected, low, high, ", ".join(parts)])
	print("WEATHER_BALANCE_IMPACT note=条目等权诊断，未按胜率/章节进度加权，不声称完成平衡")

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
