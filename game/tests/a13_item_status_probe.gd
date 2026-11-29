extends Node
## A13 物品的状态事务与存档往返。
##
## 台账保留「物品范围、状态事务、存档往返、死亡生命周期与原版实机仍待核」。
##
## 本轮可静态确认的部分：
##
## 1. **物品状态掩码来自 TKItem 的 cause/cure 两组字段**，各两个 word 拼成 32 位：
##    `cause = cause_mask1 | (cause_mask2 << 16)`、`cure` 同理。
##    实测全表 600 条里 23 条带 cause、9 条带 cure，其中：
##      item111 cure1=3      item112 cure1=12     item115 cause1=31 / cure2=8192
##      item118 cure1=8192/cure2=4096             item322 cause1=3
##      item323 cause1=12    item8044 cause1=16   item8046 cause1=3
##    注意 item118 的 cure 跨了两个 word（8192 → bit13、4096 → bit12），
##    这正是「两个 word 拼接」必须存在的理由。
##
## 2. **掩码非零时消耗两次随机**（`randi_range(0,32)` 与 `(0,24)`），
##    与技能状态施加同构。
##
## 3. `item115` 有独立分支（`if cure != 0 and (item_id == 115 or not has_status(unit, 29))`）。
##
## 仍待核：物品范围、真实存档往返、死亡生命周期——需实机。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A13_ITEM_STATUS ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 全表统计：只有 8 条带掩码 ----
	var cause_items: Array = []
	var cure_items: Array = []
	for record in GameData.item_records.keys():
		var item := GameData.item(int(record))
		var c1 := int(item.get("cause_mask1", 0))
		var c2 := int(item.get("cause_mask2", 0))
		var r1 := int(item.get("cure_mask1", 0))
		var r2 := int(item.get("cure_mask2", 0))
		if c1 != 0 or c2 != 0:
			cause_items.append(int(record))
		if r1 != 0 or r2 != 0:
			cure_items.append(int(record))
	# 实测全表 600 条：23 条带 cause、9 条带 cure
	_check("cause_items_count_23", cause_items.size(), 23)
	_check("cure_items_count_9", cure_items.size(), 9)

	# ---- 2. 具体值 ----
	var i111 := GameData.item(111)
	var i115 := GameData.item(115)
	var i118 := GameData.item(118)
	_check("item111_cure1_3", int(i111.get("cure_mask1", 0)), 3)
	_check("item115_cause1_31", int(i115.get("cause_mask1", 0)), 31)
	_check("item115_cure2_8192", int(i115.get("cure_mask2", 0)), 8192)
	_check("item118_cure1_8192", int(i118.get("cure_mask1", 0)), 8192)
	_check("item118_cure2_4096", int(i118.get("cure_mask2", 0)), 4096)

	# ---- 3. 掩码拼接：高位必须在 bit16 以上 ----
	var cure_118 := (int(i118.get("cure_mask1", 0)) & 0xFFFF) \
		| ((int(i118.get("cure_mask2", 0)) & 0xFFFF) << 16)
	# cure1=8192 → bit13（低位字）；cure2=4096 → 4096<<16 = bit28（高位字）
	_check("item118_cure_has_bit13", (cure_118 >> 13) & 1, 1)
	_check("item118_cure_has_bit28", (cure_118 >> 28) & 1, 1)
	# 若不拼接高位字，bit28 会丢 —— 这正是必须拼接的理由
	_check("without_high_word_bit28_lost",
		(int(i118.get("cure_mask1", 0)) >> 28) & 1, 0)

	# ---- 4. item115 的 cause=31 覆盖前五位 ----
	var cause_115 := int(i115.get("cause_mask1", 0)) & 0xFFFF
	_check("item115_cause_low5_all_set", cause_115 & 0x1F, 0x1F)
	_check("item115_cause_is_5_bits", cause_115, 31)

	# ---- 5. 源码：拼接方式与特殊分支 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("composes_cause_from_two_words",
		scene.contains("var cause := (int(record.get(\"cause_mask1\", 0)) & 0xFFFF)")
			and scene.contains("((int(record.get(\"cause_mask2\", 0)) & 0xFFFF) << 16)"))
	_check("composes_cure_from_two_words",
		scene.contains("var cure := (int(record.get(\"cure_mask1\", 0)) & 0xFFFF)"))
	_check("item115_special_case", scene.contains("item_id == 115 or not BattleRules.has_status(unit, 29)"))
	_check("consumes_two_draws",
		scene.contains("_rng.randi_range(0, 32)") and scene.contains("_rng.randi_range(0, 24)"))
	_check("decrements_item", scene.contains("GameState.add_item(item_id, -1)"))

	# ---- 6. 掩码为 0 时不掷骰 ----
	# mask_sum != 0 才进入状态事务；0 掩码物品不该消耗随机流
	_check("guarded_by_mask_sum", scene.contains("if mask_sum != 0:"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
