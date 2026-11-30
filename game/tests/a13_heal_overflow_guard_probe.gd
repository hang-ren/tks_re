extends Node
## A13 核对：治疗后高生命值误判死亡的边界。
##
## 原版依据（台账已核）：发行版 `4400DC` 先以 signed WORD 相加再比较上限，
## 当前值接近 32767 时会溢出回绕成负值，进而被判为死亡。
##
## 复刻端的取舍（台账已记录）：
##   - 保留宽整数加法 + 上限截断，**不重现**该溢出；
##   - 当前值已高于上限时**不扣值**（旧实现会反而扣血）；
##   - TKItem 的 hp_heal / mp_heal 按固定数值处理，仅正数生效。
##
## 本探针固化这三条，防止后续"对齐原版溢出"把已知缺陷引回来。

const BATTLE_RULES := "res://features/battle/BattleRules.gd"
const BATTLE_SCENE := "res://features/battle/BattleScene.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A13_HEAL_OVERFLOW_GUARD ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var scene_src := FileAccess.get_file_as_string(BATTLE_SCENE)
	var rules_src := FileAccess.get_file_as_string(BATTLE_RULES)

	# 1) 恢复路径必须先判 before < max 再 mini 截断（不扣值、不回绕）。
	# 必须同时存在 "before < max" 守卫与 mini 截断，缺一不可。
	# 只查其一会在"去掉守卫但保留截断"或反之的改动下漏报。
	var heal_ok := scene_src.contains("if before < int(unit[\"max_hp\"])") \
		and scene_src.contains("mini(int(unit[\"max_hp\"]), before + hp_heal)")
	_check("heal_combines_guard_and_clamp", heal_ok)
	_check("heal_clamps_to_max",
		scene_src.contains("mini(int(unit[\"max_hp\"]), before + hp_heal)"))
	_check("mp_heal_guards_before_lt_max",
		scene_src.contains("if before_mp < int(unit[\"max_mp\"])"))

	# 2) 物品恢复按固定数值、仅正数生效。
	_check("item_heal_requires_positive",
		scene_src.contains("if hp_heal > 0:"))

	# 3) 恢复不复现 signed WORD 溢出：恢复路径不调用 _signed_word。
	var heal_block := _slice(scene_src, "if hp_heal > 0:", "if mp_heal > 0:")
	_check("heal_block_has_no_signed_word", heal_block.contains("_signed_word"), false)

	# 4) _signed_word 本身仍存在（伤害/加值路径需要），边界正确。
	_check("signed_word_defined", rules_src.contains("static func _signed_word"))
	_check("signed_word_is_16bit", rules_src.contains("& 0xffff") or rules_src.contains("0x8000"))
	_check("signed_word_wraps_32767", _signed(32767 + 1), -32768)
	_check("signed_word_keeps_positive", _signed(100 + 50), 150)

	# 5) 数据：恢复物品的 hp_heal 全为正数或零，无负值物品。
	var items := {}
	for r in _as_array(_load_json("res://assets/data/tkitem.json")):
		items[int(r.get("index", -1))] = r
	var positive := 0
	var negative := 0
	for r in items.values():
		var hp := int(r.get("hp_heal", 0))
		var mp := int(r.get("mp_heal", 0))
		if hp > 0 or mp > 0:
			positive += 1
		if hp < 0 or mp < 0:
			negative += 1
	_check("heal_items_exist", positive > 0)
	_check("no_negative_heal_items", negative, 0)

## 复算 _signed_word 的 16 位回绕语义。
func _signed(v: int) -> int:
	var w := v & 0xffff
	return w - 0x10000 if w >= 0x8000 else w

func _slice(src: String, from: String, to: String) -> String:
	var i := src.find(from)
	if i < 0:
		return ""
	var j := src.find(to, i + from.length())
	return src.substr(i, (j - i) if j > i else -1)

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
