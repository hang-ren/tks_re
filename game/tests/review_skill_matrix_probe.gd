extends Node
## 技能类别归属矩阵：通用技能 vs 专属技能。
##
## 依据：`TKItem.dat`/`WarPC.dat`（模板）+ `Save/sav.1`（真实角色状态）+ `TKSkill.dat`。
##
## ## 1. 六个技能槽（WarPC word 82..87，字节偏移 164）存的是**混合内容**
## 存档里 615 个非空槽中，**151 个是类别组头**（43 武术技能 63 次、83 辅助技能 38 次…），
## 其余是具体技能（304 近战反击２、289 抗魔２、331 移动＋1…）。
## 也就是说一个槽既可能表示"会这一类"，也可能表示"会这一个"。
## 靠 ID 本身区分，不靠槽位位置。
##
## ## 2. WarPC.dat 是**初始模板**，不能当作角色能力表
## - 36 个 hp_max>0 的角色：技能槽**全空**
## - 107 个 hp_max=0 的模板：有 359 个非空槽（其中 148 个组头）
## 真实能力在存档里（615 个非空槽）。直接把 WarPC.dat 当"角色会什么"会得到空集。
##
## ## 3. 20 个类别组头的实测条数（通用 vs 专属的判断基础）
## 每个组头声明 `sub_count` 个子技能，覆盖区间 [head+1, head+sub_count]。
## 组头本身也是 TKSkill 记录（type=0 且 sub_count>0），不与子技能重叠。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SKILL_MATRIX ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 20 个组头的 ID 与 sub_count ----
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
		if int(record.get("type", -1)) != 0:
			continue
		if int(record.get("sub_count", -1)) <= 0:
			continue
		heads[int(record.get("index", -1))] = int(record.get("sub_count", 0))
	_check("head_count_20", heads.size(), 20)
	for head: int in expected.keys():
		_check("head_%d_sub_count" % head, int(heads.get(head, -1)), int(expected[head]))

	# ---- 2. 子区间不重叠（否则"属于哪一类"会有歧义）----
	var ranges: Array = []
	for head: int in heads.keys():
		ranges.append([head, head + int(heads[head])])
	ranges.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	var overlap := 0
	for i in range(1, ranges.size()):
		if int(ranges[i][0]) <= int(ranges[i - 1][1]):
			overlap += 1
	_check("no_overlapping_ranges", overlap, 0)
	# 组头本身不在任何别的组头子区间内
	var head_in_other := 0
	for head: int in heads.keys():
		for range_pair: Array in ranges:
			if int(range_pair[0]) == head:
				continue
			if int(range_pair[0]) < head and head <= int(range_pair[1]):
				head_in_other += 1
	_check("heads_not_inside_others", head_in_other, 0)

	# ---- 3. 独立技能（98/99）不属于任何类别 ----
	for special in [98, 99]:
		var covered := false
		for range_pair: Array in ranges:
			if int(range_pair[0]) < special and special <= int(range_pair[1]):
				covered = true
		_check("skill_%d_not_in_any_category" % special, covered, false)
		_check("skill_%d_not_a_head" % special, heads.has(special), false)

	# ---- 4. 存档里的技能槽是混合的（组头 + 具体技能）----
	# 这项依赖 sav.1 是否存在；不存在时只记录不计失败
	var sav_path := "res://../source/真三国群侠传/Save/sav.1"
	if not FileAccess.file_exists(sav_path):
		print("[note] sav.1 不在预期路径，跳过存档槽位断言")
	else:
		var slots := _read_save_skill_slots(sav_path)
		_check("save_slots_readable", not slots.is_empty())
		var head_slots := 0
		var skill_slots := 0
		for value: int in slots:
			if heads.has(value):
				head_slots += 1
			else:
				skill_slots += 1
		# 实测 615 个非空槽，其中 151 个组头
		_check("save_total_slots_615", slots.size(), 615)
		_check("save_head_slots_151", head_slots, 151)
		_check("save_specific_slots_present", skill_slots > 0)

	# ---- 5. 实现侧：类别解析走 skill_categories（A12 已实现）----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("has_skill_categories", rules.contains("static func skill_categories"))
	_check("scans_type0_sub_count", rules.contains("sub_count"))
	# 组头与独立技能在菜单层平级
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("menu_emits_category_rows", scene.contains("skill_categories(unit)"))
	_check("menu_has_item_standalone", scene.contains("if int(99) in skills"))
	_check("menu_has_escape_standalone", scene.contains("if int(98) in skills"))

## 直接从 sav.1 解出各角色的 6 个技能槽（WarPC word 82..87）。
## 这里内联 LZSS 解码，避免依赖外部工具。
func _read_save_skill_slots(path: String) -> Array:
	const RING := 4096
	const INIT := 0x20
	const POS := 4078
	var blob := FileAccess.get_file_as_bytes(path)
	if blob.is_empty():
		return []
	# 第一帧 = TKMat；第二帧 = 三段块 + WarPC
	var first := _frame(blob, 0, RING, INIT, POS)
	if first.is_empty():
		return []
	var second := _frame(blob, int(first["next"]), RING, INIT, POS)
	if second.is_empty():
		return []
	var payload: PackedByteArray = second["data"]
	if payload.size() <= 9200:
		return []
	var warpc := payload.slice(9200, payload.size())
	var result: Array = []
	var record_size := 1054
	for i in 143:
		var base := i * record_size
		if base + record_size > warpc.size():
			break
		var name_id := warpc.decode_u16(base)
		if name_id == 0:
			continue
		for k in 6:
			var value := warpc.decode_u16(base + 164 + k * 2)
			if value > 0 and value != 0xFFFF:
				result.append(value)
	return result

func _frame(blob: PackedByteArray, offset: int, ring: int, init: int, pos0: int) -> Dictionary:
	if offset + 8 > blob.size():
		return {}
	var total := blob.decode_u32(offset)
	var original := blob.decode_u32(offset + 4)
	if total <= 0 or original <= 0:
		return {}
	var stream_len := maxi(0, total - 4)
	var start := offset + 8
	var data := blob.slice(start, mini(blob.size(), start + stream_len))
	var out := PackedByteArray()
	out.resize(original)
	var window := PackedByteArray()
	window.resize(ring)
	window.fill(init)
	var wp := pos0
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
			var byte_value := int(data[pos])
			pos += 1
			out[produced] = byte_value
			produced += 1
			window[wp] = byte_value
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
				var byte_value2 := int(window[(dist + j) & 0xFFF])
				out[produced] = byte_value2
				produced += 1
				window[wp] = byte_value2
				wp = (wp + 1) & 0xFFF
	return {"data": out.slice(0, produced), "next": offset + 4 + total}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
