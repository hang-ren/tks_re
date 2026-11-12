extends Node
## Diagnose type-110 clicks from original portal arrival points.
## Uses MapScene's real click, movement, interaction and inventory updates.

const MAX_TICKS: int = 3600

var _rows: Array[Dictionary] = []
var _failures: Array[String] = []


func _ready() -> void:
	_ensure_move_actions()
	call_deferred("_run")


func _run() -> void:
	GameState.reset_new_game()
	_check_walk_kernel()
	var pickups_by_scene: Dictionary = {}
	var entries_by_scene: Dictionary = {}
	for record in GameData.entities.values():
		var entity_type: int = int(record.get("type", 0))
		if entity_type == 110:
			var pickup_scene: int = int(record.get("scene", -1))
			if not pickups_by_scene.has(pickup_scene):
				pickups_by_scene[pickup_scene] = []
			(pickups_by_scene[pickup_scene] as Array).append(record)
		elif entity_type == 10:
			var target_scene: int = int(record.get("target", -1))
			var raw: Array = record.get("raw", [])
			if target_scene < 0 or raw.size() <= 56:
				continue
			var spawn := Vector2i(int(record.get("target_x", -1)), int(record.get("target_y", -1)))
			if spawn.x < 0 or spawn.y < 0:
				continue
			if not entries_by_scene.has(target_scene):
				entries_by_scene[target_scene] = []
			(entries_by_scene[target_scene] as Array).append({
				"source_scene": int(record.get("scene", -1)),
				"source_portal": int(record.get("index", -1)),
				"spawn": spawn,
				"direction": int(raw[56]),
			})

	var scene_ids: Array = pickups_by_scene.keys()
	scene_ids.sort()
	for scene_key in scene_ids:
		var scene_id: int = int(scene_key)
		var case_filter := OS.get_environment("SANGUO_PICKUP_APPROACH_CASE")
		if not case_filter.is_empty() and int(case_filter.get_slice(":", 0)) != scene_id:
			continue
		var map: MapScene = _mount(scene_id)
		if map == null:
			continue
		if map.player == null:
			_failures.append("scene%d player missing" % scene_id)
			map.free()
			continue

		var scene_pickups: Array = pickups_by_scene[scene_id]
		scene_pickups.sort_custom(func(a, b): return int(a.index) < int(b.index))
		var scene_entries: Array = entries_by_scene.get(scene_id, [])
		if scene_entries.is_empty():
			# Keep uncovered scenes visible in the report instead of silently dropping them.
			scene_entries = [{
				"source_scene": -1,
				"source_portal": -1,
				"spawn": Vector2i(int(map.player.position.x), int(map.player.position.y)),
				"direction": 0,
			}]
		for entry in scene_entries:
			for record in scene_pickups:
				var key := "%d:%d:%d" % [scene_id, int(record.index), int(entry.source_portal)]
				if not case_filter.is_empty() and key != case_filter:
					continue
				await _check_pickup(map, entry, record)
		map.free()

	var output_path: String = OS.get_environment("SANGUO_PICKUP_APPROACH_OUTPUT")
	if not output_path.is_empty():
		var file := FileAccess.open(output_path, FileAccess.WRITE)
		if file == null:
			_failures.append("cannot write output: " + output_path)
		else:
			file.store_string(JSON.stringify({"rows": _rows, "failures": _failures}, "\t") + "\n")

	var counts: Dictionary = {}
	if _rows.size() != (1 if not OS.get_environment("SANGUO_PICKUP_APPROACH_CASE").is_empty() else 101):
		_failures.append("pickup approach case coverage changed: %d" % _rows.size())
	for row in _rows:
		var key: String = row.result
		counts[key] = int(counts.get(key, 0)) + 1
	print("MAP_PICKUP_APPROACH ", "PASS" if _failures.is_empty() else "FAIL",
		" rows=", _rows.size(), " results=", JSON.stringify(counts))
	for failure in _failures:
		push_error(failure)
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check_pickup(map: MapScene, entry: Dictionary, record: Variant) -> void:
	var entity_id: int = int(record.index)
	var entity: EntityRoot = map.entities.get(entity_id)
	if entity == null:
		_failures.append("scene%d pickup%d missing" % [map.scene_id, entity_id])
		return

	GameState.reset_new_game()
	map.input_locks.clear()
	map.input_locked = false
	map._move_tick_accum = 0.0
	entity.pickup_taken = (int(record.flags) & 0x100) != 0
	entity.record.flags = int(record.flags)
	entity.set_entity_enabled((int(record.flags) & 1) != 0)
	entity.set_entity_visible((int(record.flags) & 2) != 0)
	var entry_position: Vector2 = entry.spawn
	map.player.set_map_position(entry_position)
	var valid_entry_position: bool = map.can_walk(entry_position, map.player)
	var entry_direction: int = int(entry.direction)
	if entry_direction >= 1 and entry_direction <= 8:
		map.player.set_direction_value(entry_direction)
	map.move_target_active = false
	map.pending_click_entity = -1
	var click_point: Vector2 = entity.record.box.get_center()
	var selected: EntityRoot = map.entity_at(click_point)
	var box_samples: int = 0
	var cursor_target_samples: int = 0
	var selected_target_samples: int = 0
	var expected_item: int = entity.record.pickup_groups()[0].item_min \
		if not entity.record.pickup_groups().is_empty() else 0
	var before_count := GameState.item_count(expected_item)
	var center_selected := selected
	var exposed_point_mode := OS.get_environment("SANGUO_PICKUP_APPROACH_EXPOSED_POINT") == "1"
	var cancel_repeat_mode := OS.get_environment("SANGUO_PICKUP_APPROACH_CANCEL_REPEAT") == "1"
	for yi in 5:
		for xi in 5:
			var point: Vector2 = entity.record.box.position + entity.record.box.size \
				* Vector2(xi / 4.0, yi / 4.0)
			box_samples += 1
			if map._cursor_hits(entity, point):
				cursor_target_samples += 1
			if map.entity_at(point) == entity:
				selected_target_samples += 1
	if exposed_point_mode:
		var found_exposed_point := false
		for yi in 5:
			for xi in 5:
				var point: Vector2 = entity.record.box.position + entity.record.box.size \
					* Vector2(xi / 4.0, yi / 4.0)
				if map.entity_at(point) == entity:
					click_point = point
					found_exposed_point = true
					break
			if found_exposed_point:
				break
		if not found_exposed_point:
			_failures.append("scene%d pickup%d has no exposed sampled click point" \
				% [map.scene_id, entity_id])
		selected = map.entity_at(click_point)
	var start_distance: float = _manhattan(entry_position, entity.position)
	var initial_range: bool = map.within_interact_range(entity)
	var result: String
	var ticks: int = 0
	var first_interaction_range_tick: int = -1
	var final_position: Vector2 = entry_position
	var requested_target: Vector2 = entity.position
	var movement_started := false
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)

	if not entity.enabled_state or not entity.visible_state:
		result = "inactive_in_current_state"
	elif selected != entity:
		result = "intercepted_by_%d" % selected.entity_id if selected != null else "missed_click"
	elif not valid_entry_position:
		result = "invalid_entry_position"
	elif initial_range:
		# A new in-range interaction must cancel an older click walk immediately.
		map.move_target_active = true
		map.click_target = entry_position + Vector2(100, 100)
		map.handle_world_click(click_point)
		result = "ready_immediate"
	else:
		map.handle_world_click(click_point)
		requested_target = map.click_target
		if not map.move_target_active:
			result = "click_did_not_start_walk"
		else:
			movement_started = true
			while map.move_target_active and ticks < MAX_TICKS:
				map._handle_player_movement(MapScene.ENTITY_TICK_SECONDS)
				ticks += 1
				final_position = map.player.position
				var bytes := PackedByteArray()
				bytes.resize(8)
				bytes.encode_s32(0, int(final_position.x))
				bytes.encode_s32(4, int(final_position.y))
				trace.update(bytes)
				if first_interaction_range_tick < 0 and map.within_interact_range(entity):
					first_interaction_range_tick = ticks
				if cancel_repeat_mode and ticks >= int(_approach_fixture()[
					"%d:%d:%d" % [map.scene_id, entity_id, int(entry.source_portal)]
				].first_repeat_tick):
					break
			if map.move_target_active:
				if cancel_repeat_mode:
					var repeat_fixture: Dictionary = _approach_fixture()[
						"%d:%d:%d" % [map.scene_id, entity_id, int(entry.source_portal)]
					]
					if ticks != int(repeat_fixture.first_repeat_tick) \
							or final_position != Vector2(repeat_fixture.final[0], repeat_fixture.final[1]):
						_failures.append("pickup repeat boundary changed before keyboard cancel")
					var cancel_action := _available_cancel_action(map)
					if cancel_action.is_empty():
						_failures.append("no walkable keyboard direction at repeated pickup boundary")
					else:
						var before_cancel := map.player.position
						Input.action_press(cancel_action)
						map._handle_player_movement(MapScene.ENTITY_TICK_SECONDS)
						Input.action_release(cancel_action)
						if map.move_target_active or map.pending_click_entity != -1 \
								or map.player.position == before_cancel:
							_failures.append("keyboard input did not cancel repeated pickup approach")
						else:
							result = "repeat_cancelled_by_" + String(cancel_action)
				else:
					result = "walk_active_in_range" if first_interaction_range_tick > 0 \
						else "tick_limit_outside_range"
			elif map.within_interact_range(entity):
				result = "walk_stopped_in_range"
			elif final_position.distance_to(requested_target) <= 4.0:
				result = "walk_reached_target_out_of_range"
			else:
				result = "blocked_outside_range"
	var granted := entity.pickup_taken
	var item_delta := GameState.item_count(expected_item) - before_count
	if (initial_range or first_interaction_range_tick > 0) and selected == entity \
			and entity.record.pickup_mode == 1 and not granted:
		_failures.append("scene%d pickup%d entered range without grant from portal%d" \
			% [map.scene_id, entity_id, int(entry.source_portal)])
	if granted and (item_delta <= 0 or map.move_target_active):
		_failures.append("scene%d pickup%d grant must stop walking and add item" \
			% [map.scene_id, entity_id])
	var astar_diagnostic: Dictionary = {}
	if movement_started and result in ["tick_limit_outside_range", "blocked_outside_range"]:
		astar_diagnostic = _diagnose_astar_reachability(map, entry_position, entity,
			requested_target)

	var row := {
		"entity": entity_id,
		"scene": map.scene_id,
		"source_scene": int(entry.source_scene),
		"source_portal": int(entry.source_portal),
		"spawn": [entry_position.x, entry_position.y],
		"item": expected_item,
		"interact_distance": entity.record.interact_distance,
		"distance_at_click": start_distance,
		"click_point": [click_point.x, click_point.y],
		"center_selected_entity": center_selected.entity_id if center_selected != null else -1,
		"selected_entity": selected.entity_id if selected != null else -1,
		"box_samples": box_samples,
		"cursor_target_samples": cursor_target_samples,
		"selected_target_samples": selected_target_samples,
		"active_at_entry": (int(record.flags) & 3) == 3,
		"valid_entry_position": valid_entry_position,
		"requested_target": [requested_target.x, requested_target.y],
		"ticks": ticks,
		"first_interaction_range_tick": first_interaction_range_tick,
		"final": [final_position.x, final_position.y],
		"final_distance": _manhattan(final_position, entity.position),
		"pickup_granted": granted,
		"item_count_delta": item_delta,
		"move_active_after": map.move_target_active,
		"timeline_sha256": trace.finish().hex_encode(),
		"result": result,
	}
	row.merge(astar_diagnostic, true)
	_rows.append(row)
	var fixture: Dictionary = _approach_fixture()
	var key := "%d:%d:%d" % [map.scene_id, entity_id, int(entry.source_portal)]
	if not fixture.has(key):
		_failures.append("unexpected pickup approach case " + key)
	else:
		var expected: Dictionary = fixture[key]
		var expected_grant: bool = bool(expected.in_range) \
			and not String(expected.initial_click_classification).begins_with("intercepted") \
			and String(expected.initial_click_classification) != "inactive_in_current_state"
		if exposed_point_mode:
			expected_grant = bool(expected.in_range) and selected == entity
		if granted != expected_grant:
			_failures.append("pickup approach %s grant=%s expected=%s" \
				% [key, granted, expected_grant])
		if movement_started and not cancel_repeat_mode:
			if ticks != int(expected.ticks) or row.timeline_sha256 != expected.timeline_sha256 \
					or final_position != Vector2(expected.final[0], expected.final[1]):
				_failures.append("pickup approach %s original integer movement trace differs" % key)
	if granted:
		# _pickup_entity releases its input lock after the same 0.9s shown in game.
		# Keep the map alive until its coroutine completes; no orphaned timer awaits.
		await get_tree().create_timer(0.92).timeout
		var count_after_grant := GameState.item_count(expected_item)
		map.handle_world_click(click_point)
		await get_tree().process_frame
		if GameState.item_count(expected_item) != count_after_grant:
			_failures.append("scene%d pickup%d repeated click granted another item" \
				% [map.scene_id, entity_id])


