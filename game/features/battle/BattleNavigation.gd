class_name BattleNavigation
extends Node
## Godot 原生四邻格求路；等长路线按既有「右、左、下、上」次序排序。
## 距离由 AStarGrid2D 计算，排序只保留同长路径与 AI 的稳定选择，不再手写洪泛遍历。

const SIZE := 32
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
var _terrain := AStarGrid2D.new()
var _movement := AStarGrid2D.new()
var _source_grid: Array = []
var _source_obstacles: Array = []
var _configured := false
var _previous_occupied: Array = []
var _fields: Dictionary = {}

func configure(grid: Array, obstacles: Array) -> void:
	if _configured and grid == _source_grid and obstacles == _source_obstacles:
		return
	_source_grid = grid.duplicate()
	_source_obstacles = obstacles.duplicate()
	_configured = true
	_previous_occupied.clear()
	_fields.clear()
	for astar in [_terrain, _movement]:
		astar.region = Rect2i(0, 0, SIZE, SIZE)
		astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
		astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		astar.update()
		for y in SIZE:
			for x in SIZE:
				var cell := Vector2i(x, y)
				astar.set_point_solid(cell, not _walkable(cell))

func reachable(origin: Vector2i, budget: int, occupied: Dictionary) -> Dictionary:
	for cell in _previous_occupied:
		if _movement.is_in_boundsv(cell):
			_movement.set_point_solid(cell, not _walkable(cell))
	_previous_occupied = occupied.keys()
	for cell in _previous_occupied:
		if _movement.is_in_boundsv(cell):
			_movement.set_point_solid(cell, true)
	var paths := _ordered_paths(origin, _distances(_movement, origin, budget))
	paths.erase(origin)
	return paths

func distance_field(origin: Vector2i) -> Dictionary:
	if _fields.has(origin):
		return _fields[origin]
	var distances := _distances(_terrain, origin)
	var ordered: Dictionary = {}
	for cell in _ordered_paths(origin, distances):
		ordered[cell] = distances[cell]
	if _fields.size() >= 32:
		_fields.clear()
	_fields[origin] = ordered
	return ordered

func _walkable(cell: Vector2i) -> bool:
	if cell.x < 2 or cell.y < 2 or cell.x > 29 or cell.y > 29 or _source_obstacles.has(cell):
		return false
	var index := cell.y * SIZE + cell.x
	# WarWay uses 0 for ordinary floor, 1..5 for placement regions, and
	# 128..255 for blocked cells or transient obstacles.
	return index < _source_grid.size() and (int(_source_grid[index]) & 0xff) < 128

func _distances(astar: AStarGrid2D, origin: Vector2i, budget: int = -1) -> Dictionary:
	var distances := {origin: 0}
	if not astar.is_in_boundsv(origin):
		return distances
	# 旧行为允许从被占用/已封锁的起点离开，但不能穿越其他阻挡。
	var was_solid := astar.is_point_solid(origin)
	astar.set_point_solid(origin, false)
	for y in range(2, 30):
		for x in range(2, 30):
			var cell := Vector2i(x, y)
			if cell == origin or astar.is_point_solid(cell):
				continue
			if budget >= 0 and absi(x - origin.x) + absi(y - origin.y) > budget:
				continue
			var path := astar.get_id_path(origin, cell)
			if not path.is_empty() and (budget < 0 or path.size() - 1 <= budget):
				distances[cell] = path.size() - 1
	astar.set_point_solid(origin, was_solid)
	return distances

func _ordered_paths(origin: Vector2i, distances: Dictionary) -> Dictionary:
	var paths := {origin: [origin]}
	var prefixes := {origin: ""}
	var layers: Dictionary = {}
	var maximum := 0
	for cell in distances:
		var cost := int(distances[cell])
		if cost == 0:
			continue
		if not layers.has(cost):
			layers[cost] = []
		layers[cost].append(cell)
		maximum = maxi(maximum, cost)
	for cost in range(1, maximum + 1):
		var cells: Array = layers.get(cost, [])
		for cell in cells:
			var best := ""
			var parent := origin
			for direction in DIRECTIONS.size():
				var previous: Vector2i = cell - DIRECTIONS[direction]
				if int(distances.get(previous, -1)) != cost - 1:
					continue
				var candidate := String(prefixes[previous]) + str(direction)
				if best.is_empty() or candidate < best:
					best = candidate
					parent = previous
			prefixes[cell] = best
			var path: Array = paths[parent].duplicate()
			path.append(cell)
			paths[cell] = path
		cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return prefixes[a] < prefixes[b])
		# 层内顺序影响 AI 的同分选择；先移除再按稳定次序插入。
		for cell in cells:
			var path: Array = paths[cell]
			paths.erase(cell)
			paths[cell] = path
	return paths
