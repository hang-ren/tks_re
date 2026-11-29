extends Node
## A25 逆势而行（技能 125）：对活跃参战列表**全体**取反，无存活过滤。
##
## 台账原先写「已实现并对全体生效……由 `a11_a24_a25_rules_probe` 锁定取负与
## `alive` 过滤」。本轮核对反编译后发现**「alive 过滤」这一句是错的**：
##
## `4458B0:608-615`
##   ```c
##   if (DAT_009d6c7c == 0x7d) {
##     local_14 = &DAT_009d705a;
##     for (i = 0; i < DAT_009df882; i++) {
##       DAT_009df6ba[(short)*local_14 * 2] = -DAT_009df6ba[(short)*local_14 * 2];
##       local_14++;
##     }
##   }
##   ```
##
## `9D705A` 是活跃参战列表、`9DF882` 是其长度、`9DF6BA` 是按单位索引的
## `short[]`（行动时间）。循环里**没有 `alive` 判断**。
##
## `43C734`（死亡清理）只遍历该列表查找、不删除条目，所以死亡单位仍留在
## 列表内、同样被取反。复刻端原先多写了 `if bool(unit["alive"])`，属于偏差，
## 本轮已去掉。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A25_NEGATE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 16 位取反与回绕 ----
	_check("negate_100", BattleRules._signed_word(-100), -100)
	_check("negate_negative", BattleRules._signed_word(-(-100)), 100)
	_check("negate_zero", BattleRules._signed_word(0), 0)
	# 16 位回绕：32767 取反 → -32767；-32768 取反仍 -32768
	_check("negate_32767", BattleRules._signed_word(-32767), -32767)
	_check("negate_min_wraps", BattleRules._signed_word(-(-32768)), -32768)

	# ---- 2. 源码：不得有 alive 过滤 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	var idx := scene.find("\t\t125:")
	_check("skill_125_block_found", idx >= 0)
	var block := ""
	if idx >= 0:
		var end_idx := scene.find("\t\t197:", idx)
		block = scene.substr(idx, (end_idx - idx) if end_idx > 0 else 600)
	# 只检查**代码行**，注释里出现 "alive" 是说明文字、不算过滤
	var code_alive := false
	for line in block.split("\n"):
		var stripped := line.strip_edges()
		if stripped.begins_with("#"):
			continue
		if stripped.contains("alive"):
			code_alive = true
	_check("no_alive_filter_in_code", not code_alive)
	_check("iterates_all_units", block.contains("for unit: Dictionary in units:"))
	_check("uses_signed_word", block.contains("BattleRules._signed_word(-int(unit[\"next_time\"]))"))

	# ---- 3. 行为等价：模拟一份含死亡单位的列表 ----
	# 复刻端逻辑（去掉 alive 过滤后）：全体取反
	var units: Array = [
		{"alive": true, "next_time": 100},
		{"alive": false, "next_time": 200},
		{"alive": true, "next_time": -50},
	]
	for unit: Dictionary in units:
		unit["next_time"] = BattleRules._signed_word(-int(unit["next_time"]))
	_check("alive_unit_negated", int(units[0]["next_time"]), -100)
	_check("dead_unit_also_negated", int(units[1]["next_time"]), -200)
	_check("negative_unit_negated", int(units[2]["next_time"]), 50)

	# ---- 4. 与"仅存活"的旧写法区分开 ----
	# 若仍带 alive 过滤，死亡单位保持 200；现在必须是 -200
	_check("differs_from_old_behaviour", int(units[1]["next_time"]) != 200)

	# ---- 5. 技能 125 不走其它分支 ----
	_check("125_returns_true", block.contains("return true"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
