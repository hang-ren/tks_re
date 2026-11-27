extends Node
## OBS-006 途经门绕行夹具与真实桃源乡入口，OBS-003 失败只报告一次。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_PORTAL_AVOIDANCE FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.title_screen.hide()
	var map: MapScene = main.current_map
	map.set_process(false)
	map._abort_scripts_and_walks()
	map.player_act = true
	map.input_locked = false
	map.player.set_map_position(Vector2(1259, 1979))
	map.enable_entity(808)
	map.set_entity_block(808, false)
	var origin := Vector2i(map.player.position)
	var driver: PlayScript = main.diagnostics.play_driver
	driver.halt_on_failure = true
	for spec in ["portal:2242", "portal:0"]:
		driver.load_spec(spec)
		for frame in 4:
			driver.tick(0.1)
		_check(driver.finished and driver.failures == 1,
			"invalid portal fails once immediately: %s" % spec)
	_check(map.player.position == Vector2(origin) and not map.walk_in_progress(),
		"invalid portal requests preserve the player position and movement")
	map.set_entity_block(412, true)
	driver.load_spec("portal:412")
	for frame in 4:
		driver.tick(0.1)
	_check(driver.finished and driver.failures == 1,
		"story-locked portal fails immediately instead of waiting for timeout")
	_check(map.player.position == Vector2(origin) and not map.walk_in_progress(),
		"story-locked portal requests do not start movement")
	map.set_entity_block(412, false)
	driver.load_spec("")
	var destination: Dictionary = driver._resolve_portal_cell(map, "412")
	_check(destination.cell.x >= 0, "original destination portal has a valid entry")
	var goal := map.debug_walk_towards(Vector2(destination.cell))
	var original_l2 := hash(map.l2_bytes)
	var terrain_path := map._find_grid_path(origin, goal)
	_check(not terrain_path.is_empty(), "original terrain route is reachable")
	if terrain_path.is_empty():
		main.queue_free()
		await get_tree().process_frame
		await Audio.shutdown()
		get_tree().quit(1)
		return
	# Put a real enabled trigger on the route to exercise exclusion independently
	# of story-specific door flags. Collision bytes and destination stay original.
	var passing_gate: EntityRoot = map.entities[808]
	var original_box := passing_gate.record.box
	var crossing: Vector2i = terrain_path[terrain_path.size() / 2]
	passing_gate.record.box = Rect2(Vector2(crossing) - Vector2(2, 2), Vector2(4, 4))
	var wrong_portal := false
	for cell: Vector2i in terrain_path:
		if map._portal_at(cell) == 808:
			wrong_portal = true
			break
	_check(wrong_portal, "unfiltered route crosses the isolated passing-gate fixture")
	var endpoint := map.debug_walk_towards(Vector2(goal))
	_check(endpoint.x >= 0 and map.walk_in_progress(), "navigation finds the destination route")
	var bad_cells := 0
	for cell: Vector2i in map._walk_path:
		var portal := map._portal_at(cell)
		if portal >= 0 and portal != 412 and portal != map._portal_at(origin):
			bad_cells += 1
	_check(bad_cells == 0, "complete route avoids every unrelated portal")
	_check(hash(map.l2_bytes) == original_l2, "planning preserves original collision data")
	_check(map._find_grid_path(origin, goal) == terrain_path,
		"temporary trigger exclusions fully restore the shared terrain grid")
	passing_gate.record.box = original_box
	map.debug_walk_speed_multiplier = 40
	var ticks := 0
	while not main.changing and map.walk_in_progress() and ticks < 2000:
		map._advance_debug_walk(0.06)
		map._update_triggers()
		ticks += 1
		if ticks % 10 == 0:
			await get_tree().process_frame
	_check(main.changing, "normal movement and trigger checks reach the intended portal")
	var deadline := Time.get_ticks_msec() + 5000
	while main.changing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(main.current_map.scene_id == 2, "original route arrives in Taoyuan instead of the stone maze")
	main.current_map.set_process(false)
	main.current_map._abort_scripts_and_walks()
	main.current_map.player_act = true
	main.current_map.input_locked = false
	driver.load_spec("walk:-100,-100")
	driver.tick(0.1)
	driver.tick(0.1)
	for frame in 20:
		driver.tick(0.1)
	_check(driver.finished and driver.failures == 1,
		"unreachable walk finishes with one failure and stops replanning")
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("STORY_PORTAL_AVOIDANCE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)
