extends Node
## BUG-015: invalid mailbox input must return structured errors.

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_PILOT_INPUT FAIL ", description)

func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_pilot_input_validation_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	OS.set_environment("SANGUO_SCENE", "12")
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	var pilot = main.diagnostics.get_node("StoryPilot")
	_check(main.current_map != null, "real Main mounted")
	var response: Dictionary = await pilot._execute({
		"op": "click", "x": [33, 422], "y": [174, 64]})
	_check(not response.ok and response.error == "invalid_coordinate"
		and response.field == "x", "array click coordinate is rejected")
	response = await pilot._execute({"op": "mousemove", "x": "320", "y": 240})
	_check(not response.ok and response.error == "invalid_coordinate"
		and response.field == "x", "string mouse coordinate is rejected")
	response = await pilot._execute({"op": "click", "x": 320})
	_check(not response.ok and response.error == "invalid_coordinate"
		and response.field == "y", "missing coordinate is rejected")
	response = await pilot._execute({
		"op": "click", "x": 320, "y": 240, "button": "left"})
	_check(not response.ok and response.error == "invalid_button",
		"non-numeric mouse button is rejected")
	for invalid_scene in [null, [], {}, "12", true, INF, NAN]:
		response = await pilot._execute({
			"op": "inspect", "expected_scene": invalid_scene})
		_check(not response.ok and response.error == "invalid_scene"
			and response.field == "expected_scene",
			"invalid expected scene returns a structured error")
	for expected_scene in [12, 12.0]:
		response = await pilot._execute({
			"op": "inspect", "expected_scene": expected_scene})
		_check(response.ok and response.state.scene == 12,
			"numeric expected scene accepts the current map")
	response = await pilot._execute({"op": "inspect", "expected_scene": 13})
	_check(not response.ok and response.error == "scene_changed"
		and response.expected_scene == 13 and response.actual_scene == 12,
		"stale expected scene is rejected")
	var portals: Array = main.current_map.entities.values().filter(
		func(entity: EntityRoot) -> bool: return entity.entity_type == 10)
	_check(not portals.is_empty(), "real map contains a portal for snapshot checks")
	if not portals.is_empty():
		var portal: EntityRoot = portals[0]
		for blocked in [true, false]:
			main.current_map.set_entity_block(portal.entity_id, blocked)
			var detail: Dictionary = pilot.snapshot(true)
			var entries: Array = detail.entities.filter(
				func(entry: Dictionary) -> bool: return int(entry.id) == portal.entity_id)
			_check(entries.size() == 1 and entries[0].get("blocked") == blocked,
				"portal snapshot reports effective blocked state %s" % blocked)
	print("STORY_PILOT_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
