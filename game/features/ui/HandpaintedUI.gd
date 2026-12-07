class_name HandpaintedUI
extends RefCounted
## Shared renderer for the confirmed hand-painted menu and shop materials.
##
## The source artwork is authored at 1920x1440. Every helper below maps it to
## the 640x480 logical viewport so the game uses individual reusable pieces.

const TEXTURES := {
	"brush_divider": preload("res://art/ui/handpainted/brush_divider.png"),
	"brush_selected_row": preload("res://art/ui/handpainted/brush_selected_row.png"),
	"brush_underline": preload("res://art/ui/handpainted/brush_underline.png"),
	"cat_tab_0": preload("res://art/ui/handpainted/cat_tab_0.png"),
	"cat_tab_1": preload("res://art/ui/handpainted/cat_tab_1.png"),
	"cat_tab_2": preload("res://art/ui/handpainted/cat_tab_2.png"),
	"cat_tab_3": preload("res://art/ui/handpainted/cat_tab_3.png"),
	"cat_tab_4": preload("res://art/ui/handpainted/cat_tab_4.png"),
	"cat_tab_5": preload("res://art/ui/handpainted/cat_tab_5.png"),
	"cat_tab_selected": preload("res://art/ui/handpainted/cat_tab_selected.png"),
	"coin": preload("res://art/ui/handpainted/coin.png"),
	"menu_detail_note": preload("res://art/ui/handpainted/menu_detail_note.png"),
	"menu_sheet": preload("res://art/ui/handpainted/menu_sheet.png"),
	"qty_1": preload("res://art/ui/handpainted/qty_1.png"),
	"qty_5": preload("res://art/ui/handpainted/qty_5.png"),
	"qty_all": preload("res://art/ui/handpainted/qty_all.png"),
	"roster_board": preload("res://art/ui/handpainted/roster_board.png"),
	"seal_buy": preload("res://art/ui/handpainted/seal_buy.png"),
	"seal_cancel": preload("res://art/ui/handpainted/seal_cancel.png"),
	"seal_confirm": preload("res://art/ui/handpainted/seal_confirm.png"),
	"seal_inventory": preload("res://art/ui/handpainted/seal_inventory.png"),
	"seal_party": preload("res://art/ui/handpainted/seal_party.png"),
	"seal_shop": preload("res://art/ui/handpainted/seal_shop.png"),
	"seal_sell": preload("res://art/ui/handpainted/seal_sell.png"),
	"seal_three": preload("res://art/ui/handpainted/seal_three.png"),
	"shop_button_dark": preload("res://art/ui/handpainted/shop_button_dark.png"),
	"shop_button_light": preload("res://art/ui/handpainted/shop_button_light.png"),
	"shop_detail_note": preload("res://art/ui/handpainted/shop_detail_note.png"),
	"shop_mode_idle": preload("res://art/ui/handpainted/shop_mode_idle.png"),
	"shop_mode_selected": preload("res://art/ui/handpainted/shop_mode_selected.png"),
	"shop_sheet": preload("res://art/ui/handpainted/shop_sheet.png"),
	"shop_title_plaque": preload("res://art/ui/handpainted/shop_title_plaque.png"),
	"tab_0": preload("res://art/ui/handpainted/tab_0.png"),
	"tab_1": preload("res://art/ui/handpainted/tab_1.png"),
	"tab_2": preload("res://art/ui/handpainted/tab_2.png"),
	"tab_3": preload("res://art/ui/handpainted/tab_3.png"),
	"tab_4": preload("res://art/ui/handpainted/tab_4.png"),
	"tab_5": preload("res://art/ui/handpainted/tab_5.png"),
	"tab_selected": preload("res://art/ui/handpainted/tab_selected.png"),
}
const ART_SCALE := 1.0 / 3.0
const INK := Color("#2B2016")
const INK_SOFT := Color("#5C4933")
const PAPER := Color("#EAD9B5")
const GOLD := Color("#D9B76D")
const GOLD_BRIGHT := Color("#F0D69A")
const CINNABAR := Color("#9D3D2F")
const JADE := Color("#48735F")
## 楷体在小字号下的字面高度偏低，正文行距比字号多 2px，
## 避免 640×480 下多行说明与记事挤成一片。
const BODY_LINE_GAP := 2

const FONT_PATH := "res://art/font/NotoSansSC-Regular.otf"
const UI_FONT := preload(FONT_PATH)
const KAI_FONT := preload("res://art/font/LXGWWenKai-Regular.ttf")
const HEADING_FONT := preload("res://art/font/MaShanZheng-Regular.ttf")
const SERIF_NUMBER_FONT := preload("res://art/font/NotoSerif-Variable.ttf")

var _fonts: Dictionary = {}
var _bold_fonts: Dictionary = {}

func texture(asset_name: String) -> Texture2D:
	return TEXTURES.get(asset_name) as Texture2D

func font(role: String = "body") -> Font:
	if not _fonts.has(role):
		if role == "number":
			# 数字用思源/Noto Serif；中文标签（如“生 55”）回退到楷体，
			# 不依赖目标设备是否预装宋体。
			var number_font := FontVariation.new()
			number_font.base_font = SERIF_NUMBER_FONT
			number_font.fallbacks = [KAI_FONT, UI_FONT]
			_fonts[role] = number_font
		elif role == "heading":
			var heading_font := FontVariation.new()
			heading_font.base_font = HEADING_FONT
			heading_font.fallbacks = [KAI_FONT, UI_FONT]
			_fonts[role] = heading_font
		else:
			var kai_font := FontVariation.new()
			kai_font.base_font = KAI_FONT
			kai_font.fallbacks = [UI_FONT]
			_fonts[role] = kai_font
	return _fonts[role]

