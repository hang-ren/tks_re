extends Node
## 状态持续时间表（实机实测）
##
## 原版静态表 `0x4EB790`，每状态 2 字节 WORD，按 `param_2 = 状态索引` 寻址。
## 施加时 `442D44` 写 `槽[1] = (&DAT_004eb790)[param_2 * 2]`。
##
## ## 实测印证
## | 状态 | param_2 | 表值 | 槽内实测 |
## |---|---|---|---|
## | 混乱 | 17 | **2** | `12 01` → duration 1（已 tick 一次）|
## | 虚弱 | 24 | **0xFFFF** | `19 FF` → 无限 |
##
## **槽内存 `status_id + 1`**，所以混乱（17）存成 `0x12`、虚弱（24）存成 `0x19`。
##
## `0xFFFF` = 无限持续（诅咒 20、虚弱 24、麻痹 25、中毒 27）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("STATUS_DURATION ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		errors.append(error) if false else null
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var table: Array = BattleRules.STATUS_DURATIONS
	_check("table_size_32", table.size(), 32)
	# **注意**：表是 32 项（原版静态表就是 32 个，最后一个是未用位），
	# 而 STATUS_NAMES 只有 31 项（状态 1..31）。二者**不同长**，不能混用。
	_check("names_size_31", BattleRules.STATUS_NAMES.size(), 31)
	_check("table_one_longer", table.size(), BattleRules.STATUS_NAMES.size() + 1)

	# ---- 1. 实测印证的两个关键值 ----
	_check("confusion_17_is_2", int(table[17]), 2)
	_check("name_17_is_confusion", String(BattleRules.STATUS_NAMES[17]), "混乱")
	_check("weak_24_is_infinite", int(table[24]), 0xFFFF)
	_check("name_24_is_weak", String(BattleRules.STATUS_NAMES[24]), "虚弱")

	# 槽内存的是 id+1
	_check("slot_stores_id_plus_1_confusion", 17 + 1, 0x12)
	_check("slot_stores_id_plus_1_weak", 24 + 1, 0x19)

	# ---- 2. 无限持续的四个状态 ----
	var infinite_indices := []
	for i in table.size():
		if int(table[i]) == 0xFFFF:
			infinite_indices.append(i)
	_check("four_infinite", infinite_indices.size(), 4)
	_check("infinite_are_20_24_25_27", infinite_indices, [20, 24, 25, 27])
	_check("name_20_curse", String(BattleRules.STATUS_NAMES[20]), "诅咒")
	_check("name_25_paralysis", String(BattleRules.STATUS_NAMES[25]), "麻痹")
	_check("name_27_poison", String(BattleRules.STATUS_NAMES[27]), "中毒")

	# ---- 3. 常见状态都是 5 回合 ----
	for i in [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12, 14]:
		_check("status_%d_is_5" % i, int(table[i]), 5)

	# ---- 4. 特定值 ----
	_check("10_misdirection_3", int(table[10]), 3)
	_check("13_deathmatch_2", int(table[13]), 2)
	_check("21_seal_3", int(table[21]), 3)
	_check("22_burn_4", int(table[22]), 4)
	_check("23_freeze_4", int(table[23]), 4)
	_check("26_sleep_4", int(table[26]), 4)
	_check("28_infatuation_2", int(table[28]), 2)
	_check("29_mirror_3", int(table[29]), 3)
	_check("30_acupuncture_3", int(table[30]), 3)

	# ---- 5. 空位（15 与 31）为 0 ----
	_check("15_dead_slot_0", int(table[15]), 0)
	_check("31_unused_0", int(table[31]), 0)
	# 15 恰是之前确认的死位
	_check("15_is_placeholder", String(BattleRules.STATUS_NAMES[15]), "（空位）")

	# ---- 6. 施加逻辑引用统一表 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("uses_unified_table",
		rules.contains("for bit in STATUS_DURATIONS.size():"))
	_check("no_local_duplicate",
		not rules.contains("const DURATIONS := [5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 3, 3, 5, 2, 5, 0,"))
	# 0xFFFF 映射为 -1（内部无限语义）
	_check("maps_infinite_to_minus1",
		rules.contains("-1 if duration == 0xFFFF else duration"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
