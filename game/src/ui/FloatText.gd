extends Control
class_name FloatText
## 原版 sub_40B1B4 浮动文字队列 + sub_40B2D0 绘制。
## 记录布局（每条 20 字节）：[-4] 文本指针 / [+0] 颜色 / [+4] 计时器 / [+8] 闪烁标志 / [+0xC] 居中标志，
## 计数在 dword_754708，上限 10。GetItem（sub_40CE30）调用
## SysTalk(10, 26, 40, 0, 1, 0) → 颜色 26、计时 40 帧、不闪烁、居中。

const MAX_ENTRIES := 10
const STACK_STEP := 17.0   # 原版 sub [ebp-0x18], 0x11
const BOX_H := 24.0        # 原版 0x18
const TEXT_INSET := 12.0   # 绘制坐标 = 框左上 + 0xC
const CENTER_Y := 260.0    # 居中分支 [ebp-0x20] = 0x104
const LEFT_Y := 460.0      # 非居中分支 [ebp-0x18] = 0x1CC
const LEFT_X := 5.0        # 非居中分支 [ebp-0x14] = 5
const SCREEN_W := 320.0    # 居中分支 0x140 - 宽/2 - 0xC

var _entries: Array = []
var _font: SystemFont
var _frame_accum := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	hide()

## text_id 走 TKT 原文（含 FCOLOR / VARTXT 255），base_color 是 SysTalk 的 color 参数。
func push(text_id: int, base_color: int = 26, frames: int = 40,
		centered: bool = true, blink: bool = false) -> void:
	if text_id <= 0 or _entries.size() >= MAX_ENTRIES:
		return
	var segments := GameData.display_segments(text_id, base_color)
	if segments.is_empty():
		return
	_entries.append({
		"segments": segments,
		"timer": maxi(1, frames),
		"blink": blink,
		"centered": centered,
	})
	show()
	queue_redraw()

func clear() -> void:
	_entries.clear()
	queue_redraw()
	hide()

func _process(delta: float) -> void:
	if _entries.is_empty():
		if visible:
			hide()
		return
	_frame_accum += delta * 60.0
	var steps := int(_frame_accum)
	if steps <= 0:
		return
	_frame_accum -= float(steps)
	var keep: Array = []
	for entry in _entries:
		entry["timer"] = int(entry["timer"]) - steps
		if int(entry["timer"]) > 0:
			keep.append(entry)
	_entries = keep
	queue_redraw()

func _draw() -> void:
	for i in _entries.size():
		var entry: Dictionary = _entries[i]
		# 原版 0x40B38D：闪烁标志非 0 时，计时器 %4==0 的帧整条跳过。
		if bool(entry["blink"]) and int(entry["timer"]) & 3 == 0:
			continue
		var text_w := _segments_width(entry["segments"])
		var box_w := text_w + TEXT_INSET * 2.0
		var y := LEFT_Y
		var x := LEFT_X
		if bool(entry["centered"]):
			y = CENTER_Y
			x = SCREEN_W - text_w * 0.5 - TEXT_INSET
		y -= float(i) * STACK_STEP
		draw_rect(Rect2(x, y, box_w, BOX_H), Color(0, 0, 0, 0.72))
		var cursor := x + TEXT_INSET
		for seg in entry["segments"]:
			var piece := String(seg["text"])
			if piece.is_empty():
				continue
			draw_string(_font, Vector2(cursor, y + TEXT_INSET + 6.0), piece,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, GameData.fcolor(int(seg["color"])))
			cursor += _font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x

func _segments_width(segments: Array) -> float:
	var total := 0.0
	for seg in segments:
		var piece := String(seg["text"])
		if piece.is_empty():
			continue
		total += _font.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	return total