func bold_font(role: String = "body") -> Font:
	if not _bold_fonts.has(role):
		var bold_font := FontVariation.new()
		bold_font.base_font = font(role)
		bold_font.variation_embolden = 0.35
		_bold_fonts[role] = bold_font
	return _bold_fonts[role]

func draw_asset(canvas: CanvasItem, asset_name: String, rect: Rect2,
		modulate: Color = Color.WHITE) -> void:
	var image := texture(asset_name)
	if image == null:
		return
	canvas.draw_texture_rect(image, rect, false, modulate)

func draw_center(canvas: CanvasItem, asset_name: String, center: Vector2,
		scale: float = ART_SCALE, modulate: Color = Color.WHITE) -> void:
	var image := texture(asset_name)
	if image == null:
		return
	var size := Vector2(image.get_size()) * scale
	draw_asset(canvas, asset_name, Rect2(center - size * 0.5, size), modulate)

func draw_nine_patch(canvas: CanvasItem, asset_name: String, rect: Rect2,
		margin_source: int = 42) -> void:
	var image := texture(asset_name)
	if image == null:
		return
	var style := StyleBoxTexture.new()
	style.texture = image
	var margin := float(margin_source)
	style.texture_margin_left = margin
	style.texture_margin_top = margin
	style.texture_margin_right = margin
	style.texture_margin_bottom = margin
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * ART_SCALE)
	canvas.draw_style_box(style, Rect2(rect.position / ART_SCALE, rect.size / ART_SCALE))
	canvas.draw_set_transform(Vector2.ZERO)

func draw_text(canvas: CanvasItem, text_value: String, position: Vector2,
		size: int, color: Color = INK, role: String = "body",
		shadow: bool = false, bold: bool = false) -> void:
	var active_font := bold_font(role) if bold else font(role)
	if active_font == null:
		return
	if shadow:
		canvas.draw_string(active_font, position + Vector2(1, 1), text_value,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.08, 0.05, 0.03, 0.72))
	canvas.draw_string(active_font, position, text_value,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func draw_centered_text(canvas: CanvasItem, text_value: String, center: Vector2,
		size: int, color: Color = INK, role: String = "body") -> void:
	var active_font := font(role)
	if active_font == null:
		return
	var width := active_font.get_string_size(text_value,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_text(canvas, text_value, Vector2(center.x - width * 0.5,
		center.y + size * 0.35), size, color, role)

func draw_wrapped(canvas: CanvasItem, text_value: String, position: Vector2,
		max_width: float, size: int, color: Color = INK_SOFT,
		role: String = "body", max_lines: int = 8) -> void:
	var active_font := font(role)
	if active_font == null:
		return
	var lines := wrapped_lines(text_value, max_width, size)
	var visible_lines := mini(max_lines, lines.size())
	for index in visible_lines:
		draw_text(canvas, lines[index],
			position + Vector2(0, line_height(size) * index),
			size, color, role)

func wrapped_lines(text_value: String, max_width: float,
		size: int) -> Array[String]:
	var active_font := font("body")
	if active_font == null:
		return []
	var lines: Array[String] = []
	for paragraph in text_value.split("\n"):
		var line := ""
		for character in paragraph:
			var candidate := line + character
			var width := active_font.get_string_size(candidate,
				HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			if width > max_width and not line.is_empty():
				lines.append(line)
				line = character
			else:
				line = candidate
		lines.append(line)
	return lines

func draw_wrapped_window(canvas: CanvasItem, text_value: String,
		position: Vector2, max_width: float, size: int, color: Color,
		first_line: int, visible_lines: int) -> int:
	var lines := wrapped_lines(text_value, max_width, size)
	var start := clampi(first_line, 0, maxi(0, lines.size() - 1))
	var end := mini(lines.size(), start + visible_lines)
	for index in range(start, end):
		draw_text(canvas, lines[index],
			position + Vector2(0, line_height(size) * (index - start)),
			size, color, "body")
	return lines.size()

func line_height(size: int) -> int:
	return size + BODY_LINE_GAP

func draw_divider(canvas: CanvasItem, center: Vector2, width: float,
		alpha: float = 0.82) -> void:
	var image := texture("brush_divider")
	if image == null:
		return
	var height := width * float(image.get_height()) / float(image.get_width())
	draw_asset(canvas, "brush_divider",
		Rect2(center - Vector2(width, height) * 0.5, Vector2(width, height)),
		Color(1, 1, 1, alpha))

func draw_arrow(canvas: CanvasItem, center: Vector2, direction: int,
		enabled: bool = true) -> void:
	var color := CINNABAR if enabled else Color("#B8A98A")
	var points := PackedVector2Array()
	if direction < 0:
		points = PackedVector2Array([
			center + Vector2(5, -7),
			center + Vector2(-5, 0),
			center + Vector2(5, 7),
		])
	else:
		points = PackedVector2Array([
			center + Vector2(-5, -7),
			center + Vector2(5, 0),
			center + Vector2(-5, 7),
		])
	canvas.draw_colored_polygon(points, color)

func draw_meter(canvas: CanvasItem, rect: Rect2, ratio: float,
		fill: Color = JADE) -> void:
	var amount := clampf(ratio, 0.0, 1.0)
	canvas.draw_rect(rect, Color("#D8C6A2"))
	if amount > 0.0:
		var inner := Rect2(rect.position + Vector2(1, 1),
			Vector2((rect.size.x - 2) * amount, rect.size.y - 2))
		canvas.draw_rect(inner, fill)
	canvas.draw_rect(rect, Color("#5C4933"), false, 1.0)
