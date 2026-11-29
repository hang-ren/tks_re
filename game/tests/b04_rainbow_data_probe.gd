extends Node
## B04 核对：飞虹六式（技能 101..106）的命中字段与武器伤害倍数。
##
## 原版依据（`original_tks_b04_rainbow.md`，基于 game_restored corpus）：
##   - WarPC 0/36/141/142 的技能 101..106 全部映射 TKKon 40..45；
##   - accuracy 位于记录偏移 12，值为 10/20/30/40/50/0；
##   - 六条 hp_damage 均为 -1，exec_flags 前五式=4、紫破(106)=0；
##   - 基础伤害 = 角色攻击 + 武器攻击×(1/4/7/10/13)，紫破 = 武器攻击×16；
##   - TKT 9602..9606 写命中 +10/20/30/30/40，后两项与记录冲突，保留文本。
##
## 本探针固化数据链与公式倍数，不声称状态/反应/AI 评分已验收。

const CASES := [
	{"skill": 101, "kon": 40, "accuracy": 10, "flags": 4, "factor": 1},
	{"skill": 102, "kon": 41, "accuracy": 20, "flags": 4, "factor": 4},
	{"skill": 103, "kon": 42, "accuracy": 30, "flags": 4, "factor": 7},
	{"skill": 104, "kon": 43, "accuracy": 40, "flags": 4, "factor": 10},
	{"skill": 105, "kon": 44, "accuracy": 50, "flags": 4, "factor": 13},
	{"skill": 106, "kon": 45, "accuracy": 0, "flags": 0, "factor": 16},
]
const CASTERS := [0, 36, 141, 142]

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("B04_RAINBOW_DATA ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var kons := {}
	for r in _as_array(_load_json("res://assets/data/tkkon.json")):
		kons[int(r.get("index", -1))] = r
	_check("tkkon_loaded", kons.size() > 0)
	var warpcs := {}
	for r in _as_array(_load_json("res://assets/data/warpc.json")):
		warpcs[int(r.get("index", -1))] = r

	# 1) TKKon 40..45 的 accuracy / hp_damage / exec_flags。
	for case in CASES:
		var kon := int(case.kon)
		var r: Dictionary = kons.get(kon, {})
		_check("tkkon_%d_present" % kon, not r.is_empty())
		if r.is_empty():
			continue
		_check("tkkon_%d_accuracy" % kon, int(r.get("accuracy", -1)), case.accuracy)
		_check("tkkon_%d_hp_damage" % kon, int(r.get("hp_damage", 0)), -1)
		_check("tkkon_%d_exec_flags" % kon, int(r.get("exec_flags", -1)), case.flags)

	# 2) 四名施法者的 skill 101..106 全部映射到同一组 TKKon。
	for cid in CASTERS:
		var w: Dictionary = warpcs.get(int(cid), {})
		_check("warpc_%d_present" % cid, not w.is_empty())
		if w.is_empty():
			continue
		var raw := _as_array(w.get("_raw16"))
		for case in CASES:
			var idx := 273 + int(case.skill)
			if raw.size() <= idx:
				_check("warpc_%d_has_skill_%d" % [cid, case.skill], false)
				continue
			_check("warpc_%d_skill_%d_to_kon_%d" % [cid, case.skill, case.kon],
				int(raw[idx]), case.kon)

	# 3) 公式倍数为 1+3k，且紫破不含角色攻击。
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("formula_uses_1_plus_3k", rules.contains("1 + (skill_id - 101) * 3"))
	_check("purple_skips_caster_atk",
		rules.contains("0 if skill_id == 106 else int(caster.get(\"atk\", 0))"))
	# 复算：角色攻击 100、武器攻击 14 时六式基础值。
	var expected := [114, 156, 198, 240, 282, 224]
	for i in CASES.size():
		var case: Dictionary = CASES[i]
		var atk := 0 if int(case.skill) == 106 else 100
		var base := 14 * int(case.factor) + atk
		_check("formula_skill_%d_base" % int(case.skill), base, expected[i])

	# 4) 紫破忽略普通防御：走 power*2(燃烧) 而不是 _physical_defense_damage。
	_check("purple_skips_physical_defense",
		rules.contains("if skill_id != 106:"))
	# 5) 组 10 在命中抽样前抵抗。
	_check("group10_resists_before_roll",
		rules.contains("reaction_profile(target).group) == 10"))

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
