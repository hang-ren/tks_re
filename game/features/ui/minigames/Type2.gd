extends "res://features/ui/minigames/MinigameBoard.gd"
## 原版 428F40/429AFC 的卦石取放，常量来自 game_restored.exe 4EA41C..4EA694。

const T2_TARGETS := [64, 37, 26, 28, 7, 39, 55, 52]
const T2_POOL := [
	7, 8, 9, 10, 11, 12, 13, 14, 63, 64,
	21, 22, 23, 24, 25, 26, 27, 28, 65, 66,
	35, 36, 37, 38, 39, 40, 41, 42, 67, 68,
	49, 50, 51, 52, 53, 54, 55, 56, 69, 70,
]
const T2_ALLOWED := [
	[8, 9, 12, 14, 7, 11, 13, 10],
	[22, 23, 26, 28, 21, 25, 27, 24],
	[36, 37, 40, 42, 35, 39, 41, 38],
	[50, 51, 54, 56, 49, 53, 55, 52],
	[64, 65, 68, 70, 63, 67, 69, 66],
]
const SLOT_X := [152, 206, 228, 207, 153, 98, 75, 96]
const SLOT_Y := [54, 79, 135, 189, 215, 190, 135, 79]
const POOL_X := [15, 65, 115, 166, 214, 266, 315, 364, 414, 463]
const POOL_Y := [306, 344, 386, 427]
const HIT_SIZE := Vector2(44, 38)
const EXIT_RECT := Rect2(526, 413, 71, 38)
## 293F0 的 0x24E 是换行右边界，说明字符串实际位于 4EA2CC。
const HELP_TEXT := "  誤入八陣圖的陸遜被久困於此，唯有將正確的卦石放到正確的方位上，才能破解迷陣、救出陸遜。蜀國軍師諸葛孔明深明此道，可以提供極大的助益。  卦石有八種造型（八卦）、五種顏色（五行），你必須找出其中八個正確的卦石，安置到正確的位置上。只要先點一下下方的卦石，再點一下想放到的位置，就能放置卦石了。在已放置卦石的位置點一下，則可以取下卦石。"

var _t2_pool: Array = []
var _t2_slots: Array = []
var _t2_selected := -1
var _t2_placed := 0
var _frames: Array[Dictionary] = []
var _mouse := Vector2(-1, -1)

func initialize() -> void:
	title_text = "八陣圖"
	hint_text = ""
	_t2_pool = T2_POOL.duplicate()
	_t2_slots.assign([0, 0, 0, 0, 0, 0, 0, 0])
	var manifest: Dictionary = Assets.load_json("jvg/MG_EIGHT/manifest.json")
	for block: Dictionary in manifest.get("blocks", []):
		for frame: Dictionary in block.get("frames", []):
			_frames.append({
				"texture": Assets.load_texture("jvg/MG_EIGHT/" + String(frame.png)),
				"offset": Vector2(frame.x_off, frame.y_off),
			})
	mouse_exited.connect(func() -> void:
		_mouse = Vector2(-1, -1)
		queue_redraw())
	queue_redraw()

func _slot_origin(index: int) -> Vector2:
	return Vector2(SLOT_X[index], SLOT_Y[index])

func _pool_origin(index: int) -> Vector2:
	return Vector2(POOL_X[index % 10], POOL_Y[index / 10])

func _accepts(slot: int, value: int) -> bool:
	for family: Array in T2_ALLOWED:
		if int(family[slot]) == value:
			return true
	return false

func _t2_return() -> void:
	if _t2_selected < 1:
		_t2_selected = -1
		return
	var index := T2_POOL.find(_t2_selected)
	if index >= 0 and int(_t2_pool[index]) == 0:
		_t2_pool[index] = _t2_selected
		_t2_selected = -1

func _t2_pool_click(index: int) -> void:
	if _failed or index < 0 or index >= _t2_pool.size():
		return
	_t2_return()
	_t2_selected = int(_t2_pool[index])
	_t2_pool[index] = 0
	queue_redraw()

func _t2_slot_click(slot_index: int) -> void:
	if _failed or slot_index < 0 or slot_index >= _t2_slots.size():
		return
	var previous := int(_t2_slots[slot_index])
	if _t2_selected < 1:
		_t2_selected = previous
		_t2_slots[slot_index] = 0
		_t2_return()
	elif _accepts(slot_index, _t2_selected):
		_t2_slots[slot_index] = _t2_selected
		_t2_selected = previous if previous != 0 else -1
	else:
		_t2_return()
	_t2_placed = 0
	for value: int in _t2_slots:
		if value != 0:
			_t2_placed += 1
	queue_redraw()
	if _t2_slots == T2_TARGETS:
		succeed(1)

func _gui_input(event: InputEvent) -> void:
	if _failed:
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		_mouse = event.position
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_t2_return()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if EXIT_RECT.has_point(_mouse):
				finish(0)
			else:
				for index in 8:
					if Rect2(_slot_origin(index), HIT_SIZE).has_point(_mouse):
						_t2_slot_click(index)
						accept_event()
						return
				for index in 40:
					if Rect2(_pool_origin(index), HIT_SIZE).has_point(_mouse):
						_t2_pool_click(index)
						accept_event()
						return
		queue_redraw()
		accept_event()

func _slot_frame(value: int) -> int:
	var local_value := (value - 1) % 14 + 1
	match local_value:
		9: return value - 8
		12: return value - 7
		14: return value - 14
		11, 13: return value - 9
		10: return value - 7
	return value - 1

func _draw_frame(frame: int, origin: Vector2) -> void:
	if frame >= 0 and frame < _frames.size():
		var record: Dictionary = _frames[frame]
		draw_texture(record.texture, origin + Vector2(record.offset))

func _draw() -> void:
	for index in _t2_slots.size():
		var value := int(_t2_slots[index])
		if value > 0:
			_draw_frame(_slot_frame(value), _slot_origin(index))
	for index in _t2_pool.size():
		var value := int(_t2_pool[index])
		if value > 0:
			_draw_frame(value - 1, _pool_origin(index))
	MenuFont.draw_wrapped(self, HELP_TEXT, 346, 62, 244, 16, MenuFont.palette(0))
	for index in 8:
		var rect := Rect2(_slot_origin(index), HIT_SIZE)
		if rect.has_point(_mouse):
			draw_rect(rect, Color.WHITE, false, 1.0)
	for index in 40:
		var rect := Rect2(_pool_origin(index), HIT_SIZE)
		if rect.has_point(_mouse):
			draw_rect(rect, Color.WHITE, false, 1.0)
	if EXIT_RECT.has_point(_mouse):
		_draw_frame(70, Vector2(528, 415))
	MenuFont.draw(self, "離開", 537, 421, 16, MenuFont.palette(0))
	if _t2_selected > 0 and Rect2(Vector2.ZERO, size).has_point(_mouse):
		_draw_frame(_t2_selected - 1, _mouse)
