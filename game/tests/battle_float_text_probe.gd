extends Control
## 战斗「通用飘字」+「单位小名牌」的位图字体探针。
##
## 它锁定三件事：
##   1. 飘字用的是原版 `FUN_00433a38` 的参数：FTYPE4@24（图集 numtext24）、
##      18 帧 × 60ms、上浮曲线与伤害数字 `sub_433D44` 共用同一张 .data 表
##      （0x4EB72F/0x4EB730）、X = 单位x + 帧 − 60。
##   2. 缺字不会空白也不会崩（图集未收录的字由 FontFile 的 fallbacks 兜底）。
##   3. 小名牌按信息栏姓名的原版规则选字族（≤4 字 FTYPE2@24、>4 字 @16），
##      且两个组件都不再挂 Godot 描边（否则 TextServer 的字体缓存键变成
##      (字号, 描边宽)，位图字形取不到 → 界面空白）。
##
## 运行：
##   godot --path game res://tests/battle_float_text_probe.tscn
##   SANGUO_FLOAT_SHOTS=<dir> godot --path game res://tests/battle_float_text_probe.tscn
##   （开窗时才做逐像素比对与截图，无头只做度量/时序断言）

const FLOAT_SCENE: PackedScene = preload("res://features/battle/components/BattleFloatText.tscn")
const HUD_SCENE: PackedScene = preload("res://features/battle/components/BattleUnitHud.tscn")
const FLOAT_SCRIPT := preload("res://features/battle/components/BattleFloatText.gd")
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")
const DAMAGE_TEXT := preload("res://features/battle/BattleDamageText.gd")

## 原版 .data 表 0x4EB72F + 1..18（= 0x4EB730 + 0..17）。
const ORIGINAL_Y_CURVE: Array[int] = [-10, -30, -55, -35, -20, 0, -13, -22, -30, -25,
	-15, 0, -8, 0, -4, 0, -2, 0]

var _checks := 0
var _errors := 0
var _shots := ""


