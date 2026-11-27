extends Node
## Exercise the real Main in an isolated save root; do not advance the story.

const MAIN := preload("res://app/main/Main.tscn")
const ROUTE := [0, 12, 0, 17, 0, 26, 0, 30]

var _main: Node
var _rows: Array[Dictionary] = []
var _profiles: Array[Dictionary] = []
var _old_maps: Array[WeakRef] = []
var _old_grids: Array[WeakRef] = []
var _errors := 0
var _navigation := false

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("story_memory_probe requires an isolated SANGUO_SAVE_ROOT")
		get_tree().quit(2)
		return
	_navigation = OS.get_environment("SANGUO_MEMORY_NAV") == "1"
	Engine.max_fps = 60
	_main = MAIN.instantiate()
	add_child(_main)
	await _frames(3)
	_main.title_screen._load_slot(1)
	if _main.current_map == null:
		push_error("story_memory_probe requires an isolated slot_1.json")
		get_tree().quit(2)
		return
	_freeze_map()
	await _frames(3)
	_sample("loaded", 0)
	if OS.get_environment("SANGUO_MEMORY_SPEED") == "8":
		var pilot = _main.diagnostics.get_node("StoryPilot")
		if pilot.run_root.is_empty():
			push_error("SANGUO_MEMORY_SPEED requires an isolated SANGUO_STORY_RUN")
			get_tree().quit(2)
			return
		await pilot._execute({"op": "configure", "map_speed": 8.0, "battle_speed": 8.0})
	var shot := OS.get_environment("SANGUO_MEMORY_SCREENSHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot)
	if OS.get_environment("SANGUO_MEMORY_CURSOR") == "1":
		await _cursor_profile()
	if OS.get_environment("SANGUO_MEMORY_SKIP_CURSOR") == "1":
		_main.current_map.game_cursor = null
	if OS.get_environment("SANGUO_MEMORY_SKIP_ENTITIES") == "1":
		for entity in _main.current_map.entities.values():
			entity.set_process(false)
	_main.current_map.process_mode = Node.PROCESS_MODE_INHERIT
	if OS.get_environment("SANGUO_MEMORY_PROFILE") == "1":
		await _runtime_profile()
	_main.current_map.process_mode = Node.PROCESS_MODE_DISABLED
	if OS.get_environment("SANGUO_MEMORY_GATE") == "1":
		_gate_profile()
	var cycles := maxi(1, int(OS.get_environment("SANGUO_MEMORY_CYCLES")))
	for cycle in cycles:
		for scene_id in ROUTE:
			var old_map = _main.current_map
			_old_maps.append(weakref(old_map))
			if old_map._astar != null:
				_old_grids.append(weakref(old_map._astar))
			old_map = null
			var started := Time.get_ticks_usec()
			_main._mount_scene(scene_id, Vector2i(2278, 2057) \
				if scene_id == 0 else Vector2i(-1, -1), 0)
			_freeze_map()
			var mount_usec := Time.get_ticks_usec() - started
			await _frames(3)
			_sample("cycle%d-scene%d-mounted" % [cycle, scene_id], mount_usec)
			if _navigation:
				started = Time.get_ticks_usec()
				_main.current_map._ensure_astar()
				var build_usec := Time.get_ticks_usec() - started
				await _frames(3)
				_sample("cycle%d-scene%d-grid" % [cycle, scene_id], build_usec)
	_main._return_to_title()
	await _frames(5)
	_sample("title", 0)
	for ref in _old_maps + _old_grids:
		if ref.get_ref() != null:
			_errors += 1
	var output := OS.get_environment("SANGUO_MEMORY_OUTPUT")
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output.get_base_dir())
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"navigation": _navigation,
				"errors": _errors, "rows": _rows, "profiles": _profiles}, "\t"))
	print("STORY_MEMORY_PROBE ", "PASS" if _errors == 0 else "FAIL",
		" errors=", _errors, " navigation=", _navigation)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _gate_profile() -> void:
	var map = _main.current_map
	var started := Time.get_ticks_usec()
	map._ensure_astar()
	_sample("gate-initial-grid", Time.get_ticks_usec() - started)
	var grid = map._astar
	var gate: EntityRoot = map.entities.get(822)
	if gate == null:
		_errors += 1
		return
	for blocked in [true, false, true]:
		map.set_entity_block(822, blocked)
		started = Time.get_ticks_usec()
		map._ensure_astar()
		_sample("gate-update-%s" % str(blocked), Time.get_ticks_usec() - started)
		if map._astar != grid or map._astar_revision != map._l2_revision:
			_errors += 1
		for line in gate.record.gate_lines():
			if line.marker == 0:
				continue
			var point: Vector2i = line.start
			var expected: bool = map._walk_edge_flags_at(Vector2(point), map.player.get_box_size()) != 0
			if grid.is_point_solid(point) != expected:
				_errors += 1

