extends Node
## 原版 sav.N 读写（sub_410ED4 / sub_41103C）。
## 双 Frame LZSS：
##   Frame 1 = TKMat 实体表 2304000B（重制版不维护 TKMat 运行时态，写回时原样保留/填 0）
##   Frame 2 = BlockA 3432B + BlockB 5768B + WarPC 143×1054B
## LZSS 参数：窗口 4096、初始填充 0x20、起始位置 4078、最小匹配 3、最大 18。

const RING_SIZE := 4096
const RING_INIT := 0x20
const RING_POS := 4078
const MIN_MATCH := 3
const MAX_MATCH := 18

const SEG1_SIZE := 3432
const SEG2_SIZE := 5768
const WARPC_OFFSET := 9200
const WARPC_REC := 1054
const WARPC_COUNT := 143
const TKMAT_SIZE := 2304000
const FRAME2_SIZE := 159922

# ---- Block A 偏移 ----
const A_MAP_ID := 0x40
const A_CURRENT_CHAR := 0x44
const A_GAME_ACTIVE := 0x48
const A_BGM_TABLE := 0x5C
const A_SWITCHES := 0x2F8
const A_RESULTS := 0x338
const A_VARIABLES := 0x368
const A_FLAGS := 0x568

# ---- Block B 偏移 ----
const B_GOLD := 0x02
const B_WISDOM := 0x04
const B_BENEVOLENCE := 0x06
const B_COURAGE := 0x08
const B_MEDICINE := 0x0A
const B_TEAM := 0x0C
const B_NOTES := 0x58
const B_INV_COUNT := 0x828
const B_INV_ITEMS := 0x82A
const B_INV_TYPES := 0xCDA
const B_INV_QTY := 0x118A
const B_WINS := 0x163A
const B_LOSSES := 0x163C
const B_KILLS := 0x163E
const B_QUEST_PCT := 0x167E
const B_SPECIAL_PCT := 0x1680
const B_SOULS := 0x1684
const B_BEASTS := 0x1686

# ---- WarPC 字段（int16 word 索引；编辑器文档里的 offset 是字节偏移，需 /2） ----
# 真实 sav.1 校验：char0 word2=等级, w5=当前HP, w7=HP基础, w8=HP上限, w10=MP上限,
# w73..76=装备物品ID, w82..87=装备/被动技能槽, w88..259=技能学习状态（每字 2 技能）。
const W_CURRENT_EXP := 3
const W_CUR_HP := 5
const W_CUR_MP := 6
const W_HP_BASE := 7
const W_HP_MAX := 8
const W_MP_BASE := 9
const W_MP_MAX := 10
const W_JP := 31
const W_GROWTH_EARLY := 264
const W_GROWTH_MID := 265
const W_GROWTH_LATE := 266
const W_EQUIP_ID := 73
const W_EQUIP_SKILL := 82
const W_PASSIVE := 86
const W_SKILL_LEARN := 88
const W_PHYSICAL_RESIST := 267


# ============================================================ LZSS
static func decompress(data: PackedByteArray, pos: int, total_size: int) -> PackedByteArray:
	var window := PackedByteArray()
	window.resize(RING_SIZE)
	window.fill(RING_INIT)
	var wp := RING_POS
	var out := PackedByteArray()
	out.resize(total_size)
	var produced := 0
	var flags := 0
	var size := data.size()
	while produced < total_size:
		flags >>= 1
		if (flags & 0x100) == 0:
			if pos >= size:
				break
			flags = int(data[pos]) | 0xFF00
			pos += 1
		if flags & 1:
			if pos >= size:
				break
			var b := int(data[pos])
			pos += 1
			out[produced] = b
			produced += 1
			window[wp] = b
			wp = (wp + 1) & 0xFFF
		else:
			if pos + 1 >= size:
				break
			var b1 := int(data[pos])
			var b2 := int(data[pos + 1])
			pos += 2
			var offset := ((b2 & 0xF0) << 4) | b1
			var length := (b2 & 0x0F) + 3
			for _j in length:
				if produced >= total_size:
					break
				var b := int(window[(offset + _j) & 0xFFF])
				out[produced] = b
				produced += 1
				window[wp] = b
				wp = (wp + 1) & 0xFFF
	return out.slice(0, produced)


