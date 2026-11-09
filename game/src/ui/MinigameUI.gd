extends Control
class_name MinigameUI

signal closed

const GOLD := Color(0.95, 0.84, 0.56)
const TEXT := Color(0.9, 0.87, 0.79)
const DIM := Color(0.62, 0.59, 0.5)
const T2_TARGETS := [64, 37, 26, 28, 7, 39, 55, 52]
const T4_TARGETS := [6, 5, 4, 3, 2, 1]
const T6_SYMBOLS := ["乾", "兑", "离", "震", "巽", "坎", "艮", "坤", "中"]
const T6_ARROWS := ["↑", "→", "↓", "←"]
## 原版每个小游戏的 GXP 背景（sub_40E97C 按类型加载）
const MG_BACKGROUND := {
	1: "gxp/MG_WA.png",
	2: "gxp/MG_EIGHT.png",
	3: "gxp/MG_Eighteen.png",
	4: "gxp/MG_Ball.png",
	5: "gxp/MG_44.png",
	6: "gxp/MG_rotate.png",
	7: "gxp/MG_reverse.png",
}

## 各小游戏的主操作区（**面板内**坐标；_panel 自身位于画布 (10,8)，调用时自动扣该偏移）。
## 数值取自 MG_*.gxp 实测（640×480 画布坐标）：
##  - 1 铁笼 MG_WA：画框内区 x36..297 / y66..407；底边木条只剩 x46..107 与 x234..297 两段，
##        缺口在 x107..234（第 1~2 列），是 2×2 主角块的出口
const BODY_ORIGIN := {
	1: Vector2(43, 69),
	2: Vector2(10, 20),
	3: Vector2(41, 146),
	4: Vector2(58, 76),
	5: Vector2(49, 94),
	6: Vector2(61, 116),
	7: Vector2(62, 125),
}
const BODY_SIZE := {
	1: Vector2(248, 335),
	2: Vector2(328, 280),
	3: Vector2(553, 256),
	4: Vector2(232, 300),
	5: Vector2(246, 266),
	6: Vector2(240, 240),
	7: Vector2(231, 230),
}

var _font: SystemFont
var _brush: SystemFont
var _bg: TextureRect
var _panel: Panel
var _title: Label
var _hint: Label
var _status: Label
var _body: Control
var _close_button: Button
var _type := 0
var _result := 0
var _failed := false

var _t1_pieces: Array = []
var _t1_occ: Array = []
var _t1_cells: Array = []
var _t1_buttons: Array = []
var _t1_selected := -1

var _t2_pool: Array = []
var _t2_used: Array = []
var _t2_slots: Array = []
var _t2_grid: GridContainer
var _t2_selected := -1
var _t2_placed := 0

var _t3_player_funds := 3000
var _t3_dealer_funds := 3000
var _t3_bet := 500
var _t3_bet_buttons: Array = []
var _t3_roll_button: Button

var _t4_left: Array = [0, 0, 0, 0, 0, 0]
var _t4_pool: Array = []
var _t4_left_buttons: Array = []
var _t4_pool_buttons: Array = []

var _t5_board: Array = []
var _t5_buttons: Array = []
var _t5_first := -1

var _t6_rot: Array = []
var _t6_sym: Array = []
var _t6_buttons: Array = []
var _t6_selected := -1

var _t7_side: Array = []
var _t7_buttons: Array = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_brush = SystemFont.new()
	_brush.font_names = PackedStringArray(["Kaiti SC", "STKaiti", "Songti SC", "PingFang SC"])
	_brush.font_weight = 600
	_build_shell()
	hide()

func _build_shell() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_SCALE
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_bg)

	_panel = Panel.new()
	_panel.position = Vector2(10, 8)
	_panel.size = Vector2(620, 464)
	# MG_*.gxp 背景图本身已画好外框（MG_WA: x35..298/y60..407 铁笼框、右侧橙色信息板、
	# 底部紫/灰按钮）。这里不能再画边框，否则与原画框叠成双线；只保留极淡压暗以突出文字。
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.052, 0.042, 0.10)
	style.border_color = Color(0, 0, 0, 0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	# 7 张 MG_*.gxp 共用同一骨架：左侧主操作区、右上橙色文字板 (x341..591/y60..254)、
	# 右下按钮。标题/提示/状态必须落在橙色板内，否则会压在左侧画框与格盘上。
	_title = _label("", 24, GOLD)
	_title.position = Vector2(331, 56)
	_title.size = Vector2(250, 32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override("font", _brush)
	_panel.add_child(_title)

	_hint = _label("", 13, Color(0.82, 0.77, 0.65), true)
	_hint.position = Vector2(338, 92)
	_hint.size = Vector2(238, 62)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_hint)

	var divider := ColorRect.new()
	divider.color = Color(0.55, 0.44, 0.26, 0.35)
	divider.position = Vector2(345, 88)
	divider.size = Vector2(220, 1)
	_panel.add_child(divider)

	# 各类型把 _body 摆到背景图对应的主操作区（MG_*.gxp 骨架各不相同：
	# 铁笼=左侧画框内，八阵图=上半八角盘+下半青色板，其余见各 _build_typeN 注释）。
	_body = Control.new()
	_body.position = Vector2(20, 52)
	_body.size = Vector2(310, 352)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_body)

	_status = _label("", 13, Color(0.9, 0.82, 0.64), true)
	_status.position = Vector2(338, 158)
	_status.size = Vector2(238, 90)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_status)

	# 关闭按钮对齐背景右下角灰按钮 (x509..610 / y401..447 → 面板坐标 499,393)。
	_close_button = _button("离 开", _on_close, 101, 46)
	_close_button.position = Vector2(499, 393)
	_close_button.add_theme_font_size_override("font_size", 15)
	_close_button.add_theme_stylebox_override("normal", _plate_style(0.0))
	_close_button.add_theme_stylebox_override("hover", _plate_style(0.18))
	_close_button.add_theme_stylebox_override("pressed", _plate_style(0.32))
	_panel.add_child(_close_button)

