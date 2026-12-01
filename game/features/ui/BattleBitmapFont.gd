class_name BattleBitmapFont
extends RefCounted
## 战斗界面用的原版位图字体（FONT9696 原生 1:1 像素 + 原版 1px 黑投影）。
##
## 为什么要新建一套而不是继续用 `BattleFont.tres`（系统黑体）：
##   原版战斗界面所有文字都走 `sub_44E49C`（文本）/`sub_44E8A8`、`sub_44E8E0`
##   （`"%d"` 数字），字体是 FONT9696 位图字库（96×96 掩码 → 24/16px 盒滤波），
##   不是矢量字。640×480 下系统黑体的抗锯齿笔画与原版位图字的观感差得很远。
##
## 图集由 `tools/bake_battle_font.py` 烘焙，一个图集 = 一个原版 FTYPE + 字号，
## 每个字形格子里已经把 `sub_44C6A4` 的膨胀投影合成进去（格 = 字宽+2、字高+2，
## 笔位在格内 (1,1)，见烘焙脚本顶部注释）。因为投影是烘进 alpha 的，Label 只需要
## 设置字体 + 颜色，就能得到与原版逐像素一致的「字身 + 四周 1px 黑边」。
##
## 缺字回退：FontFile 的 `fallbacks` 指向 `BattleFont.tres`（系统黑体）。
## 战斗常用字实测无缺失，但物品/技能名来自数据表，仍可能遇到未收录的字符；
## 此时由系统字体兜底，不会空白也不会崩。
##
## 字族与原版调用点（地址为 `game_restored.exe`）：
##   text24   FTYPE2@24  439411 指令菜单 / 43B31C、43B6EE 结算页 / 4379B5 HUD 姓名
##   text16   FTYPE2@16  4379D1 超过 4 字的姓名
##   desc16   FTYPE0@16  439549 指令说明 / 4399D0、439AB7 物品、技能说明
##   attr24   FTYPE1@24  437D27 状态名 / 437F68 六维标题
##   digit24  FTYPE4@24  437CB3 等级 "%02d" / 437EB1、438327 数值 / 439F5C 队列序号
##   digit16  FTYPE4@16  437BAF Hp、Mp "%4d/%4d" / 439FA6 16px 队列序号
##   numtext24 FTYPE4@24 433C8C 战斗通用飘字（FUN_00433a38，文案「迷戀」「指令失敗」等）
##
## 飘字为什么是 FTYPE4 而不是 FTYPE2：`FUN_00433a38`（0x00433A38）在 0x433C8C 处
## 压栈 `1,0,0,1,0x18,0x4` 调 `sub_44AF7C(ctx,4,0x18,1,0,0,1)` —— 第 2 个参数
## 是 FTYPE 区段 4、第 3 个是 24px，与伤害数字 `sub_433D44` 同一分支（half=0 全宽）。
## 伤害数字只需 ASCII，飘字要画「迷戀」「法術反彈」这类中文，故单独一套全字集图集。

## 字族表：图集基路径（res://art/font/<name>.png|json）+ 原版字号。
## ascii_advance 是原版 `sub_44E49C` 对 ASCII（半宽字形）的步进：由
## `sub_44B0CC` 的 `SAR EAX,CL`（ctx+0x41 = half 标志）与调用点的
## half/wrap 参数决定，为 size 或 size/2。
const FAMILIES := {
	&"text24": {"base": "res://art/font/battle_text24", "size": 24, "ascii_advance": 12},
	&"text16": {"base": "res://art/font/battle_text16", "size": 16, "ascii_advance": 8},
	&"desc16": {"base": "res://art/font/battle_desc16", "size": 16, "ascii_advance": 8},
	&"attr24": {"base": "res://art/font/battle_attr24", "size": 24, "ascii_advance": 12},
	&"digit24": {"base": "res://art/font/battle_digit24", "size": 24, "ascii_advance": 24},
	&"digit16": {"base": "res://art/font/battle_digit16", "size": 16, "ascii_advance": 8},
	# 战斗通用飘字（`FUN_00433a38`）：与 digit 系列同属 FTYPE4，但文案含 CJK，
	# 所以是同一区段的全字集图集（ASCII 全宽步进 24，与原版 half=0 一致）。
	&"numtext24": {"base": "res://art/font/battle_numtext24", "size": 24, "ascii_advance": 24},
}

## 投影格相对笔位的固定偏移（烘焙时投影画在 (x-1, y-1)）。
const SHADOW_OFFSET := Vector2(-1, -1)

const SYSTEM_FONT_PATH := "res://features/battle/BattleFont.tres"

static var _fonts: Dictionary = {}
static var _metrics: Dictionary = {}
static var _system_font: Font = null


## 系统字体：只当作缺字回退与旧接口的兜底（不是主绘制路径）。
static func system_font() -> Font:
	if _system_font == null:
		_system_font = load(SYSTEM_FONT_PATH)
	return _system_font


