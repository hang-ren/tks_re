extends Control
## 4393A8（指令菜单）/ 439750（物品·技能列表）的菜单底板。
##
## 原版用 `FUN_0045408C(wm, 8)` 取第 8 块的**扁平帧号**：块 0..7 的帧数是
## 1+1+1+1+1+1+2+1 = 9，所以第 8 块的 f0..f9 就是扁平帧 9..18，原版全程用
## `[0x9D6F70 + n]`（+0..+9）直接寻址。逐项对应（地址为 game_restored.exe）：
##
## | 元素 | 帧 | 尺寸 | 原版调用 | 位置 / 混合 |
## | --- | --- | --- | --- | --- |
## | 标题底 | f8 | 136×37 | 4397D5 `454D24(bank, x, y-40, 9+8, surf, 22, -1)` | 只有列表有标题 |
## | 标题阴影 | f9 | 148×49 | 4397CC `458020(bank, x, y-40, 9+9, surf, 0, 0, -1)` | 逐通道减法 |
## | 顶边 | f0 | 136×10 | 43989B `454D24(x, y-10, 9+0)` | y=119（命令菜单）/159（列表） |
## | 顶边阴影 | f1 | 148×15 | 4398CA `458020(x, y-10, 9+1)` | |
## | 行底 | f4 | 136×28 | 439B61 `454D24(x, row_y, 9+4)` | alpha 22/32 |
## | 悬停行底 | f6 | 136×28 | 439929 `454D24(x, row_y, 9+6)` | **替换** f4，不叠加 |
## | 行阴影 | f5 | 148×33 | 439BF9 `458020(x, row_y, 9+5)` | |
## | 底边 | f2 | 136×10 | 439C4A `454D24(x, 169+28n, 9+2)` | |
## | 底边阴影 | f3 | 148×22 | 439C7C `458020(x, 169+28n, 9+3)` | |
##
## 混合：alpha 0x16 走 4553A4 的 `table[22][src] + table[10][dst]`（= 22/32），
## 阴影走 458130 的逐通道 `max(0, dst - src)`，对应场景里 Shadow 的
## `CanvasItemMaterial.blend_mode = 2`(Sub)。
##
## 逐像素复核（frames_2fps/0673.jpg，物品列表 8 行，t≈336.5s）：
##   标题顶黄 119、标题底 154、顶边黄 159、行 0 起点 169、悬停条核心 178..187、
##   底边黄 401，与上表硬编码几何逐项吻合；菜单内部按上面的混合模型反解出的
##   背景 = (216,212,53) 等金色地面色，与菜单外的地面一致 ⇒ 行底是**平的**
##   f4 帧，录像里看到的纵向渐变来自 31% 透出的地面，不是额外的渐变层。

## 原版行高 28（439750 的 `ADD word ptr [EBP-0x4], 0x1C`）。
const ROW_HEIGHT := 28
## 顶边帧在列表 y 之上 10px（`0x9E0932 - 0x28` 是标题，顶边再 +0xA）。
const TOP_EDGE_OFFSET := -10.0
## 标题底相对列表 y 是 -50（= -40 - 10）。
const TITLE_OFFSET := -50.0
## 454D24 的 alpha 0x16 / 0x20。
const BODY_ALPHA := 22.0 / 32.0

const FRAME_TOP_EDGE := 0
const FRAME_BOTTOM_EDGE := 2
const FRAME_ROW := 4
const FRAME_ROW_HOVER := 6
const FRAME_TITLE := 8
const FRAME_COUNT := 10

var rows := 1
var selected_row := -1
var title_visible := false
var draw_rows := true
var _frames: Array[Texture2D] = []
@onready var _shadow: Control = $Shadow

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in FRAME_COUNT:
		_frames.append(Assets.load_texture("jvg/wm/b008/f%04d.png" % index))

func update_layout(row_count: int, hover_row: int = -1, has_title: bool = false) -> void:
	rows = row_count
	selected_row = hover_row
	title_visible = has_title
	if _shadow != null:
		_shadow.update_layout(row_count, hover_row, has_title)
	queue_redraw()

func _draw() -> void:
	if _frames.size() != FRAME_COUNT:
		return
	if title_visible:
		draw_texture(_frames[FRAME_TITLE], Vector2(0, TITLE_OFFSET), Color(1, 1, 1, BODY_ALPHA))
	draw_texture(_frames[FRAME_TOP_EDGE], Vector2(0, TOP_EDGE_OFFSET), Color(1, 1, 1, BODY_ALPHA))
	if draw_rows:
		for row in rows:
			# 4394A5 / 439B61：选中的行**换成** f6，其余 f4；两者都是 136×28。
			draw_texture(_frames[FRAME_ROW_HOVER if row == selected_row else FRAME_ROW],
				Vector2(0, row * ROW_HEIGHT), Color(1, 1, 1, BODY_ALPHA))
	draw_texture(_frames[FRAME_BOTTOM_EDGE], Vector2(0, rows * ROW_HEIGHT),
		Color(1, 1, 1, BODY_ALPHA))
