extends "res://features/ui/minigames/MinigameBoard.gd"
## 珠子顺序，原版6至1双列12槽。
## 原版 sub_42DD88 十二槽，MG_Ball.gxp 浅绿框58..289/76..306，双列每格115×38。

const T4_TARGETS := [6, 5, 4, 3, 2, 1]
const T4_CELL := Vector2(115, 38)

var _t4_left: Array = [0, 0, 0, 0, 0, 0]
var _t4_pool: Array = []
var _t4_left_buttons: Array = []
var _t4_pool_buttons: Array = []

func initialize() -> void:
	title_text = "珠 子 顺 序"
	hint_text = "把右列珠子按 6、5、4、3、2、1 排入左列；点左列珠子可取回。"
	_t4_pool = T4_TARGETS.duplicate()
	_t4_pool.shuffle()
	for i in 6:
		var target_tile := get_node("T4LeftButtons%d" % i) as Control
		_tile_hit(target_tile).pressed.connect(_t4_left_click.bind(i))
		_t4_left_buttons.append(target_tile)
	for i in 6:
		var pool_tile := get_node("T4PoolButtons%d" % i) as Control
		_tile_hit(pool_tile).pressed.connect(_t4_pool_click.bind(i))
		_t4_pool_buttons.append(pool_tile)
	_t4_refresh()

func _t4_ball_texture(value: int) -> Texture2D:
	return _mg_texture("MG_BALL", clampi(value, 1, 6) - 1)

func _t4_set_tile(tile: Control, value: int) -> void:
	var holder: Control = tile
	var art := holder.get_node("Ball") as TextureRect
	if value > 0:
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
		status_text = "左侧已满，请先取回一颗珠子。"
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
	succeed(1)
