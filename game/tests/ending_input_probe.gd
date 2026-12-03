extends Node

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _main: Node
var _ending: EndingScreen

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SAVE_ROOT", "/tmp/sanguo_ending_input_probe")
	DirAccess.make_dir_recursive_absolute("/tmp/sanguo_ending_input_probe")
	OS.set_environment("SANGUO_TOUCH", "1")
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	_main = MAIN.instantiate()
	add_child(_main)
	for _frame in 8:
		await get_tree().process_frame
	_main.current_map._abort_scripts_and_walks()
	_main.current_map.set_process(false)
	_ending = _main.ending_ui
	_show_text_page()
	await _test_gamepad()
	await _test_touch()
	await _test_keyboard_and_video_wait()
	_ending.hide()
	print("ENDING_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("ENDING_INPUT FAIL ", description)

func _show_text_page() -> void:
	_ending._ending_id = 1
	_ending._closing = false
	_ending._waiting_video = false
	_ending._page_index = 0
	_ending._line_index = 0
	_ending._text_id = int(EndingScreen.ENDING_PAGES[1]["first_text"])
	_ending.show()
	_ending.queue_redraw()

func _test_gamepad() -> void:
	var before := int(_ending._text_id)
	await _tap_joy(JOY_BUTTON_A)
	_check(_ending._text_id == before + 1, "A advances the ending text")
	before = int(_ending._text_id)
	await _tap_joy(JOY_BUTTON_B)
	_check(_ending._text_id == before, "B does not advance the ending text")

func _test_touch() -> void:
	_check(_main.touch_controls.visible, "touch controls are enabled")
	_check(not _main.touch_controls._toolbar.visible,
		"the touch toolbar stays hidden on the ending page")
	var before := int(_ending._text_id)
	await _tap_screen(Vector2(320, 240))
	_check(_ending._text_id == before + 1, "one touch advances exactly one ending line")
	_main.touch_controls.set_process_input(false)
	before = int(_ending._text_id)
	await _tap_screen(Vector2(320, 240))
	_check(_ending._text_id == before + 1,
		"the ending page handles a touch even without the touch-control bridge")
	_main.touch_controls.set_process_input(true)

func _test_keyboard_and_video_wait() -> void:
	var before := int(_ending._text_id)
	await _tap_key(KEY_ENTER)
	_check(_ending._text_id == before, "keyboard Enter keeps the original ending behavior")
	_ending._waiting_video = true
	before = int(_ending._text_id)
	await _tap_joy(JOY_BUTTON_A)
	await _tap_screen(Vector2(320, 240))
	_check(_ending._text_id == before, "ending text ignores input while the video is waiting")
	_ending._waiting_video = false

func _tap_joy(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await get_tree().process_frame

func _tap_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
	await get_tree().process_frame

func _tap_screen(position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = position
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await get_tree().process_frame
