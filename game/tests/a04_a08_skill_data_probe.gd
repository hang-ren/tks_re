extends Node
## A04 / A05 / A06 / A07 / A08 核对：技能效果字段与 WarPC→TKKon 映射。
##
## 台账已逐项核过原版行为；本探针固化**数据链**，防止数据被改动后
## 实现静默走错分支（这些技能都靠 `hp_damage` / `exec_flags` 精确匹配分派）。
##
##   A04 火箭：skill 70 → TKKon#36 `hp_damage=20`；另一批角色 → TKKon#95/157/218/267
##       `hp_damage=1005`。两者 exec_flags 均为 0，走不同结算路径。
##   A05 连破五岳：skill 113 → TKKon#51 `hp_damage=1200` `exec_flags=4`。
##   A06 连击：skill 50 → TKKon#590 `hp_damage=2050` `exec_flags=4`。
##   A07 龙奔百里：skill 112 → TKKon#50 `hp_damage=2130` `exec_flags=0`。
##   A08 神并天地：WarPC 0/36/141/142 → TKKon#37；WarPC 132 → TKKon#517。

const CASES := [
	{"id": "A04_36", "kon": 36, "hp": 20, "flags": 0},
	{"id": "A04_95", "kon": 95, "hp": 1005, "flags": 0},
	{"id": "A04_157", "kon": 157, "hp": 1005, "flags": 0},
	{"id": "A04_218", "kon": 218, "hp": 1005, "flags": 0},
	{"id": "A04_267", "kon": 267, "hp": 1005, "flags": 0},
	{"id": "A05_51", "kon": 51, "hp": 1200, "flags": 4},
	{"id": "A06_590", "kon": 590, "hp": 2050, "flags": 4},
	{"id": "A07_50", "kon": 50, "hp": 2130, "flags": 0},
]
## A08：技能 117 的神并天地映射（实测技能槽 117，不是 0）。
const A08_EXPECT := {0: 37, 36: 37, 141: 37, 142: 37, 132: 517}
const A08_SKILL_SLOT := 117

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A04_A08_SKILL_DATA ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var kons := {}
	for r in _as_array(_load_json("res://assets/data/tkkon.json")):
		kons[int(r.get("index", -1))] = r
	var warpcs := {}
	for r in _as_array(_load_json("res://assets/data/warpc.json")):
		warpcs[int(r.get("index", -1))] = r

	# 1) 各 TKKon 的 hp_damage / exec_flags 精确值。
	for case in CASES:
		var kon := int(case.kon)
		var r: Dictionary = kons.get(kon, {})
		_check("%s_present" % case.id, not r.is_empty())
		if r.is_empty():
			continue
		_check("%s_hp_damage" % case.id, int(r.get("hp_damage", -9999)), case.hp)
		_check("%s_exec_flags" % case.id, int(r.get("exec_flags", -1)), case.flags)

	# 2) 实现按 (skill_id, hp_damage, exec_flags) 精确分派。
	var src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("rocket_matches_20_or_1005",
		src.contains("skill_id == 70 and int(shape.get(\"hp_damage\", 0)) in [20, 1005]"))
	_check("wuyue_uses_physical_percentage_dispatch",
		src.contains("hp_damage > 1000 and hp_damage <= 2000")
			and src.contains("(int(shape.get(\"exec_flags\", 0)) & 4) != 0")
			and src.contains("elif physical_percentage_effect:"))
	_check("combo_matches_2050_flags4",
		src.contains("skill_id == 50 and int(shape.get(\"hp_damage\", 0)) == 2050"))
	_check("dragon_matches_2130_flags0",
		src.contains("skill_id == 112 and int(shape.get(\"hp_damage\", 0)) == 2130"))

	# 3) A08：技能槽 117 在指定 WarPC 上映射到 TKKon 37 / 517。
	for cid in A08_EXPECT.keys():
		var w: Dictionary = warpcs.get(int(cid), {})
		_check("warpc_%d_present" % int(cid), not w.is_empty())
		if w.is_empty():
			continue
		var raw := _as_array(w.get("_raw16"))
		var idx := 273 + A08_SKILL_SLOT
		_check("warpc_%d_skill117_to_kon_%d" % [int(cid), int(A08_EXPECT[cid])],
			int(raw[idx]) if raw.size() > idx else -1, int(A08_EXPECT[cid]))

	# 4) A08 两个恢复型 TKKon 的 hp_damage 为 0（纯恢复，不是伤害型）。
	_check("kon37_is_restore_type", int(kons.get(37, {}).get("hp_damage", -1)), 0)
	_check("kon517_is_restore_type", int(kons.get(517, {}).get("hp_damage", -1)), 0)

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
