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
## 0040b3b9 `SUB dword ptr [EBP+(-0x18)],0x11`：叠放步长硬常量 17。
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
	var text_id := 0

var _entries: Array = []
var _frame_accum := 0.0
## 最近一次入栈的条目；原版 DAT_004e716c 只记住「上次的 text_id」，
## 重制版直接持条目引用，用于同 text_id 覆盖合并。
var _last_entry: Entry = null

func _ready() -> void:
	for child in get_children():
		_entries.append(_bind_entry(child as Control))
	hide()



func _bind_entry(root: Control) -> Entry:
	var entry := Entry.new()
	entry.root = root
	entry.panel = root.get_node("Panel") as Panel
	entry.label = root.get_node("Label") as RichTextLabel
	return entry

func push(text_id: int, base_color: int = 26, frames: int = 40,
		centered: bool = true, blink: bool = false) -> void:
	if text_id <= 0:
		return
	var segments := GameData.display_segments(text_id, base_color)
	if segments.is_empty():
		return
	var text := GameData.segments_to_bbcode(segments)
	# ---- 原版 else 分支（0040B1E7..0040B229）：覆盖最后一条的 4 个字段 ----
	# 触发条件（0040B1CC）：第 6 参数非 0 && 队列非空 && text_id == 上次的 text_id。
	# 重制版调用点没有第 6 参数，用「text_id 与最后一条相同且最后一条仍在使用」等价，
	# 这样一次性 GetItem 多件物品只刷新同一条提示，不会叠出两行重叠提示。
	if _last_entry != null and _last_entry.used and _last_entry.text_id == text_id:
		_last_entry.label.text = text
		_last_entry.timer = maxi(1, frames)
		_last_entry.blink = blink
		_last_entry.centered = centered
		_last_entry.root.visible = true
		show()
		_relayout()
		return
	var entry := _acquire()
	if entry == null:
		return
	entry.label.text = text
	entry.timer = maxi(1, frames)
	entry.blink = blink
	entry.centered = centered
	entry.text_id = text_id
	entry.used = true
	entry.root.visible = true
	_last_entry = entry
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
	_last_entry = null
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
			if entry == _last_entry:
				_last_entry = null
			relayout = true
			continue
		# 原版 0x40B38D：闪烁标志非 0 时，计时器 %4==0 的帧整条跳过。
		var show_now: bool = not entry.blink or (entry.timer & 3) != 0
		if entry.root.visible != show_now:
			entry.root.visible = show_now
	if relayout:
		_relayout()

## 叠放顺序与居中/左对齐：原版按队列下标向上堆叠（越大越靠上）。
## 文本宽度取 `get_content_width()`：Label 关掉 fit_content 之后
## `get_combined_minimum_size()` 恒为 0，继续用它会让框宽塌成 24px。
func _relayout() -> void:
	var slot := 0
	for entry in _entries:
		if not entry.used:
			continue
		var text_w: float = maxf(1.0, float(entry.label.get_content_width()))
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
		entry.label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		slot += 1

func _has_used() -> bool:
	for entry in _entries:
		if entry.used:
			return true
	return false
