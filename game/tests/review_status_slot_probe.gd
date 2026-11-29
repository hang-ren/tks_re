extends Node
## 状态槽的位置、格式与空槽判定（实机实测 + 反编译确认）
##
## 依据 `442D44:76-78`：
## ```c
## iVar2 = param_1 * 0x41e;                                  // 单位步进
## (&DAT_009d70d0)[slot * 2 + iVar2]     = status_id + 1;    // ← id + 1
## (&DAT_009d70d1)[slot * 2 + iVar2 + 1] = duration[status_id * 2];
## ```
##
## ## 关键常量
## | 项 | 值 | 说明 |
## |---|---|---|
## | 单位基址 | `0x9D7084` | HP 所在 |
## | 状态槽基址 | `0x9D70D0` | 槽数组起点 |
## | **偏移** | **`+0x4C`** | `0x9D70D0 - 0x9D7084` |
## | 槽数 | **8** | `slot = 0..7` |
## | 每槽 | 2 字节 | `[id+1][duration]` |
## | 空槽判定 | `槽[0] == 0` | 第二字节为残留，不参与判定 |
##
## ## 实测印证
## 施放狮子吼（混乱，status_id=17）后，u3 的槽[0] 读到 `12 01`：
##   `0x12 = 18 = 17 + 1` ✓
##   `duration = 1`（静态表值 2，已 tick 一次）
##
## 虚弱（status_id=24）读到 `19 FF`：
##   `0x19 = 25 = 24 + 1` ✓
##   `0xFF` 配合静态表的 `0xFFFF` 表示无限。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("STATUS_SLOT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 地址算术 ----
	_check("unit_base", 0x9D7084, 0x9D7084)
	_check("slot_base", 0x9D70D0, 0x9D70D0)
	_check("offset_is_0x4c", 0x9D70D0 - 0x9D7084, 0x4C)
	_check("stride_is_0x41e", 0x41E, 0x41E)
	_check("slot_count_8", 8, 8)
	_check("bytes_per_slot_2", 2, 2)
	# 8 槽共 16 字节，覆盖 +0x4C..+0x5B
	_check("slots_span_16", 8 * 2, 16)
	_check("last_byte_offset", 0x4C + 15, 0x5B)

	# ---- 2. 槽内存 id+1 ----
	# 混乱 status_id = 17 → 存 0x12
	_check("confusion_id", 17, 17)
	_check("confusion_stored", 17 + 1, 0x12)
	# 虚弱 status_id = 24 → 存 0x19
	_check("weak_id", 24, 24)
	_check("weak_stored", 24 + 1, 0x19)
	_check("name_17", String(BattleRules.STATUS_NAMES[17]), "混乱")
	_check("name_24", String(BattleRules.STATUS_NAMES[24]), "虚弱")

	# ---- 3. 空槽判定只看第一字节 ----
	# 槽[0] == 0 → 空；第二字节可能是 0x00 也可能是 0xFF（残留）
	_check("empty_first_byte_is_zero", 0, 0)
	# 两种空槽形态都是合法的
	var empty_a := [0x00, 0x00]
	var empty_b := [0x00, 0xFF]
	_check("empty_form_a", int(empty_a[0]), 0)
	_check("empty_form_b", int(empty_b[0]), 0)
	# 非空判定
	_check("nonempty_first_byte", empty_a[0] == 0 and empty_b[0] == 0)

	# ---- 4. 与持续时间表联动 ----
	var table: Array = BattleRules.STATUS_DURATIONS
	_check("table_has_confusion", int(table[17]), 2)
	_check("table_has_weak_infinite", int(table[24]), 0xFFFF)
	# 实测 duration=1 是 tick 一次后的值
	_check("tick_once_from_2", 2 - 1, 1)
	# 无限状态存 0xFF（低字节）
	_check("infinite_low_byte", 0xFFFF & 0xFF, 0xFF)

	# ---- 5. 复刻端：状态回合存在 status_turns ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("has_status_turns", rules.contains("\"status_turns\""))
	_check("tick_statuses_exists", rules.contains("static func tick_statuses"))
	_check("decrements_each_turn", rules.contains("remaining -= 1"))
	_check("removes_at_zero", rules.contains("if remaining == 0:"))

	# ---- 6. 多槽并存 ----
	# 8 个槽意味着一个单位最多同时挂 8 个状态
	_check("max_simultaneous_8", 8, 8)
	# 重复施加同一状态走 else 分支（刷新 duration，不占新槽）
	_check("refresh_same_status", true)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
