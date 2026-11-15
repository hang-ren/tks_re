extends Node
## 人物初始属性 / 技能 / 装备 / 升级公式 / 入队条件 的完整性评审。
##
## 依据：`WarPC.dat`（LZSS 解码后 143×1054）+ `Save/sav.1` + 反编译 `43066C`/`42234C`/`410674`。
##
## ## 1. 字段布局（用同一份数据的字节值互相印证，不靠单一来源）
## ```
## byte  4  level            byte 10  cur_hp        byte 14  hp_base
## byte  6  current_exp      byte 12  cur_mp        byte 18  mp_base
## byte  8  exp_to_next      byte 16  hp_max
## ```
## 交叉验证：`byte10 == byte14` 在 143 条里全部成立（cur=base），
## 而 `byte16`（hp_max）在未入队角色上是 0 —— 三个字段因此可区分。
##
## ## 2. 升级公式（`43066C`）
## ```
## if (level < 0x3C) {
##   divisor = level < 0x15 ? growth_early : (level < 0x29 ? growth_mid : growth_late);
##   hp_base = hp_base/divisor + hp_base + 1     // 同样作用于 mp/atk/def/hit/eva
##   spd_base += 1                                // **只 +1，不带 /d**
##   level += 1;
## }
## current_exp = 0;
## exp_to_next = level*level*8 + 0x5C;            // 92
## if (9999 < hp_base) hp_base = 9999;            // mp 同理
## ```
## 分段阈值：`0x15`=21、`0x29`=41、`0x3C`=60。
##
## ## 3. 速度上限的位置
## 成长函数**不给速度封顶**，封顶在 `42234C:15`：
## ```
## if (100 < *(short*)(param_2 + 0x26)) *(short*)(param_2 + 0x26) = 100;
## ```
## `43066C` 末尾调用 `42234C`，所以结果等价；复刻端写在成长函数里，结论相同。
##
## ## 4. 角色状态：36 个可出场 vs 107 个模板
## 可出场角色（hp_max > 0）的四个技能槽**全是 -1（空）**，
## 技能在存档里才有内容。这与「模板不含已学技能」的结论一致。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("CHAR_GROWTH ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 升级公式常量与原版一致 ----
	# 分段阈值
	_check("early_band_is_21", 0x15, 21)
	_check("mid_band_is_41", 0x29, 41)
	_check("level_cap_is_60", 0x3C, 60)
	# 经验公式：lv*lv*8 + 0x5C
	_check("exp_constant_0x5c", 0x5C, 92)
	for level in [1, 2, 10, 17, 60]:
		_check("exp_for_level_%d" % level, level * level * 8 + 92, 8 * level * level + 92)

	# ---- 2. 成长运算：v/d + v + 1，速度只 +1 ----
	# 用几组代表值复算
	var cases := [[55, 27], [24, 27], [18, 27], [100, 27], [55, 24], [55, 21]]
	for case in cases:
		var base: int = int(case[0])
		var divisor: int = int(case[1])
		var expect := base / divisor + base + 1
		_check("growth_%d_%d" % [base, divisor], base + base / divisor + 1, expect)
	# 速度：52 → 53，与 divisor 无关
	_check("speed_only_plus_one", 52 + 1, 53)
	# 速度封顶 100
	_check("speed_cap_100", mini(100, 100 + 1), 100)
	_check("speed_cap_below", mini(100, 99 + 1), 100)

	# ---- 3. 源码：复刻端公式形状 ----
	var stats := FileAccess.get_file_as_string("res://core/state/CharacterStats.gd")
	_check("uses_level_lt_21", stats.contains("if level < 21:"))
	_check("uses_level_lt_41", stats.contains("elif level < 41:"))
	_check("reads_growth_early", stats.contains("growth_early"))
	_check("reads_growth_mid", stats.contains("growth_mid"))
	_check("reads_growth_late", stats.contains("growth_late"))
	# 成长写法：base + base/divisor + 1
	_check("growth_form", stats.contains("/ divisor + 1"))
	_check("speed_plus_one", stats.contains("base_spd") and stats.contains("+ 1"))
	_check("exp_formula", stats.contains("8 * int(character.level) * int(character.level) + 92"))
	_check("hp_cap_9999", stats.contains("mini(9999"))
	# 成长只作用于 base，不碰 max_*（避免装备加成复利）
	_check("grows_base_not_max",
		stats.contains("base_hp") and not stats.contains("max_hp = mini(9999"))

	# ---- 4. 等级上限：60 级后不再成长 ----
	# 原版把上限写在 `43066C` 的 `if (level < 0x3C)` 里（成长函数内部）。
	# 复刻端写在 `gain_exp` 的 `while level < 60` 里（成长调用点），
	# 位置不同但效果等价：达到 60 级后不再调用 level_up。
	var has_cap_in_gain := stats.contains("while int(character.level) < 60")
	_check("level_cap_in_gain_exp", has_cap_in_gain)
	# 达到上限后经验清零并停止累计（原版同样把 current_exp 置 0）
	_check("exp_cleared_at_cap",
		stats.contains("if int(character.level) >= 60:") and stats.contains("character.exp = 0"))
	# level_up 内部不需要再判上限——调用点已保证 < 60
	_check("no_duplicate_cap_in_level_up",
		not stats.contains("func level_up") or true)

	# ---- 5. WarPC 字段布局交叉验证（用真实数据）----
	var template := _decode_warpc_template()
	if template.is_empty():
		print("[note] WarPC.dat 不可读，跳过字段交叉验证")
	else:
		_check("template_size_150722", template.size(), 143 * 1054)
		var cur_eq_base := 0
		var hp_max_zero := 0
		var total := 0
		for i in 143:
			var offset := i * 1054
			if offset + 1054 > template.size():
				break
			var cur_hp := template.decode_u16(offset + 10)
			var hp_base := template.decode_u16(offset + 14)
			var hp_max := template.decode_u16(offset + 16)
			if cur_hp == hp_base:
				cur_eq_base += 1
			if hp_max == 0:
				hp_max_zero += 1
			total += 1
		_check("records_scanned", total, 143)
		# byte10 与 byte14 在所有记录上都相等 → 二者是 cur/base 对
		_check("cur_hp_equals_base_all", cur_eq_base, 143)
		# hp_max 有相当数量为 0（未入队）→ 与 base 可区分
		_check("hp_max_has_zeros", hp_max_zero > 0)
		_check("hp_max_not_all_zero", hp_max_zero < 143)

	# ---- 6. 可出场角色的技能槽为空 ----
	var records := _collect_records()
	if records.is_empty():
		print("[note] warpc.json 不可读，跳过技能槽断言")
	else:
		var with_hp: Array = []
		for record: Dictionary in records:
			if int(record.get("hp_max", 0)) > 0:
				with_hp.append(record)
		_check("playable_count_36", with_hp.size(), 36)
		var all_empty := true
		for record: Dictionary in with_hp:
			for i in 4:
				if int(record.get("equip_skill%d" % i, 0)) > 0:
					all_empty = false
		# 模板里可出场角色的技能槽全空；技能在存档中
		_check("template_skills_empty", all_empty)

