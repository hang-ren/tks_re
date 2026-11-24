extends Node
## The world driver must obey the same flags as normal cursor interaction.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_INTERACTION_GUARD FAIL ", description)

func _frames(count: int = 8) -> void:
	for frame in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_interaction_guard_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames()
	var map = main.current_map
	map.set_process(false)
	map.player.set_map_position(Vector2i(422, 380))
	var target = map.entities[2357]
	var flags: int = target.record.flags
	var define_id: int = map.interaction_define_for(2357)
	var original_define: Dictionary = GameData.defines[define_id].duplicate(true)
	# Omit only the greeting choice so this fixture isolates dispatch eligibility.
	GameData.defines[define_id] = {"id": define_id, "body": "BuyMenu(13,0,22)\nEnd(0)"}
	ScriptVM._ast_cache.erase(define_id)
	var pilot = main.diagnostics.get_node("StoryPilot")
	var driver = main.diagnostics.play_driver
	for mask in [~1, ~4]:
		target.record.flags = flags & mask
		var receipt: Dictionary = await pilot._execute(
			{"op": "play", "expected_scene": 82, "spec": "interact:2357@82"})
		_check(bool(receipt.get("ok", false)), "the driver accepts the bounded plan")
		await _frames()
		_check(driver.finished and driver.failures == 1,
			"disabled or noninteractive targets stop with a failure")
		_check(not bool(driver.steps[0].get("clicked", false)) \
			and not main.shop_ui.visible and not map.vm_scripts.has(2357),
			"invalid targets never dispatch their interaction script")
		if main.shop_ui.visible:
			await pilot._execute({"op": "key", "key": "Escape"})
			await _frames()
		await pilot._execute({"op": "stop"})
		target.record.flags = flags
	var receipt: Dictionary = await pilot._execute(
		{"op": "play", "expected_scene": 82, "spec": "interact:2357@82"})
	_check(bool(receipt.get("ok", false)), "a normal eligible interaction is accepted")
	await _frames()
	_check(main.shop_ui.visible and driver.failures == 0,
		"the eligible apothecary still opens the real shop")
	if main.shop_ui.visible:
		await pilot._execute({"op": "key", "key": "Escape"})
	await _frames(20)
	_check(driver.finished and driver.failures == 0 and not main.shop_ui.visible,
		"normal shop dismissal completes the interaction")
	GameData.defines[define_id] = original_define
	ScriptVM._ast_cache.erase(define_id)
	await pilot._execute({"op": "stop"})
	var clicked := {"clicked": true, "interaction_scene": 82}
	driver.step_timer = 0.3
	main._mount_scene(44, Vector2i(274, 335), 8)
	await _frames()
	map = main.current_map
	map._abort_scripts_and_walks()
	map.set_process(false)
	map.player_act = true
	map.input_locked = false
	main.title_screen.hide()
	_check(not map.entities.has(2357), "destination omits the source interaction entity")
	_check(driver._poll_interact(clicked, "2357@82"),
		"completed interaction can finish after its scene filter changes")
	_check(driver._poll_interact(clicked, "2357"),
		"completed unfiltered interaction can finish without the source entity")
	_check(not driver._poll_interact({}, "2357@82"),
		"scene filter still protects interactions that have not started")
	map.input_locked = true
	_check(not driver._poll_interact(clicked, "2357@82"),
		"cross-scene interaction waits while destination control is locked")
	map.input_locked = false
	map.pending_scene_change = {"scene": 0}
	_check(not driver._poll_interact(clicked, "2357@82"),
		"cross-scene interaction waits for a pending transition")
	map.pending_scene_change.clear()
	driver.step_timer = 0.1
	_check(not driver._poll_interact(clicked, "2357@82"),
		"interaction retains the post-script settling interval")
	main.queue_free()
	await _frames(2)
	print("STORY_INTERACTION_GUARD ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
