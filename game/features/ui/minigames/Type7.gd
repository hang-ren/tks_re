extends "res://features/ui/minigames/MinigameBoard.gd"
## 龙蛇拼图，原版自身与四邻格翻面。
## 原版 sub_42E414，MG_REVERSE.JVG 0..15龙面/16..31蛇面，点自身和四邻格。

var _t7_side: Array = []
var _t7_buttons: Array = []

func initialize() -> void:
	title_text = "龙 蛇 拼 图"
	hint_text = "点击一格会翻转自身与上下左右。令十六格全为龙或全为蛇。"
	_t7_side = []
	for i in 16:
		_t7_side.append(0)
	for flip in 3:
		_t7_flip(randi() % 16, false)
	if _t7_uniform() != 0:
		_t7_flip(randi() % 16, false)
	var grid := get_node("GridContainer1") as GridContainer
	for i in 16:
		var tile := grid.get_node("T7Buttons%d" % i) as Control
		_tile_hit(tile).pressed.connect(_t7_click.bind(i))
		_t7_buttons.append(tile)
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
			succeed(1)
		elif uniform == 2:
			succeed(2)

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