var _fixture: Dictionary = {}


func _check_walk_kernel() -> void:
	var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		"res://tests/baseline/original_pickup_motion_20261113.json"))
	var kernel: Dictionary = original.kernel
	var map := (load("res://features/world/map/MapScene.tscn") as PackedScene).instantiate() as MapScene
	add_child(map)
	var walk := map.click_walk
	for row in kernel.directions:
		walk.begin(Vector2i(row.start[0], row.start[1]), Vector2i(row.target[0], row.target[1]), int(row.mode))
		if walk.direction != int(row.direction):
			_failures.append("original click direction mismatch: " + str(row))
	for row in kernel.lines:
		var points := MapClickWalk.line_points(Vector2i(row.start[0], row.start[1]),
			Vector2i(row.target[0], row.target[1]), int(row.budget))
		var expected: Array[Vector2i] = []
		for point in row.points:
			expected.append(Vector2i(point[0], point[1]))
		if points != expected:
			_failures.append("original click line mismatch: " + str(row))
	map.map_size = Vector2(kernel.size[0], kernel.size[1])
	map.l2_width = int(kernel.size[0])
	map.l2_height = int(kernel.size[1])
	map.l2_bytes.resize(map.l2_width * map.l2_height)
	map.l2_bytes.fill(1)
	for point in kernel.walls:
		map.l2_bytes[int(point[1]) * map.l2_width + int(point[0])] = 0
	var foot := Vector2(kernel.foot[0], kernel.foot[1])
	var edge_query := func(point: Vector2i) -> int: return map._walk_edge_flags_at(Vector2(point), foot)
	for row in kernel.ticks:
		var start := Vector2i(row.start[0], row.start[1])
		walk.begin(start, Vector2i(row.target[0], row.target[1]), int(row.mode))
		var result := walk.advance(start, int(row.budget), Rect2i(Vector2i.ZERO, Vector2i(map.map_size)), edge_query)
		if result.position != Vector2i(row.position[0], row.position[1]) or result.moving != row.moving:
			_failures.append("original click tick mismatch: " + str(row))
	map.free()
	print("MAP_CLICK_WALK_KERNEL ", "PASS" if _failures.is_empty() else "FAIL",
		" directions=", kernel.directions.size(), " lines=", kernel.lines.size(), " ticks=", kernel.ticks.size())


