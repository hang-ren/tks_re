extends Node
## A17 核对：七星阵（诸葛亮）与其他兵法家的时序值差异。
##
## 原版依据（台账已核，`4400DC` + WarPC + TKKon）：
##   - 技能效果目标的 `next_time` 加上各自 TKKon 的 `timing_mod` 字，
##     以 16 位有符号回绕，**不统一增强**；
##   - 诸葛亮七星阵映射 TKKon#134，`timing_mod = -100`；
##   - 司马懿/周瑜/吕蒙等对应 TKKon 的 `timing_mod = -150`。
##
## 全表只有 6 个 TKKon 带负时序：134(-100) 与 68/182/213/331/463(-150)。
## 本探针锁住这些值与运行时加法，防止被"统一成 -150"或忽略时序。

const SCENE := "res://features/battle/BattleScene.gd"
const NEG_150 := [68, 182, 213, 331, 463]

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A17_SEVEN_STARS_TIMING ", "PASS" if errors.is_empty() else "FAIL",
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

	# 1) 全表负时序只有这 6 个，且取值分布正确。
	var negatives := {}
	for idx in kons.keys():
		var t := int(kons[idx].get("timing_mod", 0))
		if t < 0:
			negatives[int(idx)] = t
	_check("negative_timing_count", negatives.size(), 6)
	_check("zhuge_134_is_minus_100", int(negatives.get(134, 0)), -100)
	for kon in NEG_150:
		_check("tkkon_%d_is_minus_150" % kon, int(negatives.get(int(kon), 0)), -150)
	# 134 是唯一 -100。
	var minus100 := negatives.values().filter(func(v): return int(v) == -100)
	_check("only_one_minus_100", minus100.size(), 1)

	# 2) 角色映射：诸葛亮(10/46) → 134；司马懿(2/38)、周瑜(18/54) → 68/182。
	var expect := {10: 134, 46: 134, 2: 68, 38: 68, 18: 182, 54: 182}
	for cid in expect.keys():
		var w: Dictionary = warpcs.get(int(cid), {})
		_check("warpc_%d_present" % int(cid), not w.is_empty())
		if w.is_empty():
			continue
		var raw := _as_array(w.get("_raw16"))
		var idx := 273 + 1   # 这些角色的首技能槽
		_check("warpc_%d_skill1_to_kon_%d" % [int(cid), int(expect[cid])],
			int(raw[idx]) if raw.size() > idx else -1, int(expect[cid]))

	# 3) 运行时：把 timing_mod 加到 next_time，且经 _signed_word 回绕。
	var src := FileAccess.get_file_as_string(SCENE)
	_check("applies_timing_mod", src.contains("timing_mod"))
	_check("uses_signed_word_for_timing",
		src.contains("_signed_word(int(unit[\"next_time\"]) + timing_mod)"))
	_check("skips_when_zero", src.contains("if timing_mod != 0:"))
	# 16 位回绕复算。
	_check("wrap_negative", _signed(100 - 150), -50)
	_check("wrap_large", _signed(32700 + 200), -32636)

## 复算 16 位有符号回绕。
func _signed(v: int) -> int:
	var w := v & 0xffff
	return w - 0x10000 if w >= 0x8000 else w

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
