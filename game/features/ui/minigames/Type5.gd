extends "res://features/ui/minigames/MinigameBoard.gd"
## 十六同数，原版4×4幻方。
## MG_44.JVG 1..16牌面62×67；白格区画布49..294/94..360，按4×4铺满。

var _t5_board: Array = []
var _t5_buttons: Array = []
var _t5_first := -1

func initialize() -> void:
	title_text = "十 六 同 数"
	hint_text = "交换两格，使每行、每列、两条对角线之和都等于 34。"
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
	var grid := get_node("GridContainer1") as GridContainer
	for i in 16:
		var tile := grid.get_node("T5Buttons%d" % i) as Control
		_tile_hit(tile).pressed.connect(_t5_click.bind(i))
		_t5_buttons.append(tile)
		(tile.get_node("Art") as TextureRect).texture = _mg_texture("MG_44", int(_t5_board[i]) - 1)

func _t5_click(index: int) -> void:
	if _failed:
		return
	if _t5_first < 0:
		_t5_first = index
		_t5_buttons[index].modulate = Color(1.3, 1.15, 0.7)
		status_text = "已选 %d，再选另一格交换。" % int(_t5_board[index])
		return
	if _t5_first == index:
		_t5_buttons[index].modulate = Color(1, 1, 1)
		_t5_first = -1
		status_text = ""
		return
	var temp: int = _t5_board[_t5_first]
	_t5_board[_t5_first] = _t5_board[index]
	_t5_board[index] = temp
	_t5_buttons[_t5_first].modulate = Color(1, 1, 1)
	_t5_first = -1
	_t5_refresh()
	if _t5_solved():
		succeed(1)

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
