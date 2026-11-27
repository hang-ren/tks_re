extends Node
## B03d 核对：饰品文本与字段冲突（全量扫描）。
##
## 台账记「待提供具体原文对照」。本探针用**全量比对**自动找出所有
## 「文案声明某属性＋N，而对应字段不是 N」的条目，替代人工逐条对照。
##
## 实测命中 2 条，均为「闪避＋N」而 `dodge=0`：
##   - index 443 / item 536 烽火石：文案「攻击＋5、闪避＋5」
##     字段 `atk=5, hit=5, dodge=0` —— 第二项实际是 hit(命中)
##   - index 454 / item 547 无道戒：文案「装备：闪避＋50」
##     字段 `atk=0, hit=0, dodge=0` —— 闪避并无加成
##
## 结论：原版**文本与字段冲突**，复刻保留字段行为（不按文案臆改 dodge）。
## 与 B03c 同一类问题，本探针覆盖整个物品表，不局限于这两条。

const LABELS := {
	"攻击": "atk", "防御": "def_", "命中": "hit", "闪避": "dodge",
	"内力": "mp_inc", "气血": "hp_inc", "速度": "spd",
	"幸运": "luk", "精神": "spi", "体力": "vit",
}
## 已知的原版冲突，必须保持"文案与字段不符"这一事实。
const KNOWN_CONFLICTS := {443: "dodge", 454: "dodge"}

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("B03D_ACCESSORY_TEXT_CONFLICT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var items := {}
	for r in _as_array(_load_json("res://assets/data/tkitem.json")):
		items[int(r.get("index", -1))] = r
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	_check("tkitem_loaded", items.size() > 0)
	_check("tkt_loaded", tkt is Dictionary)
	if not (tkt is Dictionary):
		return

	# 1) 全量扫描：文案声明值与字段不符的条目。
	var conflicts := {}
	for idx in items.keys():
		var r: Dictionary = items[idx]
		# JSON 数字在 GDScript 里是 float，str(11045.0) = "11045.0" 查不到字典。
		var desc_id := int(r.get("desc_id", -1))
		var desc := str(tkt.get(str(desc_id), ""))
		if desc.is_empty():
			continue
		# 逐属性独立判定：同一条文案可能同时声明多个属性，
		# 只有全部属性都相符才算无冲突。
		var bad_key := ""
		for label in LABELS.keys():
			var key: String = LABELS[label]
			var claimed := _claimed_value(desc, label)
			if claimed < 0:
				continue
			var actual := int(r.get(key, 0))
			if actual != claimed:
				bad_key = key
				break
		if not bad_key.is_empty():
			conflicts[idx] = bad_key

	# 2) 已知冲突必须仍被检出（防止有人"修"掉文案或字段）。
	for idx in KNOWN_CONFLICTS.keys():
		_check("known_conflict_%d_detected" % int(idx), conflicts.has(int(idx)))
		_check("known_conflict_%d_field_is_%s" % [int(idx), KNOWN_CONFLICTS[idx]],
			conflicts.get(int(idx), ""), KNOWN_CONFLICTS[idx])

	# 3) 冲突只出现在 dodge 上（当前实测结论）。
	var keys := {}
	for v in conflicts.values():
		keys[v] = true
	_check("conflicts_only_on_dodge", keys.keys(), ["dodge"])

	# 4) 复刻保留字段行为：dodge 仍为 0，不随文案改动。
	_check("fenghuoshi_dodge_unchanged", int(items.get(443, {}).get("dodge", -1)), 0)
	_check("wudaijie_dodge_unchanged", int(items.get(454, {}).get("dodge", -1)), 0)

## 解析文案里「X＋N」的 N；没有则返回 -1。
func _claimed_value(desc: String, label: String) -> int:
	var pos := desc.find(label)
	while pos >= 0:
		var rest := desc.substr(pos + label.length())
		var plus := rest.find("＋")
		if plus < 0:
			plus = rest.find("+")
		if plus == 0:
			var digits := ""
			var i := 1
			while i < rest.length() and rest[i] >= "0" and rest[i] <= "9":
				digits += rest[i]
				i += 1
			if not digits.is_empty():
				return int(digits)
		pos = desc.find(label, pos + 1)
	return -1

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
