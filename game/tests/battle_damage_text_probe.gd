extends SceneTree
## 战斗伤害数字 / MISS 探针（缺陷 17：原版样式与显示动画）。
##
## 运行：godot --headless --path game --script tests/battle_damage_text_probe.gd
##
## 本探针**不信任**烘焙脚本的结论，全部从原版二进制/原版字库独立复算：
##   1. FONT9696：自己按 sub_44B384 / sub_44B208 / sub_44B5A8 解出第 4 区段
##      24px 字形 alpha，与 art/font/battle_num24.png 逐像素比对；
##      半宽（MISS）按 sub_44DA64 的相邻两列平均复算，投影按 sub_44CDB0 膨胀复算。
##   2. 常量：直接读恢复样本 game_restored.exe 的 .data —— 0x4EC810（ASCII
##      重映射）、0x4EC7EF（24px 覆盖度→alpha LUT）、0x4EB72F（Y 曲线字节表）。
##   3. 动画状态机：真实跑 BattleDamageText，核对 18 帧 / 60ms / 曲线 / 抖动范围 /
##      合并去重 / 颜色 / 步进 / 绘制层数。

const DAMAGE_TEXT := preload("res://features/battle/BattleDamageText.gd")

const SECTIONS := 8
const GLYPHS_PER_SECTION := 14915
const GLYPH_BYTES := 1152
const FTYPE := 4
## 0x4EC7EF（24px）：4×4 方块覆盖度 0..16 → alpha 0..32
const LUT24 := [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 32]

var checks := 0
var errors: Array[String] = []
var _root_dir := ""


