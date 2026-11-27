extends Node
## 固定原版卦石表、320 种放置组合及真实 Main 鼠标交互。

const MAIN := preload("res://app/main/Main.tscn")
const POOL := [
	7, 8, 9, 10, 11, 12, 13, 14, 63, 64,
	21, 22, 23, 24, 25, 26, 27, 28, 65, 66,
	35, 36, 37, 38, 39, 40, 41, 42, 67, 68,
	49, 50, 51, 52, 53, 54, 55, 56, 69, 70,
]
const SHAPES := [8, 9, 12, 14, 7, 11, 13, 10]
const TARGETS := [64, 37, 26, 28, 7, 39, 55, 52]
var _checks := 0
var _errors := 0
var _main: Node
var _pilot: Node
var _ui: MinigameUI
var _board: Control
var _root := ""

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MINIGAME_EIGHT_ORIGINAL FAIL ", description)

func _frames(count := 4) -> void:
	for frame in count:
		await get_tree().process_frame

func _reset() -> void:
	_board._t2_pool = POOL.duplicate()
	_board._t2_slots = [0, 0, 0, 0, 0, 0, 0, 0]
	_board._t2_selected = -1
	_board._t2_placed = 0
	_board.queue_redraw()

func _conserved() -> bool:
	var values: Array = []
	for value: int in _board._t2_pool + _board._t2_slots:
		if value > 0:
			values.append(value)
	if _board._t2_selected > 0:
		values.append(_board._t2_selected)
	values.sort()
	var expected := POOL.duplicate()
	expected.sort()
	return values == expected

func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _pilot._execute({"op": "click", "x": point.x, "y": point.y, "button": button})
	await _frames(2)

