extends Node
## R04 边缘传送落点运行探针。
##
## 只验证当前复刻端在真实 MapScene 挂载路径下的首帧位置、初始稳定性、
## 以及沿原版 407AA8 方向逐拍输入时是否能脱离异常落点。
## 原版坐标/边标记来源：r04_portal_edge_audit_20261113.md；
## 碰撞/侧移语义来源：original_tks_rea/headless/game-0040723c.json、
## game-00407aa8.json。该探针不推断原版运行时首拍结果。

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")

const CASES: Array[Dictionary] = [
	{
		"portal": 492,
		"target_scene": 0,
		"spawn": Vector2i(1445, 2311),
		"direction": 6,
		"expected_edges": 0,
		"expected_walkable": true,
		"expected_escape": [1, 2, 3, 4, 5, 6, 7, 8],
	},
	{
		"portal": 1074,
		"target_scene": 0,
		"spawn": Vector2i(1826, 2146),
		"direction": 8,
		"expected_edges": 0,
		"expected_walkable": true,
		"expected_escape": [1, 2, 3, 4, 5, 6, 7, 8],
	},
	{
		"portal": 4339,
		"target_scene": 51,
		"spawn": Vector2i(57, 525),
		"direction": 0,
		"expected_edges": 0x11,
		"expected_walkable": false,
		"expected_escape": [1, 2, 3, 4, 5, 6, 7],
	},
]

const DIRECTIONS: Array[Vector2] = [
	Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1),
	Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1),
]

var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	GameState.reset_new_game()
	for row in CASES:
		_check_case(row)
	print("PORTAL_EDGE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " cases=", CASES.size())
	for error in _errors:
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _check_case(row: Dictionary) -> void:
	var scene_id := int(row.target_scene)
	var packed := load(MapScene.scene_path_for(scene_id)) as PackedScene
	_expect(packed != null, true, "portal%d target scene loaded" % int(row.portal))
	if packed == null:
		return
	var map := packed.instantiate() as MapScene
	_expect(map != null, true, "portal%d MapScene instantiated" % int(row.portal))
	if map == null:
		return
	add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(row.spawn), int(row.direction))
	_expect(map.player != null, true, "portal%d player exists" % int(row.portal))
	if map.player == null:
		map.free()
		return

	var spawn := Vector2i(row.spawn)
	var first_pos := Vector2i(roundi(map.player.position.x), roundi(map.player.position.y))
	var edges := map._walk_edge_flags_at(Vector2(spawn), map.player.get_box_size())
	_expect(first_pos, spawn, "portal%d first-frame position" % int(row.portal))
	_expect(edges, int(row.expected_edges), "portal%d first-frame edge flags" % int(row.portal))
	_expect(map.can_walk(Vector2(spawn), map.player), bool(row.expected_walkable),
		"portal%d initial center walkability" % int(row.portal))
	# target_dir=0 means the original record direction is preserved; the current
	# scene 51 protagonist record is direction 8. Only the valid direction domain
	# is asserted here because no original runtime first-frame capture is available.
	_expect(map.player.direction >= 1 and map.player.direction <= 8, true,
		"portal%d first-frame direction is valid" % int(row.portal))

	# 无输入保持首帧，不得自行弹回或漂移。
	map._move_player(Vector2.ZERO)
	_expect(Vector2i(roundi(map.player.position.x), roundi(map.player.position.y)), spawn,
		"portal%d no-input stable" % int(row.portal))

	var actual_escape: Array[int] = []
	var movement_by_direction: Dictionary = {}
	for index in DIRECTIONS.size():
		map.player.set_map_position(Vector2(spawn))
		var before := map.player.position
		map._move_player(DIRECTIONS[index] * 8.0)
		var after := map.player.position
		var moved := after.distance_squared_to(before) > 0.0001
		movement_by_direction[index + 1] = [roundi(after.x), roundi(after.y)]
		if moved:
			actual_escape.append(index + 1)
	_expect(actual_escape, Array(row.expected_escape),
		"portal%d escape directions" % int(row.portal))
	print("PORTAL_EDGE portal=", int(row.portal),
		" target=", scene_id, " spawn=", spawn,
		" first=", first_pos, " dir=", map.player.direction,
		" edges=0x", String.num_int64(edges, 16),
		" escape=", actual_escape, " positions=", movement_by_direction)
	map.free()

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_errors.append("%s actual=%s expected=%s" % [label, actual, expected])
