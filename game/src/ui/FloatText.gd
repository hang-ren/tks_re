extends Control
class_name FloatText
## 原版 sub_40B1B4 浮动文字队列 + sub_40B2D0 绘制。
##
## 记录布局（每条 20 字节）：[-4] 文本指针 / [+0] 颜色 / [+4] 计时器 /
## [+8] 闪烁标志 / [+0xC] 居中标志，计数在 dword_754708，上限 10。
## GetItem（sub_40CE30）调用 SysTalk(10, 26, 40, 0, 1, 0) →
## 颜色 26、计时 40 帧、不闪烁、居中。
##
## 用引擎组件而不是手绘：
##   · 每条消息 = 一个 Panel(背景) + 一个 RichTextLabel(分段着色文字)
##     节点，进池复用，不再 `_draw` 里自己算宽度、画矩形、逐段 draw_string
##   · 颜色分段交给 BBCode（GameData.segments_to_bbcode），不再手动累加游标
##   · 计时用 `_process` 里的帧计数（原版以 60Hz 帧为单位的硬语义，必须保留），
##     但不参与绘制
##
## 布局常量仍按原版：叠放步长 0x11=17、框高 0x18=24、文字内缩 0xC=12、
## 居中基线 0x104=260、左对齐基线 0x1CC=460、左对齐 x=5、居中 x=320-宽/2-12。

const MAX_ENTRIES := 10
const STACK_STEP := 17.0
const BOX_H := 24.0
const TEXT_INSET := 12.0
const CENTER_Y := 260.0
const LEFT_Y := 460.0
const LEFT_X := 5.0
const SCREEN_W := 320.0
const FONT_SIZE := 16

## 一条消息的两件套；池按最大条数预建，避免弹字时临时 new 节点。
class Entry:
	var root: Control
	var panel: Panel
	var label: RichTextLabel
	var timer: int = 0
	var blink := false
	var centered := true
	var used := false

var _entries: Array = []
var _font: SystemFont
var _frame_accum := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = _make_font()
	for i in MAX_ENTRIES:
		_entries.append(_build_entry())
	hide()

func _make_font() -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	font.font_weight = 400
	font.allow_system_fallback = true
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return font

## 一条消息的节点：外层 Control 负责定位，里面是半透明底板 + BBCode 文本。
func _build_entry() -> Entry:
	var entry := Entry.new()
	entry.root = Control.new()
	entry.root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.root.visible = false
	add_child(entry.root)

	entry.panel = Panel.new()
	entry.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	# 原版 0x40B7xx 的底板是纯黑 72% 不透明、无边框。
	style.bg_color = Color(0, 0, 0, 0.72)
	style.set_corner_radius_all(0)
	entry.panel.add_theme_stylebox_override("panel", style)
	entry.root.add_child(entry.panel)

	entry.label = RichTextLabel.new()
	entry.label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.label.bbcode_enabled = true
	entry.label.fit_content = true
	entry.label.scroll_active = false
	entry.label.autowrap_mode = TextServer.AUTOWRAP_OFF
	entry.label.add_theme_font_override("normal_font", _font)
	entry.label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	# 去掉 RichTextLabel 默认的内边距，位置完全按原版常量算。
	entry.label.add_theme_constant_override("outline_size", 0)
	entry.root.add_child(entry.label)
	return entry

## text_id 走 TKT 原文（含 FCOLOR / VARTXT 255），base_color 是 SysTalk 的 color 参数。
func push(text_id: int, base_color: int = 26, frames: int = 40,
		centered: bool = true, blink: bool = false) -> void:
	if text_id <= 0:
		return
	var entry := _acquire()
	if entry == null:
		return
	var segments := GameData.display_segments(text_id, base_color)
	if segments.is_empty():
		return
	var text := GameData.segments_to_bbcode(segments)
	entry.label.text = text
	entry.timer = maxi(1, frames)
	entry.blink = blink
	entry.centered = centered
	entry.used = true
	entry.root.visible = true
	show()
	_relayout()

## 取一个空槽；池满时按原版语义丢弃（dword_754708 上限 10，满了就不再加）。
func _acquire() -> Entry:
	for entry in _entries:
		if not entry.used:
			return entry
	return null

func clear() -> void:
	for entry in _entries:
		entry.used = false
		entry.root.visible = false
	queue_redraw()

func _process(delta: float) -> void:
	if not _has_used():
		if visible:
			hide()
		return
	# 原版计时单位是 60Hz 帧，必须按帧累加而不是按秒，否则不同帧率下消失时机不同。
	_frame_accum += delta * 60.0
	var steps := int(_frame_accum)
	if steps <= 0:
		return
	_frame_accum -= float(steps)
	var relayout := false
	for entry in _entries:
		if not entry.used:
			continue
		entry.timer -= steps
		if entry.timer <= 0:
			entry.used = false
			entry.root.visible = false
			relayout = true
			continue
		# 原版 0x40B38D：闪烁标志非 0 时，计时器 %4==0 的帧整条跳过。
		var show_now: bool = not entry.blink or (entry.timer & 3) != 0
		if entry.root.visible != show_now:
			entry.root.visible = show_now
	if relayout:
		_relayout()

## 叠放顺序与居中/左对齐：原版按队列下标向上堆叠（越大越靠上）。
func _relayout() -> void:
	var slot := 0
	for entry in _entries:
		if not entry.used:
			continue
		var text_size: Vector2 = entry.label.get_combined_minimum_size()
		var text_w: float = text_size.x
		var box_w: float = text_w + TEXT_INSET * 2.0
		# 原版居中分支 x = 320 - 宽/2 - 12；非居中 x = 5。
		var x: float = LEFT_X if not entry.centered else SCREEN_W - text_w * 0.5 - TEXT_INSET
		var y: float = LEFT_Y if not entry.centered else CENTER_Y
		y -= float(slot) * STACK_STEP
		entry.root.position = Vector2(x, y)
		entry.root.size = Vector2(box_w, BOX_H)
		entry.panel.position = Vector2.ZERO
		entry.panel.size = Vector2(box_w, BOX_H)
		entry.label.position = Vector2(TEXT_INSET, 0)
		entry.label.size = Vector2(text_w, BOX_H)
		slot += 1

func _has_used() -> bool:
	for entry in _entries:
		if entry.used:
			return true
	return false
