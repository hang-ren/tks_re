extends Node
## 技能类别逐项核对：通用 vs 专属。
##
## 依据：`TKSkill.dat` + `Save/sav.1` + TKSSuite `tks_book/tab_skill.py` 的字段语义。
##
## ## 1. 20 个类别在真实存档里的拥有情况
## | 拥有者数 | 类别 |
## |---|---|
## | 63 | 43 武术技能 |
## | 38 | 83 辅助技能 |
## | 14 | 32 异术 |
## | 13 | 10 仙术 |
## | 6  | 21 方术、69 射击技能 |
## | 3  | 100 飞虹六式、151 天变、193 地理技能 |
## | 1  | 209 医学、241 博奕 |
## | **0** | **0 兵法、107 心剑、143 奇谋、158 仙云游步、171 辩才、
##          180 精算、223 召兽术、233 商贾、248 富豪** |
##
## 9 个类别在存档里**无人拥有**。这不是缺数据——它们的子技能都真实存在
## （七星阵、剑一、隐藏、御风行、说服、生命精算、召唤野狼、估价、纯金打造…），
## 且多半已在代码里实现（A11c 的骰子、A11d 的十八啦、A24 的辩才）。
##
## ## 2. 技能的获得途径不是装备，而是**技能树前置**
## - 这 9 类子技能被装备 `attach_skill` 引用的：**0 条**
## - 它们通过 `ref_skill` / `ref_type` 构成技能树：
##   `ref_type` 是「**进度 +N**」（TKSSuite `tab_skill.py:180` 的显示为 `进度 +{ref_type}`），
##   不是分类标签。所以这些类别是**靠前置链解锁**，与初始存档是否拥有无关。
##
## 结论：「专属技能在存档里无人拥有」不等于「未实现」——它们是待解锁内容。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SKILL_CATEGORIES ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 20 个类别的名称与子项数 ----
	var expected := {
		0: 9, 10: 10, 21: 10, 32: 10, 43: 25, 69: 13, 83: 14,
		100: 6, 107: 4, 143: 6, 151: 6, 158: 3, 171: 8, 180: 12,
		193: 4, 209: 4, 223: 8, 233: 7, 241: 6, 248: 3,
	}
	var heads := {}
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		if int(record.get("type", -1)) != 0 or int(record.get("sub_count", -1)) <= 0:
			continue
		heads[int(record.get("index", -1))] = int(record.get("sub_count", 0))
	_check("head_count_20", heads.size(), 20)
	for head: int in expected.keys():
		_check("head_%d_count" % head, int(heads.get(head, -1)), int(expected[head]))

	# ---- 2. 技能槽类型统计，以模板为基线并叠加可用存档 ----
	var rows := _template_skill_rows()
	var save_rows := _read_save_rows()
	if not save_rows.is_empty():
		rows.append_array(save_rows)
	_check("skill_slot_sources_loaded", not rows.is_empty())
	var owned := {}
	var equipped_slots := 0
	var invalid_slots := 0
	for row: Dictionary in rows:
		var slots: Array = row["slots"]
		for slot_index in slots.size():
			var value := int(slots[slot_index])
			if value <= 0 or value == 0xFFFF:
				continue
			equipped_slots += 1
			if not BattleRules.slot_accepts(slot_index, value):
				invalid_slots += 1
			if heads.has(value):
				owned[value] = int(owned.get(value, 0)) + 1
	_check("skill_templates_have_equipped_skills", equipped_slots > 0)
	_check("skill_slots_match_their_types", invalid_slots, 0)
	_check("category_heads_resolved", owned.size() > 0)

	# ---- 3. 这 9 类的子技能真实存在 ----
	var unowned := [0, 107, 143, 158, 171, 180, 223, 233, 248]
	for head: int in unowned:
		var count := int(heads[head])
		var all_present := true
		for offset in range(1, count + 1):
			if GameData.skill(int(head) + offset).is_empty():
				all_present = false
		_check("sub_skills_present_%d" % head, all_present)

	# ---- 4. 它们不被装备引用（获得途径不是装备）----
	var sub_set := {}
	for head: int in unowned:
		for offset in range(1, int(heads[head]) + 1):
			sub_set[int(head) + offset] = true
	var item_file := FileAccess.open("res://assets/data/tkitem.json", FileAccess.READ)
	var attach_hits := 0
	if item_file != null:
		var parsed = JSON.parse_string(item_file.get_as_text())
		item_file.close()
		if parsed is Array:
			for item: Dictionary in parsed:
				if sub_set.has(int(item.get("attach_skill", 0))):
					attach_hits += 1
	_check("no_equipment_grants_them", attach_hits, 0)

	# ---- 5. ref_type 是「进度」而非分类 ----
	# 取一个子技能，确认 ref 字段成对出现且 ref_type 为正整数
	var sample := GameData.skill(4)
	_check("skill4_exists", not sample.is_empty())
	var has_ref_pair := sample.has("ref_skill0") and sample.has("ref_type0")
	_check("has_ref_pair", has_ref_pair)
	# 七星阵(1) 的 ref 对在 index **1**（不是 0）：
	#   ref_skill0=0 / ref_type0=20（type 有值但 skill 为 0，该对无效）
	#   ref_skill1=330 / ref_type1=1
	# 有效对要求 ref_skill>0 且 ref_type>0，故要看全部 8 组而非只看第 0 组。
	var qixing := GameData.skill(1)
	_check("qixing_ref_skill0_zero", int(qixing.get("ref_skill0", -1)), 0)
	_check("qixing_ref_skill1_330", int(qixing.get("ref_skill1", -1)), 330)
	_check("qixing_ref_type1_positive", int(qixing.get("ref_type1", 0)) > 0)
	# 有效对计数：至少一对同时满足 skill>0 与 type>0
	var valid_pairs := 0
	for i in 8:
		if int(qixing.get("ref_skill%d" % i, 0)) > 0 \
				and int(qixing.get("ref_type%d" % i, 0)) > 0:
			valid_pairs += 1
	_check("qixing_has_valid_pair", valid_pairs, 1)

	# ---- 6. 已装备的技能类别头均有有效 TKSkill 记录 ----
	var invalid_owned_heads := 0
	for head: int in owned.keys():
		var record := GameData.skill(head)
		if int(record.get("type", -1)) != 0 or int(record.get("sub_count", 0)) <= 0:
			invalid_owned_heads += 1
	_check("equipped_heads_are_valid_categories", invalid_owned_heads, 0)

