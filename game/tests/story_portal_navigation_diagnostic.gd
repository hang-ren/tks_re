extends Node
## Read-only isolated Main diagnosis; never used for official story progress.

const MAIN := preload("res://app/main/Main.tscn")

func _ready() -> void:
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
	var load_slot := int(OS.get_environment("SANGUO_NAV_LOAD_SLOT"))
	if load_slot > 0:
		main._on_title_load(load_slot)
		for frame in 5:
			await get_tree().process_frame
	var map: MapScene = main.current_map
	map._abort_scripts_and_walks()
	map.set_process(false)
	var origin := Vector2(1259, 1979)
	if OS.get_environment("SANGUO_NAV_START") == "wuling_exit":
		origin = Vector2(1445, 2311)
	var origin_text := OS.get_environment("SANGUO_NAV_ORIGIN")
	var origin_value: Variant = null if origin_text.is_empty() else JSON.parse_string(origin_text)
	if origin_value is Array and origin_value.size() == 2:
		origin = Vector2(float(origin_value[0]), float(origin_value[1]))
	map.player.set_map_position(origin)
	var gate: int = int(OS.get_environment("SANGUO_NAV_GATE"))
	var portal: EntityRoot = map.entities[gate]
	var entries := map.portal_entry_candidates(gate, portal.position)
	print("PORTAL_DIAGNOSTIC gate=", gate, " box=", portal.record.box,
		" entries=", entries.size(), " locked=", map.is_entity_blocked(gate),
		" footprint=", map.player.get_box_size())
	print("PORTAL_DIAGNOSTIC start=", origin, " edges=",
		map._walk_edge_flags_at(origin, map.player.get_box_size()),
		" l2=", map.l2_at(int(origin.x), int(origin.y)))
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var position := origin
		for tick in 10:
			var step: Vector2 = direction.normalized() * map.player.record.walk_step_pixels
			var facing := map.dir_from_vector(step)
			position = map._sweep_walk_axis(position, Vector2(step.x, 0), facing,
				map.player.get_box_size())
			position = map._sweep_walk_axis(position, Vector2(0, step.y), facing,
				map.player.get_box_size())
		print("PORTAL_DIAGNOSTIC move=", direction, " result=", position,
			" edges=", map._walk_edge_flags_at(position, map.player.get_box_size()))
	map._ensure_astar()
	var dump_root := OS.get_environment("SANGUO_NAV_DUMP")
	if not dump_root.is_empty():
		DirAccess.make_dir_recursive_absolute(dump_root)
		var terrain := Image.create_from_data(map.l2_width, map.l2_height, false,
			Image.FORMAT_L8, map.l2_bytes)
		terrain.save_png(dump_root.path_join("runtime_l2.png"))
		var solid := PackedByteArray()
		solid.resize(int(map.map_size.x * map.map_size.y))
		for y in int(map.map_size.y):
			for x in int(map.map_size.x):
				solid[y * int(map.map_size.x) + x] = \
					0 if map._astar.is_point_solid(Vector2i(x, y)) else 255
		Image.create_from_data(int(map.map_size.x), int(map.map_size.y), false,
			Image.FORMAT_L8, solid).save_png(dump_root.path_join("walkable.png"))
		var gates: Array[Dictionary] = []
		for entity: EntityRoot in map.entities.values():
			if entity.entity_type == 10:
				var rect := map._trigger_rect(entity)
				gates.append({"id": entity.entity_id, "enabled": entity.enabled_state,
					"blocked": map.is_entity_blocked(entity.entity_id),
					"box": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]})
		var file := FileAccess.open(dump_root.path_join("gates.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify(gates))
		print("PORTAL_DIAGNOSTIC dump=", dump_root, " loaded_slot=", load_slot)
	# Only this disposable planning grid changes; map collision and portals stay intact.
	var avoid_text := OS.get_environment("SANGUO_NAV_AVOID")
	var avoid: Variant = null if avoid_text.is_empty() else JSON.parse_string(avoid_text)
	if avoid is Array:
		for value in avoid:
			var obstacle: EntityRoot = map.entities.get(int(value))
			if obstacle == null:
				continue
			var rect := map._trigger_rect(obstacle)
			for y in range(maxi(0, int(rect.position.y) - 7),
					mini(int(map.map_size.y), int(rect.end.y) + 8)):
				for x in range(maxi(0, int(rect.position.x) - 9),
						mini(int(map.map_size.x), int(rect.end.x) + 10)):
					map._astar.set_point_solid(Vector2i(x, y), true)
			print("PORTAL_DIAGNOSTIC planning_only_avoid=", int(value))
	var goals: Array[Vector2i] = []
	if not entries.is_empty():
		goals.append(entries[0][1])
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var best := Vector2i(-1, -1)
		var score := -INF
		for row in entries:
			var projection := Vector2(row[1]).dot(direction)
			if projection > score:
				score = projection
				best = row[1]
		if best.x >= 0 and not goals.has(best):
			goals.append(best)
	var goal_text := OS.get_environment("SANGUO_NAV_GOAL")
	var goal_value: Variant = null if goal_text.is_empty() else JSON.parse_string(goal_text)
	var explicit_goal: bool = goal_value is Array and goal_value.size() == 2
	if explicit_goal:
		goals = [Vector2i(int(goal_value[0]), int(goal_value[1]))]
	for goal in goals:
		var started := Time.get_ticks_msec()
		var path := map._find_grid_path(Vector2i(map.player.position), goal, true)
		var end := Vector2i(-1, -1) if path.is_empty() else Vector2i(path[-1])
		print("PORTAL_DIAGNOSTIC goal=", goal, " size=", path.size(), " end=", end,
			" end_portal=", map._portal_at(end), " depth=", map.debug_depth_at(end),
			" ms=", Time.get_ticks_msec() - started)
		if not dump_root.is_empty() and not path.is_empty():
			var cells: Array = []
			for point in path:
				cells.append([point.x, point.y])
			var file := FileAccess.open(dump_root.path_join(
				"path_%d_%d.json" % [goal.x, goal.y]), FileAccess.WRITE)
			file.store_string(JSON.stringify(cells))
		if end.x >= 0 and (end == goal if explicit_goal else map._portal_at(end) == gate):
			var crossed: Dictionary = {}
			for index in path.size():
				var cell: Vector2i = path[index]
				var crossed_gate := map._portal_at(cell)
				if crossed_gate >= 0 and not crossed.has(crossed_gate):
					crossed[crossed_gate] = true
					print("PORTAL_DIAGNOSTIC crossing=", crossed_gate, " index=", index,
						" cell=", cell, " before=", path[maxi(0, index - 32)])
				if index % 128 == 0:
					print("PORTAL_DIAGNOSTIC sample=", index, " cell=", cell)
			break
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit()
