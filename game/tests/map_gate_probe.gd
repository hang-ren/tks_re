extends Node
## 原版路径线/SetBlock 的运行时核对。
## 只覆盖 TKMat 中带 d62 与五段路径线的真实门记录；不把普通传送盒当动态门。

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	GameState.reset_new_game()
	var gates_by_scene: Dictionary = {}
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 10:
			continue
		var raw: Array = record.get("raw", [])
		if raw.size() < 88 or int(raw[62]) <= 0:
			continue
		var has_line := false
		for group in 5:
			if int(raw[63 + group * 5]) != 0:
				has_line = true
				break
		if not has_line:
			continue
		var scene_id := int(record.get("scene", -1))
		if scene_id < 0:
			continue
		if not gates_by_scene.has(scene_id):
			gates_by_scene[scene_id] = []
		(gates_by_scene[scene_id] as Array).append(int(record.index))

	for scene_id in gates_by_scene.keys():
		_check_scene(int(scene_id), gates_by_scene[scene_id] as Array)
	print("MAP_GATE ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks,
		" scenes=", gates_by_scene.size(), " gates=", _gate_count(gates_by_scene))
	for error in _errors.slice(0, 20):
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _check_scene(scene_id: int, gate_ids: Array) -> void:
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.scene_id = scene_id
	map.scene_info = GameData.scene(scene_id)
	map.enter()
	map._ensure_astar()
	var initial_revision := map._l2_revision
	for gate_id in gate_ids:
		var entity: EntityRoot = map.entities.get(int(gate_id))
		if entity == null:
			_fail("scene%d gate%d missing" % [scene_id, gate_id])
			continue
		var lines: Array = entity.record.gate_lines()
		for line in lines:
			if line.marker == 0:
				continue
			for point in _line_points(line.start, line.end):
				_expect(map.l2_at(point.x, point.y), 0,
					"scene%d gate%d initial blocked %s" % [scene_id, gate_id, str(point)])
		var before_open := map._l2_revision
		map.set_entity_block(int(gate_id), false)
		_expect(map._l2_revision > before_open, true,
			"scene%d gate%d open bumps L2 revision" % [scene_id, gate_id])
		map._ensure_astar()
		_expect(map._astar_revision == map._l2_revision, true,
			"scene%d gate%d open rebuilds AStar" % [scene_id, gate_id])
		for line in lines:
			if line.marker == 0:
				continue
			for point in _line_points(line.start, line.end):
				_expect(map.l2_at(point.x, point.y), line.marker,
					"scene%d gate%d open marker %s" % [scene_id, gate_id, str(point)])
		map.set_entity_block(int(gate_id), true)
		for line in lines:
			if line.marker == 0:
				continue
			for point in _line_points(line.start, line.end):
				_expect(map.l2_at(point.x, point.y), 0,
					"scene%d gate%d close marker %s" % [scene_id, gate_id, str(point)])
	_expect(map._l2_revision > initial_revision, true,
		"scene%d gate edits advance revision" % scene_id)
	map.free()

func _line_points(start: Vector2i, end: Vector2i) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	var dx := absi(end.x - start.x)
	var dy := -absi(end.y - start.y)
	var sx := 1 if start.x < end.x else -1
	var sy := 1 if start.y < end.y else -1
	var err := dx + dy
	var x := start.x
	var y := start.y
	while true:
		points.append(Vector2i(x, y))
		if x == end.x and y == end.y:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy
	return points

func _gate_count(groups: Dictionary) -> int:
	var count := 0
	for ids in groups.values():
		count += (ids as Array).size()
	return count

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_fail("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _fail(message: String) -> void:
	_errors.append(message)