## 取字族对应的 Font。`ascii_advance` 覆盖图集默认的 ASCII 步进（同一张图集可以
## 派生「全宽 / 半宽」两种字体，例如结算页数量 16px 全宽 16 与 Hp/Mp 16px 半宽 8）。
static func font(family: StringName, ascii_advance: int = -1) -> Font:
	if not FAMILIES.has(family):
		push_error("BattleBitmapFont: 未知字族 %s" % family)
		return system_font()
	var definition: Dictionary = FAMILIES[family]
	var advance := int(definition["ascii_advance"]) if ascii_advance < 0 else ascii_advance
	var key := "%s|%d" % [family, advance]
	if _fonts.has(key):
		return _fonts[key]
	var built := _build(definition, advance)
	_fonts[key] = built
	return built


## 把字族套到 Label / Button 上：字体、字号、颜色一次设好（颜色走原版调色板
## 索引时用 `palette()` 换算）。用 Control 而不是 Label，是因为指令/列表行在原版
## 是纯文本绘制，重制版落在 Button 上。
static func apply(control: Control, family: StringName, color: Color,
		ascii_advance: int = -1) -> void:
	if control == null:
		return
	control.add_theme_font_override("font", font(family, ascii_advance))
	control.add_theme_font_size_override("font_size", int(FAMILIES[family]["size"]))
	control.add_theme_color_override("font_color", color)


## 原版调色板：`GameTextParser.fcolor` 是 1 基（TKT 的 FCOLOR 控制码），
## `sub_44B028(ctx, n)` 的 n 是 0 基，差 1。
static func palette(index: int) -> Color:
	return GameTextParser.fcolor(index + 1)


## 读取图集度量（烘焙产物 json），供探针与诊断使用。
static func metrics(family: StringName) -> Dictionary:
	var key := String(family)
	if _metrics.has(key):
		return _metrics[key]
	var definition: Dictionary = FAMILIES.get(family, {})
	if definition.is_empty():
		return {}
	var file := FileAccess.open(String(definition["base"]) + ".json", FileAccess.READ)
	_metrics[key] = JSON.parse_string(file.get_as_text()) if file != null else {}
	return _metrics[key]


static func _build(definition: Dictionary, ascii_advance: int) -> Font:
	var size := int(definition["size"])
	var base := String(definition["base"])
	var metrics := _read_metrics(base)
	var texture := load(base + ".png") as Texture2D
	var image := texture.get_image() if texture != null else null
	if metrics.is_empty() or image == null:
		# 图集缺失（例如未先跑 bake 脚本）时退回系统字体，绝不让界面空白。
		push_warning("BattleBitmapFont: %s 图集缺失，回退系统字体" % base)
		return system_font()
	var font := FontFile.new()
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font.multichannel_signed_distance_field = false
	font.generate_mipmaps = false
	# 位图字库：把字号声明为「固定尺寸」，TextServer 才会直接使用我们填的
	# uv/size/advance 表，而不是尝试在运行时重新栅格化（后者对位图字体只会得到空白）。
	font.fixed_size = size
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	# 行高 = 原版字号（sub_44B04C 把 ctx+0x3c/0x38 都设为 size），ascender 取整格，
	# 这样 Label 的首行文字顶部与传入 y 对齐（原版 44E49C 的 y 就是字格顶）。
	font.set_cache_ascent(0, size, float(size))
	font.set_cache_descent(0, size, 0.0)
	font.set_cache_scale(0, size, 1.0)
	# Godot 4.7 的字体缓存键是 (字号, 描边宽度)；Label 无描边时为 (size, 0)。
	# 若用 (size, size) 会把字形写进另一个缓存，绘制时取不到，界面上就是一片空白。
	var cache_size := Vector2i(size, 0)
	font.set_texture_image(0, cache_size, 0, image)
	var ascent := float(size)
	var family_ascii := int(metrics.get("ascii_advance", size / 2))
	for ch: String in metrics["glyphs"]:
		var entry: Array = metrics["glyphs"][ch]
		if entry.size() < 5 or ch.is_empty():
			continue
		var code := ch.unicode_at(0)
		# 图集里 ASCII 半宽字形的步进 = 烘焙时的 ascii_advance，全角 = size；
		# 这里按需覆盖 ASCII 步进（同图集派生全宽/半宽两种字体）。
		var advance := ascii_advance if int(entry[4]) == family_ascii else size
		var glyph_size := Vector2(float(entry[2]), float(entry[3]))
		var uv_rect := Rect2(float(entry[0]), float(entry[1]), glyph_size.x, glyph_size.y)
		font.set_glyph_texture_idx(0, cache_size, code, 0)
		font.set_glyph_uv_rect(0, cache_size, code, uv_rect)
		font.set_glyph_size(0, cache_size, code, glyph_size)
		font.set_glyph_advance(0, size, code, Vector2(float(advance), 0.0))
		# 字格顶 = 笔位 + SHADOW_OFFSET；字形以基线定位，偏移 = -(ascender) + 格偏移。
		font.set_glyph_offset(0, cache_size, code,
			Vector2(SHADOW_OFFSET.x, SHADOW_OFFSET.y - ascent))
	var fallbacks: Array[Font] = []
	if system_font() != null:
		fallbacks.append(system_font())
	font.fallbacks = fallbacks
	return font


static func _read_metrics(base: String) -> Dictionary:
	var file := FileAccess.open(base + ".json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}
