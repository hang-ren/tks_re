extends Control
class_name HoverHintLabel
## 原版 sub_4070E0 / sub_40711C 的地图悬停提示：屏幕坐标单行底框 + 16px 文本。
##
## 4070E0 只把三个值写进全局（0x7547F0=hint id、0x7547E8/EC=鼠标 X / (Y-0x20)、
## 0x7547F4=TKT 文本指针）；真正的绘制在 40711C 的 60ms 主循环里：
##   · 宽 = strlen(text)*8 + 0x18，高 = 0x12，以鼠标 X 为中心、Y-0x20 为顶边；
##   · 44F8B4 先用 DAT_00A2C55C（RGB 0x00400080 深蓝）按 22/32 混合铺底；
##   · 44B028 设 FCOLOR 20（0xFFE0 纯黄），44E49C 在 (框左+0xC, 框顶+1) 画 16px 文本。
## 宽度这里用 MenuFont 实测字宽（FONT9696 的汉字是 16px，不是原版的 8px 估算）。

const OFFSET_Y := 0x20
const FONT_SIZE := 16
const PADDING_X := 0x0c
const BOX_HEIGHT := 0x12
## Cur.JVG 门光标块 3 的原始帧范围是 y=-21..21。提示框上移到门图标上方，
## 保留 4px 间距，避免光标和场景名底框重叠。
const PORTAL_CURSOR_Y_OFFSET := -21.0
const PORTAL_HINT_GAP := 4.0
## 40711C 的 `PUSH 0x13`(=19) 交给 44B028 零基索引 palette，
## 该表[19] == TKT FCOLOR 20（0xFFE0 纯黄）；写 20 会得到纯绿。
const TEXT_COLOR_INDEX := 19
const BOX_COLOR := Color(0.0, 64.0 / 255.0, 128.0 / 255.0, 22.0 / 32.0)

var text := ""

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## 按鼠标屏幕坐标摆放；钳制规则照抄 40711C（先夹 x，再夹 y）。
func place_at(screen: Vector2, content: String, avoid_portal_cursor: bool = false) -> void:
	text = content
	if text.is_empty():
		visible = false
		queue_redraw()
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var width := MenuFont.text_width(text, FONT_SIZE) + PADDING_X * 2
	var left := clampf(screen.x - width * 0.5, 0.0,
		maxf(0.0, viewport_size.x - width))
	var offset_y := float(OFFSET_Y)
	if avoid_portal_cursor:
		offset_y = -PORTAL_CURSOR_Y_OFFSET + float(BOX_HEIGHT) + PORTAL_HINT_GAP
	var top := clampf(screen.y - offset_y, 0.0,
		maxf(0.0, viewport_size.y - float(BOX_HEIGHT)))
	position = Vector2(left, top)
	size = Vector2(width, float(BOX_HEIGHT))
	visible = true
	queue_redraw()

func clear() -> void:
	text = ""
	visible = false
	queue_redraw()

func _draw() -> void:
	if text.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), BOX_COLOR, true)
	# 原版位图字模自带描边，这里用 MenuFont 的 shadow 分支画左上 1px 黑底。
	MenuFont.draw(self, text, PADDING_X, 1.0, FONT_SIZE,
		MenuFont.palette(TEXT_COLOR_INDEX), true)
