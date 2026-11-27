extends Node

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const VM_SCENE: PackedScene = preload("res://features/story/script_runtime/ScriptVM.tscn")
const TEST_DEFINE_ID := 2147000003
const TEST_FLAG_ID := 65425

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "6")
	OS.set_environment("SANGUO_X", "290")
	OS.set_environment("SANGUO_Y", "576")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	for ending_id in [1, 2, 0]:
		var main: Node = MAIN_SCENE.instantiate()
		add_child(main)
		var map: MapScene
		for _frame in 120:
			map = main.get("current_map") as MapScene
			if map != null and map.player != null:
				break
			await get_tree().process_frame
		_check("main_scene_loads", map != null and map.player != null, true)
		if map != null and map.player != null:
			await _run_ending(main, map, ending_id)
		GameState.set_active_map(null)
		main.queue_free()
		for _frame in 3:
			await get_tree().process_frame
	print("MAIN_ENDING_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_ending(main: Node, map: MapScene, ending_id: int) -> void:
	map._abort_scripts_and_walks()
	map.set_process(false)
	for _frame in 3:
		await get_tree().process_frame

	var old_flag := GameState.get_flag(TEST_FLAG_ID)
	var old_define: Dictionary = GameData.defines[TEST_DEFINE_ID].duplicate(true) \
		if GameData.defines.has(TEST_DEFINE_ID) else {}
	GameState.set_flag(TEST_FLAG_ID, 0)
	GameState.ending_result_code = 0
	GameData.defines[TEST_DEFINE_ID] = {
		"id": TEST_DEFINE_ID,
		"body": "TheEnd(%d)\nAddFlag(%d,1)" % [ending_id, TEST_FLAG_ID],
	}
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

	var ending: EndingScreen = main.get("ending_ui") as EndingScreen
	var title: TitleScreen = main.get("title_screen") as TitleScreen
	ending.get("_video").speed_scale = 64.0
	var vm: ScriptVM = VM_SCENE.instantiate()
	map.add_child(vm)
	vm.setup(map, null, null, null, null, null, ending)
	vm.owner_entity_id = map.player.entity_id
	var state := {"done": false, "returns": 0, "pc": -1, "saved_pc": -2,
		"result": 0}
	vm.dispatch_returned.connect(func() -> void:
		state.returns += 1
	)
	var run_script := func() -> void:
		await vm.run(TEST_DEFINE_ID, map.player.entity_id, 0, 7)
		state.pc = vm.script_pc
		state.saved_pc = vm.script_saved_pc
		state.result = vm.dispatch_result
		state.done = true
	run_script.call()

	_check("the_end_sets_result_code", GameState.ending_result_code, 100 + ending_id)
	_check("the_end_holds_current_pc", vm.script_pc, 0)
	_check("the_end_preserves_saved_pc", vm.script_saved_pc, 7)
	_check("the_end_waits_for_ui", state.done, false)
	_check("the_end_skips_following_command", GameState.get_flag(TEST_FLAG_ID), 0)
	_check("the_end_video_is_visible", ending.modulate.a, 1.0)
	map._update_walk_cursor(0.0)
	_check("the_end_uses_original_cursor", main.game_cursor.block, 10)
	_check("the_end_shows_cursor", main.game_cursor.shown, true)
	await _mouse(MOUSE_BUTTON_LEFT)
	_check("the_end_video_wait_survives_mouse_input", state.done, false)

	var started_at := Time.get_ticks_msec()
	while not state.done and (ending.get("_bg").texture == null or ending._waiting_video) \
			and Time.get_ticks_msec() - started_at < 20000:
		await get_tree().process_frame
	if ending_id == 0:
		_check("general_ending_returns_after_video", state.done, true)
		_check("general_ending_has_no_character_art", ending._bg.texture == null, true)
		if not state.done:
			ending._close()
	else:
		_check("the_end_loads_ending_art", ending._bg.texture != null, true)
		_check("the_end_shows_real_ending_ui", ending.visible, true)
		_check("the_end_has_not_returned_to_title", not title.visible, true)
		var counts: Array = [2, 1, 2, 4] if ending_id == 1 else [1, 5, 4, 3]
		var first_image := 0 if ending_id == 1 else 4
		var text_id := 28727 if ending_id == 1 else 28714
		for page in 4:
			for line in int(counts[page]):
				_check("ending_%d_page_%d_image" % [ending_id, page],
					ending._bg.texture == Assets.load_texture(
						"gxp/%02d.png" % (first_image + page)), true)
				_check("ending_%d_text_%d" % [ending_id, text_id],
					ending.get("_text_id"), text_id)
				var plain := GameData.segments_plain_text(GameData.display_segments(text_id))
				_check("ending_text_resolves_player_name",
					not plain.is_empty() and not plain.contains(String.chr(29)), true)
				await _mouse(MOUSE_BUTTON_RIGHT)
				_check("ending_right_click_preserves_line", ending.get("_text_id"), text_id)
				for keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
					await _key(keycode)
					_check("ending_keyboard_preserves_line", ending.get("_text_id"), text_id)
				if line == 0:
					await _capture_ending_screenshot(ending, ending_id, page)
				await _mouse(MOUSE_BUTTON_LEFT)
				text_id += 1
		if not state.done:
			ending._close()
	for _frame in 120:
		if state.done and main.get("current_map") == null and title.visible:
			break
		await get_tree().process_frame
	_check("the_end_returns_to_title", title.visible, true)
	_check("the_end_unmounts_map", main.get("current_map") == null, true)
	_check("the_end_hides_screen", not ending.visible, true)
	_check("the_end_restores_system_cursor", main.game_cursor.active, false)
	_check("the_end_finishes_vm_once", state.done and state.returns == 1, true)
	_check("the_end_returns_negative", state.result, -1)
	_check("the_end_keeps_current_pc", state.pc, 0)
	_check("the_end_keeps_saved_pc", state.saved_pc, 7)
	_check("the_end_keeps_result_code_after_close", GameState.ending_result_code, 100 + ending_id)
	_check("the_end_never_runs_following_command", GameState.get_flag(TEST_FLAG_ID), 0)

	GameState.set_flag(TEST_FLAG_ID, old_flag)
	if old_define.is_empty():
		GameData.defines.erase(TEST_DEFINE_ID)
	else:
		GameData.defines[TEST_DEFINE_ID] = old_define
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

func _mouse(button: MouseButton) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = Vector2(320, 240)
		event.global_position = event.position
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame

func _key(keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame

func _capture_ending_screenshot(ending: EndingScreen, ending_id: int, page: int) -> void:
	var path := OS.get_environment("SANGUO_MAIN_ENDING_SHOT")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	path = "%s.end%d.page%d.png" % [path.get_basename(), ending_id, page]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var image := get_viewport().get_texture().get_image()
	_check("the_end_screenshot_saved", image.save_png(path) == OK, true)
	image.resize(640, 480, Image.INTERPOLATE_NEAREST)
	var background := ending._bg.texture.get_image()
	var caption_pixels := 0
	for y in range(340, 436):
		for x in range(33, 607):
			var actual := image.get_pixel(x, y)
			var original := background.get_pixel(x, y)
			if absf(actual.r - original.r) + absf(actual.g - original.g) \
					+ absf(actual.b - original.b) > 0.2:
				caption_pixels += 1
	_check("the_end_caption_is_rendered", caption_pixels > 100, true)

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s: got %s, expected %s" % [label, actual, expected])