func _approach_fixture() -> Dictionary:
	if _fixture.is_empty():
		var original: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			"res://tests/baseline/original_pickup_motion_20261113.json"))
		for row in original.rows:
			_fixture["%d:%d:%d" % [row.scene, row.entity, row.portal]] = row
	return _fixture


func _available_cancel_action(map: MapScene) -> StringName:
	var directions: Array[Dictionary] = [
		{"action": &"move_up", "step": Vector2.UP},
		{"action": &"move_right", "step": Vector2.RIGHT},
		{"action": &"move_down", "step": Vector2.DOWN},
		{"action": &"move_left", "step": Vector2.LEFT},
	]
	for direction in directions:
		var destination: Vector2 = map.player.position + direction.step \
			* map.player.speed * MapScene.ENTITY_TICK_SECONDS
		if map.can_walk(destination, map.player):
			return direction.action
	return &""


func _diagnose_astar_reachability(map: MapScene, start_position: Vector2,
		entity: EntityRoot, requested_target: Vector2) -> Dictionary:
	if not map._ensure_astar():
		return {"astar_available": false}
	var start := Vector2i(int(start_position.x), int(start_position.y))
	var target := Vector2i(int(requested_target.x), int(requested_target.y))
	if start.x < 0 or start.y < 0 or start.x >= int(map.map_size.x) \
			or start.y >= int(map.map_size.y):
		return {"astar_available": true, "astar_start_valid": false}
	var target_valid := target.x >= 0 and target.y >= 0 \
		and target.x < int(map.map_size.x) and target.y < int(map.map_size.y)
	var target_solid := not target_valid or map._astar.is_point_solid(target)
	var target_path: Array = []
	if target_valid and not target_solid:
		target_path = map._find_grid_path(start, target)
	var limit := map.interact_distance(entity)
	var center := Vector2i(int(entity.position.x), int(entity.position.y))
	if limit <= 0:
		return {"astar_available": true, "astar_start_valid": not map._astar.is_point_solid(start),
			"astar_click_target_solid": target_solid, "astar_click_path_steps": target_path.size(),
			"astar_range_goal": [], "astar_range_path_steps": -1,
			"astar_range_search_complete": false, "astar_candidates_checked": 0}
	var candidates: Array[Vector2i] = []
	for y in range(maxi(0, center.y - limit), mini(int(map.map_size.y), center.y + limit + 1)):
		for x in range(maxi(0, center.x - limit), mini(int(map.map_size.x), center.x + limit + 1)):
			var candidate := Vector2i(x, y)
			if absf(float(x) - entity.position.x) + absf(float(y) - entity.position.y) \
					> float(limit) or map._astar.is_point_solid(candidate):
				continue
			candidates.append(candidate)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return absf(float(a.x - start.x)) + absf(float(a.y - start.y)) \
			< absf(float(b.x - start.x)) + absf(float(b.y - start.y)))
	var checked := 0
	for candidate in candidates:
		if candidate == start:
			return {"astar_available": true, "astar_start_valid": true,
				"astar_click_target_solid": target_solid,
				"astar_click_path_steps": target_path.size(),
				"astar_range_goal": [candidate.x, candidate.y],
				"astar_range_goal_distance": absf(float(candidate.x) - entity.position.x) \
					+ absf(float(candidate.y) - entity.position.y),
				"astar_range_path_steps": 0, "astar_range_search_complete": true,
				"astar_candidates_checked": checked}
		var candidate_path: Array = map._find_grid_path(start, candidate)
		checked += 1
		if not candidate_path.is_empty():
			return {
				"astar_available": true,
				"astar_start_valid": not map._astar.is_point_solid(start),
				"astar_click_target_solid": target_solid,
				"astar_click_path_steps": target_path.size(),
				"astar_range_goal": [candidate.x, candidate.y],
				"astar_range_goal_distance": absf(float(candidate.x) - entity.position.x) \
					+ absf(float(candidate.y) - entity.position.y),
				"astar_range_path_steps": candidate_path.size(),
				"astar_range_search_complete": true,
				"astar_candidates_checked": checked,
			}
		if checked >= 8:
			break
	return {
		"astar_available": true,
		"astar_start_valid": not map._astar.is_point_solid(start),
		"astar_click_target_solid": target_solid,
		"astar_click_path_steps": target_path.size(),
		"astar_range_goal": [],
		"astar_range_path_steps": -1,
		"astar_range_search_complete": checked >= candidates.size(),
		"astar_candidates_checked": checked,
	}


func _mount(scene_id: int) -> MapScene:
	var packed: PackedScene = load(MapScene.scene_path_for(scene_id)) as PackedScene
	if packed == null:
		_failures.append("scene%d packed scene missing" % scene_id)
		return null
	var map: MapScene = packed.instantiate() as MapScene
	add_child(map)
	map.enter()
	map.set_process(false)
	for entity in map.entities.values():
		entity.set_process(false)
	return map


func _manhattan(from: Vector2, to: Vector2) -> float:
	return absf(to.x - from.x) + absf(to.y - from.y)


func _ensure_move_actions() -> void:
	# Main registers these actions before gameplay. The probe mounts MapScene
	# directly, so register empty actions to reproduce the neutral input state.
	for action in ["move_up", "move_down", "move_left", "move_right"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
