extends Node
## 原版40723C的独立全图期望、优化掩码、移动与AStar通行空间对照。
const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
const STEP := 13
const FOOT := Vector2i(18, 16)
var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	GameState.reset_new_game()
	_synthetic_edges()
	_movement_sweep_cases()
	_incremental_astar_cases()
	_navigation_cache_cases()
	_portal_path_repro()
	_full_map_edges()
	print("MAP_COLLISION ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks)
	for error in _errors.slice(0, 20):
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _synthetic_edges() -> void:
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.map_size = Vector2(40, 40)
	map.l2_width = 40
	map.l2_height = 40
	map.l2_bytes.resize(1600)
	map.l2_bytes.fill(1)
	for x in range(14, 21):
		map.l2_bytes[14 * 40 + x] = 0
	_expect(map._walk_edge_flags_at(Vector2(18, 22), Vector2(18, 16)), 1, "top edge inclusive scan")
	map.l2_bytes.fill(1)
	for y in range(16, 29):
		map.l2_bytes[y * 40 + 27] = 0
	_expect(map._walk_edge_flags_at(Vector2(18, 22), Vector2(18, 16)), 0x1000, "right edge inclusive scan")
	map.l2_bytes.fill(1)
	map.l2_bytes[20 * 40 + 18] = 0
	_expect(map._walk_edge_flags_at(Vector2(18, 22), Vector2(18, 16)), 0, "interior pixels do not replace four edge checks")
	map.l2_bytes.fill(1)
	for x in range(40):
		map.l2_bytes[8 * 40 + x] = 0
	var masks := map._walk_masks_for(FOOT)
	_expect(map._walk_edge_flags_from_masks(Vector2i(18, 16), FOOT, masks.horizontal, masks.vertical),
		map._walk_edge_flags_at(Vector2(18, 16), Vector2(18, 16)), "prefix mask matches direct edge scan")
	map.free()

func _full_map_edges() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline/original_map_collision_20261112.json"))
	for row in fixture.maps:
		var map := MAP_SCENE.instantiate() as MapScene
		add_child(map)
		map.scene_id = int(row.scene)
		map.scene_info = GameData.scene(map.scene_id)
		map.map_size = Vector2(row.size[0], row.size[1])
		map._load_collision_layers()
		var masks := map._walk_masks_for(FOOT)
		var signature := HashingContext.new()
		signature.start(HashingContext.HASH_SHA256)
		var written := 0
		for x in range(0, map.l2_width, STEP):
			for y in range(0, map.l2_height, STEP):
				var pos := Vector2i(x, y)
				var flags := map._walk_edge_flags_from_masks(pos, FOOT, masks.horizontal, masks.vertical)
				var pair := PackedByteArray([flags & 0xFF, (flags >> 8) & 0xFF])
				signature.update(pair)
				written += 1
		var actual := signature.finish().hex_encode()
		_expect([actual, written], [String(row.flags_sha256), int(row.samples)], "map%d original flags" % map.scene_id)
		for i in 64:
			var x := (i * 97 + 3) % map.l2_width
			var y := (i * 53 + 5) % map.l2_height
			var pos := Vector2i(x, y)
			_expect(map._walk_edge_flags_from_masks(pos, FOOT, masks.horizontal, masks.vertical),
				map._walk_edge_flags_at(Vector2(pos), Vector2(FOOT)), "map%d direct%d" % [map.scene_id, i])
		map.free()
	print("MAP_COLLISION original maps=", fixture.maps.size(), " step=", STEP)

func _movement_sweep_cases() -> void:
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.map_size = Vector2(40, 40)
	map.l2_width = 40
	map.l2_height = 40
	map.l2_bytes.resize(1600)
	map.l2_bytes.fill(1)
	# Eastward motion against the north edge follows 407AA8 case 3: nudge down
	# one pixel, then keep moving parallel to the wall without crossing it.
	for x in range(9, 28):
		map.l2_bytes[14 * 40 + x] = 0
	var slid := map._sweep_walk_axis(Vector2(18, 22), Vector2(1, 0), 3, Vector2(18, 16))
	_expect(slid, Vector2(19, 23), "407AA8 east slides off north edge")
	var parallel := map._sweep_walk_axis(slid, Vector2(8, 0), 3, Vector2(18, 16))
	_expect(parallel, Vector2(27, 23), "parallel travel after edge slide")
	# A one-pixel wall still blocks a long step; samples cannot tunnel through it.
	map.l2_bytes.fill(1)
	for y in range(40):
		map.l2_bytes[y * 40 + 28] = 0
	var stopped := map._sweep_walk_axis(Vector2(18, 22), Vector2(20, 0), 3, Vector2(18, 16))
	_expect(stopped.x <= 18.0, true, "407AA8 thin wall never tunnels")
	# Directional response table transcribed from original 407AA8's 1..8 switch.
	var cases: Array = [
		[1, 0x1001, Vector2(-1, 1)], [2, 1, Vector2(1, 1)],
		[3, 1, Vector2(0, 1)], [4, 0x100, Vector2(1, -1)],
		[5, 0x1000, Vector2(-1, 0)], [6, 0x100, Vector2(-1, -1)],
		[7, 0x110, Vector2(1, -1)], [8, 0x10, Vector2(1, -1)],
	]
	for row in cases:
		_expect(map._original_walk_slide_offset(int(row[0]), int(row[1])), row[2],
			"407AA8 direction %d" % int(row[0]))
	# Gate/path-line writes invalidate the cached edge masks before the next query.
	map.l2_bytes.fill(1)
	var before_masks := map._walk_masks_for(FOOT)
	_expect(map._walk_edge_flags_from_masks(Vector2i(18, 18), FOOT,
		before_masks.horizontal, before_masks.vertical), 0, "open gate mask")
	map._l2_write(18, 10, 0)
	var after_masks := map._walk_masks_for(FOOT)
	_expect(map._walk_edge_flags_from_masks(Vector2i(18, 18), FOOT,
		after_masks.horizontal, after_masks.vertical), 1, "closed gate invalidates mask")
	map.free()

func _incremental_astar_cases() -> void:
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.map_size = Vector2(40, 40)
	map.l2_width = 40
	map.l2_height = 40
	map.l2_bytes.resize(1600)
	map.l2_bytes.fill(1)
	map._ensure_astar()
	var grid := map._astar
	for change in [[0, 0, 0], [39, 39, 0], [18, 10, 0], [20, 20, 0],
			[18, 10, 7], [0, 0, 1], [39, 39, 1], [20, 20, 2]]:
		map._l2_write(change[0], change[1], change[2])
		map._ensure_astar()
		_expect(map._astar == grid, true, "incremental update reuses grid")
		_expect(map._astar_revision, map._l2_revision, "incremental revision synchronized")
		for y in 40:
			for x in 40:
				var point := Vector2i(x, y)
				var solid := map._walk_edge_flags_at(Vector2(point), Vector2(16, 10)) != 0
				_expect(map._astar.is_point_solid(point), solid,
					"incremental change %s point %s" % [str(change), str(point)])
	var revision := map._l2_revision
	map._l2_write(20, 20, 2)
	_expect(map._l2_revision, revision, "identical write does not invalidate")
	map.free()

func _navigation_cache_cases() -> void:
	MapScene.clear_navigation_cache()
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.scene_id = 0
	map.map_size = Vector2(40, 40)
	map.l2_width = 40
	map.l2_height = 40
	map.l2_bytes.resize(1600)
	map.l2_bytes.fill(1)
	map._ensure_astar()
	var grid := map._astar
	# Leave with a pending edit: the cached snapshot must describe the grid,
	# rather than the latest unprocessed collision data.
	map._l2_write(10, 10, 0)
	map.free()
	map = MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.scene_id = 0
	map.map_size = Vector2(40, 40)
	map.l2_width = 40
	map.l2_height = 40
	map.l2_bytes.resize(1600)
	map.l2_bytes.fill(1)
	map._l2_write(30, 30, 0)
	map._ensure_astar()
	_expect(map._astar == grid, true, "world grid is reused across map instances")
	for y in 40:
		for x in 40:
			var point := Vector2i(x, y)
			var solid := map._walk_edge_flags_at(Vector2(point), Vector2(16, 10)) != 0
			_expect(grid.is_point_solid(point), solid, "restored grid point %s" % str(point))
	map.free()
	MapScene.clear_navigation_cache()
	_expect(MapScene._world_navigation_cache.is_empty(), true, "navigation cache can be released")

func _portal_path_repro() -> void:
	var map := MAP_SCENE.instantiate() as MapScene
	add_child(map)
	map.scene_id = 15
	map.scene_info = GameData.scene(15)
	map.enter()
	map.player.set_map_position(Vector2(536, 444))
	var start := Vector2i(536, 444)
	var goal := Vector2i(590, 476)
	var path := map._find_grid_path(start, goal)
	var start_edges := map._walk_edge_flags_at(Vector2(start), map.player.get_box_size())
	var goal_edges := map._walk_edge_flags_at(Vector2(goal), map.player.get_box_size())
	var entries: Array = map.portal_entry_candidates(4317, Vector2(goal))
	var entry: Vector2i = entries[0][1] if not entries.is_empty() else Vector2i(-1, -1)
	var entry_path: Array = map._find_grid_path(start, entry) if entry.x >= 0 else []
	_expect(goal_edges != 0, true, "portal center retains original edge collision")
	_expect(entry.x >= 0, true, "portal has walkable entry")
	_expect(map._portal_at(entry) == 4317, true, "portal entry remains target portal")
	_expect(map._walk_edge_flags_at(Vector2(entry), map.player.get_box_size()), 0,
		"portal entry has clear four edges")
	_expect(entry_path.is_empty(), false, "portal entry is reachable")
	print("MAP_COLLISION portal_repro start_edges=0x", String.num_int64(start_edges, 16),
		" goal_edges=0x", String.num_int64(goal_edges, 16), " path=", path.size(),
		" entry=", entry, " entry_path=", entry_path.size(),
		" start_l2=", map.l2_at(start.x, start.y), " goal_l2=", map.l2_at(goal.x, goal.y))
	map.free()

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_errors.append("%s actual=%s expected=%s" % [label, actual, expected])
