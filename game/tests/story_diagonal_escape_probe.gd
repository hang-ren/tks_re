extends Node
## Reproduce the post-War217 landing using only an isolated Main.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_DIAGONAL_ESCAPE FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map._abort_scripts_and_walks()
	map.set_process(false)
	map.player_act = true
	var origin := Vector2(2360, 2382)
	map.player.set_map_position(origin)
	_check(map.player.get_box_size() == Vector2(5, 5),
		"the original world-map collision profile is active")
	_check(map.can_walk(origin, map.player),
		"the world-map profile fits the post-War217 landing")
	# Keep the previous large-footprint recovery case as an isolated fixture.
	map.player.record.box.size = Vector2(18, 16)
	map.player.record.raw[20] = 18
	map.player.record.raw[21] = 16
	map.player.set_map_position(origin)
	map._invalidate_astar()
	var size := map.player.get_box_size()
	_check(not map.can_walk(origin, map.player), "the original landing overlaps a wall edge")
	for step in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var destination := map._sweep_walk_axis(origin, step, map.dir_from_vector(step), size)
		_check(destination == origin, "cardinal input is blocked: %s" % step)
	var diagonal := Vector2(1, -1)
	map._move_player(diagonal)
	var escaped := map.player.position
	print("STORY_DIAGONAL_ESCAPE ordinary_input=", escaped)
	_check(escaped != origin and map.can_walk(escaped, map.player),
		"a normal diagonal input reaches a walkable position")
	map.player.set_map_position(origin)
	var recovery := map._debug_walk_escape(Vector2i(origin), Vector2i(2400, 2350), -1)
	_check(not recovery.is_empty(), "navigation discovers the legal diagonal input")
	if not recovery.is_empty():
		map._move_player(recovery.step)
		_check(map.player.position == recovery.position,
			"the predicted escape exactly matches ordinary movement")
	map.player.set_map_position(origin)
	var goal := map.debug_walk_towards(Vector2(2400, 2350))
	_check(goal == Vector2i(2400, 2350) and map.walk_in_progress(),
		"navigation plans a route from the obstructed landing")
	_check(map.player.position == origin, "planning does not move or relocate the player")
	var ticks := 0
	while map.walk_in_progress() and ticks < 200:
		map._advance_debug_walk(0.06)
		ticks += 1
	_check(map.player.position.distance_to(Vector2(2400, 2350)) < 0.01,
		"normal movement reaches the waypoint without changing terrain")
	_check(not map.walk_in_progress() and map.debug_walk_error.is_empty(),
		"the route completes without a blocked escape")
	_check(map.scene_id == 0 and GameState.get_flag(1007) == 0,
		"the isolated test does not complete story events")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var shot := OS.get_environment("SANGUO_NAV_SCREENSHOT")
		if not shot.is_empty():
			get_viewport().get_texture().get_image().save_png(shot)
	main.queue_free()
	await get_tree().process_frame
	# Let the freshly started MP3 reach the audio mixer before teardown.
	await get_tree().create_timer(0.1, true, false, true).timeout
	await Audio.shutdown()
	print("STORY_DIAGONAL_ESCAPE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)
