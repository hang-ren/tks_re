extends Node
## Audit every original portal destination against its target map's foot collision.

const EXPECTED_ROUTES := 395

var _routes_by_scene: Dictionary = {}
var _invalid: Array[Dictionary] = []
var _ignored_origin_sentinels: Array[Dictionary] = []
var _orphan_origin_records: Array[Dictionary] = []
var _incoming_route_counts: Dictionary = {}
var _failures: Array[String] = []
var _route_count := 0
var _checked_count := 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	GameState.reset_new_game()
	_collect_routes()
	_check_alternate_wiring()
	var scene_ids: Array = _routes_by_scene.keys()
	scene_ids.sort()
	for scene_value in scene_ids:
		_check_scene(int(scene_value), _routes_by_scene[scene_value] as Array)
	_write_report()
	print("MAP_PORTAL_LANDING AUDIT complete routes=", _route_count,
		" checked=", _checked_count, " scenes=", scene_ids.size(), " invalid=", _invalid.size(),
		" failures=", _failures.size())
	for failure in _failures:
		push_error(failure)
	get_tree().quit(1 if not _failures.is_empty() else 0)


func _check_alternate_wiring() -> void:
	# Entity 2007 is an original-release portal with d60/d61 set. Verify the
	# real MapScene -> Main signal payload carries the final landing coordinates.
	var packed := load(MapScene.scene_path_for(7)) as PackedScene
	if packed == null:
		_failures.append("alternate wiring source map 7 failed to load")
		return
	var map := packed.instantiate() as MapScene
	add_child(map)
	map.enter(Vector2i(118, 551), 1)
	var portal: EntityRoot = map.entities.get(2007)
	var captured: Array = []
	map.scene_change_requested.connect(func(scene_id: int, x: int, y: int, direction: int,
		final_x: int, final_y: int) -> void:
		captured.append([scene_id, x, y, direction, final_x, final_y]))
	if portal == null:
		_failures.append("alternate wiring portal 2007 missing")
	else:
		map._request_portal_change(portal)
		if captured != [[6, 441, 361, 7, 395, 421]]:
			_failures.append("portal 2007 final landing payload changed: %s" % str(captured))
	map.free()


func _collect_routes() -> void:
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 10:
			continue
		var target_scene := int(record.get("target", -1))
		var target_x := int(record.get("target_x", -1))
		var target_y := int(record.get("target_y", -1))
		if target_scene < 0 or target_x < 0 or target_y < 0:
			continue
		var raw: Array = record.get("raw", [])
		var alternate := Vector2i(
			int(raw[60]) if raw.size() > 60 else 0,
			int(raw[61]) if raw.size() > 61 else 0)
		var primary := Vector2i(target_x, target_y)
		var landing := alternate if alternate.x != 0 or alternate.y != 0 else primary
		_route_count += 1
		if target_scene == 0 and landing == Vector2i.ZERO:
			_ignored_origin_sentinels.append({
				"source_scene": int(record.get("scene", -1)),
				"source_portal": int(record.get("index", -1)),
				"flags": int(record.get("flags", 0)),
				"gate_block_mode": int(raw[62]) if raw.size() > 62 else 0,
			})
			continue
		var route := {
			"source_scene": int(record.get("scene", -1)),
			"source_portal": int(record.get("index", -1)),
			"target_scene": target_scene,
			"primary": primary,
			"alternate": alternate,
			"spawn": landing,
			"direction": int(record.get("raw", [])[56]) if record.get("raw", []).size() > 56 else 0,
		}
		_incoming_route_counts[target_scene] = int(_incoming_route_counts.get(target_scene, 0)) + 1
		if not _routes_by_scene.has(target_scene):
			_routes_by_scene[target_scene] = []
		(_routes_by_scene[target_scene] as Array).append(route)
	if _route_count != EXPECTED_ROUTES:
		_failures.append("portal route count changed: %d != %d" % [_route_count, EXPECTED_ROUTES])
	# The original release contains an isolated scene-179 map with two zero-origin
	# exits. No portal record points into scene 179, so these are not reachable from
	# the normal portal graph and must not be reported as gameplay landing bugs.
	for routes in _routes_by_scene.values():
		for route in routes:
			if route.spawn != Vector2i.ZERO or route.target_scene == route.source_scene:
				continue
			if int(_incoming_route_counts.get(route.source_scene, 0)) != 0:
				continue
			route["orphan_origin"] = true


func _check_scene(scene_id: int, routes: Array) -> void:
	if not MapScene.has_scene(scene_id):
		_failures.append("target map %d has no scene" % scene_id)
		return
	var route: Dictionary = routes[0]
	for candidate in routes:
		if not bool(candidate.get("orphan_origin", false)):
			route = candidate
			break
	var packed := load(MapScene.scene_path_for(scene_id)) as PackedScene
	if packed == null:
		_failures.append("target map %d failed to load" % scene_id)
		return
	GameState.reset_new_game()
	var map := packed.instantiate() as MapScene
	if map == null:
		_failures.append("target map %d failed to instantiate" % scene_id)
		return
	add_child(map)
	map.enter(Vector2i(route.spawn), int(route.direction))
	map.set_process(false)
	map.set_process_unhandled_input(false)
	if map.player == null:
		_failures.append("target map %d has no player" % scene_id)
		map.free()
		return
	for arrival in routes:
		var point := Vector2i(arrival.spawn)
		_checked_count += 1
		if bool(arrival.get("orphan_origin", false)):
			_orphan_origin_records.append({
				"source_scene": int(arrival.source_scene),
				"source_portal": int(arrival.source_portal),
				"target_scene": scene_id,
				"primary": [int(arrival.primary.x), int(arrival.primary.y)],
				"target": [int(point.x), int(point.y)],
				"reason": "source scene has no incoming type10 portal record",
			})
			continue
		var walkable := map.can_walk(Vector2(point), map.player)
		if walkable:
			continue
		var escape_directions := _escape_directions(map, point)
		_invalid.append({
			"source_scene": int(arrival.source_scene),
			"source_portal": int(arrival.source_portal),
			"target_scene": scene_id,
			"primary": [int(arrival.primary.x), int(arrival.primary.y)],
			"alternate": [int(arrival.alternate.x), int(arrival.alternate.y)],
			"spawn": [point.x, point.y],
			"direction": int(arrival.direction),
			"center_l2": map.l2_at(point.x, point.y),
			"edge_flags": map._walk_edge_flags_at(Vector2(point), map.player.get_box_size()),
			"escape_directions": escape_directions,
		})
	map.free()


func _escape_directions(map: MapScene, point: Vector2i) -> Array[int]:
	var vectors := [
		Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1),
		Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1),
	]
	var result: Array[int] = []
	for index in vectors.size():
		map.player.set_map_position(Vector2(point))
		var before := map.player.position
		map._move_player(vectors[index] * 8.0)
		if map.player.position.distance_squared_to(before) > 0.0001:
			result.append(index + 1)
	map.player.set_map_position(Vector2(point))
	return result


func _write_report() -> void:
	var output_path := OS.get_environment("SANGUO_PORTAL_LANDING_OUTPUT")
	if output_path.is_empty():
		return
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	if file == null:
		_failures.append("cannot write portal landing report: " + output_path)
		return
	file.store_string(JSON.stringify({
		"routes": _route_count,
		"checked": _checked_count,
		"invalid": _invalid,
		"ignored_origin_sentinels": _ignored_origin_sentinels,
		"orphan_origin_records": _orphan_origin_records,
		"failures": _failures,
	}, "\t") + "\n")
