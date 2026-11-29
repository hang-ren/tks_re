extends Node

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node
var _pilot: Node

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_SCREENSHOT FAIL ", description)

func _request(name: String, operation: String) -> String:
	var path: String = _pilot.run_root.path_join("requests").path_join(name + ".json")
	_pilot._write_json(path, {"op": operation, "session_id": _pilot.session_id})
	return _pilot.run_root.path_join("responses").path_join(name + ".json")

func _wait_receipt(path: String, milliseconds: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + milliseconds
	while not FileAccess.file_exists(path) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not FileAccess.file_exists(path):
		return {}
	var value = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		push_error("story_pilot_screenshot_probe requires an isolated SANGUO_SAVE_ROOT")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_STORY_RUN", save_root.path_join("pilot"))
	OS.set_environment("SANGUO_SCENE", "12")
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_pilot = _main.diagnostics.get_node("StoryPilot")
	_check(is_instance_valid(_main.current_map), "real Main mounted")
	var shop = _main.shop_ui
	shop.open(5, 2)
	for frame in 3:
		await get_tree().process_frame
	var observation: Dictionary = _pilot.snapshot(true).shop
	_check(observation.visible and not get_tree().paused,
		"real shop is observable while SceneTree stays unpaused")
	_check(observation.id == 5 and observation.category == 2 \
		and observation.tabs.size() == 2 and not observation.items.is_empty(),
		"shop observation includes actual inventory and category buttons")
	if not observation.items.is_empty():
		_check(observation.items[0].item_id == shop._current_items()[0] \
			and observation.items[0].input_position.size() == 2,
			"shop inventory ids and visible row input positions match")
	var close_point: Array = observation.close.input_position
	var closed: Dictionary = await _pilot._execute(
		{"op": "click", "x": close_point[0], "y": close_point[1]})
	_check(closed.get("ok", false) and not _pilot.snapshot().shop.visible,
		"observed close button accepts a normal virtual click")

	var menu = _main.game_menu
	menu.open("skills")
	await _pilot._execute({"op": "click", "x": 100, "y": 40})
	await _pilot._execute({"op": "click", "x": 361, "y": 114})
	var menu_before := JSON.stringify(GameState.characters)
	observation = _pilot.snapshot(true).menu
	_check(observation.visible and observation.member_id == GameState.party[0] \
		and observation.category == 3, "menu reports the selected character and category")
	_check(JSON.stringify(GameState.characters) == menu_before,
		"menu observation leaves characters unchanged")
	_check(not observation.rows.is_empty() and observation.rows[0].skill_id == 331,
		"menu exposes the actual sorted movement skill row")
	var point: Array = observation.rows[0].input_position
	_check(menu._skill_list_row_at(Vector2(point[0], point[1])) == 0 \
		and observation.rows[0].cost == GameState.learn_skill_cost(observation.member_id, 331),
		"observed skill position and cost match the real menu")
	_check(observation.slots[5].user_slot and not observation.slots[0].user_slot,
		"menu distinguishes selectable slots from protected slots")
	await _pilot._execute({"op": "click", "x": 530, "y": 257})
	_check(_pilot.snapshot(true).menu.focus == 9,
		"observed movement slot accepts the normal virtual click")
	menu.close()
	_check(not _pilot.snapshot(true).menu.visible,
		"closed menu does not expose stale visible rows")

	if DisplayServer.get_name() == "headless":
		var response: Dictionary = await _pilot._execute({"op": "screenshot"})
		_check(not response.get("ok", true) \
			and response.get("error") == "headless_has_no_screenshot",
			"headless screenshot returns a structured refusal")
	else:
		for paused in [false, true]:
			get_tree().paused = paused
			_pilot.map_speed = 1.0 if paused else 8.0
			RenderingServer.set_render_loop_enabled(false)
			# Drain a frame that may already have been submitted before disabling.
			for frame in 3:
				await get_tree().process_frame
			var label := "paused" if paused else "accelerated"
			var started := Time.get_ticks_msec()
			var screenshot_path := _request(label + "_01", "screenshot")
			var inspect_path := _request(label + "_02", "inspect")
			var response := await _wait_receipt(screenshot_path, 5000)
			var elapsed := Time.get_ticks_msec() - started
			_check(not response.is_empty() and not response.get("ok", true) \
				and response.get("error") == "screenshot_timeout",
				label + " screenshot times out without a rendered frame")
			_check(elapsed >= 2900 and elapsed < 4500,
				label + " timeout uses wall time, elapsed=" + str(elapsed))
			var inspection := await _wait_receipt(inspect_path, 300)
			_check(inspection.get("ok", false),
				label + " queued inspect completes while drawing stays disabled")
			_check(not _pilot._busy, label + " mailbox releases its busy flag")
			RenderingServer.set_render_loop_enabled(true)
			get_tree().paused = false
			# Also releases the old implementation during the pre-fix failure run.
			await _wait_receipt(inspect_path, 1500)
			for frame in 3:
				await get_tree().process_frame

		var path := _request("normal", "screenshot")
		var response := await _wait_receipt(path, 4500)
		_check(response.get("ok", false), "rendered screenshot succeeds after timeouts")
		var image_path := String(response.get("path", ""))
		var image := Image.load_from_file(image_path) if not image_path.is_empty() else null
		_check(image != null and not image.is_empty(),
			"successful screenshot contains a readable image")
		if image != null and not image.is_empty():
			var first := image.get_pixel(0, 0)
			var varied := false
			for row in range(0, image.get_height(), maxi(1, image.get_height() / 12)):
				for column in range(0, image.get_width(), maxi(1, image.get_width() / 12)):
					varied = varied or image.get_pixel(column, row) != first
			_check(varied, "successful screenshot contains scene pixels")

	get_tree().paused = false
	_main.queue_free()
	for frame in 4:
		await get_tree().process_frame
	print("STORY_SCREENSHOT checks=%d errors=%d" % [_checks, _errors])
	get_tree().quit(1 if _errors else 0)
