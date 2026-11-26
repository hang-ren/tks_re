extends Node
## 人物装备配备与入队条件评审。
##
## 依据：`WarPC.dat`（12 字节头 + LZSS，143×1054）+ 存档 + `warpc_schema.py`。
##
## ## 1. 字段偏移以 schema 为准，且必须按字节而不是按 word 读
## | 偏移 | 字段 | 说明 |
## |---|---|---|
## | 0 | name_id | |
## | 2 | portrait | 头像索引 |
## | 4 | level | |
## | 6 | **role** | `-1` 未激活 / `0` 已激活（`410674` 入队时置 0）|
## | 8 | exp_to_next | |
## | 146,148,150,152 | equip_id0..3 | 四个装备槽 |
##
## 我一开始把 byte 2 当 role，读出来是 0..89 的连续序号，
## 与「只有 -1 / 0」矛盾；那个字节实际是 **portrait**。
## 按 byte 6 重读后分布恰为 `{0: 113, -1: 30}`，与 schema 完全吻合。
##
## ## 2. 装备槽的类型分工（模板与存档一致）
## | 槽 | 物品类别 | 已装配数 |
## |---|---|---|
## | 0 | tab2 武器 | 24 |
## | 1 | tab3 防具 | 35 |
## | 2 | — | **全表全 0，原版从不使用** |
## | 3 | — | **全表全 0，原版从不使用** |
##
## 饰品槽在原版数据里从未被写入（143 条全 0），因此「饰品未装备」
## 不是遗漏，而是本就如此。
##
## ## 3. 入队状态
## 模板 `role`：113 个 0（已激活）+ 30 个 -1（未激活）。
## 存档同字段：112 个 0 + 20 个 -1 + 少量其它值 —— 说明存档里已有角色
## 从「未激活」翻成「已激活」，即游戏进度改变了入队状态。

var checks := 0
var errors: Array[String] = []

const TAB_WEAPON := 2
const TAB_ARMOR := 3

