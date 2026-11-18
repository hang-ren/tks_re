extends Node
## Real Main route from the stone maze exit through Chengdu's edge entrance.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

class BudgetMap extends MapScene:
	var attempts := 0

	func _ensure_astar() -> bool:
		return true

	func can_walk(_position: Vector2, _exclude) -> bool:
		return true

	func _portal_at(_cell: Vector2i) -> int:
		return 815

	func portal_entry_candidates(_portal_id: int, _preferred: Vector2) -> Array:
		var result: Array = []
		for i in 20:
			result.append([i, Vector2i(i + 1, 10)])
		return result

	func _find_grid_path(_from: Vector2i, _to: Vector2i,
			_allow_partial: bool = false) -> Array:
		attempts += 1
		return [Vector2i(0, 0)]

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_CHENGDU_NAV FAIL ", description)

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
	map.player.set_map_position(Vector2(1259, 1979))
	map.player_act = true
	var started := Time.get_ticks_msec()
	var entries := map.portal_entry_candidates(815, Vector2(669, 1960))
	print("STORY_CHENGDU_NAV entries=", entries.size(), " candidate_ms=",
		Time.get_ticks_msec() - started, " start_walkable=",
		map.can_walk(map.player.position, map.player), " footprint=", map.player.get_box_size())
	var has_edge := false
	for row in entries:
		if row[1] == Vector2i(606, 2010):
			has_edge = true
			break
	_check(has_edge, "the reachable footprint-overlap edge is a portal candidate")
	_check(map.can_walk(Vector2(606, 2010), map.player),
		"the edge entrance admits the real hero footprint")
	_check(map._portal_at(Vector2i(606, 2010)) == 815,
		"the edge entrance overlaps Chengdu's normal trigger")
	_check(map.debug_depth_at(Vector2i(606, 2010)) == 1,
		"the edge entrance satisfies the original depth condition")
	# Do not enter the known unbounded planner in the pre-fix regression run.
	if has_edge:
		map._ensure_astar()
		started = Time.get_ticks_msec()
		main.play_driver.load_spec("portal:815")
		main.play_driver.halt_on_failure = true
		main.play_driver.timeout_seconds = 60.0
		main.play_driver.set_current_map(map)
		# The planner normally waits six seconds after a previous request.
		main.play_driver.steps[0]["since_plan"] = 6.0
		main.play_driver.tick(0.0)
		main.play_driver.tick(0.0)
		var plan_ms := Time.get_ticks_msec() - started
		_check(plan_ms < 3000, "portal planning completes within its bounded budget")
		var cell: Vector2i = main.play_driver.steps[0].get("portal_cell", Vector2i(-1, -1))
		_check(map._portal_at(cell) == 815 and not map._walk_path.is_empty(),
			"the driver caches the reachable actual endpoint")
		print("STORY_CHENGDU_NAV planned=", cell, " ms=", plan_ms)
		var deadline := Time.get_ticks_msec() + 60000
		var last_tick := Time.get_ticks_msec()
		while main.current_map.scene_id == 0 and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			var now := Time.get_ticks_msec()
			main.play_driver.tick(float(now - last_tick) / 1000.0)
			last_tick = now
		var transition_deadline := Time.get_ticks_msec() + 5000
		while main.changing and Time.get_ticks_msec() < transition_deadline:
			await get_tree().process_frame
		main.play_driver.tick(0.0)
		_check(main.current_map.scene_id == 19, "ordinary pixel movement enters Chengdu")
		_check(main.play_driver.finished_all() and main.play_driver.failures == 0,
			"the normal portal driver finishes without timeout or failure")
		_check(not main.changing, "the scene transition returns control")
		var shot := OS.get_environment("SANGUO_NAV_SCREENSHOT")
		if not shot.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(shot)
		main._mount_scene(0, Vector2i(1259, 1979), 6)
		for frame in 5:
			await get_tree().process_frame
		map = main.current_map
		map._abort_scripts_and_walks()
		map.player_act = true
		map._ensure_astar()
		main.play_driver.load_spec("portal:525")
		main.play_driver.steps[0]["since_plan"] = 6.0
		started = Time.get_ticks_msec()
		main.play_driver.tick(0.0)
		main.play_driver.tick(0.0)
		_check(main.play_driver.failures == 0 and not map._walk_path.is_empty(),
			"Wuling planning samples the reachable far edge before its budget expires")
		_check(Time.get_ticks_msec() - started < 3000,
			"Wuling planning also returns within a bounded time")
		if not map._walk_path.is_empty():
			deadline = Time.get_ticks_msec() + 60000
			last_tick = Time.get_ticks_msec()
			while main.current_map.scene_id == 0 and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
				var now := Time.get_ticks_msec()
				main.play_driver.tick(float(now - last_tick) / 1000.0)
				last_tick = now
			transition_deadline = Time.get_ticks_msec() + 5000
			while main.changing and Time.get_ticks_msec() < transition_deadline:
				await get_tree().process_frame
			main.play_driver.tick(0.0)
		_check(main.current_map.scene_id == 124, "ordinary pixel movement enters Wuling")
		_check(main.play_driver.finished_all() and main.play_driver.failures == 0,
			"the Wuling portal driver finishes without failure")
		main._mount_scene(0, Vector2i(1445, 2311), 6)
		for frame in 5:
			await get_tree().process_frame
		map = main.current_map
		map._abort_scripts_and_walks()
		map.player_act = true
		_check(map.can_walk(map.player.position, map.player),
			"the original world-map footprint fits Wuling's exit")
		_check(map._sweep_walk_axis(map.player.position, Vector2.DOWN, 5,
			map.player.get_box_size()) == Vector2(1445, 2312),
			"ordinary movement leaves the original exit without a collision correction")
		map._ensure_astar()
		main.play_driver.load_spec("walk:1400,2400")
		main.play_driver.tick(0.0)
		main.play_driver.tick(0.0)
		_check(main.play_driver.failures == 0 and not map._walk_path.is_empty(),
			"navigation plans from a legal ordinary movement escape")
		if not map._walk_path.is_empty():
			deadline = Time.get_ticks_msec() + 60000
			last_tick = Time.get_ticks_msec()
			while map.walk_in_progress() and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
				var now := Time.get_ticks_msec()
				main.play_driver.tick(float(now - last_tick) / 1000.0)
				last_tick = now
			transition_deadline = Time.get_ticks_msec() + 5000
			while main.changing and Time.get_ticks_msec() < transition_deadline:
				await get_tree().process_frame
			main.play_driver.tick(0.0)
		_check(main.current_map.scene_id == 0 and map.player.position.distance_to(Vector2(1400, 2400)) < 1,
			"normal movement leaves Wuling's exit and reaches a safe nearby waypoint")
		_check(main.play_driver.finished_all() and main.play_driver.failures == 0,
			"the exit recovery finishes without failure")
		map.player.set_map_position(Vector2(1399.9999, 2400))
		map.debug_walk_towards(Vector2(1400, 2401))
		map._advance_debug_walk(0.06)
		_check(not map.walk_in_progress() and map.player.position.y > 2400.5,
			"a subpixel distance below the movement threshold does not stall a path")
	_check(GameState.get_flag(140) == 0, "the isolated test leaves story progress untouched")
	var bounded := BudgetMap.new()
	bounded.scene_id = 0
	bounded.player = EntityRoot.new()
	bounded.add_child(bounded.player)
	bounded.player.position = Vector2(1000, 1000)
	bounded.l2_bytes = PackedByteArray([1])
	var result := bounded.debug_walk_towards(Vector2(10, 10))
	_check(result == Vector2i(-1, -1) and bounded._walk_path.is_empty(),
		"a partial path outside every valid portal endpoint is rejected")
	_check(bounded.attempts > 0 and bounded.attempts <= MapScene.PORTAL_PATH_MAX_ATTEMPTS \
			and bounded.attempts < 20,
		"the planner stops before exhausting its candidate list")
	var driver := PlayScript.new()
	driver.set_current_map(bounded)
	driver.halt_on_failure = true
	driver.load_spec("portal:815")
	driver.steps[0]["scene"] = 0
	driver.steps[0]["portal_cell"] = Vector2i(10, 10)
	driver.steps[0]["portal_dir"] = 1
	driver.steps[0]["since_plan"] = 6.0
	bounded.player_act = true
	driver.started = true
	driver.tick(0.0)
	_check(driver.finished_all() and driver.failures == 1,
		"the driver stops after a failed plan without advancing the route")
	driver.free()
	bounded.free()
	print("STORY_CHENGDU_NAV ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