func _capture(label: String, check_pool := false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(_root.path_join(label + ".png")) == OK, "save " + label)
	if not check_pool:
		return
	var scale_factor := Vector2(image.get_size()) / get_viewport().get_visible_rect().size
	var manifest: Dictionary = Assets.load_json("jvg/MG_EIGHT/manifest.json")
	for index in POOL.size():
		var frame_index: int = POOL[index] - 1
		var source: Dictionary = manifest.blocks[frame_index / 14].frames[frame_index % 14]
		var texture := Assets.load_texture("jvg/MG_EIGHT/" + String(source.png))
		var pixels := texture.get_image()
		var origin: Vector2 = _board._pool_origin(index) + Vector2(source.x_off, source.y_off)
		var samples := 0
		var max_error := 0.0
		for y in pixels.get_height():
			for x in pixels.get_width():
				var color := pixels.get_pixel(x, y)
				if color.a < 0.999:
					continue
				var rendered := image.get_pixelv(Vector2i((origin + Vector2(x + 0.5, y + 0.5)) * scale_factor))
				max_error = maxf(max_error, absf(color.r - rendered.r))
				max_error = maxf(max_error, absf(color.g - rendered.g))
				max_error = maxf(max_error, absf(color.b - rendered.b))
				samples += 1
		_check(samples > 100 and max_error < 0.02,
			"original pool sprite and anchor %d samples=%d error=%f" % [index, samples, max_error])

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = OS.get_environment("SANGUO_SAVE_ROOT")
	if _root.is_empty() or _root.contains("/full_story_20261117/"):
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", _root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	await _frames(12)
	_main.title_screen.hide()
	_main.current_map.set_process(false)
	_main.game_cursor.set_shown(false)
	_pilot = _main.diagnostics.get_node("StoryPilot")
	_ui = _main.get_node("%Minigame")
	_ui.open(2)
	await _frames()
	_board = _ui.get_active_board()
	_check(_board._t2_pool == POOL, "fixed original 40 stones")
	_check(_board._t2_slots == [0, 0, 0, 0, 0, 0, 0, 0], "eight empty original slots")
	_check(_board._frames.size() == 71, "all 70 original stones and exit frame load")
	_check(_board.get_global_rect() == Rect2(0, 0, 640, 480), "original full screen board")
	_check(not _ui._title.visible and not _ui._close_button.visible, "shared decoration hidden")
	await _capture("eight_initial", true)

	for value: int in POOL:
		for slot in 8:
			_reset()
			_board._t2_pool_click(POOL.find(value))
			_check(_board._t2_selected == value and _conserved(), "pick stone %d" % value)
			_board._t2_slot_click(slot)
			var shape := (value - 1) % 14 + 1
			var allowed: bool = shape == SHAPES[slot]
			# The fifth family wraps from southern 63 back through northern 64.
			if value >= 63:
				allowed = [64, 65, 68, 70, 63, 67, 69, 66][slot] == value
			_check((_board._t2_slots[slot] == value) == allowed,
				"original allowed table stone=%d slot=%d" % [value, slot])
			_check(_board._t2_selected == -1 and _conserved(), "placement conserves stones")

	_reset()
	await _click(Vector2(87, 325))
	await _click(Vector2(174, 73))
	_check(_board._t2_slots[0] == 8 and _board._t2_placed == 1, "mouse places a nonwinning color")
	await _click(Vector2(87, 363))
	await _click(Vector2(174, 73))
	_check(_board._t2_slots[0] == 22 and _board._t2_selected == 8 and _conserved(),
		"occupied slot swaps and holds previous stone")
	await _capture("eight_swap")
	await _click(Vector2(600, 300), MOUSE_BUTTON_RIGHT)
	_check(_ui.visible and _board._t2_selected == -1 and _board._t2_pool[1] == 8,
		"right click returns held stone and keeps game open")
	await _click(Vector2(174, 73))
	_check(_board._t2_slots[0] == 0 and _board._t2_pool[11] == 22 and _conserved(),
		"empty handed slot click returns stone to original pool cell")
	await _click(Vector2(37, 325))
	await _click(Vector2(174, 73))
	_check(_board._t2_slots[0] == 0 and _board._t2_pool[0] == 7 and _conserved(),
		"wrong shape returns to original cell")
	await _click(Vector2(87, 325))
	await _click(Vector2(37, 325))
	_check(_board._t2_selected == 7 and _board._t2_pool[1] == 8 and _conserved(),
		"selecting another pool cell first returns previous held stone")
	await _click(Vector2(600, 300), MOUSE_BUTTON_RIGHT)
	_reset()
	for slot in 8:
		var value: int = SHAPES[slot]
		_board._t2_pool_click(POOL.find(value))
		_board._t2_slot_click(slot)
	_check(_board._t2_placed == 8 and not _board._failed and _ui.visible,
		"eight valid shapes with wrong colors do not win")
	_reset()
	for slot in 8:
		var index := POOL.find(TARGETS[slot])
		await _click(_board._pool_origin(index) + Vector2(22, 19))
		await _click(_board._slot_origin(slot) + Vector2(22, 19))
	_check(_board._t2_slots == TARGETS and _board._failed, "exact original solution wins through mouse input")
	await _capture("eight_solved")
	await get_tree().create_timer(0.8).timeout
	_check(not _ui.visible and _ui._result == 1, "success returns one to real Main")
	_ui.open(1)
	await _frames()
	_check(_ui._title.visible and _ui._close_button.visible and _ui._panel.self_modulate.a == 1.0,
		"other minigames restore their shared layout")
	_ui._on_close()
	_ui.open(2)
	await _frames()
	_board = _ui.get_active_board()
	_check(_board._t2_pool == POOL and _board._t2_placed == 0, "reopening resets original fixed pool")
	await _click(Vector2(558, 432))
	_check(not _ui.visible and _ui._result == 0, "original exit hitbox cancels")
	_main.queue_free()
	await _frames()
	await Audio.shutdown()
	print("MINIGAME_EIGHT_ORIGINAL ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)