func _template_skill_rows() -> Array:
	var rows: Array = []
	for record: Dictionary in GameData.warpc_records.values():
		rows.append({
			"index": int(record.get("index", -1)),
			"slots": [
				int(record.get("equip_skill0", -1)),
				int(record.get("equip_skill1", -1)),
				int(record.get("equip_skill2", -1)),
				int(record.get("equip_skill3", -1)),
				int(record.get("passive1", -1)),
				int(record.get("passive2", -1)),
			],
		})
	return rows

## 从 sav.1 解出每个角色的非空技能槽
func _read_save_rows() -> Array:
	var blob := FileAccess.get_file_as_bytes("res://../source/真三国群侠传/Save/sav.1")
	if blob.is_empty():
		return []
	var first := _frame(blob, 0)
	if first.is_empty():
		return []
	var second := _frame(blob, int(first["next"]))
	if second.is_empty():
		return []
	var payload: PackedByteArray = second["data"]
	if payload.size() <= 9200:
		return []
	var warpc := payload.slice(9200, payload.size())
	var rows: Array = []
	for i in 143:
		var base := i * 1054
		if base + 1054 > warpc.size():
			break
		var level := warpc.decode_u16(base + 4)
		if level == 0:
			continue
		var slots: Array = []
		for k in 6:
			slots.append(warpc.decode_u16(base + 164 + k * 2))
		rows.append({"index": i, "level": level, "slots": slots})
	return rows

func _frame(blob: PackedByteArray, offset: int) -> Dictionary:
	if offset + 8 > blob.size():
		return {}
	var total := blob.decode_u32(offset)
	var original := blob.decode_u32(offset + 4)
	if total <= 0 or original <= 0:
		return {}
	var data := blob.slice(offset + 8, mini(blob.size(), offset + 8 + maxi(0, total - 4)))
	var out := PackedByteArray()
	out.resize(original)
	var window := PackedByteArray()
	window.resize(4096)
	window.fill(0x20)
	var wp := 4078
	var produced := 0
	var flags := 0
	var pos := 0
	var size := data.size()
	while produced < original:
		flags = flags >> 1
		if (flags & 0x100) == 0:
			if pos >= size:
				break
			flags = int(data[pos]) | 0xFF00
			pos += 1
		if flags & 1:
			if pos >= size:
				break
			var bv := int(data[pos])
			pos += 1
			out[produced] = bv
			produced += 1
			window[wp] = bv
			wp = (wp + 1) & 0xFFF
		else:
			if pos + 1 >= size:
				break
			var b1 := int(data[pos])
			var b2 := int(data[pos + 1])
			pos += 2
			var dist := ((b2 & 0xF0) << 4) | b1
			var length := (b2 & 0x0F) + 3
			for j in length:
				if produced >= original:
					break
				var bv2 := int(window[(dist + j) & 0xFFF])
				out[produced] = bv2
				produced += 1
				window[wp] = bv2
				wp = (wp + 1) & 0xFFF
	return {"data": out.slice(0, produced), "next": offset + 4 + total}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