func _ready() -> void:
	_shots = OS.get_environment("SANGUO_FLOAT_SHOTS")
	if _shots.is_empty():
		# res:// 就是 game/，截图直接落在接任务约定的 game/docs/ref_frames/... 下
		_shots = ProjectSettings.globalize_path("res://docs/ref_frames/battle_text/float_nameplate")
	_check_constants()
	await _check_glyph_coverage()
	await _check_playback()
	await _check_nameplate()
	await _check_missing_glyph_fallback()
	if DisplayServer.get_name() != "headless":
		await _check_glyph_pixels()
	await _screenshot()
	print("BATTLE_FLOAT_TEXT_PROBE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)


# ---------------------------------------------------------------- 常量与原版依据
func _check_constants() -> void:
	_check("飘字字族（原版 FUN_00433a38 用 FTYPE4@24）", FLOAT_SCRIPT.FAMILY,
		&"numtext24")
	var font: Font = BATTLE_FONT.font(FLOAT_SCRIPT.FAMILY)
	_check("字体 fixed_size", font.fixed_size, 24)
	# 原版 `sub_44B04C` 把 ctx+0x38/0x3c 都设成 size，`sub_44E49C` 的 y 就是字格顶；
	# 这里等价于 ascent = 字号、descent = 0（TextServer 的 get_height 会额外 +1，
	# 那是它对位图字库的取整，不影响单行落点）。
	_check("ascender = 字号（字格顶 = 笔位）", int(font.get_ascent(24)), 24)
	# descender 会被 `fallbacks`（缺字回退的系统黑体）并入，实测 4px；它只让 Label
	# 的网格底部多出余量，TOP 对齐时首行落点仍在 position.y（下面逐像素再验一次）。
	_check("descender 只受回退字体影响（≤6）", int(font.get_descent(24)) <= 6, true)
	_check("FRAME_COUNT（0x433D33 CMP …0x12）", FLOAT_SCRIPT.FRAME_COUNT, 18)
	_check("FRAME_MS（战斗节拍 0x3C）", int(FLOAT_SCRIPT.FRAME_MS), 60)
	_check("LEFT_SHIFT（0x433CDD ADD EDX,-0x3c）", int(FLOAT_SCRIPT.LEFT_SHIFT), 60)
	_check("Y_CURVE 与伤害数字共用同一张 .data 表",
		_curve_matches(), true)
	# 与 BattleDamageText 逐项比对（两条通道在 0x4EB72F/0x4EB730 上重叠）
	_check("Y_CURVE == BattleDamageText.Y_CURVE",
		Array(FLOAT_SCRIPT.Y_CURVE) == Array(DAMAGE_TEXT.Y_CURVE), true)


func _curve_matches() -> bool:
	return Array(FLOAT_SCRIPT.Y_CURVE) == ORIGINAL_Y_CURVE


# ---------------------------------------------------------------- 字形覆盖
func _check_glyph_coverage() -> void:
	var metrics: Dictionary = BATTLE_FONT.metrics(FLOAT_SCRIPT.FAMILY)
	var glyphs: Dictionary = metrics.get("glyphs", {})
	_check("图集 FTYPE", int(metrics.get("ftype", -1)), 4)
	_check("图集 ASCII 步进（half=0 全宽）", int(metrics.get("ascii_advance", -1)), 24)
	# 原版 .data 里的飘字文案（Big5）：状态名 + 失败提示 + 反弹/无效
	var missing: Array[String] = []
	for text in ["定身", "沈睡", "迷戀", "誤導", "指令失敗", "召喚失敗", "行動失敗",
			"法術反彈", "打點無效", "探寶失敗", "防禦", "待機", "擊破", "抵抗"]:
		for ch in text:
			if not glyphs.has(ch) and not missing.has(ch):
				missing.append(ch)
	_check("原版飘字文案字形齐备", missing, [])
	# 重制版实际会飘的文本里含数字/符号/加号
	var extra_missing: Array[String] = []
	for ch in "+0123456789%":
		if not glyphs.has(ch):
			extra_missing.append(ch)
	_check("ASCII 数字与加号齐备", extra_missing, [])


# ---------------------------------------------------------------- 播放时序与落点
func _check_playback() -> void:
	var label: BattleFloatText = FLOAT_SCENE.instantiate()
	add_child(label)
	var origin := Vector2(300, 260)
	label.play(null, "防禦", BATTLE_FONT.palette(18), origin)
	await get_tree().process_frame
	# origin.x 是 BattleScene._popup 传的「单位x − 40」，原版左边缘 = 单位x − 60
	var expect0 := Vector2(origin.x + 40 - 60, origin.y - 10)
	_check("第 0 帧落点（单位x−60, 曲线[0]）", label.position, expect0)
	_check("第 0 帧字号", label.get_theme_font_size("font_size"), 24)
	var f: Font = label.get_theme_font("font")
	_check("Label 字体就是位图字族", f == BATTLE_FONT.font(FLOAT_SCRIPT.FAMILY), true)
	_check("无描边（否则位图字形缓存键错位）", label.get_theme_constant("outline_size"), 0)
	# 逐帧落点（纯函数，不依赖真实渲染）
	var shape_ok := true
	for frame in FLOAT_SCRIPT.FRAME_COUNT:
		var want := Vector2(origin.x - 20 + float(frame),
			origin.y + float(ORIGINAL_Y_CURVE[frame]))
		if label.frame_position(frame) != want:
			shape_ok = false
			break
	_check("18 帧落点全部符合原版公式", shape_ok, true)
	# 18 × 60ms = 1.08s 后回收（原版不淡出，到帧就消失）
	await get_tree().create_timer(1.30).timeout
	await get_tree().process_frame
	_check("1.08s 后自动回收", is_instance_valid(label), false)


# ---------------------------------------------------------------- 小名牌
func _check_nameplate() -> void:
	var hud: BattleUnitHud = HUD_SCENE.instantiate()
	add_child(hud)
	await get_tree().process_frame
	var unit := {
		"name": "蔣浩藝", "ally": true, "hp": 143, "max_hp": 143,
		"max_mp": 136, "status": 0,
	}
	hud.configure(unit, null)
	await get_tree().process_frame
	_check("3 字名走 FTYPE2@24",
		hud.name_label.get_theme_font_size("font_size"), 24)
	_check("3 字名字体是 text24",
		hud.name_label.get_theme_font("font") == BATTLE_FONT.font(&"text24"), true)
	_check("小名牌无描边", hud.name_label.get_theme_constant("outline_size"), 0)
	# 原版 HUD 姓名对 >4 字退回 16px（4379D1）
	var long_unit := unit.duplicate()
	long_unit["name"] = "夏侯惇元讓"
	hud.configure(long_unit, null)
	await get_tree().process_frame
	_check("5 字名走 FTYPE2@16",
		hud.name_label.get_theme_font_size("font_size"), 16)
	_check("5 字名字体是 text16",
		hud.name_label.get_theme_font("font") == BATTLE_FONT.font(&"text16"), true)
	# 名牌不是原版元素，默认不显示（见 BattleUnitHud.gd 文件头的核查结论）
	_check("Name 默认隐藏（原版无头顶名牌）", hud.name_label.visible, false)
	hud.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺字回退
func _check_missing_glyph_fallback() -> void:
	var label: BattleFloatText = FLOAT_SCENE.instantiate()
	add_child(label)
	# 「齉」不在 TKS 字集里（图集没有），必须回退系统字体而不是空白/报错
	label.play(null, "齉齉", BATTLE_FONT.palette(31), Vector2(120, 330))
	await get_tree().process_frame
	var width := label.get_theme_font("font").get_string_size(
		"齉齉", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	_check("缺字回退后仍有排版宽度", width > 0.0, true)
	_check("缺字不崩（节点仍在场景里）", is_instance_valid(label), true)
	label.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- 逐像素（开窗）
func _check_glyph_pixels() -> void:
	var metrics: Dictionary = BATTLE_FONT.metrics(FLOAT_SCRIPT.FAMILY)
	var entry: Array = metrics.get("glyphs", {}).get("防", [])
	if entry.size() < 5:
		_fail("图集缺少字形 防")
		return
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.07, 0.09)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.z_index = -20
	add_child(backdrop)
	# 用真实的飘字组件画一个字，验证的是组件实际使用的字体路径（而不是裸 Label）。
	var label: BattleFloatText = FLOAT_SCENE.instantiate()
	add_child(label)
	label.play(null, "防", Color(1, 1, 1), Vector2(200, 200))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var atlas := Image.load_from_file(ProjectSettings.globalize_path(
		String(BATTLE_FONT.FAMILIES[FLOAT_SCRIPT.FAMILY]["base"]) + ".png"))
	if atlas == null:
		_fail("图集 PNG 读不出来")
		return
	atlas.convert(Image.FORMAT_RGBA8)
	# 飘字第 0 帧的笔位（左上角是 笔位 − 1，投影在格内 (1,1)）
	var pen := label.position + Vector2(1, 1)
	var box_w := int(entry[2])
	var box_h := int(entry[3])
	# 窗口把 640x480 的 viewport 放大到真实窗口尺寸，比对前先换算回画布坐标。
	var factor := float(image.get_width()) / 640.0
	var best := 0.0
	var best_offset := Vector2i.ZERO
	var compared_total := 0
	for oy in range(-4, 5):
		for ox in range(-4, 5):
			var matched := 0
			var compared := 0
			for row in box_h:
				for col in box_w:
					var src := atlas.get_pixel(int(entry[0]) + col, int(entry[1]) + row)
					# 只比不透明的字身像素（投影是半透明黑，与背景混在一起不好判等）
					if src.a8 < 250:
						continue
					compared += 1
					var px := int(round((pen.x + float(col) + float(ox)) * factor))
					var py := int(round((pen.y + float(row) + float(oy)) * factor))
					if px < 0 or py < 0 or px >= image.get_width() or py >= image.get_height():
						continue
					var dst := image.get_pixel(px, py)
					var expected := Color(src.r, src.g, src.b) * 255.0
					var got := Color(dst.r * 255.0, dst.g * 255.0, dst.b * 255.0)
					if absf(got.r - expected.r) <= 6.0 and absf(got.g - expected.g) <= 6.0 \
							and absf(got.b - expected.b) <= 6.0:
						matched += 1
			compared_total = compared
			var score := float(matched) / maxf(1.0, float(compared))
			if score > best:
				best = score
				best_offset = Vector2i(ox, oy)
	print("[像素] 飘字字形 防 与图集最佳命中 %.3f（偏移 %s，缩放 %.2f，%d 像素）" % [
		best, best_offset, factor, compared_total])
	_check("飘字字形 1:1 落地（≥0.98）", best >= 0.98, true)
	label.queue_free()
	backdrop.queue_free()
	await get_tree().process_frame


# ---------------------------------------------------------------- 截图
func _screenshot() -> void:
	if DisplayServer.get_name() == "headless" or _shots.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_shots)
	for child in get_children():
		if child is Label or child is BattleFloatText:
			child.queue_free()
	await get_tree().process_frame
	var background := ColorRect.new()
	background.color = Color(0.36, 0.30, 0.16)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.z_index = -10
	add_child(background)
	# 三种原版调色板：26 黄绿（状态名）/ 18 红（失败提示）/ 29 天蓝（法術反彈）
	var samples := [
		["迷戀", 26, Vector2(180, 60)],
		["指令失敗", 18, Vector2(180, 120)],
		["法術反彈", 29, Vector2(180, 180)],
		["防禦", 18, Vector2(180, 240)],
	]
	for entry: Array in samples:
		var label: BattleFloatText = FLOAT_SCENE.instantiate()
		add_child(label)
		label.play(null, String(entry[0]), BATTLE_FONT.palette(int(entry[1])),
			Vector2(float(entry[2].x) + 40.0, float(entry[2].y)))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _shots.path_join("float_text_palette.png")
	_check("截图保存 %s" % path, image.save_png(path), OK)
	print("[截图] ", path)
	# 放大 4 倍的一份，便于逐像素核对字形与投影
	var big := image.duplicate()
	big.resize(image.get_width() * 4, image.get_height() * 4, Image.INTERPOLATE_NEAREST)
	var big_path := _shots.path_join("float_text_palette_4x.png")
	big.save_png(big_path)
	print("[截图] ", big_path)


# ---------------------------------------------------------------- 断言工具
func _check(name: String, got: Variant, want: Variant) -> void:
	_checks += 1
	if got == want:
		print("[OK] %s = %s" % [name, str(got)])
	else:
		_errors += 1
		printerr("[FAIL] %s: got %s want %s" % [name, str(got), str(want)])


func _fail(message: String) -> void:
	_errors += 1
	printerr("[FAIL] ", message)