## 压缩：哈希链找最近匹配（与 editor_utils/lzss.py 同算法的 GDScript 版）。
## 偏移量语义：解码窗口 wp 起始 4078、源码平铺起点 4096，故 flat 索引 = 窗口索引 + 18，
## 编码 offset = (候选源码索引 + 4096 - 18) & 0xFFF。
## 哈希链随压缩进度增量插入，查询时链上只含 pos 之前的位置（避免长串 0 退化成 O(n²)）。
static func compress(src: PackedByteArray) -> PackedByteArray:
	var length := src.size()
	if length == 0:
		return PackedByteArray()
	var flat := PackedByteArray()
	flat.resize(RING_SIZE)
	flat.fill(RING_INIT)
	flat.append_array(src)
	var head := PackedInt32Array()
	head.resize(RING_SIZE)
	head.fill(-1)
	var prev := PackedInt32Array()
	prev.resize(length)
	prev.fill(-1)
	var out := PackedByteArray()
	var pos := 0
	var tokens_flag := 0
	var token_count := 0
	var token_bytes := PackedByteArray()
	while pos < length:
		var cur := RING_SIZE + pos
		var best_len := 0
		var best_off := 0
		var max_len := mini(MAX_MATCH, length - pos)
		if max_len >= MIN_MATCH:
			var h := ((int(src[pos]) << 8) | int(src[pos + 1])) & 0xFFF
			var candidate := head[h]
			var tries := 0
			while candidate >= 0 and tries < 32:
				var dist := pos - candidate
				if dist > RING_SIZE - 18:
					break
				var match_len := 0
				while match_len < max_len and flat[RING_SIZE + candidate + match_len] == flat[cur + match_len]:
					match_len += 1
				if match_len > best_len:
					best_len = match_len
					best_off = (RING_SIZE + candidate - 18) & 0xFFF
					if best_len >= max_len:
						break
				candidate = prev[candidate]
				tries += 1
		var step := best_len if best_len >= MIN_MATCH else 1
		var insert_end := mini(pos + step, length - 1)
		for k in range(pos, insert_end):
			var h2 := ((int(src[k]) << 8) | int(src[k + 1])) & 0xFFF
			prev[k] = head[h2]
			head[h2] = k
		if best_len >= MIN_MATCH:
			token_bytes.append(best_off & 0xFF)
			token_bytes.append(((best_off >> 4) & 0xF0) | ((best_len - 3) & 0x0F))
		else:
			tokens_flag |= 1 << token_count
			token_bytes.append(int(src[pos]))
		pos += step
		token_count += 1
		if token_count == 8:
			out.append(tokens_flag)
			out.append_array(token_bytes)
			tokens_flag = 0
			token_count = 0
			token_bytes = PackedByteArray()
	if token_count > 0:
		out.append(tokens_flag)
		out.append_array(token_bytes)
	return out


static func frame_decode(blob: PackedByteArray, offset: int) -> Dictionary:
	if offset + 8 > blob.size():
		return {}
	var total := blob.decode_u32(offset)
	var original := blob.decode_u32(offset + 4)
	if total <= 0 or original <= 0:
		return {}
	var stream_len := maxi(0, total - 4)
	var start := offset + 8
	var data := blob.slice(start, mini(blob.size(), start + stream_len))
	var decoded := decompress(data, 0, original)
	return {"data": decoded, "next": offset + 4 + total}


## Frame = [4B compressed_total(=stream+4)][4B original_size][LZSS stream]
static func frame_encode(payload: PackedByteArray) -> PackedByteArray:
	var stream := compress(payload)
	var out := PackedByteArray()
	out.append_array(_u32(stream.size() + 4))
	out.append_array(_u32(payload.size()))
	out.append_array(stream)
	return out


static func _u32(value: int) -> PackedByteArray:
	var buf := PackedByteArray()
	buf.resize(4)
	buf.encode_u32(0, value)
	return buf


