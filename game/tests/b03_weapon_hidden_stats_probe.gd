extends Node
## B03a / B03b / B03c 核对：武器与饰品的隐藏属性。
##
## 台账记载的三项已核对结论，本探针固化，防止后续被"文本修正"带偏。
##
##   B03a 蝎尾矛 index=204：atk=14 hit=20 attach_skill=259（命中被动）
##   B03b 天妖戟 index=234：atk=18 hit=8  attach_skill=292（经验被动）
##   B03c 烽火石 index=443：atk=5 hit=5 dodge=0 mp_inc=0
##        TKT 11045 却写「攻击＋5、闪避＋5」—— 原版文本与字段冲突。
##        字段是 hit（命中）不是 dodge（闪避），也不涉及 mp_inc（内力）。
##
## 结论：复刻沿用 TKItem 字段，不按文案臆改闪避或内力加成。

const CASES := [
	{"index": 204, "name": "蝎尾矛", "atk": 14, "hit": 20, "attach": 259},
	{"index": 234, "name": "天妖戟", "atk": 18, "hit": 8, "attach": 292},
	{"index": 443, "name": "烽火石", "atk": 5, "hit": 5, "attach": 255},
]

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("B03_WEAPON_HIDDEN_STATS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var items := {}
	for r in _as_array(_load_json("res://assets/data/tkitem.json")):
		items[int(r.get("index", -1))] = r
	_check("tkitem_loaded", items.size() > 0)

	for case in CASES:
		var idx := int(case.index)
		var r: Dictionary = items.get(idx, {})
		_check("%s_%d_present" % [case.name, idx], not r.is_empty())
		if r.is_empty():
			continue
		_check("%s_%d_atk" % [case.name, idx], int(r.get("atk", -1)), case.atk)
		_check("%s_%d_hit" % [case.name, idx], int(r.get("hit", -1)), case.hit)
		_check("%s_%d_attach_skill" % [case.name, idx],
			int(r.get("attach_skill", -1)), case.attach)

	# B03a/B03b 的被动技能记录必须存在且非空。
	var skills := {}
	for r in _as_array(_load_json("res://assets/data/tkskill.json")):
		skills[int(r.get("index", -1))] = r
	for sid in [259, 292, 255]:
		_check("attach_skill_%d_present" % sid, skills.has(sid))

	# B03c：烽火石 dodge 与 mp_inc 都是 0 —— 与 TKT 11045 的「闪避＋5」冲突。
	var stone: Dictionary = items.get(443, {})
	_check("fenghuoshi_dodge_is_zero", int(stone.get("dodge", -1)), 0)
	_check("fenghuoshi_mp_inc_is_zero", int(stone.get("mp_inc", -1)), 0)

	# B03c：原始文案确实写「闪避＋5」，而字段给的是 hit。
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	var desc := ""
	if tkt is Dictionary:
		desc = str(tkt.get("11045", ""))
	_check("tkt_11045_present", not desc.is_empty())
	_check("tkt_11045_says_dodge_plus_5", desc.contains("闪避＋5"))
	_check("tkt_11045_does_not_say_hit", not desc.contains("命中"))

	# B02：枪/矛图标索引直接来自 TKItem.icon，无额外映射表。
	_check("scorpion_icon_is_3", int(items.get(204, {}).get("icon", -1)), 3)
	_check("tianyao_icon_is_2", int(items.get(234, {}).get("icon", -1)), 2)

func _as_array(v: Variant) -> Array:
	return v if v is Array else []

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