func _cursor_profile() -> void:
	var map = _main.current_map
	var points := [map.player.position, Vector2(-500, -500),
		map.player.position + Vector2(50, 50)]
	for point in points:
		var started := Time.get_ticks_usec()
		for iteration in 3:
			map._cursor_hit_entity(point)
		_sample("cursor-%s-3-calls" % str(point), Time.get_ticks_usec() - started)
	map.process_mode = Node.PROCESS_MODE_INHERIT
	await _runtime_profile("cursor")
	map.process_mode = Node.PROCESS_MODE_DISABLED

func _runtime_profile(phase: String = "runtime") -> void:
	await _frames(30)
	var count := maxi(240, int(OS.get_environment("SANGUO_MEMORY_FRAMES")))
	var frame_times: Array[float] = []
	var previous := Time.get_ticks_usec()
	for frame in count:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_times.append((now - previous) / 1000.0)
		previous = now
	frame_times.sort()
	var profile := {"phase": phase, "frames": count,
		"frame_median_ms": frame_times[count / 2],
		"frame_p95_ms": frame_times[int(count * 0.95)],
		"frame_max_ms": frame_times.back(), "time_scale": Engine.time_scale,
		"logic_scale_cap": _main.current_map.logic_scale_cap}
	_profiles.append(profile)
	print("STORY_MEMORY_RUNTIME ", JSON.stringify(profile))

func _freeze_map() -> void:
	_main.current_map.process_mode = Node.PROCESS_MODE_DISABLED

func _sample(label: String, elapsed_usec: int) -> void:
	var image_bytes := 0
	for image in Assets._image_cache.values():
		image_bytes += image.get_data_size()
	var texture_bytes := 0
	for texture in Assets._texture_cache.values():
		texture_bytes += texture.get_width() * texture.get_height() * 4
	var live_maps := 0
	var live_grids: Dictionary = {}
	for ref in _old_maps:
		live_maps += int(ref.get_ref() != null)
	for ref in _old_grids:
		if ref.get_ref() != null:
			live_grids[ref.get_ref().get_instance_id()] = true
	var rss_output: Array = []
	OS.execute("/bin/ps", PackedStringArray(["-p", str(OS.get_process_id()), "-o", "rss="]),
		rss_output)
	var row := {
		"label": label, "elapsed_ms": elapsed_usec / 1000.0,
		"at_msec": Time.get_ticks_msec(), "rss_kib": int(String(rss_output[0])),
		"static_bytes": OS.get_static_memory_usage(),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"entities": _main.current_map.entities.size() if _main.current_map != null else 0,
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"images": Assets._image_cache.size(), "image_bytes": image_bytes,
		"textures": Assets._texture_cache.size(), "texture_bytes_estimate": texture_bytes,
		"old_maps_alive": live_maps, "old_grids_alive": live_grids.size(),
	}
	_rows.append(row)
	print("STORY_MEMORY_SAMPLE ", JSON.stringify(row))