# ============================================================ 原版存档
## 读取 sav.N，返回 BlockA / BlockB / WarPC 三段原始字节。
static func load_sav(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var blob := file.get_buffer(file.get_length())
	file.close()
	var first := frame_decode(blob, 0)
	if first.is_empty():
		return {}
	var second := frame_decode(blob, int(first["next"]))
	if second.is_empty():
		return {}
	var frame2: PackedByteArray = second["data"]
	if frame2.size() < WARPC_OFFSET:
		return {}
	return {
		"tkmats": first["data"],
		"block_a": frame2.slice(0, SEG1_SIZE),
		"block_b": frame2.slice(SEG1_SIZE, WARPC_OFFSET),
		"warpc": frame2.slice(WARPC_OFFSET, frame2.size()),
	}


## 写出 sav.N；tkmats 为空时填充零块（重制版不维护 TKMat 运行时态）。
static func save_sav(path: String, block_a: PackedByteArray, block_b: PackedByteArray, warpc: PackedByteArray, tkmats: PackedByteArray = PackedByteArray()) -> bool:
	var frame_a := block_a.duplicate()
	frame_a.resize(SEG1_SIZE)
	var frame_b := block_b.duplicate()
	frame_b.resize(SEG2_SIZE)
	var frame_c := warpc.duplicate()
	frame_c.resize(WARPC_REC * WARPC_COUNT)
	var payload := PackedByteArray()
	payload.append_array(frame_a)
	payload.append_array(frame_b)
	payload.append_array(frame_c)
	var mats := tkmats
	if mats.is_empty():
		mats.resize(TKMAT_SIZE)
	var out := PackedByteArray()
	out.append_array(frame_encode(mats))
	out.append_array(frame_encode(payload))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(out)
	file.close()
	return true


# ============================================================ 字段读写
static func read_u16(data: PackedByteArray, offset: int) -> int:
	if offset + 2 > data.size():
		return 0
	return data.decode_u16(offset)


static func write_u16(data: PackedByteArray, offset: int, value: int) -> void:
	if offset + 2 > data.size():
		return
	data.encode_u16(offset, value & 0xFFFF)


static func read_i16(data: PackedByteArray, offset: int) -> int:
	var raw := read_u16(data, offset)
	return raw - 0x10000 if raw >= 0x8000 else raw


static func write_i16(data: PackedByteArray, offset: int, value: int) -> void:
	data.encode_u16(offset, value & 0xFFFF)


static func read_u32(data: PackedByteArray, offset: int) -> int:
	if offset + 4 > data.size():
		return 0
	return data.decode_u32(offset)


static func write_u32(data: PackedByteArray, offset: int, value: int) -> void:
	if offset + 4 > data.size():
		return
	data.encode_u32(offset, value)


# ============================================================ 导入/导出
## 把原版存档三段转成重制版 GameState 可用的字典。
static func to_state(segments: Dictionary) -> Dictionary:
	var block_a: PackedByteArray = segments["block_a"]
	var block_b: PackedByteArray = segments["block_b"]
	var warpc: PackedByteArray = segments["warpc"]
	var state := {
		"flags": {}, "variables": {}, "switches": {}, "results": {}, "notes": {},
		"items": {}, "money": 0, "party": [], "characters": {},
		"current_scene": read_u32(block_a, A_MAP_ID),
		"current_char": read_u32(block_a, A_CURRENT_CHAR),
		"counters": {}, "scene_music": {},
	}
	for i in 1024:
		var value := read_i16(block_a, A_FLAGS + i * 2)
		if value != 0:
			state["flags"][str(i)] = value
	for i in 250:
		var value := read_i16(block_a, A_VARIABLES + i * 2)
		if value != 0:
			state["variables"][str(i)] = value
	for i in 32:
		var value := read_i16(block_a, A_SWITCHES + i * 2)
		if value != 0:
			state["switches"][str(i)] = value
	for i in 24:
		var value := read_i16(block_a, A_RESULTS + i * 2)
		if value != 0:
			state["results"][str(i)] = value
	for i in 1000:
		var value := read_i16(block_b, B_NOTES + i * 2)
		if value != 0:
			state["notes"][str(i)] = value
	var money := read_u16(block_b, B_GOLD)
	state["money"] = money
	var count := read_u16(block_b, B_INV_COUNT)
	var items: Dictionary = {}
	for i in count:
		var item_id := read_u16(block_b, B_INV_ITEMS + i * 2)
		var qty := read_u16(block_b, B_INV_QTY + i * 2)
		if item_id > 0 and qty > 0:
			items[str(item_id)] = int(items.get(str(item_id), 0)) + qty
	state["items"] = items
	var party: Array = []
	for i in 6:
		var member := read_i16(block_b, B_TEAM + i * 2)
		if member >= 0 and not party.has(member):
			party.append(member)
	state["party"] = party
	state["counters"] = {
		"10": read_u16(block_b, B_QUEST_PCT),
		"11": read_u16(block_b, B_SPECIAL_PCT),
		"12": read_u16(block_b, B_WINS),
		"13": read_u16(block_b, B_LOSSES),
		"15": read_u16(block_b, B_KILLS),
		"16": read_u16(block_b, B_SOULS),
		"17": read_u16(block_b, B_BEASTS),
	}
	var characters: Dictionary = {}
	for character_id in party:
		if character_id < 0 or character_id >= WARPC_COUNT:
			continue
		var record := warpc.slice(character_id * WARPC_REC, (character_id + 1) * WARPC_REC)
		characters[str(character_id)] = _warpc_to_character(character_id, record)
	state["characters"] = characters
	return state


static func _warpc_to_character(character_id: int, record: PackedByteArray) -> Dictionary:
	var max_hp := maxi(1, read_i16(record, W_HP_MAX * 2))
	var max_mp := maxi(0, read_i16(record, W_MP_MAX * 2))
	var current_exp := read_i16(record, W_CURRENT_EXP * 2)
	var character := {
		"id": character_id,
		"level": maxi(1, read_i16(record, 4)),
		"exp": maxi(0, current_exp),
		"exp_next": 8 * maxi(1, read_i16(record, 4)) * maxi(1, read_i16(record, 4)) + 92,
		"base_hp": maxi(1, read_i16(record, W_HP_BASE * 2)),
		"base_mp": maxi(0, read_i16(record, W_MP_BASE * 2)),
		"max_hp": max_hp,
		"hp": read_i16(record, W_CUR_HP * 2),
		"max_mp": max_mp,
		"mp": read_i16(record, W_CUR_MP * 2),
		"base_atk": read_i16(record, 22),
		"base_def": read_i16(record, 26),
		"base_hit": read_i16(record, 30),
		"base_eva": read_i16(record, 34),
		"base_spd": read_i16(record, 38),
		"base_luk": read_i16(record, 42),
		"base_mov": maxi(1, read_i16(record, 46)),
		"base_wis": read_i16(record, 50),
		"wisdom": read_i16(record, 54),
		"benevolence": read_i16(record, 56),
		"courage": read_i16(record, 58),
		"medicine": read_i16(record, 60),
		"atk": read_i16(record, 24),
		"def": read_i16(record, 28),
		"hit": read_i16(record, 32),
		"eva": read_i16(record, 36),
		"spd": read_i16(record, 40),
		"luk": read_i16(record, 44),
		"mov": maxi(1, read_i16(record, 48)),
		"wis": read_i16(record, 52),
		"jp": maxi(0, read_i16(record, W_JP * 2)),
		"team_initialized": current_exp != -1,
		"equipment": [],
		"skills": [],
		"passives": [],
		"skill_levels": {},
		"skill_states": {},
		"skill_slots": [],
		"status": 0,
		"growth_early": maxi(1, read_i16(record, W_GROWTH_EARLY * 2)),
		"growth_mid": maxi(1, read_i16(record, W_GROWTH_MID * 2)),
		"growth_late": maxi(1, read_i16(record, W_GROWTH_LATE * 2)),
		"passive_atk_count": 0, "mp_reduce": 0, "special_flags": 0,
		"immunity": 0, "magic_def": 0, "physical_resist": read_i16(record, W_PHYSICAL_RESIST * 2),
		"exp_bonus": 0, "jp_bonus": 0,
	}
	for i in 4:
		var item_id := read_i16(record, W_EQUIP_ID * 2 + i * 2)
		character["equipment"].append(item_id if item_id > 0 else -1)
	for i in 6:
		var skill_id := read_i16(record, W_EQUIP_SKILL * 2 + i * 2)
		character["skill_slots"].append(skill_id if skill_id > 0 else -1)
		if i >= 4 and skill_id > 0:
			character["passives"].append(skill_id)
	for skill_id in 344:
		var packed := read_i16(record, (W_SKILL_LEARN + skill_id / 2) * 2)
		var value := (packed >> (8 * (skill_id % 2))) & 0xFF
		if value == 0:
			continue
		character["skill_states"][str(skill_id)] = value
		if value == 20 or value == 30:
			character["skills"].append(skill_id)
	return character


static func _indexed_int(values: Dictionary, index: int) -> int:
	return int(values.get(index, values.get(str(index), 0)))

## 把重制版状态写回三段（Block A/B 未覆盖字段保持原值）。
static func from_state(state: Dictionary, block_a: PackedByteArray, block_b: PackedByteArray, warpc: PackedByteArray) -> Dictionary:
	var a := block_a.duplicate()
	var b := block_b.duplicate()
	var c := warpc.duplicate()
	c.resize(WARPC_REC * WARPC_COUNT)
	write_u32(a, A_MAP_ID, int(state.get("current_scene", 2)))
	# 原版 dword_755B5C：当前玩家实体（sub_40C7CC SetPlayer 写入，41103C 读档据此定位）。
	# 未显式提供时保持原字节，避免把老存档的 0 覆盖成别的实体。
	if state.has("current_char"):
		write_u32(a, A_CURRENT_CHAR, int(state["current_char"]))
	write_u32(a, A_GAME_ACTIVE, 1)
	for i in 1024:
		write_i16(a, A_FLAGS + i * 2, _indexed_int(state.get("flags", {}), i))
	for i in 250:
		write_i16(a, A_VARIABLES + i * 2, _indexed_int(state.get("variables", {}), i))
	for i in 32:
		write_i16(a, A_SWITCHES + i * 2, _indexed_int(state.get("switches", {}), i))
	for i in 24:
		write_i16(a, A_RESULTS + i * 2, _indexed_int(state.get("results", {}), i))
	for i in 1000:
		write_i16(b, B_NOTES + i * 2, _indexed_int(state.get("notes", {}), i))
	write_u16(b, B_GOLD, mini(65535, int(state.get("money", 0))))
	# 重制版上限 100 万，超出 u16 的部分只活在 JSON 存档里，写回原版格式时钳到 65535。
	var inventory: Dictionary = state.get("items", {})
	var slots := []
	for key in inventory.keys():
		var item_id := int(key)
		var qty := int(inventory[key])
		if item_id > 0 and item_id != 10000 and qty > 0:
			slots.append([item_id, mini(99, qty)])
	slots.sort_custom(func(x, y): return int(x[0]) < int(y[0]))
	# 保持原版槽位顺序：同 ID 的槽位回填到它原来的位置，新物品才追加到末尾。
	var original := []
	for i in 600:
		var item_id := read_u16(b, B_INV_ITEMS + i * 2)
		if item_id > 0:
			original.append(item_id)
	var ordered := []
	for item_id in original:
		for entry in slots:
			if int(entry[0]) == int(item_id) and not ordered.has(entry):
				ordered.append(entry)
				break
	for entry in slots:
		if not ordered.has(entry):
			ordered.append(entry)
	slots = ordered
	# 清空旧背包区，再按顺序写回；inv_types 是物品分类缓存，原槽保持不变，新槽按 TKItem 分类填。
	for i in 600:
		write_u16(b, B_INV_ITEMS + i * 2, 0)
		write_u16(b, B_INV_QTY + i * 2, 0)
	write_u16(b, B_INV_COUNT, slots.size())
	for i in mini(slots.size(), 600):
		var item_id := int(slots[i][0])
		write_u16(b, B_INV_ITEMS + i * 2, item_id)
		write_u16(b, B_INV_QTY + i * 2, int(slots[i][1]))
		if read_u16(b, B_INV_TYPES + i * 2) == 0:
			write_u16(b, B_INV_TYPES + i * 2, int(GameData.item(item_id).get("category", 0)))
	var party: Array = state.get("party", [])
	for i in 6:
		write_i16(b, B_TEAM + i * 2, int(party[i]) if i < party.size() else -1)
	var counters: Dictionary = state.get("counters", {})
	write_u16(b, B_WINS, _indexed_int(counters, 12))
	write_u16(b, B_LOSSES, _indexed_int(counters, 13))
	write_u16(b, B_KILLS, _indexed_int(counters, 15))
	write_u16(b, B_QUEST_PCT, _indexed_int(counters, 10))
	write_u16(b, B_SPECIAL_PCT, _indexed_int(counters, 11))
	write_u16(b, B_SOULS, _indexed_int(counters, 16))
	write_u16(b, B_BEASTS, _indexed_int(counters, 17))
	var characters: Dictionary = state.get("characters", {})
	for key in characters.keys():
		var character_id := int(key)
		if character_id < 0 or character_id >= WARPC_COUNT:
			continue
		var character: Dictionary = characters[key]
		var base := character_id * WARPC_REC
		var team_initialized := bool(character.get("team_initialized", true))
		var current_exp := maxi(0, int(character.get("exp", 0)))
		if party.has(character_id):
			team_initialized = true
		write_i16(c, base + W_CURRENT_EXP * 2, current_exp if team_initialized else -1)
		write_i16(c, base + 4, int(character.get("level", 1)))
		write_i16(c, base + W_GROWTH_EARLY * 2,
			int(character.get("growth_early", 27)))
		write_i16(c, base + W_GROWTH_MID * 2, int(character.get("growth_mid", 24)))
		write_i16(c, base + W_GROWTH_LATE * 2, int(character.get("growth_late", 21)))
		write_i16(c, base + W_CUR_HP * 2, int(character.get("hp", 1)))
		write_i16(c, base + W_CUR_MP * 2, int(character.get("mp", 0)))
		write_i16(c, base + W_HP_MAX * 2, int(character.get("max_hp", 1)))
		write_i16(c, base + W_MP_MAX * 2, int(character.get("max_mp", 0)))
		write_i16(c, base + W_HP_BASE * 2, int(character.get("base_hp", character.get("max_hp", 1))))
		write_i16(c, base + W_MP_BASE * 2, int(character.get("base_mp", character.get("max_mp", 0))))
		# WarPC bytes 22-60 store base/current stats and four character traits.
		write_i16(c, base + 22, int(character.get("base_atk", character.get("atk", 0))))
		write_i16(c, base + 24, int(character.get("atk", 0)))
		write_i16(c, base + 26, int(character.get("base_def", character.get("def", 0))))
		write_i16(c, base + 28, int(character.get("def", 0)))
		write_i16(c, base + 30, int(character.get("base_hit", character.get("hit", 0))))
		write_i16(c, base + 32, int(character.get("hit", 0)))
		write_i16(c, base + 34, int(character.get("base_eva", character.get("eva", 0))))
		write_i16(c, base + 36, int(character.get("eva", 0)))
		write_i16(c, base + 38, int(character.get("base_spd", character.get("spd", 0))))
		write_i16(c, base + 40, int(character.get("spd", 0)))
		write_i16(c, base + 42, int(character.get("base_luk", character.get("luk", 0))))
		write_i16(c, base + 44, int(character.get("luk", 0)))
		write_i16(c, base + 46, int(character.get("base_mov", character.get("mov", 1))))
		write_i16(c, base + 48, int(character.get("mov", 1)))
		write_i16(c, base + 50, int(character.get("base_wis", character.get("wis", 0))))
		write_i16(c, base + 52, int(character.get("wis", 0)))
		write_i16(c, base + 54, int(character.get("wisdom", 50)))
		write_i16(c, base + 56, int(character.get("benevolence", 50)))
		write_i16(c, base + 58, int(character.get("courage", 50)))
		write_i16(c, base + 60, int(character.get("medicine", 25)))
		write_i16(c, base + W_JP * 2, int(character.get("jp", 0)))
		if character.has("physical_resist"):
			write_i16(c, base + W_PHYSICAL_RESIST * 2, int(character["physical_resist"]))
		# 原有空槽保留0/-1写法；已卸下或消耗的旧装备必须清除。
		var equipment: Array = character.get("equipment", [])
		for i in mini(4, equipment.size()):
			var item_id := int(equipment[i])
			var offset := base + W_EQUIP_ID * 2 + i * 2
			if item_id > 0 or read_i16(c, offset) > 0:
				write_i16(c, offset, item_id if item_id > 0 else -1)
		var slots_arr: Array = character.get("skill_slots", [])
		if slots_arr.size() >= 6:
			for i in 6:
				write_i16(c, base + W_EQUIP_SKILL * 2 + i * 2, int(slots_arr[i]))
		var states: Dictionary = character.get("skill_states", {})
		for skill_id in 344:
			var value := int(states.get(str(skill_id), states.get(skill_id, 0)))
			var word_offset := base + (W_SKILL_LEARN + skill_id / 2) * 2
			var packed := read_i16(c, word_offset)
			var shift := 8 * (skill_id % 2)
			packed = (packed & ~(0xFF << shift)) | ((value & 0xFF) << shift)
			write_i16(c, word_offset, packed)
	return {"block_a": a, "block_b": b, "warpc": c}