func _initialize() -> void:
	_root_dir = ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	_check_constants()
	_check_atlas()
	_check_binary_tables()
	_check_animation()
	print("BATTLE_DAMAGE_TEXT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for item in errors:
		push_error(item)
	quit(0 if errors.is_empty() else 1)


# ── 断言工具 ────────────────────────────────────────────

func _ok(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		errors.append(message)


func _eq(actual, expected, message: String) -> void:
	_ok(actual == expected, "%s：实际 %s，期望 %s" % [message, actual, expected])


# ── 1. 常量（对照 sub_433F04 / sub_433D44 / 0x441CF1）────

func _check_constants() -> void:
	_eq(DAMAGE_TEXT.FRAME_COUNT, 18, "帧数（0x433ECF..0x433ED6 从 −1 到 −18）")
	_eq(DAMAGE_TEXT.FRAME_MS, 60.0, "帧节拍（0x433A38 的 0x3C ms）")
	_eq(DAMAGE_TEXT.GLYPH_SIZE, 24, "字号（0x433E2B PUSH 0x18）")
	_eq(DAMAGE_TEXT.CENTER_X, 12, "X 居中偏移（0x433DD4 ADD AX,-0xc）")
	_eq(DAMAGE_TEXT.BASE_Y, 30, "Y 基线上移（0x433D9D ADD AX,0x1e）")
	_eq(DAMAGE_TEXT.X_JITTER, 33, "X 抖动模（0x433FFB PUSH 0x21）")
	_eq(DAMAGE_TEXT.X_JITTER_BIAS, -16, "X 抖动偏置（0x43400A ADD AL,0xf0）")
	_eq(DAMAGE_TEXT.Y_JITTER, 25, "Y 抖动模（0x434058 PUSH 0x19）")
	_eq(DAMAGE_TEXT.Y_JITTER_BIAS, -12, "Y 抖动偏置（0x434067 ADD AL,0xf4）")
	_eq(DAMAGE_TEXT.WIDE_SHIFT, -20, "百/千位左移（0x43402E ADD …,0xec）")
	_eq(DAMAGE_TEXT.PALETTE_DAMAGE_EVEN, 18, "伤害偶数段调色板（0x441D14 PUSH 0x12）")
	_eq(DAMAGE_TEXT.PALETTE_DAMAGE_ODD, 23, "伤害奇数段调色板（0x441CF7 PUSH 0x17）")
	_eq(DAMAGE_TEXT.PALETTE_MISS, 31, "MISS 调色板（0x433E99 PUSH 0x1f）")
	# dword_A2C528（0x451FA0 静态初始化）：18 红 / 23 品红 / 31 白 / 0 黑
	_ok(GameTextParser.fcolor(19).is_equal_approx(Color(1, 0, 0)), "调色板 18 应为纯红 (255,0,0)")
	_ok(GameTextParser.fcolor(24).is_equal_approx(Color(1, 0, 1)), "调色板 23 应为品红 (255,0,255)")
	_ok(GameTextParser.fcolor(32).is_equal_approx(Color(1, 1, 1)), "调色板 31 应为纯白 (255,255,255)")
	_ok(GameTextParser.fcolor(1).is_equal_approx(Color(0, 0, 0)), "调色板 0 应为纯黑 (0,0,0)")
	var total := 0
	for value in DAMAGE_TEXT.Y_CURVE:
		total += absi(value)
	_eq(DAMAGE_TEXT.Y_CURVE.size(), 18, "Y 曲线项数")
	print("[常量] 帧数=%d 节拍=%.0fms 字号=%d 曲线=%s" % [
		DAMAGE_TEXT.FRAME_COUNT, DAMAGE_TEXT.FRAME_MS, DAMAGE_TEXT.GLYPH_SIZE,
		str(DAMAGE_TEXT.Y_CURVE)])
	print("[常量] 曲线绝对值和=%d（实测 269，可据此识别曲线被改动）" % total)


# ── 2. 图集（对照原版 FONT9696 独立解码）─────────────────

func _check_atlas() -> void:
	var metrics: Dictionary = DAMAGE_TEXT.metrics()
	_ok(not metrics.is_empty(), "读取 art/font/battle_num24.json 失败")
	if metrics.is_empty():
		return
	_eq(int(metrics["size"]), 24, "图集字号")
	_eq(int(metrics["render_scale"]), 1, "图集缩放（原版 24px 直接落地）")
	_eq(int(metrics["ftype"]), FTYPE, "图集 FTYPE 区段")
	# 图集 JSON 里也抄了一份动画常量；不一致说明 bake 与运行时常量已漂移
	_eq(int(metrics.get("frame_count", -1)), DAMAGE_TEXT.FRAME_COUNT, "JSON frame_count")
	_eq(float(metrics.get("frame_ms", -1.0)), DAMAGE_TEXT.FRAME_MS, "JSON frame_ms")
	var json_curve := []
	for value in metrics.get("y_curve", []):
		json_curve.append(int(value))
	_eq(json_curve, DAMAGE_TEXT.Y_CURVE, "JSON y_curve")
	var glyphs: Dictionary = metrics.get("glyphs", {})
	var shadows: Dictionary = metrics.get("shadows", {})
	_eq(glyphs.size(), 13, "字形数（0-9 + m/i/s）")
	_eq(shadows.size(), 13, "投影格数")

	var image := Image.load_from_file(ProjectSettings.globalize_path(DAMAGE_TEXT.ATLAS_BASE + ".png"))
	_ok(image != null, "读取 battle_num24.png 失败")
	if image == null:
		return
	image.convert(Image.FORMAT_RGBA8)

	var exe := _read_exe_tables()
	if exe.is_empty():
		errors.append("无法读取原版 game_restored.exe，跳过二进制对照")
		return
	var font := _open_font()
	if font == null:
		return

	for ch in ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]:
		var entry: Array = glyphs.get(ch, [])
		if entry.size() != 5:
			errors.append("缺少字形 '%s'" % ch)
			checks += 1
			continue
		_eq(int(entry[2]), 24, "数字 '%s' 宽" % ch)
		_eq(int(entry[3]), 24, "数字 '%s' 高" % ch)
		_eq(int(entry[4]), 24, "数字 '%s' 步进" % ch)
		# 原版独立复算：ASCII → word_4EC810 → 第 4 区段 → 4×4 盒 + LUT
		var code := int(exe["remap"][ch.unicode_at(0)])
		_eq(code, 0xA2AF + int(ch), "ASCII '%s' 的重映射码（word_4EC810）" % ch)
		var alpha := _glyph_alpha(font, code, FTYPE)
		_compare_glyph(image, entry, alpha, "数字 '%s'" % ch, false)
		_compare_shadow(image, shadows.get(ch, []), alpha, "数字 '%s'" % ch, false)

	for ch in ["m", "i", "s"]:
		var entry: Array = glyphs.get(ch, [])
		if entry.size() != 5:
			errors.append("缺少字形 '%s'" % ch)
			checks += 1
			continue
		_eq(int(entry[2]), 12, "miss 字符 '%s' 宽（半宽 = 24 >> 1）" % ch)
		_eq(int(entry[3]), 24, "miss 字符 '%s' 高" % ch)
		_eq(int(entry[4]), 12, "miss 字符 '%s' 步进" % ch)
		var expected := {"m": 0xA2F5, "i": 0xA2F1, "s": 0xA2FB}
		var code := int(exe["remap"][ch.unicode_at(0)])
		_eq(code, int(expected[ch]), "'%s' 的重映射码（word_4EC810）" % ch)
		var alpha := _glyph_alpha(font, code, FTYPE)
		_compare_glyph(image, entry, alpha, "miss '%s'" % ch, true)
		_compare_shadow(image, shadows.get(ch, []), alpha, "miss '%s'" % ch, true)

	# 像素抽样（输出到报告）
	var zero: Array = glyphs.get("0", [])
	if zero.size() == 5:
		for row in [2, 8, 12, 21]:
			var line: Array[String] = []
			for x in 24:
				line.append(str(image.get_pixel(int(zero[0]) + x, int(zero[1]) + row).a8))
			print("[图集] '0' 第%2d行 alpha = %s" % [row, ", ".join(line)])
	font.close()
	checks += 1


func _compare_glyph(image: Image, entry: Array, alpha: Array, label: String, half: bool) -> void:
	var expected := alpha
	if half:
		expected = _half_width(alpha)
	var w := int(entry[2])
	var h := int(entry[3])
	_eq(w, expected[0].size(), "%s alpha 宽" % label)
	_eq(h, expected.size(), "%s alpha 高" % label)
	var mismatches := 0
	for y in mini(h, expected.size()):
		for x in mini(w, expected[0].size()):
			var want := _alpha8(int(expected[y][x]))
			var got := image.get_pixel(int(entry[0]) + x, int(entry[1]) + y).a8
			if got != want:
				mismatches += 1
	_ok(mismatches == 0, "%s 位图与原版解码不一致：%d 个像素" % [label, mismatches])
	var ink := 0
	for y in expected.size():
		for x in expected[0].size():
			if int(expected[y][x]) >= 16:
				ink += 1
	print("[图集] %s %dx%d 步进 %d 墨点(alpha>=16) %d 像素一致" % [
		label, w, h, int(entry[4]), ink])


func _compare_shadow(image: Image, box: Array, alpha: Array, label: String, half: bool) -> void:
	if box.size() != 4:
		errors.append("%s 缺少投影格" % label)
		checks += 1
		return
	var expected := alpha
	if half:
		expected = _half_width(alpha)
	var dilated := _dilate(expected)
	_eq(int(box[2]), dilated[0].size(), "%s 投影宽（字宽 + 2）" % label)
	_eq(int(box[3]), dilated.size(), "%s 投影高（字高 + 2）" % label)
	var mismatches := 0
	for y in dilated.size():
		for x in dilated[0].size():
			if image.get_pixel(int(box[0]) + x, int(box[1]) + y).a8 != _alpha8(int(dilated[y][x])):
				mismatches += 1
	_ok(mismatches == 0, "%s 投影与原版膨胀不一致：%d 个像素" % [label, mismatches])


## alpha(0..32) → 8bit；≥31 视作纯色（0x44DBAC CMP 0x1f）。
func _alpha8(value: int) -> int:
	if value >= 31:
		return 255
	return (value * 255 + 16) / 32


## sub_44DA64:0044DB7B `(src[x] + src[x+1]) >> 1`。
func _half_width(alpha: Array) -> Array:
	var out := []
	for row in alpha:
		var line := []
		var x := 0
		while x + 1 < row.size():
			line.append((int(row[x]) + int(row[x + 1])) >> 1)
			x += 2
		out.append(line)
	return out


## sub_44CDB0：右 2 / 下 2 最大值膨胀。
## 原版的右膨胀循环 `local_28 = &DAT_009E14E3` 后 `local_24--` 是**从右往左**扫，
## 每次读到的 `local_24[-1]` 还没被本次改写，所以每个 pass 只扩 1 像素
## （正向原地扫会变成累进最大值，是错的）。两遍 pass = 窗口 3×3。
func _dilate(alpha: Array) -> Array:
	var h := alpha.size()
	var w: int = alpha[0].size()
	var buf := []
	for y in h + 2:
		var line := []
		for x in w + 2:
			var best := 0
			for dy in 3:
				for dx in 3:
					var sy := y - dy
					var sx := x - dx
					if sy >= 0 and sy < h and sx >= 0 and sx < w:
						best = maxi(best, int(alpha[sy][sx]))
			line.append(best)
		buf.append(line)
	return buf


# ── 3. 原版二进制静态表 ─────────────────────────────────

func _check_binary_tables() -> void:
	var exe := _read_exe_tables()
	if exe.is_empty():
		return
	_eq(exe["y_curve"], DAMAGE_TEXT.Y_CURVE, "Y 曲线 == exe 0x4EB72F[1..18]")
	_eq(exe["lut24"], LUT24, "24px 覆盖度 LUT == exe 0x4EC7EF")
	for i in 10:
		_eq(int(exe["remap"][0x30 + i]), 0xA2AF + i, "exe 0x4EC810['%d']" % i)
	_eq(int(exe["remap"][0x6D]), 0xA2F5, "exe 0x4EC810['m']")
	_eq(int(exe["remap"][0x69]), 0xA2F1, "exe 0x4EC810['i']")
	_eq(int(exe["remap"][0x73]), 0xA2FB, "exe 0x4EC810['s']")
	print("[二进制] 0x4EB72F[0]（永不取到的第 0 项）= %d" % int(exe["y_curve0"]))
	var codes: Array[String] = []
	for i in 10:
		codes.append("0x%04X" % int(exe["remap"][0x30 + i]))
	print("[二进制] 0x4EC810['0'..'9'] = %s" % ", ".join(codes))


func _read_exe_tables() -> Dictionary:
	var path := _root_dir.path_join(
		"tools/research/workspaces/original_tks/artifacts/game_restored.exe")
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var blob := file.get_buffer(file.get_length())
	file.close()
	var out := {}
	var lut_off := _va_to_offset(blob, 0x4EC7EF)
	if lut_off < 0:
		return {}
	var lut := []
	for i in 17:
		lut.append(blob[lut_off + i])
	out["lut24"] = lut
	var remap_off := _va_to_offset(blob, 0x4EC810)
	if remap_off < 0:
		return {}
	var remap := []
	for i in 128:
		remap.append(blob.decode_u16(remap_off + i * 2))
	out["remap"] = remap
	var curve_off := _va_to_offset(blob, 0x4EB72F)
	if curve_off < 0:
		return {}
	var curve := []
	for i in 18:
		curve.append(_signed8(blob[curve_off + 1 + i]))
	out["y_curve"] = curve
	out["y_curve0"] = _signed8(blob[curve_off])
	return out


func _signed8(value: int) -> int:
	return value - 256 if value >= 128 else value


## VA → 文件偏移（按 PE 节表）。
func _va_to_offset(blob: PackedByteArray, va: int) -> int:
	if blob.size() < 0x40:
		return -1
	var pe := blob.decode_u32(0x3C)
	var sections := blob.decode_u16(pe + 6)
	var opt := blob.decode_u16(pe + 20)
	var image_base := blob.decode_u32(pe + 24 + 28)
	var base := pe + 24 + opt
	for i in sections:
		var off := base + i * 40
		var va_size := blob.decode_u32(off + 8)
		var va_addr := blob.decode_u32(off + 12)
		var raw_size := blob.decode_u32(off + 16)
		var raw_ptr := blob.decode_u32(off + 20)
		var span := maxi(va_size, raw_size)
		if image_base + va_addr <= va and va < image_base + va_addr + span:
			return raw_ptr + (va - (image_base + va_addr))
	return -1


# ── FONT9696：sub_44B384 + sub_44B208 + sub_44B5A8 ─────

func _open_font() -> FileAccess:
	var path := _root_dir.path_join("source/真三国群侠传/FONT9696")
	if not FileAccess.file_exists(path):
		errors.append("找不到原版 FONT9696：%s" % path)
		checks += 1
		return null
	return FileAccess.open(path, FileAccess.READ)


func _glyph_alpha(font: FileAccess, code: int, ftype: int) -> Array:
	var index := _glyph_index(code, ftype)
	font.seek(index * 4)
	var start := font.get_32()
	var end := font.get_32()
	if end <= start:
		errors.append("字形 0x%04X 偏移异常" % code)
		checks += 1
		return []
	font.seek(start)
	var rle := font.get_buffer(end - start)
	return _alpha_from_rle(rle)


## sub_44B384；code < 0x80 时先查 word_4EC810（由调用方预先换算）。
func _glyph_index(code: int, ftype: int) -> int:
	var low := code & 0xFF
	var li := 0
	if low >= 0x40 and low <= 0x7E:
		li = low - 64
	elif low >= 0xA1 and low <= 0xFE:
		li = low - 98
	else:
		errors.append("非法 BIG5 低字节 0x%02X" % low)
		checks += 1
		return 0
	var high := (code >> 8) & 0xFF
	if code >= 0xA100 and code <= 0xFE00:
		li += 157 * (high - 0xA1)
	return li + GLYPHS_PER_SECTION * ftype


## sub_44B208 RLE → 96×96 1bpp（bit=1 背景）→ sub_44B5A8 4×4 盒 + LUT。
func _alpha_from_rle(rle: PackedByteArray) -> Array:
	var bitmap := PackedByteArray()
	bitmap.resize(GLYPH_BYTES)
	bitmap.fill(0xFF)
	var byte_pos := 0
	var bit_pos := 7
	var i := 0
	while i + 2 < rle.size():
		var b0 := rle[i]
		var b1 := rle[i + 1]
		var b2 := rle[i + 2]
		i += 3
		var runs := [
			b0 & 0x3F,
			(b0 >> 6) | ((b1 & 0x0F) << 2),
			(b1 >> 4) | ((b2 & 0x03) << 4),
			b2 >> 2,
		]
		for ri in 4:
			var length := int(runs[ri])
			var is_background := ri == 0 or ri == 2
			for _n in length:
				if byte_pos >= GLYPH_BYTES:
					break
				if is_background:
					bitmap[byte_pos] = bitmap[byte_pos] | (1 << bit_pos)
				else:
					bitmap[byte_pos] = bitmap[byte_pos] & ~(1 << bit_pos)
				bit_pos -= 1
				if bit_pos < 0:
					bit_pos = 7
					byte_pos += 1
	var rows := []
	for by in 24:
		var row := []
		for bx in 24:
			var coverage := 0
			for yy in range(by * 4, by * 4 + 4):
				var base := yy * 12
				for xx in range(bx * 4, bx * 4 + 4):
					# bit=0 为笔画（decoder 已按背景置位）
					if ((bitmap[base + (xx >> 3)] >> (7 - (xx & 7))) & 1) == 0:
						coverage += 1
			row.append(LUT24[coverage])
		rows.append(row)
	return rows


# ── 4. 动画状态机 / 绘制清单 ────────────────────────────

func _check_animation() -> void:
	var host := Node2D.new()
	root.add_child(host)
	var unit := Node2D.new()
	unit.position = Vector2(300, 360)
	host.add_child(unit)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = Vector2(-20, -126)
	unit.add_child(sprite)

	var layer = DAMAGE_TEXT.ensure(host)
	_ok(layer != null, "创建飘字层失败")
	if layer == null:
		return
	_ok(DAMAGE_TEXT.ensure(host) == layer, "重复 ensure 必须复用同一个层")
	var layer_count := 0
	for child in host.get_children():
		if child.get_script() == DAMAGE_TEXT:
			layer_count += 1
	_eq(layer_count, 1, "层数")

	# ── 单条伤害：18 帧、每帧曲线、X/Y 公式 ──
	layer.push(unit, sprite, 123, -1)
	_eq(layer.active_count(), 1, "入队一条")
	_eq(int(layer.records()[0]["frame"]), 1, "入队即第 1 帧（原版 433D44 同帧绘制）")
	var record: Dictionary = layer.records()[0]
	var anchor: Vector2 = unit.global_position
	var top := anchor.y - sprite.global_position.y
	_eq(top, 126.0, "精灵顶点到锚点距离（sub_454418 语义）")
	_eq(int(record["wide"]), -20, "|123| ≥ 100 → X 再左移 20")
	var seen_frames := []
	var quads_per_char := 0
	for frame in 18:
		_eq(int(layer.records()[0]["frame"]), frame + 1, "第 %d 帧计数" % (frame + 1))
		var quads: Array = layer.draw_list()
		quads_per_char = quads.size()
		var glyph_quad: Dictionary = quads[1]
		var want_x := round(anchor.x - DAMAGE_TEXT.CENTER_X + int(record["x_off"]) + int(record["index"]) + int(record["wide"]))
		var want_y := round(anchor.y - top - DAMAGE_TEXT.BASE_Y
			+ DAMAGE_TEXT.Y_CURVE[frame] + int(record["y_off"]))
		_ok(is_equal_approx(glyph_quad["dst"].position.x, want_x),
			"第 %d 帧 X = 锚点 −12 + 抖动 + 序号 + 百位偏移" % (frame + 1))
		_ok(is_equal_approx(glyph_quad["dst"].position.y, want_y),
			"第 %d 帧 Y = 锚点 −顶距 −30 + 曲线 + 抖动" % (frame + 1))
		seen_frames.append(int(round(glyph_quad["dst"].position.y - (anchor.y - top - DAMAGE_TEXT.BASE_Y) - int(record["y_off"]))))
		layer._process(0.06)
	_eq(seen_frames, DAMAGE_TEXT.Y_CURVE, "18 帧 Y 曲线逐帧吻合")
	_eq(layer.active_count(), 0, "18×60ms 后回收")
	_eq(quads_per_char, 3 * 2, "3 位数字 = 每位 2 层（投影 + 字身）")

	# ── 步进：数字 24 / miss 12 ──
	layer.push(unit, sprite, 7, -1)
	var digit_quads: Array = layer.draw_list()
	_eq(digit_quads.size(), 2, "1 位数字 2 层")
	_eq(digit_quads[1]["src"].size.x, 24.0, "数字字形宽 24")
	layer._process(0.06 * 19)
	layer.push(unit, sprite, -1, -1)
	var miss_quads: Array = layer.draw_list()
	_eq(layer.records()[0]["text"], "miss", "MISS 文本为小写 miss（exe 0x4EBA20）")
	_eq(miss_quads.size(), 4 * 2, "miss 4 字符 = 8 层")
	_eq(miss_quads[1]["src"].size.x, 12.0, "miss 字形宽 12（半宽）")
	var step: float = float(miss_quads[2]["dst"].position.x) - float(miss_quads[0]["dst"].position.x)
	_eq(int(step), 12, "miss 步进 12")
	_ok(miss_quads[0]["shadow"] and is_equal_approx(miss_quads[0]["dst"].position.x, miss_quads[1]["dst"].position.x - 1),
		"投影画在 (x−1, y−1)")
	_ok(miss_quads[0]["color"].is_equal_approx(Color(0, 0, 0)), "投影色 = 调色板 0 黑")
	_ok(miss_quads[1]["color"].is_equal_approx(Color(1, 1, 1)), "MISS 字色 = 调色板 31 白")
	layer._process(0.06 * 19)

	# ── 颜色：分段序号奇偶 18/23 ──
	layer.push(unit, sprite, 60, -1)
	layer.push(unit, sprite, 60, -1)
	_eq(layer.active_count(), 2, "不同颜色的两段不合并")
	_eq(layer.records()[0]["color"], GameTextParser.fcolor(19), "第 1 段 = 调色板 18 红")
	_eq(layer.records()[1]["color"], GameTextParser.fcolor(24), "第 2 段 = 调色板 23 品红")
	layer._process(0.06 * 19)

	# ── 合并 / 去重（0x433F18..0x433F6B）──
	layer.push(unit, sprite, 14, -1)          # 序号 0 → 18
	layer.push(unit, sprite, 13, -1)          # 序号 1 → 23
	layer.push(unit, sprite, 13, -1)          # 序号 2 → 18，并入序号 0
	_eq(layer.active_count(), 2, "3 段 14/13/13 → 同色合并成 2 条")
	_eq(int(layer.records()[0]["damage"]), 27, "合并后第一条 = 14+13")
	_eq(String(layer.records()[0]["text"]), "27", "合并后重新 sprintf（原版每帧 %d）")
	_eq(int(layer.records()[1]["damage"]), 13, "第二条仍为 13")
	layer._process(0.06 * 19)
	layer.push(unit, sprite, -1, -1)
	layer.push(unit, sprite, -1, -1)
	_eq(layer.active_count(), 1, "同对象同色的 MISS 去重（只显示一次）")
	layer._process(0.06 * 19)
	_eq(layer.active_count(), 0, "队列清空")
	_eq(layer.records().size(), 0, "记录释放")
	layer.push(unit, sprite, 5, -1)
	_eq(int(layer.records()[0]["index"]), 0, "新一轮从序号 0 开始（sub_4400DC 清零）")
	layer._process(0.06 * 19)

	# ── 新动作开始时清空未飘完的数字（sub_4400DC 0x4400F6 清零 0x9E028A）──
	# FRAME_COUNT=18 是**上限**，不是固定可见帧数：录像三例实测
	#   狮子吼   t=533.28~533.83  只看到 6 帧（Y=曲线第 1~6 项）
	#   快速射击 t=482.18~483.13  看到 13 帧（第 1~13 项）
	#   火　箭   t=395.4~396.27   走满 18 帧（抓到时已是第 5 项，第 5~18 项全中）
	# 提前消失的点都是整屏变化（下一动作开始），对应 4400DC 的队列计数清零。
	layer.push(unit, sprite, 9, -1)
	layer._process(0.06 * 2)
	layer.push(unit, sprite, 8, -1)
	_eq(layer.active_count(), 2, "清空前两条数字在飘")
	layer.clear_all()
	_eq(layer.active_count(), 0, "clear_all 立即回收（原版队列计数清零）")
	_eq(layer.draw_list().size(), 0, "清空后不再产出绘制四边形")
	layer.push(unit, sprite, 5, -1)
	_eq(int(layer.records()[0]["index"]), 0, "clear_all 后序号从 0 重来")
	layer._process(0.06 * 19)

	# ── 抖动范围：rand(33)−16 / rand(25)−12 ──
	var units := []
	var min_x := 99
	var max_x := -99
	var min_y := 99
	var max_y := -99
	for i in 64:
		var extra := Node2D.new()
		extra.position = Vector2(100 + i, 300)
		host.add_child(extra)
		var extra_sprite := Sprite2D.new()
		extra_sprite.centered = false
		extra_sprite.position = Vector2(0, -100)
		extra.add_child(extra_sprite)
		units.append([extra, extra_sprite])
		layer.push(extra, extra_sprite, 1, -1)
	for item in layer.records():
		min_x = mini(min_x, int(item["x_off"]))
		max_x = maxi(max_x, int(item["x_off"]))
		min_y = mini(min_y, int(item["y_off"]))
		max_y = maxi(max_y, int(item["y_off"]))
		_ok(int(item["x_off"]) >= -16 and int(item["x_off"]) <= 16, "X 抖动越界：%d" % int(item["x_off"]))
		_ok(int(item["y_off"]) >= -12 and int(item["y_off"]) <= 12, "Y 抖动越界：%d" % int(item["y_off"]))
	print("[动画] 64 次抖动采样 X∈[%d,%d]（原版 rand(33)−16 = [−16,16]）" % [min_x, max_x])
	print("[动画] 64 次抖动采样 Y∈[%d,%d]（原版 rand(25)−12 = [−12,12]）" % [min_y, max_y])
	layer._process(0.06 * 19)

	# ── 百/千位偏移 ──
	_eq(DAMAGE_TEXT._wide_shift(99), 0, "99 无左移")
	_eq(DAMAGE_TEXT._wide_shift(100), -20, "100 左移 20")
	_eq(DAMAGE_TEXT._wide_shift(999), -20, "999 左移 20")
	_eq(DAMAGE_TEXT._wide_shift(1000), -40, "1000 左移 40")
	_eq(DAMAGE_TEXT._wide_shift(-1000), -40, "负向同样左移 40")

	host.queue_free()
	print("[动画] 18 帧 Y 曲线实测 = %s" % str(seen_frames))