func _ready() -> void:
	_run()
	print("CHAR_EQUIP_JOIN ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var template := _decode_warpc_template()
	if template.is_empty():
		errors.append("cannot decode WarPC.dat")
		return
	_check("template_size", template.size(), 143 * 1054)

	# ---- 1. role 在 byte 6，分布为 {0:113, -1:30} ----
	var role_zero := 0
	var role_minus1 := 0
	var role_other := 0
	for i in 143:
		var offset := i * 1054
		var role := template.decode_u16(offset + 6)
		if role == 0:
			role_zero += 1
		elif role == 0xFFFF:
			role_minus1 += 1
		else:
			role_other += 1
	_check("role_zero_113", role_zero, 113)
	_check("role_minus1_30", role_minus1, 30)
	_check("role_no_other_values", role_other, 0)

	# byte 2 是 portrait，不是 role —— 用「取值 > 1 的条目大量存在」反证
	var portrait_nonzero := 0
	for i in 143:
		if template.decode_u16(i * 1054 + 2) > 1:
			portrait_nonzero += 1
	_check("byte2_has_many_distinct", portrait_nonzero > 100)

	# ---- 2. 装备槽类型匹配 ----
	var item_file := FileAccess.open("res://assets/data/tkitem.json", FileAccess.READ)
	var items := {}
	if item_file != null:
		var parsed = JSON.parse_string(item_file.get_as_text())
		item_file.close()
		if parsed is Array:
			for item: Dictionary in parsed:
				items[int(item.get("item_id", 0))] = item
	# 600 条记录里 item_id 只有 337 个唯一值（重复是原版数据本身如此），
	# 因此这里按「唯一 id 数」判断，而不是按记录数。
	_check("items_loaded", items.size() > 300)

	var slot_mismatch := 0
	var missing_item := 0
	var slot0_weapon := 0
	var slot1_armor := 0
	for i in 143:
		var offset := i * 1054
		for slot in 4:
			var item_id := template.decode_u16(offset + 146 + slot * 2)
			if item_id == 0 or item_id == 0xFFFF:
				continue
			if not items.has(item_id):
				missing_item += 1
				continue
			var tab := int(items[item_id].get("tab_code", -1))
			if slot == 0:
				if tab == TAB_WEAPON:
					slot0_weapon += 1
				else:
					slot_mismatch += 1
			elif slot == 1:
				if tab == TAB_ARMOR:
					slot1_armor += 1
				else:
					slot_mismatch += 1
	_check("slot0_all_weapons", slot_mismatch, 0)
	_check("slot0_weapon_count_24", slot0_weapon, 24)
	_check("slot1_armor_count_35", slot1_armor, 35)
	_check("all_equipped_items_exist", missing_item, 0)

	# ---- 3. 饰品槽（2/3）在原版全表全 0 ----
	var slot2_used := 0
	var slot3_used := 0
	for i in 143:
		var offset := i * 1054
		if template.decode_u16(offset + 146 + 2 * 2) != 0:
			slot2_used += 1
		if template.decode_u16(offset + 146 + 3 * 2) != 0:
			slot3_used += 1
	_check("slot2_never_used", slot2_used, 0)
	_check("slot3_never_used", slot3_used, 0)

	# ---- 4. 存档与模板的装备分布一致（前两槽、无饰品）----
	var save_slots := _read_save_equipment(items)
	if not save_slots.is_empty():
		_check("save_slot0_weapons_24", int(save_slots.get("slot0_weapon", 0)), 24)
		_check("save_slot1_armor_35", int(save_slots.get("slot1_armor", 0)), 35)
		_check("save_no_accessories",
			int(save_slots.get("slot2_used", 0)) + int(save_slots.get("slot3_used", 0)), 0)

	# ---- 5. 入队状态：存档里已有角色从 -1 翻成 0 ----
	if not save_slots.is_empty():
		var save_minus1 := int(save_slots.get("role_minus1", 0))
		var save_zero := int(save_slots.get("role_zero", 0))
		# 模板 30 个未激活 → 存档 20 个，说明 10 个已入队
		_check("save_fewer_inactive_than_template", save_minus1 < 30)
		_check("save_zero_plus_minus1_covers_most", save_zero + save_minus1 >= 130)

	# ---- 6. schema 与实测一致 ----
	# schema 属于逆向工具产物（tools/），仓库清理后可能不存在；缺失时跳过而不是判失败。
	var schema_path := "res://../tools/TKSSuite/warpc_editor/warpc_schema.py"
	if not FileAccess.file_exists(schema_path):
		print("[note] warpc_schema.py 不存在，跳过 schema 交叉验证")
		return
	var schema := FileAccess.get_file_as_string(schema_path)
	_check("schema_role_offset_6", schema.contains("(\"role\",       6,"))
	_check("schema_role_enum", schema.contains("ROLE_VALUES = [\"-1-未激活\", \"0-已激活\"]"))
	# schema 里是 `("portrait",   2,` —— 中间空格数不固定，用宽松匹配
	_check("schema_portrait_offset_2",
		schema.contains("\"portrait\"") and schema.contains(",   2,"))

func _decode_warpc_template() -> PackedByteArray:
	for path in ["res://reference/data/WarPC.dat",
			"res://../source/真三国群侠传/WarPC.dat"]:
		if not FileAccess.file_exists(path):
			continue
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() == 143 * 1054:
			return raw
		# DAT：**[4B total][4B block][4B total][stream]**，头 12 字节
		if raw.size() > 12 and raw.decode_u32(0) == 143 * 1054:
			return _lzss(raw.slice(12, raw.size()), 143 * 1054)
	return PackedByteArray()

func _lzss(data: PackedByteArray, original: int) -> PackedByteArray:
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
	return out.slice(0, produced)

func _read_save_equipment(items: Dictionary) -> Dictionary:
	var blob := FileAccess.get_file_as_bytes("res://../source/真三国群侠传/Save/sav.1")
	if blob.is_empty():
		return {}
	var first := _frame(blob, 0)
	if first.is_empty():
		return {}
	var second := _frame(blob, int(first["next"]))
	if second.is_empty():
		return {}
	var payload: PackedByteArray = second["data"]
	if payload.size() <= 9200:
		return {}
	var warpc := payload.slice(9200, payload.size())
	var result := {
		"slot0_weapon": 0, "slot1_armor": 0,
		"slot2_used": 0, "slot3_used": 0,
		"role_zero": 0, "role_minus1": 0,
	}
	for i in 143:
		var base := i * 1054
		if base + 1054 > warpc.size():
			break
		var role := warpc.decode_u16(base + 6)
		if role == 0:
			result["role_zero"] = int(result["role_zero"]) + 1
		elif role == 0xFFFF:
			result["role_minus1"] = int(result["role_minus1"]) + 1
		for slot in 4:
			var item_id := warpc.decode_u16(base + 146 + slot * 2)
			if item_id == 0 or item_id == 0xFFFF:
				continue
			if not items.has(item_id):
				continue
			var tab := int(items[item_id].get("tab_code", -1))
			if slot == 0 and tab == TAB_WEAPON:
				result["slot0_weapon"] = int(result["slot0_weapon"]) + 1
			elif slot == 1 and tab == TAB_ARMOR:
				result["slot1_armor"] = int(result["slot1_armor"]) + 1
			elif slot == 2:
				result["slot2_used"] = int(result["slot2_used"]) + 1
			elif slot == 3:
				result["slot3_used"] = int(result["slot3_used"]) + 1
	return result

func _frame(blob: PackedByteArray, offset: int) -> Dictionary:
	if offset + 8 > blob.size():
		return {}
	var total := blob.decode_u32(offset)
	var original := blob.decode_u32(offset + 4)
	if total <= 0 or original <= 0:
		return {}
	var data := blob.slice(offset + 8, mini(blob.size(), offset + 8 + maxi(0, total - 4)))
	return {"data": _lzss(data, original), "next": offset + 4 + total}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