func _label(text_value: String, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

func _button(text_value: String, callback: Callable, width: int, height: int) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(width, height)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.62))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.86, 0.5))
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.52, 0.45))
	button.add_theme_stylebox_override("normal", _button_style(0.2, 0.5))
	button.add_theme_stylebox_override("hover", _button_style(0.55, 0.95))
	button.add_theme_stylebox_override("pressed", _button_style(0.75, 1.0))
	button.add_theme_stylebox_override("disabled", _button_style(0.08, 0.25))
	button.pressed.connect(callback)
	return button

func _button_style(alpha: float, border_alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.075, 0.058, alpha)
	style.border_color = Color(0.72, 0.58, 0.34, border_alpha)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	return style

## 棋盘格按钮：背景图已画好格线与底色，按钮只保留点击热区与悬停高亮。
func _wash_button(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _button_style(0.0, 0.0))
	button.add_theme_stylebox_override("hover", _button_style(0.16, 0.55))
	button.add_theme_stylebox_override("pressed", _button_style(0.34, 0.9))
	button.add_theme_stylebox_override("disabled", _button_style(0.0, 0.0))

func open(type: int) -> int:
	_type = type
	_result = 0
	_failed = false
	_status.text = ""
	if _bg != null:
		_bg.texture = Assets.load_texture(String(MG_BACKGROUND.get(type, "")))
	_clear_body()
	_reset_state()
	_body.position = BODY_ORIGIN.get(type, Vector2(35, 60)) - Vector2(10, 8)
	_body.size = BODY_SIZE.get(type, Vector2(264, 348))
	match type:
		1:
			_build_type1()
		2:
			_build_type2()
		3:
			_build_type3()
		4:
			_build_type4()
		5:
			_build_type5()
		6:
			_build_type6()
		7:
			_build_type7()
		_:
			_title.text = "小 游 戏"
			_hint.text = "原版此处为一处小游戏。"
			_status.text = "按「离开」继续剧情。"
	show()
	if OS.get_environment("SANGUO_MG_AUTO") == "1":
		await get_tree().create_timer(0.4).timeout
		_succeed(1)
	await closed
	hide()
	return _result

func _clear_body() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()

func _reset_state() -> void:
	_t1_pieces = []
	_t1_occ = []
	_t1_cells = []
	_t1_buttons = []
	_t1_selected = -1
	_t2_pool = []
	_t2_used = []
	_t2_slots = []
	_t2_grid = null
	_t2_selected = -1
	_t2_placed = 0
	_t3_player_funds = 3000
	_t3_dealer_funds = 3000
	_t3_bet = 500
	_t3_bet_buttons = []
	_t3_roll_button = null
	_t4_left = [0, 0, 0, 0, 0, 0]
	_t4_pool = []
	_t4_left_buttons = []
	_t4_pool_buttons = []
	_t5_board = []
	_t5_buttons = []
	_t5_first = -1
	_t6_rot = []
	_t6_sym = []
	_t6_buttons = []
	_t6_selected = -1
	_t7_side = []
	_t7_buttons = []

func _succeed(result: int = 1) -> void:
	if _failed:
		return
	_failed = true
	_status.text = "挑战成功！"
	for child in _body.get_children():
		if child is Button:
			child.disabled = true
	await get_tree().create_timer(0.75).timeout
	_result = result
	closed.emit()

func _finish(result: int) -> void:
	if _failed:
		return
	_failed = true
	_result = result
	closed.emit()

func _on_close() -> void:
	_finish(0)

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _failed:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			_finish(0)
			get_viewport().set_input_as_handled()

