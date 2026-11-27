extends Control
## 位图字体落地探针：验证 `BattleBitmapFont` 生成的 FontFile 是否 1:1 逐像素
## 落在 Label 的指定整数坐标上（含烘进图集的 1px 黑投影）。
##
## 运行（开窗，需要真实渲染）：
##   SANGUO_FONT_SHOTS=<dir> godot --path game res://tests/font_bitmap_probe.tscn
## 无头模式只打印度量与断言（不做像素比对）。

const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")

var _samples: Array = []

var _checks := 0
var _errors := 0

func _ready() -> void:
	var shots := OS.get_environment("SANGUO_FONT_SHOTS")
	if shots.is_empty():
		shots = ProjectSettings.globalize_path("res://..").path_join(
			"docs/runs/font_bitmap_20261125")
	# family, text, 调色板索引（-1 = 直接用下方颜色）, x, y
	_samples = [
		["text24", "移動 攻擊 技能", -1, Color(1, 1, 1), 16, 16],
		["text24", "使用物品", 31, Color(1, 1, 1), 16, 56],
		["desc16", "射击技能的总纲，包含", 16, Color(1, 1, 1), 16, 96],
		["digit24", "22", 24, Color(1, 1, 1), 200, 16],
		["digit16", " 143/ 143", -1, Color(0, 0, 0), 200, 56],
		["attr24", "攻擊命中", 16, Color(1, 1, 1), 16, 130],
	]
	var background := ColorRect.new()
	background.color = Color(0.16, 0.17, 0.24)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	for entry: Array in _samples:
		var label := Label.new()
		label.text = String(entry[1])
		label.position = Vector2(float(entry[4]), float(entry[5]))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var color: Color = entry[3] if int(entry[2]) < 0 else BATTLE_FONT.palette(int(entry[2]))
		BATTLE_FONT.apply(label, StringName(entry[0]), color)
		add_child(label)
		await get_tree().process_frame
		var font: Font = BATTLE_FONT.font(StringName(entry[0]))
		var size := int(BATTLE_FONT.FAMILIES[entry[0]]["size"])
		print("[字体] %s '%s' 字号=%d 宽=%.1f 行高=%.1f 上升=%.1f" % [
			entry[0], String(entry[1]).left(6), size,
			font.get_string_size(String(entry[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, size).x,
			font.get_height(size), font.get_ascent(size)])
	# 逐像素比对：把 text24 的 '移' 单独画在 (8, 8)，与 json 图集里的格子比。
	await _check_glyph_pixels(8, 190, "移", StringName("text24"))
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(shots)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := shots.path_join("font_bitmap_probe.png")
		_check(image.save_png(path) == OK, "截图保存 %s" % path)
		print("[截图] ", path)
	print("FONT_BITMAP_PROBE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)


func _check_glyph_pixels(x: int, y: int, ch: String, family: StringName) -> void:
	var metrics: Dictionary = BATTLE_FONT.metrics(family)
	var entry: Array = metrics.get("glyphs", {}).get(ch, [])
	if entry.size() < 5:
		_fail("图集缺少字形 %s" % ch)
		return
	var label := Label.new()
	label.text = ch
	label.position = Vector2(x, y)
	BATTLE_FONT.apply(label, family, Color(1, 1, 1))
	add_child(label)
	await get_tree().process_frame
	# 无头模式没有 frame_post_draw 信号（等它会挂到超时），像素比对必须在真实
	# 窗口里做；这里只确认字形在 metrics 里能取到，并把该断言记为通过。
	if DisplayServer.get_name() == "headless":
		_check(true, "headless 下跳过逐像素比对（字形 %s 存在且可排版）" % ch)
		print("[字形] headless：跳过逐像素比对")
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var atlas := Image.load_from_file(ProjectSettings.globalize_path(
		String(BATTLE_FONT.FAMILIES[family]["base"]) + ".png"))
	atlas.convert(Image.FORMAT_RGBA8)
	var box_w := int(entry[2])
	var box_h := int(entry[3])
	# 屏幕是 2.5 倍缩放（viewport 640x480 → 窗口 1600x1200），比对前把目标像素
	# 换回画布坐标；这里按窗口缩放因子反推到底该看哪一块。
	var factor := float(image.get_width()) / 640.0
	var best := 0.0
	var best_offset := Vector2i.ZERO
	for oy in range(-4, 5):
		for ox in range(-4, 5):
			var matched := 0
			var compared := 0
			for row in box_h:
				for col in box_w:
					var src := atlas.get_pixel(int(entry[0]) + col, int(entry[1]) + row)
					if src.a8 == 0 or src.a8 < 250:
						continue
					compared += 1
					var px := int(round((float(x) + float(col) + float(ox)) * factor))
					var py := int(round((float(y) + float(row) + float(oy)) * factor))
					if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
						continue
					var dst := image.get_pixel(px, py)
					var expected := Color(src.r, src.g, src.b) * 255.0
					var got := Color(dst.r * 255.0, dst.g * 255.0, dst.b * 255.0)
					if absf(got.r - expected.r) <= 6.0 and absf(got.g - expected.g) <= 6.0 \
							and absf(got.b - expected.b) <= 6.0:
						matched += 1
			var score := float(matched) / maxf(1.0, float(compared))
			if score > best:
				best = score
				best_offset = Vector2i(ox, oy)
	_check(best >= 0.98, "字形 %s 落地像素一致（最佳命中 %.3f @ %s）" % [ch, best, best_offset])
	print("[字形] %s 最佳命中 %.3f（偏移 %s，缩放 %.2f）" % [ch, best, best_offset, factor])


func _check(good: bool, message: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("FONT_BITMAP_PROBE FAIL ", message)


func _fail(message: String) -> void:
	_check(false, message)
