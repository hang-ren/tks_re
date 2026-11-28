extends RefCounted
class_name MenuFont
## Draws text from the baked FONT9696 atlas so the menu matches the original
## bitmap font exactly (see tools/bake_menu_font.py).

const ATLAS_PATHS := {
	24: "res://art/font/menu24",
	16: "res://art/font/desc16",
}

static var _atlas: Dictionary = {}
static var _metrics: Dictionary = {}

static func _ensure(size: int) -> void:
	if _metrics.has(size):
		return
	var base: String = ATLAS_PATHS.get(size, ATLAS_PATHS[24])
	var image := Image.load_from_file(ProjectSettings.globalize_path(base + ".png"))
	_atlas[size] = ImageTexture.create_from_image(image) if image != null else null
	var file := FileAccess.open(base + ".json", FileAccess.READ)
	_metrics[size] = JSON.parse_string(file.get_as_text()) if file != null else {"size": size, "glyphs": {}}

static func advance_size(size: int) -> int:
	return size

static func text_width(text: String, size: int = 24) -> int:
	_ensure(size)
	var glyphs: Dictionary = _metrics[size]["glyphs"]
	var total := 0
	for ch in text:
		if ch == "\n":
			continue
		var entry = glyphs.get(ch)
		if entry == null:
			total += size
		else:
			total += int(entry[4])
	return total

static func text_height(text: String, size: int = 24) -> int:
	return maxi(1, text.count("\n") + 1) * size

static func draw(canvas: CanvasItem, text: String, x: float, y: float, size: int = 24, color := Color(1, 1, 1), shadow := false) -> void:
	_ensure(size)
	var glyphs: Dictionary = _metrics[size]["glyphs"]
	var atlas: Texture2D = _atlas[size]
	var render_scale: float = float(_metrics[size].get("render_scale", 1))
	var pos := Vector2(x, y)
	for ch in text:
		if ch == "\n":
			pos.x = x
			pos.y += size
			continue
		var entry = glyphs.get(ch)
		if entry == null:
			pos.x += size
			continue
		var gx: int = entry[0]
		var gy: int = entry[1]
		var w: int = entry[2]
		var h: int = entry[3]
		var adv: int = entry[4]
		var destination := Rect2(pos.x, pos.y, w / render_scale, h / render_scale)
		if shadow:
			var shadow_rect := destination
			shadow_rect.position -= Vector2.ONE
			canvas.draw_texture_rect_region(atlas, shadow_rect, Rect2(gx, gy, w, h), Color(0, 0, 0, 0.85))
		canvas.draw_texture_rect_region(atlas, destination, Rect2(gx, gy, w, h), color)
		pos.x += adv

static func draw_wrapped(canvas: CanvasItem, text: String, x: float, y: float, max_width: float, size: int = 16, color := Color(1, 1, 1), max_y: float = INF) -> void:
	_draw_wrapped_segmented(canvas, [{"text": text, "color": -1}], x, y, max_width, size, color, max_y)

## 带 FCOLOR 分段的换行绘制：color 为 -1 的段落用传入的默认色，
## 其余按原版调色板索引上色（日记/回忆里的关键词同样有颜色）。
static func draw_wrapped_segments(canvas: CanvasItem, segments: Array, x: float, y: float, max_width: float, size: int = 16, color := Color(1, 1, 1), max_y: float = INF) -> void:
	_draw_wrapped_segmented(canvas, segments, x, y, max_width, size, color, max_y)

static func wrapped_line_count(segments: Array, max_width: float, size: int = 16) -> int:
	_ensure(size)
	var glyphs: Dictionary = _metrics[size]["glyphs"]
	var line := 0
	var line_width := 0.0
	for segment in segments:
		for character in String(segment.get("text", "")):
			if character == "\n":
				line += 1
				line_width = 0.0
				continue
			var entry = glyphs.get(character)
			var advance := float(size if entry == null else int(entry[4]))
			if line_width + advance > max_width and line_width > 0.0:
				line += 1
				line_width = 0.0
			line_width += advance
	return line + 1

static func draw_wrapped_segments_window(
		canvas: CanvasItem, segments: Array, x: float, y: float,
		max_width: float, size: int, color: Color,
		first_line: int, visible_lines: int) -> void:
	_ensure(size)
	var glyphs: Dictionary = _metrics[size]["glyphs"]
	var atlas: Texture2D = _atlas[size]
	var render_scale: float = float(_metrics[size].get("render_scale", 1))
	var line := 0
	var line_x := x
	var last_line := first_line + visible_lines
	for segment in segments:
		var segment_color: Color = color
		if int(segment.get("color", -1)) >= 0:
			segment_color = palette(int(segment["color"]))
		for character in String(segment["text"]):
			if character == "\n":
				line += 1
				line_x = x
				continue
			var entry = glyphs.get(character)
			var advance := size if entry == null else int(entry[4])
			if line_x + advance - x > max_width and line_x > x:
				line += 1
				line_x = x
			if line >= first_line and line < last_line and entry != null:
				var destination := Rect2(
					line_x, y + float(line - first_line) * size,
					float(entry[2]) / render_scale, float(entry[3]) / render_scale)
				canvas.draw_texture_rect_region(atlas, destination,
					Rect2(entry[0], entry[1], entry[2], entry[3]), segment_color)
			line_x += advance

static func _draw_wrapped_segmented(canvas: CanvasItem, segments: Array, x: float, y: float, max_width: float, size: int, color: Color, max_y: float) -> void:
	_ensure(size)
	var glyphs: Dictionary = _metrics[size]["glyphs"]
	var atlas: Texture2D = _atlas[size]
	var render_scale: float = float(_metrics[size].get("render_scale", 1))
	var pos := Vector2(x, y)
	for seg in segments:
		var seg_color: Color = color
		if int(seg.get("color", -1)) >= 0:
			seg_color = palette(int(seg["color"]))
		for ch in String(seg["text"]):
			if ch == "\n":
				pos.x = x
				pos.y += size
				if pos.y + size > max_y:
					return
				continue
			var entry = glyphs.get(ch)
			var adv: int = size if entry == null else int(entry[4])
			if pos.x + adv - x > max_width and pos.x > x:
				pos.x = x
				pos.y += size
				if pos.y + size > max_y:
					return
			if entry != null:
				var gx: int = entry[0]
				var gy: int = entry[1]
				var w: int = entry[2]
				var h: int = entry[3]
				var destination := Rect2(pos.x, pos.y, w / render_scale, h / render_scale)
				canvas.draw_texture_rect_region(
					atlas, destination, Rect2(gx, gy, w, h), seg_color)
			pos.x += adv

static func palette(index: int) -> Color:
	# 原版 44B028 的绘制索引零基，TKT 的 FCOLOR 控制码一基。
	return GameTextParser.fcolor(index + 1)