func _grid_body(columns: int, separation: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", separation)
	grid.add_theme_constant_override("v_separation", separation)
	return grid

## 原版棋子全部来自 MG_*.JVG：每个块即一张位图（manifest 由 extract_tks.py 生成）。
## 用到 0 号帧的块直接取 f0000；缺块时返回 null，调用处退化为纯文字按钮。
func _mg_texture(lib: String, block: int, frame: int = 0) -> Texture2D:
	var manifest = Assets.load_json("jvg/%s/manifest.json" % lib)
	if manifest == null:
		return null
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	return Assets.load_texture("jvg/%s/%s" % [lib, String(frames[frame].get("png", ""))])

## 用背景图上的美术代替按钮外观：正常态全透明，只在悬停/按下时提亮。
func _art_button(button: Button) -> void:
	for state in ["normal", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.add_theme_stylebox_override("hover", _plate_style(0.18))
	button.add_theme_stylebox_override("pressed", _plate_style(0.34))

func _dice_face(value: int) -> Texture2D:
	return _mg_texture("MG_eighteen", 1, clampi(value, 1, 6) - 1)

## 原版棋子 = MG_*.JVG 位图：贴图在上、数字/文字在下、透明按钮接管点击。
## 返回的 Control 里 "Art"/"Label"/"Hit" 三个子节点供刷新时取用。
func _tile_control(tex: Texture2D, text_value: String, tile_size: Vector2, callback: Callable,
		font_size: int = 20) -> Control:
	var root := Control.new()
	root.custom_minimum_size = tile_size
	root.size = tile_size
	# Art 始终建出（哪怕初始无图）：刷新时只换 texture，避免节点缺失而永远画不出。
	var art := TextureRect.new()
	art.name = "Art"
	art.texture = tex
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(art)
	var label := _label(text_value, font_size, Color(0.98, 0.94, 0.84))
	label.name = "Label"
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(label)
	var hit := Button.new()
	hit.name = "Hit"
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	hit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	hit.add_theme_stylebox_override("hover", _plate_style(0.2))
	hit.add_theme_stylebox_override("pressed", _plate_style(0.38))
	hit.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	hit.pressed.connect(callback)
	root.add_child(hit)
	return root

func _tile_label(tile: Control) -> Label:
	return tile.get_node("Label") as Label

func _tile_hit(tile: Control) -> Button:
	return tile.get_node("Hit") as Button

# --- 1 铁笼机关：拼块华容道（MG_WA 图块，4×5 格，笼底留缺口） ---
## 原版 sub_42AC40：棋盘 5x4 = 20 格，拼块由 dword_4EAB7C 描述（该表在 exe 加密 overlay 内，
## 静态不可读）。棋盘几何改由游戏自带的 MG_WA.gxp 背景实测：
##   木框内区 x 36..297 / y 66..407（262×342），底边木条只有 x46..107 与 x234..297 两段，
##   缺口落在 x107..234（= 第 1~2 列），正是 2×2 主角块要滑出的出口。
## MG_WA.JVG 四个块 62×67 / 124×67 / 62×134 / 124×134 决定格宽高就是 62×67
## （4×62=248、5×67=335，居中后与内区吻合），旧值 59 会让拼块比原图窄 5px 并溢出木框左侧。
const T1_CELL := Vector2(62, 67)
## 棋盘左上角在画布上的绝对位置：内区 36..297/66..407 扣掉 248×335 后各留 7/3.5 的居中余量。
const T1_ORIGIN := Vector2(43, 69)
const T1_BLOCK_BY_SHAPE := {
	Vector2i(1, 1): 1,
	Vector2i(2, 1): 2,
	Vector2i(1, 2): 0,
	Vector2i(2, 2): 3,
}

func _build_type1() -> void:
	_title.text = "铁 笼 机 关"
	_hint.text = "点拼块选中，再点该方向上的空格；把红色大块挪到笼底缺口。"
	# 经典「横刀立马」布局（4 宽 × 5 高，2 空位），cell = 拼块左上角格子。
	_t1_pieces = [
		{"cell": Vector2i(1, 0), "size": Vector2i(2, 2)},
		{"cell": Vector2i(0, 0), "size": Vector2i(1, 2)},
		{"cell": Vector2i(3, 0), "size": Vector2i(1, 2)},
		{"cell": Vector2i(1, 2), "size": Vector2i(2, 1)},
		{"cell": Vector2i(0, 2), "size": Vector2i(1, 2)},
		{"cell": Vector2i(3, 2), "size": Vector2i(1, 2)},
		{"cell": Vector2i(1, 3), "size": Vector2i(1, 1)},
		{"cell": Vector2i(2, 3), "size": Vector2i(1, 1)},
		{"cell": Vector2i(0, 4), "size": Vector2i(1, 1)},
		{"cell": Vector2i(3, 4), "size": Vector2i(1, 1)},
	]
	_t1_selected = -1
	_t1_cells = []
	_t1_buttons = []
	# 透明 20 格热区在最底层：点空格走位，点拼块选中。
	for i in 20:
		var cell := Button.new()
		cell.flat = true
		cell.focus_mode = Control.FOCUS_NONE
		cell.position = Vector2(i % 4, i / 4) * T1_CELL
		cell.size = T1_CELL
		cell.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		cell.add_theme_stylebox_override("hover", _plate_style(0.10))
		cell.add_theme_stylebox_override("pressed", _plate_style(0.2))
		cell.pressed.connect(_t1_cell_click.bind(i))
		_t1_cells.append(cell)
		_body.add_child(cell)
	for index in _t1_pieces.size():
		var piece: Dictionary = _t1_pieces[index]
		var size: Vector2i = piece["size"]
		var art := TextureRect.new()
		art.texture = _mg_texture("MG_WA", int(T1_BLOCK_BY_SHAPE.get(size, 1)))
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_t1_buttons.append(art)
		_body.add_child(art)
	_t1_layout()

## 按 pieces 的格子坐标摆好拼块贴图，并刷新占用表。
func _t1_layout() -> void:
	_t1_occ = []
	_t1_occ.resize(20)
	_t1_occ.fill(0)
	for index in _t1_pieces.size():
		var piece: Dictionary = _t1_pieces[index]
		var cell: Vector2i = piece["cell"]
		var size: Vector2i = piece["size"]
		for dy in size.y:
			for dx in size.x:
				_t1_occ[(cell.y + dy) * 4 + cell.x + dx] = index + 1
		var art: TextureRect = _t1_buttons[index]
		art.position = Vector2(cell) * T1_CELL + Vector2(1, 1)
		art.size = Vector2(size) * T1_CELL - Vector2(2, 2)
		art.modulate = Color(1.12, 1.05, 0.86) if index == _t1_selected else Color(1, 1, 1)

func _t1_cell_click(index: int) -> void:
	if _failed:
		return
	var occupant: int = int(_t1_occ[index])
	if occupant > 0:
		_t1_selected = occupant - 1
		_status.text = "已选中拼块，点它上下左右的空格即可滑过去。"
		_t1_layout()
		return
	if _t1_selected < 0:
		_status.text = "请先点一个拼块。"
		return
	# 空格相对选中块的方向：取两矩形中心的主轴方向。
	var piece: Dictionary = _t1_pieces[_t1_selected]
	var dir := _t1_direction_towards(piece, index)
	if not _t1_can_move(_t1_selected, Vector2i(piece["cell"]), Vector2i(piece["size"]), dir):
		_status.text = "此方向被挡住。"
		return
	_t1_slide(_t1_selected, dir)
	_t1_selected = -1
	_t1_layout()

func _t1_direction_towards(piece: Dictionary, cell_index: int) -> Vector2i:
	var cell: Vector2i = piece["cell"]
	var size: Vector2i = piece["size"]
	var target := Vector2i(cell_index % 4, cell_index / 4)
	var center := Vector2(cell) + Vector2(size) * 0.5
	var delta := Vector2(target) + Vector2(0.5, 0.5) - center
	if absf(delta.x) > absf(delta.y):
		return Vector2i(1 if delta.x > 0.0 else -1, 0)
	return Vector2i(0, 1 if delta.y > 0.0 else -1)

func _t1_slide(index: int, dir: Vector2i) -> void:
	var piece: Dictionary = _t1_pieces[index]
	var cell: Vector2i = piece["cell"]
	var size: Vector2i = piece["size"]
	# 原版 sub_42B464/sub_42C650：一次点击只移动**一格**（与华容道一致）。
	# 旧实现「一路推到顶」会让经典「横刀立马」布局永远无解（无法做出需要的单格腾挪），
	# 已用 BFS 全状态搜索确认：滑到底语义下 20 格华容道不可达胜利格。
	if not _t1_can_move(index, cell, size, dir):
		return
	piece["cell"] = cell + dir
	if index == 0 and piece["cell"] == Vector2i(1, 3):
		_succeed(1)

func _t1_can_move(index: int, cell: Vector2i, size: Vector2i, dir: Vector2i) -> bool:
	var next := cell + dir
	if next.x < 0 or next.y < 0 or next.x + size.x > 4 or next.y + size.y > 5:
		return false
	var owner := index + 1
	for dy in size.y:
		for dx in size.x:
			var probe := next + Vector2i(dx, dy)
			var occupant: int = int(_t1_occ[probe.y * 4 + probe.x])
			if occupant != 0 and occupant != owner:
				return false
	return true

# --- 2 八阵图：将八个数字放入对应阵位 ---
func _build_type2() -> void:
	_title.text = "八 阵 图"
	_hint.text = "先点下方数字，再点上方对应阵位。八阵归位即可破阵。"
	_t2_pool = T2_TARGETS.duplicate()
	var decoys: Array = []
	while decoys.size() < 32:
		var value := randi_range(1, 64)
		if not T2_TARGETS.has(value) and not decoys.has(value):
			decoys.append(value)
	_t2_pool.append_array(decoys)
	_t2_pool.shuffle()
	_t2_used = []
	for i in _t2_pool.size():
		_t2_used.append(false)

	# 上半八角盘 x10..338 / y20..299（画布）：8 个阵位按罗盘八方落在盘面上
	# （北/东北/东/东南/南/西南/西/西北），与背景八卦方位对齐。
	var octagon_center := Vector2(164, 140)
	var octagon_radius := 96.0
	for i in 8:
		var angle := deg_to_rad(float(i) * 45.0)
		var slot_pos := octagon_center + Vector2(sin(angle) * octagon_radius, -cos(angle) * octagon_radius)
		var slot := _button(str(T2_TARGETS[i]), _t2_slot_click.bind(i), 38, 26)
		slot.add_theme_font_size_override("font_size", 13)
		slot.position = slot_pos - Vector2(19, 13)
		_t2_slots.append(slot)
		_body.add_child(slot)

	var label := _label("阵中散落之数", 12, DIM)
	label.position = Vector2(26, 262)
	_body.add_child(label)

	# 下半青色板 x10..512 / y301..468：40 格按 10×4 排布，单格 46×30 + 间距 2 → 478 宽。
	var grid := _grid_body(10, 2)
	grid.position = Vector2(0, 292)
	_t2_grid = grid
	_body.add_child(grid)
	for i in 40:
		var button := _button(str(_t2_pool[i]), _t2_pool_click.bind(i), 46, 30)
		button.add_theme_font_size_override("font_size", 12)
		grid.add_child(button)

func _t2_pool_click(index: int) -> void:
	if _failed or bool(_t2_used[index]):
		return
	_t2_selected = index
	_status.text = "已选「%d」，请点击上方阵位。" % int(_t2_pool[index])
	for i in 40:
		var button: Button = _t2_grid.get_child(i)
		button.modulate = Color(1.25, 1.15, 0.75) if i == index else Color(1, 1, 1)

func _t2_slot_click(slot_index: int) -> void:
	if _failed or _t2_selected < 0:
		_status.text = "请先在下方选择一个数字。"
		return
	if _t2_used[_t2_selected]:
		return
	var value := int(_t2_pool[_t2_selected])
	if value != int(T2_TARGETS[slot_index]):
		_status.text = "阵位「%d」与此数不合。" % int(T2_TARGETS[slot_index])
		return
	_t2_used[_t2_selected] = true
	var pool_button: Button = _t2_grid.get_child(_t2_selected)
	pool_button.text = ""
	pool_button.disabled = true
	pool_button.modulate = Color(1, 1, 1)
	var slot_button: Button = _t2_slots[slot_index]
	slot_button.text = "%d ✓" % int(T2_TARGETS[slot_index])
	slot_button.disabled = true
	_t2_selected = -1
	_t2_placed += 1
	_status.text = "已归位 %d / 8" % _t2_placed
	if _t2_placed >= 8:
		_succeed(1)

# --- 3 十八啦 / 骰子：赌碗内掷四骰，右下三块绿板为注档 ---
func _build_type3() -> void:
	_title.text = "十 八 啦"
	_hint.text = "四骰比点，大者胜。庄家与你各持 3000 文，输光为止。"
	# _body 覆盖赌碗与右下押注区（画布 x41..594 / y146..402），故各控件直接用碗内相对坐标。
	var dealer_label := _label("庄家", 15, Color(0.86, 0.74, 0.5))
	dealer_label.position = Vector2(4, 2)
	_body.add_child(dealer_label)
	var player_label := _label("你", 15, Color(0.78, 0.84, 0.68))
	player_label.position = Vector2(4, 82)
	_body.add_child(player_label)

	var dealer_row := HBoxContainer.new()
	dealer_row.name = "DealerRow"
	dealer_row.position = Vector2(52, 0)
	dealer_row.add_theme_constant_override("separation", 8)
	_body.add_child(dealer_row)
	var player_row := HBoxContainer.new()
	player_row.name = "PlayerRow"
	player_row.position = Vector2(52, 80)
	player_row.add_theme_constant_override("separation", 8)
	_body.add_child(player_row)
	for i in 4:
		var dealer_die := _die_panel()
		dealer_row.add_child(dealer_die)
		var player_die := _die_panel()
		player_row.add_child(player_die)

	var dealer_total := _label("", 15, Color(0.86, 0.74, 0.5))
	dealer_total.name = "DealerTotal"
	dealer_total.position = Vector2(52, 58)
	_body.add_child(dealer_total)
	var player_total := _label("", 15, Color(0.78, 0.84, 0.68))
	player_total.name = "PlayerTotal"
	player_total.position = Vector2(52, 138)
	_body.add_child(player_total)

	var funds := _label("", 13, TEXT)
	funds.name = "Funds"
	funds.position = Vector2(4, 166)
	_body.add_child(funds)
	_refresh_t3_funds()

	# 三块绿押注板 x348..414 / 437..503 / 526..592，y304..339（画布）→ 碗内 (307,158) 起。
	# 三档注码取自 sub_429C20（0 / 500 / 1000）。按钮底色透明，让背景绿板本身充当按钮面。
	_t3_bet_buttons = [
		_button("不 押", _t3_select_bet.bind(0), 66, 35),
		_button("押 500", _t3_select_bet.bind(500), 66, 35),
		_button("押 1000", _t3_select_bet.bind(1000), 66, 35),
	]
	for i in 3:
		var bet: Button = _t3_bet_buttons[i]
		bet.position = Vector2(307 + i * 89, 158)
		bet.add_theme_font_size_override("font_size", 13)
		bet.add_theme_stylebox_override("normal", _plate_style(0.0))
		bet.add_theme_stylebox_override("hover", _plate_style(0.22))
		bet.add_theme_stylebox_override("pressed", _plate_style(0.4))
		bet.add_theme_stylebox_override("disabled", _plate_style(0.0))
		_body.add_child(bet)
	# 底部蓝板 x470..594 / y367..402 是原版的开赌按钮。
	_t3_roll_button = _button("掷 骰", _t3_roll_selected, 124, 35)
	_t3_roll_button.position = Vector2(429, 221)
	_t3_roll_button.add_theme_stylebox_override("normal", _plate_style(0.0))
	_t3_roll_button.add_theme_stylebox_override("hover", _plate_style(0.2))
	_t3_roll_button.add_theme_stylebox_override("pressed", _plate_style(0.36))
	_body.add_child(_t3_roll_button)
	_t3_select_bet(500)

func _t3_select_bet(amount: int) -> void:
	if _failed:
		return
	_t3_bet = amount
	for i in 3:
		var chosen: bool = int([0, 500, 1000][i]) == amount
		_t3_bet_buttons[i].add_theme_stylebox_override("normal", _plate_style(0.16) if chosen else _plate_style(0.0))

func _t3_roll_selected() -> void:
	_t3_roll(_t3_bet)

func _plate_style(alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.94, 0.72, alpha)
	style.border_color = Color(1.0, 0.92, 0.6, alpha * 2.2)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	return style

## 骰面直接用 MG_eighteen 块1 的 6 张 48×53 位图（原版 sub_42A5B0 画的同一套）。
func _die_panel() -> Control:
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(48, 53)
	panel.size = Vector2(48, 53)
	var art := TextureRect.new()
	art.name = "Face"
	art.texture = _dice_face(1)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_SCALE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(art)
	return panel

func _set_dice(row: HBoxContainer, values: Array) -> void:
	for i in mini(4, values.size()):
		var face: TextureRect = row.get_child(i).get_node("Face")
		var tex := _dice_face(int(values[i]))
		if tex != null:
			face.texture = tex

func _t3_roll(bet: int) -> void:
	if _failed:
		return
	if bet > _t3_player_funds:
		_status.text = "银钱不足。"
		return
	for button in _t3_bet_buttons:
		button.disabled = true
	if _t3_roll_button != null:
		_t3_roll_button.disabled = true
	var dealer: Array = []
	var player: Array = []
	for i in 4:
		dealer.append(randi_range(1, 6))
		player.append(randi_range(1, 6))
	_set_dice(_body.get_node("DealerRow"), dealer)
	_set_dice(_body.get_node("PlayerRow"), player)
	var dealer_sum := 0
	var player_sum := 0
	for value in dealer:
		dealer_sum += int(value)
	for value in player:
		player_sum += int(value)
	_body.get_node("DealerTotal").text = "合计 %d" % dealer_sum
	_body.get_node("PlayerTotal").text = "合计 %d" % player_sum
	if player_sum >= dealer_sum:
		_t3_dealer_funds -= bet
		_status.text = "你赢了这一局！"
	else:
		_t3_player_funds -= bet
		_status.text = "庄家赢了这一局。"
	_refresh_t3_funds()
	await get_tree().create_timer(0.9).timeout
	if _failed:
		return
	if _t3_dealer_funds <= 0:
		_body.get_node("DealerTotal").text = "庄家败尽"
		_succeed(1)
		return
	if _t3_player_funds < 500:
		_body.get_node("PlayerTotal").text = "你已无钱可押"
		await get_tree().create_timer(0.8).timeout
		_finish(0)
		return
	if _t3_player_funds < 1000:
		_t3_bet_buttons[2].disabled = true
	# 每局结束重新开放注档，否则首次下注后全部按钮保持禁用、游戏卡死。
	for i in 3:
		var amount: int = [0, 500, 1000][i]
		_t3_bet_buttons[i].disabled = amount > _t3_player_funds
	if _t3_roll_button != null:
		_t3_roll_button.disabled = false

func _refresh_t3_funds() -> void:
	var funds: Label = _body.get_node_or_null("Funds")
	if funds != null:
		funds.text = "你的银钱：%d　　庄家银钱：%d" % [_t3_player_funds, _t3_dealer_funds]

# --- 4 珠子顺序：6 至 1 ---
## MG_Ball 上半浅绿框 x58..289 / y76..306 中间有一道竖绳，正好分成左右两列；
## 与 sub_42DD88 的 12 槽位（左 6 目标 / 右 6 待整理）逐一对应，
## 每列 6 行、单格约 115×38。珠子本体用 MG_BALL.JVG 的 6 张 ~38×36 位图。
const T4_CELL := Vector2(115, 38)

func _build_type4() -> void:
	_title.text = "珠 子 顺 序"
	_hint.text = "把右列珠子按 6、5、4、3、2、1 排入左列；点左列珠子可取回。"
	_t4_pool = T4_TARGETS.duplicate()
	_t4_pool.shuffle()
	for i in 6:
		var target_tile := _tile_control(null, "", T4_CELL, _t4_left_click.bind(i), 18)
		target_tile.position = Vector2(0, float(i) * T4_CELL.y)
		_body.add_child(target_tile)
		_t4_left_buttons.append(target_tile)
	for i in 6:
		var pool_tile := _tile_control(null, "", T4_CELL, _t4_pool_click.bind(i), 18)
		pool_tile.position = Vector2(T4_CELL.x, float(i) * T4_CELL.y)
		_body.add_child(pool_tile)
		_t4_pool_buttons.append(pool_tile)
	_t4_refresh()

func _t4_ball_texture(value: int) -> Texture2D:
	return _mg_texture("MG_BALL", clampi(value, 1, 6) - 1)

## 一颗珠子 = 位图 + 数字，空槽位只留一层淡色格底。
func _t4_set_tile(tile: Control, value: int) -> void:
	var holder: Control = tile
	var art := holder.get_node_or_null("Ball")
	if value > 0:
		if art == null:
			art = TextureRect.new()
			art.name = "Ball"
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			art.mouse_filter = Control.MOUSE_FILTER_IGNORE
			art.position = Vector2(6, 1)
			art.size = Vector2(36, 36)
			holder.add_child(art)
			holder.move_child(art, 0)
		art.texture = _t4_ball_texture(value)
		art.visible = true
		_tile_label(holder).text = str(value)
		_tile_label(holder).position = Vector2(48, 0)
		_tile_label(holder).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_tile_hit(holder).disabled = false
	else:
		if art != null:
			art.visible = false
		_tile_label(holder).text = "·"
		_tile_label(holder).position = Vector2.ZERO
		_tile_label(holder).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tile_hit(holder).disabled = true

func _t4_pool_click(index: int) -> void:
	if _failed:
		return
	var value := int(_t4_pool[index])
	if value <= 0:
		return
	var target := -1
	for i in 6:
		if int(_t4_left[i]) == 0:
			target = i
			break
	if target < 0:
		_status.text = "左侧已满，请先取回一颗珠子。"
		return
	_t4_left[target] = value
	_t4_pool[index] = 0
	_t4_refresh()
	_check_t4()

func _t4_left_click(index: int) -> void:
	if _failed:
		return
	var value := int(_t4_left[index])
	if value <= 0:
		return
	for i in 6:
		if int(_t4_pool[i]) == 0:
			_t4_pool[i] = value
			break
	_t4_left[index] = 0
	_t4_refresh()

func _t4_refresh() -> void:
	for i in 6:
		_t4_set_tile(_t4_left_buttons[i], int(_t4_left[i]))
	for i in 6:
		_t4_set_tile(_t4_pool_buttons[i], int(_t4_pool[i]))

func _check_t4() -> void:
	for i in 6:
		if int(_t4_left[i]) != int(T4_TARGETS[i]):
			return
	_succeed(1)

# --- 5 十六同数：4x4 幻方 ---
func _build_type5() -> void:
	_title.text = "十 六 同 数"
	_hint.text = "交换两格，使每行、每列、两条对角线之和都等于 34。"
	_t5_board = [16, 3, 2, 13, 5, 10, 11, 8, 9, 6, 7, 12, 4, 15, 14, 1]
	for swap in 4:
		var a := randi() % 16
		var b := randi() % 16
		if a == b:
			b = (b + 1) % 16
		var temp: int = _t5_board[a]
		_t5_board[a] = _t5_board[b]
		_t5_board[b] = temp
	if _t5_solved():
		var temp2: int = _t5_board[0]
		_t5_board[0] = _t5_board[15]
		_t5_board[15] = temp2
	# MG_44 白格区 x49..294 / y94..360（246×267）。原版数字牌是 MG_44.JVG 的 1..16 号块
	# （62×67，牌面自带数字），按 4×4 铺满：4×62=248、4×67=268。
	var grid := _grid_body(4, 0)
	grid.position = Vector2(-1, -1)
	_body.add_child(grid)
	for i in 16:
		var tile := _tile_control(_mg_texture("MG_44", int(_t5_board[i]) - 1), "", Vector2(62, 67),
			_t5_click.bind(i), 20)
		tile.name = "Tile%d" % i
		_t5_buttons.append(tile)
		grid.add_child(tile)

func _t5_click(index: int) -> void:
	if _failed:
		return
	if _t5_first < 0:
		_t5_first = index
		_t5_buttons[index].modulate = Color(1.3, 1.15, 0.7)
		_status.text = "已选 %d，再选另一格交换。" % int(_t5_board[index])
		return
	if _t5_first == index:
		_t5_buttons[index].modulate = Color(1, 1, 1)
		_t5_first = -1
		_status.text = ""
		return
	var temp: int = _t5_board[_t5_first]
	_t5_board[_t5_first] = _t5_board[index]
	_t5_board[index] = temp
	_t5_buttons[_t5_first].modulate = Color(1, 1, 1)
	_t5_first = -1
	_t5_refresh()
	if _t5_solved():
		_succeed(1)

func _t5_refresh() -> void:
	for i in 16:
		var art := _t5_buttons[i].get_node_or_null("Art") as TextureRect
		if art != null:
			art.texture = _mg_texture("MG_44", int(_t5_board[i]) - 1)
		# 牌面本身已印数字，只有缺图时才用文字兜底。
		_tile_label(_t5_buttons[i]).text = "" if art != null and art.texture != null else str(_t5_board[i])

func _t5_solved() -> bool:
	for row in 4:
		var total := 0
		for col in 4:
			total += int(_t5_board[row * 4 + col])
		if total != 34:
			return false
	for col in 4:
		var total := 0
		for row in 4:
			total += int(_t5_board[row * 4 + col])
		if total != 34:
			return false
	var main := 0
	var anti := 0
	for i in 4:
		main += int(_t5_board[i * 4 + i])
		anti += int(_t5_board[i * 4 + (3 - i)])
	return main == 34 and anti == 34

# --- 6 旋转拼图：9 格 4 向图块 ---
## 原版 sub_42D3A4：3×3 每格有“图案值 + 旋转方向”。MG_rotate.JVG 共 36 块 = 9 个图案 × 4 个旋转，
## 编号 block = 图案 * 4 + 旋转（已用像素比对：b3 = b0 顺时针 90°，其余同）。胜利 = 全部旋转为 0。
func _build_type6() -> void:
	_title.text = "旋 转 拼 图"
	_hint.text = "左键交换两格，右键旋转一格；令九格都转回正向。"
	_t6_rot = []
	_t6_sym = []
	for i in 9:
		_t6_rot.append(0)
		_t6_sym.append(i)
	for i in 4:
		_t6_rot[randi() % 9] = randi_range(1, 3)
	if _t6_solved():
		_t6_rot[0] = 1
	# MG_rotate 白板 x61..300 / y116..355（240×240）：3×3 每格 80×80，与 80×81 的图块等宽。
	var grid := _grid_body(3, 0)
	grid.position = Vector2.ZERO
	_body.add_child(grid)
	for i in 9:
		var tile := _tile_control(null, "", Vector2(80, 80), _t6_left.bind(i), 18)
		tile.name = "Tile%d" % i
		_tile_hit(tile).gui_input.connect(_t6_gui_input.bind(i))
		_t6_buttons.append(tile)
		grid.add_child(tile)
	_t6_refresh()

func _t6_gui_input(event: InputEvent, index: int) -> void:
	if _failed:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			_t6_rot[index] = (int(_t6_rot[index]) + 1) % 4
			_t6_refresh()
			_check_t6()
			get_viewport().set_input_as_handled()

func _t6_left(index: int) -> void:
	if _failed:
		return
	if _t6_selected < 0:
		_t6_selected = index
		_t6_buttons[index].modulate = Color(1.3, 1.15, 0.7)
		return
	if _t6_selected == index:
		_t6_buttons[index].modulate = Color(1, 1, 1)
		_t6_selected = -1
		return
	var rot: int = _t6_rot[_t6_selected]
	_t6_rot[_t6_selected] = _t6_rot[index]
	_t6_rot[index] = rot
	var sym: int = _t6_sym[_t6_selected]
	_t6_sym[_t6_selected] = _t6_sym[index]
	_t6_sym[index] = sym
	_t6_buttons[_t6_selected].modulate = Color(1, 1, 1)
	_t6_selected = -1
	_t6_refresh()
	_check_t6()

func _t6_refresh() -> void:
	for i in 9:
		var art := _t6_buttons[i].get_node_or_null("Art") as TextureRect
		if art == null:
			continue
		var sym := int(_t6_sym[i])
		var rot := int(_t6_rot[i])
		var tex := _mg_texture("MG_rotate", sym * 4 + rot)
		if tex == null:
			tex = _mg_texture("MG_rotate", sym)
		art.texture = tex
		# 缺图时退回文字方位 + 箭头。
		_tile_label(_t6_buttons[i]).text = "" if tex != null else "%s\n%s" % [
			String(T6_SYMBOLS[sym]), String(T6_ARROWS[rot])]

func _t6_solved() -> bool:
	for value in _t6_rot:
		if int(value) != 0:
			return false
	return true

func _check_t6() -> void:
	if _t6_solved():
		_succeed(1)

# --- 7 龙蛇拼图：4x4 翻面 ---
## 原版 sub_42E414：4×4，值 1..16 与 17..32 互切，点一格翻转自身与上下左右。
## MG_REVERSE.JVG 正是 32 块 58×59：0..15 龙面、16..31 蛇面，故画面直接拼原图。
func _build_type7() -> void:
	_title.text = "龙 蛇 拼 图"
	_hint.text = "点击一格会翻转自身与上下左右。令十六格全为龙或全为蛇。"
	_t7_side = []
	for i in 16:
		_t7_side.append(0)
	for flip in 3:
		_t7_flip(randi() % 16, false)
	if _t7_uniform() != 0:
		_t7_flip(randi() % 16, false)
	# MG_reverse 白格区 x62..293 / y125..355（231×230）：4×4 每格 57×57。
	var grid := _grid_body(4, 0)
	grid.position = Vector2.ZERO
	_body.add_child(grid)
	for i in 16:
		var tile := _tile_control(null, "", Vector2(57, 57), _t7_click.bind(i), 20)
		tile.name = "Tile%d" % i
		_t7_buttons.append(tile)
		grid.add_child(tile)
	_t7_refresh()

func _t7_flip(index: int, check: bool = true) -> void:
	var x := index % 4
	var y := index / 4
	var cells: Array = [index]
	if x > 0:
		cells.append(index - 1)
	if x < 3:
		cells.append(index + 1)
	if y > 0:
		cells.append(index - 4)
	if y < 3:
		cells.append(index + 4)
	for cell in cells:
		_t7_side[cell] = 1 - int(_t7_side[cell])
	if check:
		_t7_refresh()
		var uniform := _t7_uniform()
		if uniform == 1:
			_succeed(1)
		elif uniform == 2:
			_succeed(2)

func _t7_uniform() -> int:
	var first: int = _t7_side[0]
	for value in _t7_side:
		if int(value) != first:
			return 0
	return 1 if first == 0 else 2

func _t7_click(index: int) -> void:
	if _failed:
		return
	_t7_flip(index)

func _t7_refresh() -> void:
	for i in 16:
		var dragon := int(_t7_side[i]) == 0
		var art := _t7_buttons[i].get_node_or_null("Art") as TextureRect
		# 0..15 = 龙面，16..31 = 蛇面：同一块图的正反两面。
		var tex := _mg_texture("MG_REVERSE", i + (0 if dragon else 16))
		if art != null:
			art.texture = tex
		# 缺图时退回「龍 / 蛇」字。
		_tile_label(_t7_buttons[i]).text = "" if tex != null else ("龍" if dragon else "蛇")