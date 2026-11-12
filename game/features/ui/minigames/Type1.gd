extends "res://features/ui/minigames/MinigameBoard.gd"
## 铁笼机关，原版 MG_WA 格宽62、格高67；保留每次点击只滑动一格的规则。
## 原版 sub_42AC40，MG_WA.JVG 62×67 图块；MG_WA.gxp 框内36..297/66..407，缺口107..234。

const T1_CELL := Vector2(62, 67)
## 棋盘左上角在画布上的绝对位置：内区 36..297/66..407 扣掉 248×335 后各留 7/3.5 的居中余量。
const T1_ORIGIN := Vector2(43, 69)
const T1_BLOCK_BY_SHAPE := {
	Vector2i(1, 1): 1,
	Vector2i(2, 1): 2,
	Vector2i(1, 2): 0,
	Vector2i(2, 2): 3,
}

var _t1_pieces: Array = []
var _t1_occ: Array = []
var _t1_cells: Array = []
var _t1_buttons: Array = []
var _t1_selected := -1

func initialize() -> void:
	title_text = "铁 笼 机 关"
	hint_text = "点拼块选中，再点该方向上的空格；把红色大块挪到笼底缺口。"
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
	for i in 20:
		var cell := get_node("T1Cells%d" % i) as Button
		cell.pressed.connect(_t1_cell_click.bind(i))
		_t1_cells.append(cell)
	for index in _t1_pieces.size():
		var piece: Dictionary = _t1_pieces[index]
		var size: Vector2i = piece["size"]
		var art := get_node("T1Buttons%d" % index) as TextureRect
		art.texture = _mg_texture("MG_WA", int(T1_BLOCK_BY_SHAPE.get(size, 1)))
		_t1_buttons.append(art)
	_t1_layout()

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
		status_text = "已选中拼块，点它上下左右的空格即可滑过去。"
		_t1_layout()
		return
	if _t1_selected < 0:
		status_text = "请先点一个拼块。"
		return
	# 空格相对选中块的方向：取两矩形中心的主轴方向。
	var piece: Dictionary = _t1_pieces[_t1_selected]
	var dir := _t1_direction_towards(piece, index)
	if not _t1_can_move(_t1_selected, Vector2i(piece["cell"]), Vector2i(piece["size"]), dir):
		status_text = "此方向被挡住。"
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
		succeed(1)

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
