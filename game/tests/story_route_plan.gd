extends Node
## Isolated route advice; does not connect to or control the official game.

const MAIN := preload("res://app/main/Main.tscn")
const MAX_QUERIES := 128
const PLAN_BUDGET_MS := 10000

var _queries := 0
var _deadline := 0
var _rects: Array[Dictionary] = []
var _error := ""

func _ready() -> void:
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	var origin_value: Variant = JSON.parse_string(OS.get_environment("SANGUO_ROUTE_ORIGIN"))
	var gate := int(OS.get_environment("SANGUO_ROUTE_GATE"))
	if save_root.is_empty() or not OS.get_environment("SANGUO_STORY_RUN").is_empty() \
			or not origin_value is Array or origin_value.size() != 2:
		print("STORY_ROUTE_PLAN ", JSON.stringify({"error": "isolated_save_root_and_origin_required"}))
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var slot := int(OS.get_environment("SANGUO_ROUTE_SLOT"))
	if slot > 0:
		if slot > 4 or not GameState.load_game(slot) or GameState.current_scene != 0:
			print("STORY_ROUTE_PLAN ", JSON.stringify({"error": "checkpoint_load_failed"}))
			await Audio.shutdown()
			get_tree().quit(1)
			return
		main._mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
	var map: MapScene = main.current_map
	map._abort_scripts_and_walks()
	map.set_process(false)
	var origin := Vector2i(int(origin_value[0]), int(origin_value[1]))
	map.player.set_map_position(Vector2(origin))
	var result := _plan(map, origin, gate)
	result["scene"] = 0
	result["origin"] = [origin.x, origin.y]
	result["gate"] = gate
	result["queries"] = _queries
	result["reference_only"] = true
	print("STORY_ROUTE_PLAN ", JSON.stringify(result))
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(0 if result.get("error", "").is_empty() else 1)

func _plan(map: MapScene, origin: Vector2i, gate: int) -> Dictionary:
	var target: EntityRoot = map.entities.get(gate)
	if target == null or not map._portal_has_destination(target) \
			or not target.enabled_state or map.is_entity_blocked(gate):
		return {"error": "target_unavailable_in_reference_map"}
	if not map.can_walk(Vector2(origin), map.player):
		return {"error": "origin_not_walkable_in_reference_map"}
	var entries := map.portal_entry_candidates(gate, target.position)
	if entries.is_empty() or not map._ensure_astar():
		return {"error": "no_target_entry"}
	for entity: EntityRoot in map.entities.values():
		if entity.entity_type == 10 and entity.enabled_state \
				and map._portal_has_destination(entity):
			_rects.append({"id": entity.entity_id, "rect": map._trigger_rect(entity)})
	var start_gate := _portal_at(origin)
	if start_gate >= 0:
		return {"error": "origin_overlaps_portal", "portal": start_gate}
	var changed: Array[Vector2i] = []
	for row in _rects:
		if int(row.id) == gate:
			continue
		var rect: Rect2 = row.rect
		for y in range(maxi(0, int(rect.position.y) - 7),
				mini(int(map.map_size.y), int(rect.end.y) + 8)):
			for x in range(maxi(0, int(rect.position.x) - 9),
					mini(int(map.map_size.x), int(rect.end.x) + 10)):
				var cell := Vector2i(x, y)
				if not map._astar.is_point_solid(cell):
					changed.append(cell)
					map._astar.set_point_solid(cell, true)
	_deadline = Time.get_ticks_msec() + PLAN_BUDGET_MS
	var path: Array = []
	var candidates: Array[Vector2i] = [entries[0][1]]
	for direction in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var best: Vector2i = entries[0][1]
		for entry in entries:
			if Vector2(entry[1]).dot(direction) > Vector2(best).dot(direction):
				best = entry[1]
		if not candidates.has(best):
			candidates.append(best)
	for goal in candidates:
		_queries += 1
		path = map._find_grid_path(origin, goal)
		if not path.is_empty() and Vector2i(path[-1]) == goal:
			break
		path.clear()
		if Time.get_ticks_msec() > _deadline:
			break
	for cell in changed:
		map._astar.set_point_solid(cell, false)
	if path.is_empty():
		return {"error": "no_route_within_reference_budget"}
	var endpoints: Array[Vector2i] = []
	if not _verify_segments(map, path, 0, path.size() - 1, gate, endpoints):
		return {"error": _error}
	var steps: Array[Dictionary] = []
	for index in endpoints.size():
		var point: Vector2i = endpoints[index]
		if index == endpoints.size() - 1:
			# Walking to the verified entry avoids asking portal navigation
			# to replan toward a different, potentially disconnected center.
			steps.append({"scene": 0, "walk": [point.x, point.y],
				"to": target.record.portal_scene})
		else:
			steps.append({"scene": 0, "walk": [point.x, point.y]})
	return {"steps": steps, "planned_cells": path.size(),
		"entry": [endpoints[-1].x, endpoints[-1].y]}

func _verify_segments(map: MapScene, safe_path: Array, first: int, last: int,
		final_gate: int, endpoints: Array[Vector2i]) -> bool:
	if _queries >= MAX_QUERIES or Time.get_ticks_msec() > _deadline:
		_error = "segment_verification_budget_exhausted"
		return false
	var origin: Vector2i = safe_path[first]
	var goal: Vector2i = safe_path[last]
	_queries += 1
	var ordinary_path := map._find_grid_path(origin, goal)
	var valid := not ordinary_path.is_empty() and Vector2i(ordinary_path[-1]) == goal
	if valid:
		for value in ordinary_path:
			var crossed := _portal_at(Vector2i(value))
			if crossed >= 0 and (last != safe_path.size() - 1 or crossed != final_gate):
				valid = false
				break
	if valid:
		endpoints.append(goal)
		return true
	if last - first <= 1:
		_error = "ordinary_planner_cannot_follow_safe_segment"
		return false
	var middle := first + (last - first) / 2
	return _verify_segments(map, safe_path, first, middle, final_gate, endpoints) \
		and _verify_segments(map, safe_path, middle, last, final_gate, endpoints)

func _portal_at(cell: Vector2i) -> int:
	var foot := Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))
	for row in _rects:
		var rect: Rect2 = row.rect
		if rect.intersects(foot):
			return int(row.id)
	return -1
