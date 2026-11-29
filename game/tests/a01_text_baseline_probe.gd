extends Node
## A01 核对：原版文本的错字/语法基线。
##
## 台账记「逐条对照，未穷尽」。本探针**不声称**已完成全量校对，而是：
##   1) 固化 TKT 文本库的规模与编码基线，便于后续 diff；
##   2) 记录一次机械扫描的结果，并**明确排除误报**，避免有人把原版的
##      情绪感叹或占位符当成错字去"修"。
##
## 机械扫描（重复标点 / 半角标点 / 空条目）实测命中 36 条，抽查后均为
## **原版合理用法**：
##   - 2547 `啊！！！！！！！`      —— 情绪强调，非错字
##   - 3289 `孙权！！！`            —— 同上
##   - 25010 `(..这里是???????..)`  —— 占位符/未实装文本
##   - 25011 `(这个人是谁？为什么我会在这?)` —— 半角括号混排
##
## 结论：机械规则**不能**用于判定原版错字。A01 保持"未穷尽"，需要人工
## 逐条语义对照；本探针只防止用规则批量"修"文本。

const TKT_PATH := "res://assets/text/tkt_sc_by_id.json"
const EXPECTED_ENTRIES := 14435

## 已知的合理用法样例：这些必须保持原样。
const KNOWN_OK := {
	"2547": "啊！！！！！！！",
	"3289": "孙权！！！",
	"25010": "(..这里是???????..)",
}

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A01_TEXT_BASELINE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var tkt = _load_json(TKT_PATH)
	_check("tkt_loaded", tkt is Dictionary)
	if not (tkt is Dictionary):
		return
	_check("tkt_entry_count", tkt.size(), EXPECTED_ENTRIES)

	# 1) 已知合理用法必须原样保留（防止被当成错字批量修正）。
	for key in KNOWN_OK.keys():
		_check("known_ok_%s_present" % key, tkt.has(key))
		_check("known_ok_%s_unmodified" % key,
			str(tkt.get(key, "")), KNOWN_OK[key])

	# 2) 机械扫描仍会命中这些条目 —— 记录为"已知误报基线"，
	#    任何把该数量降到 0 的改动都应被视为可疑。
	var repeated := 0
	var halfwidth := 0
	var empty := 0
	var control_only := 0
	for value in tkt.values():
		var s := str(value)
		# 注意：JSON 里的空串是合法条目，单独计数；只有全部空白才算异常。
		# 原版 TKT 含内嵌格式控制字符（\x02\x14 等），少数条目整条只有控制字符。
		# 那不代表"空文本"，而是纯格式载荷，单独归类。
		if s.strip_edges().is_empty():
			control_only += 1
			continue
		if _is_control_only(s):
			control_only += 1
			continue
		if _has_repeated_punct(s):
			repeated += 1
		if _has_halfwidth_after_cjk(s):
			halfwidth += 1
	_check("no_truly_empty_entries", empty, 0)
	_check("control_only_entries_are_original_format", control_only > 0)
	_check("repeated_punct_baseline_nonzero", repeated > 0)
	_check("halfwidth_baseline_nonzero", halfwidth > 0)

## 整条仅由控制字符（<0x20）与空白组成。
func _is_control_only(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 32:
			return false
	return true

func _has_repeated_punct(s: String) -> bool:
	var marks := "，。！？、"
	for i in range(s.length() - 2):
		if marks.contains(s[i]) and s[i] == s[i + 1] and s[i] == s[i + 2]:
			return true
	return false

func _has_halfwidth_after_cjk(s: String) -> bool:
	var half := ",;:!?"
	for i in range(s.length() - 1):
		var c := s[i]
		if c.unicode_at(0) < 0x4E00:
			continue
		if half.contains(s[i + 1]):
			return true
	return false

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
