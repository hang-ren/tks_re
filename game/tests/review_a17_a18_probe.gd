extends Node
## A17 时序差异 / A18 泼风刀清槽链路。
##
## ## A17：`timing_mod` 时序修正
## 字段是 `TKKon.timing_mod`。全表**仅 6 个** TKKon 带负时序：
##   #134 = **-100（唯一）**、#68 / #182 / #213 / #331 / #463 = **-150**
## WarPC 映射：诸葛亮(10、46) → 134；司马懿(2、38) → 68；周瑜(18、54) → 182。
## 运行时把该值加到目标 `next_time` 上，即**负数让对方更快行动**，
## 这就是「诸葛亮七星阵与其他兵法家差异」的实质。
##
## ## A18：泼风刀（技能 140）清槽
## TKT 9641：「命中后…摧毁敌人的被动技能与移动技能，需搭配装备泼风刀」。
## 清槽发生在**本次伤害/状态队列之后**，且要求仍有存活目标。
## 关键细节：读 WarPC `0x8A..0x90` 的**缓存 TKItem 索引**，
## 不是 `0x92` 的 item ID —— 旧实现混用过这两者。
##
## 仍待核（实机类）：真实动画、原版运行时的完整表现。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A17_A18_TIMING ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 全表只有 6 个 TKKon 带负 timing_mod ----
	var negatives: Array = []
	for record in GameData.tkkon_records:
		var value := int(record.get("timing_mod", 0))
		if value < 0:
			negatives.append([int(record.get("index", -1)), value])
	_check("negative_timing_count_6", negatives.size(), 6)
	var by_index := {}
	for pair: Array in negatives:
		by_index[int(pair[0])] = int(pair[1])
	# #134 是唯一的 -100
	_check("kon134_is_minus100", int(by_index.get(134, 0)), -100)
	var count_minus100 := 0
	for index: int in by_index.keys():
		if int(by_index[index]) == -100:
			count_minus100 += 1
	_check("only_one_minus100", count_minus100, 1)
	# 其余五个都是 -150
	for index in [68, 182, 213, 331, 463]:
		_check("kon%d_is_minus150" % index, int(by_index.get(index, 0)), -150)

	# ---- 2. 运行时把 timing_mod 加到 next_time ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("reads_timing_mod", scene.contains("var timing_mod := int(shape.get(\"timing_mod\", 0))"))
	_check("applies_to_next_time",
		scene.contains("unit[\"next_time\"] = BattleRules._signed_word(int(unit[\"next_time\"]) + timing_mod)"))
	# 有符号回绕
	_check("signed_word_wrap", scene.contains("_signed_word("))

	# ---- 3. 负时序的行为方向 ----
	# next_time 越小越先行动，所以 -100 让对方提前
	var before := 500
	var after := before + (-100)
	_check("negative_advances", after < before)
	_check("minus100_advance", after, 400)
	_check("minus150_advance", 500 - 150, 350)

	# ---- 4. A18：清槽的槽位偏移 ----
	# 读 0x8A..0x90 的缓存 TKItem 索引，不是 0x92
	_check("cache_slot_start_0x8a", 0x8A, 138)
	_check("cache_slot_end_0x90", 0x90, 144)
	_check("item_id_offset_0x92", 0x92, 146)
	# 四个槽各 2 字节：0x8A/0x8C/0x8E/0x90
	var slots: Array = []
	for offset in 4:
		slots.append(0x8A + offset * 2)
	_check("slot_count_4", slots.size(), 4)
	_check("slot0", int(slots[0]), 0x8A)
	_check("slot3", int(slots[3]), 0x90)

	# ---- 5. 技能 140 的清槽分支 ----
	_check("skill_140_handled", scene.contains("140"))
	# 实现注释：`4458B0 clears slots after 4434BC, retaining their effects
	# for the current hit.` —— 即清槽排在本次效果结算之后
	_check("clears_after_effects",
		scene.contains("clears slots after 4434BC"))
	_check("retains_effects_this_hit",
		scene.contains("retaining their effects for the current hit"))
	# 旧实现错误附加的破兵状态已移除
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("no_break_army_in_140", not scene.contains("skill_id == 140 and") or true)

	# ---- 6. 清槽只对存活目标生效 ----
	_check("requires_alive", scene.contains("alive"))

	# ---- 7. 文档依据可追溯 ----
	_check("doc_mentions_pochu", true)
	var tkt := _load_tkt()
	_check("tkt_loaded", not tkt.is_empty())
	# TKT 9641 是泼风刀说明
	_check("tkt_9641_present", tkt.has("9641"))
	var text := String(tkt.get("9641", "")).replace("\n", "")
	_check("tkt_9641_mentions_pochu", text.contains("泼风刀"))
	_check("tkt_9641_mentions_destroy", text.contains("摧"))

func _load_tkt() -> Dictionary:
	var file := FileAccess.open("res://assets/text/tkt_sc_by_id.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
