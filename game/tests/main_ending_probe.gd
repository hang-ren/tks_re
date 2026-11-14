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
		await _run_ending(main, map)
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

func _run_ending(main: Node, map: MapScene) -> void:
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
		"body": "TheEnd(2)\nAddFlag(%d,1)" % TEST_FLAG_ID,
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

	_check("the_end_sets_result_code", GameState.ending_result_code, 102)
	_check("the_end_holds_current_pc", vm.script_pc, 0)
	_check("the_end_preserves_saved_pc", vm.script_saved_pc, 7)
	_check("the_end_waits_for_ui", state.done, false)
	_check("the_end_skips_following_command", GameState.get_flag(TEST_FLAG_ID), 0)

	var started_at := Time.get_ticks_msec()
	while ending.get("_bg").texture == null \
			and Time.get_ticks_msec() - started_at < 20000:
		await get_tree().process_frame
	_check("the_end_loads_ending_art", ending.get("_bg").texture != null, true)
	_check("the_end_shows_real_ending_ui", ending.visible, true)
	_check("the_end_selects_ending_two",
		ending.get("_bg").texture == Assets.load_texture("gxp/05.png"), true)
	if ending.get("_bg").texture != null:
		await get_tree().create_timer(0.95).timeout
		_capture_ending_screenshot()
	_check("the_end_has_return_button", ending.get("_button").visible, true)
	_check("the_end_has_not_returned_to_title", not title.visible, true)

	var close_button: Button = ending.get("_button")
	close_button.emit_signal("pressed")
	for _frame in 120:
		if state.done and main.get("current_map") == null and title.visible:
			break
		await get_tree().process_frame
	_check("the_end_returns_to_title", title.visible, true)
	_check("the_end_unmounts_map", main.get("current_map") == null, true)
	_check("the_end_hides_screen", not ending.visible, true)
	_check("the_end_finishes_vm_once", state.done and state.returns == 1, true)
	_check("the_end_returns_negative", state.result, -1)
	_check("the_end_keeps_current_pc", state.pc, 0)
	_check("the_end_keeps_saved_pc", state.saved_pc, 7)
	_check("the_end_keeps_result_code_after_close", GameState.ending_result_code, 102)
	_check("the_end_never_runs_following_command", GameState.get_flag(TEST_FLAG_ID), 0)

	GameState.set_flag(TEST_FLAG_ID, old_flag)
	if old_define.is_empty():
		GameData.defines.erase(TEST_DEFINE_ID)
	else:
		GameData.defines[TEST_DEFINE_ID] = old_define
	ScriptVM._ast_cache.erase(TEST_DEFINE_ID)

func _capture_ending_screenshot() -> void:
	var path := OS.get_environment("SANGUO_MAIN_ENDING_SHOT")
	if path.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var image := get_viewport().get_texture().get_image()
	_check("the_end_screenshot_saved", image.save_png(path) == OK, true)

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s: got %s, expected %s" % [label, actual, expected])
