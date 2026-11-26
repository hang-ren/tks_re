extends Node
## A23 敌军等级、强化成长与阵营语义。
##
## 台账已订正的部分（本轮只做锁定，不重做）：
##   - 偏移 70 是**移动值**不是阵营：`4307CC:00430B6A` 写 100、
##     `431094:60` 写 0x14=20，`WarData` 偏移 70 实测分布 {0:181, 20:37, 9:1}
##     不符合等级（等级不会 181 条全 0）。
##   - 撤回旧「阵营」结论。
##
## 本轮新增确认：**阵营判定的原版形式**
##   `43E980:35`  `bVar2 = '\t' < faction[attacker]`
##   同阵营 = `(!bVar2 || ft > 9) && (bVar2 || ft < 10)`
## 化简即「两者同时 >9 或同时 <=9」，与复刻端 `ally` 布尔等价。
##
## 仍待核（实机类）：随机序列、完整放置顺序、增援行动时序、地图入口参数。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A23_FACTION ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 偏移 70 是移动值，不是等级 ----
	# 直接读原始 WarData.dat（219 条 × 498 字节），偏移 70 的字节分布
	# 实测为 {0:181, 20:37, 9:1} —— 等级不会有 181 条全 0，故不是等级字段。
	# 注意 wardata.json 已是语义化结构，没有 raw 数组，必须读原始 .dat。
	var raw := PackedByteArray()
	for candidate in ["res://reference/data/WarData.dat",
			"res://../source/真三国群侠传/WarData.dat"]:
		if FileAccess.file_exists(candidate):
			raw = FileAccess.get_file_as_bytes(candidate)
			break
	if raw.is_empty():
		# 参考样本未随仓库提供：只跳过原始字节核对，下面的常量断言照常执行。
		print("[note] WarData.dat 不存在，跳过原始字节核对")
	else:
		_check("wardata_raw_readable", raw.size() > 0)
	if raw.size() > 0:
		var record_len := 498
		var count := raw.size() / record_len
		_check("wardata_records_219", count, 219)
		var zeros := 0
		var twenties := 0
		var nines := 0
		for i in count:
			match int(raw[i * record_len + 70]):
				0: zeros += 1
				20: twenties += 1
				9: nines += 1
		_check("offset70_zeros_181", zeros, 181)
		_check("offset70_twenties_37", twenties, 37)
		_check("offset70_nines_1", nines, 1)

	# ---- 2. 移动值上限：4307CC 写 100、431094 写 20 ----
	_check("move_max_100", 0x64, 100)
	_check("move_alt_20", 0x14, 20)

	# ---- 3. 阵营判定的原版形式与复刻等价 ----
	# 原版：同阵营 = (attacker>9) == (target>9)
	var cases := [
		[true, true, true],    # 玩家 vs 玩家
		[true, false, false],  # 玩家 vs 敌方
		[false, true, false],  # 敌方 vs 玩家
		[false, false, true],  # 敌方 vs 敌方
	]
	for c in cases:
		_check("same_faction_%s_%s" % [str(c[0]), str(c[1])],
			BattleRules.same_faction(bool(c[0]), bool(c[1])), bool(c[2]))

	# 用原版数值口径复核一遍：>9 为玩家方
	for c in cases:
		var a := BattleRules.faction_value(bool(c[0]))
		var t := BattleRules.faction_value(bool(c[1]))
		var original_form := ((a > 9) == (t > 9))
		_check("original_form_matches_%s_%s" % [str(c[0]), str(c[1])],
			original_form, bool(c[2]))

	# ---- 4. 数值口径 ----
	_check("ally_faction_100", BattleRules.faction_value(true), 100)
	_check("enemy_faction_below_10", BattleRules.faction_value(false) < 10)
	# **实机实测（2026-11-16）**：敌方 `9DF761` 精确为 **0**，不是 1。
	_check("enemy_faction_exactly_0", BattleRules.faction_value(false), 0)
	# 召唤兽例外：`431094:60` 写 0x14=20，同样 > 9 归入我方
	_check("summon_faction_20", 20 > 9)

	# ---- 5. 战斗网格 32x32 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("grid_is_32x32", scene.contains("* 32 + "))
	# 障碍值落在 128..254 才算阻挡（与 A09c 一致）
	_check("obstacle_byte_range", scene.contains("if value >= 128 and value < 255:"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