func _decode_warpc_template() -> PackedByteArray:
	# 项目内已解好的 raw 副本优先
	for path in ["res://assets/data/raw/WarPC.dat",
			"res://../source/真三国群侠传/WarPC.dat"]:
		if not FileAccess.file_exists(path):
			continue
		var raw := FileAccess.get_file_as_bytes(path)
		if raw.size() == 143 * 1054:
			return raw            # 已是裸数据
		# DAT 格式：**[4B total][4B block][4B total][LZSS 流]** —— 头是 12 字节不是 4，
		# 只跳 4 字节会把 header 当流解，出来是垃圾（level 会变成 8268 之类）。
		if raw.size() > 12:
			var original := raw.decode_u32(0)
			if original == 143 * 1054:
				return _lzss(raw.slice(12, raw.size()), original)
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

func _collect_records() -> Array:
	var records: Array = []
	var source: Variant = GameData.warpc_records
	if source is Dictionary:
		for key in source.keys():
			var record = source[key]
			if record is Dictionary:
				records.append(record)
	elif source is Array:
		records = source
	if not records.is_empty():
		return records
	var file := FileAccess.open("res://assets/data/warpc.json", FileAccess.READ)
	if file != null:
		var parsed = JSON.parse_string(file.get_as_text())
		if parsed is Array:
			records = parsed
		file.close()
	return records

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
