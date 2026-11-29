class_name MapClickWalk
extends Node
## 原版407430/407AA8点击行走：整数逐点采样、固定方向、每拍d50预算。
## 不负责地形存储与交互；MapScene注入四边查询并处理移动结果。

const DIRECTIONS: Array[Vector2] = [Vector2.UP, Vector2(1, -1), Vector2.RIGHT,
	Vector2(1, 1), Vector2.DOWN, Vector2(-1, 1), Vector2.LEFT, Vector2(-1, -1)]

var target := Vector2i.ZERO
var direction := 5


func begin(start: Vector2i, destination: Vector2i, direction_mode: int) -> void:
	target = destination
	direction = _direction_to(start, destination, direction_mode)


func facing_vector() -> Vector2:
	return DIRECTIONS[direction - 1] if direction >= 1 and direction <= 8 else Vector2.ZERO


func advance(start: Vector2i, budget: int, bounds: Rect2i, edges_at: Callable) -> Dictionary:
	return step(start, target, direction, budget, bounds, edges_at)


## 点击行走与SetWalk都走407AA8，使用同一整数采样/滑动内核。
static func step(start: Vector2i, destination: Vector2i, facing: int,
		budget: int, bounds: Rect2i, edges_at: Callable) -> Dictionary:
	var current := start
	if budget <= 0:
		return {"position": current, "moving": false}
	var sampled_target := false
	while budget > 0:
		var points := line_points(current, destination, budget)
		if points.is_empty():
			return {"position": current, "moving": false}
		sampled_target = sampled_target or points[-1] == destination
		var blocked_index := -1
		var edges := 0
		for index in points.size():
			if not bounds.has_point(points[index]):
				return {"position": current, "moving": false}
			edges = int(edges_at.call(points[index]))
			if edges != 0:
				blocked_index = index
				break
		if blocked_index < 0:
			return {"position": points[-1], "moving": not sampled_target}
		var offset: Variant = slide_offset(facing, edges)
		if offset == null:
			return {"position": current, "moving": false}
		var corrected: Vector2i = points[blocked_index] + Vector2i(offset)
		if corrected == current or not bounds.has_point(corrected) \
				or int(edges_at.call(corrected)) != 0:
			return {"position": current, "moving": false}
		current = corrected
		budget -= blocked_index + 1
	return {"position": current, "moving": not sampled_target and current != destination}


## 407430：不包含起点，每个主轴像素一项，误差从0开始。
static func line_points(start: Vector2i, goal: Vector2i, budget: int) -> Array[Vector2i]:
	var point := start
	var dx := absi(goal.x - point.x)
	var dy := absi(goal.y - point.y)
	var sx := 1 if point.x < goal.x else -1
	var sy := 1 if point.y < goal.y else -1
	var error := 0
	var result: Array[Vector2i] = []
	for _step in mini(maxi(dx, dy), budget):
		if dx > dy:
			point.x += sx
			error += dy
			if error >= dx:
				error -= dx
				point.y += sy
		else:
			point.y += sy
			error += dx
			if error >= dy:
				error -= dy
				point.x += sx
		result.append(point)
	return result


## 407AA8逐方向四边修正。6/8分支的0xfffff为原样本字面常量。
static func slide_offset(facing: int, edges: int) -> Variant:
	var offset := Vector2i.ZERO
	match facing:
		1, 5:
			offset.y = (1 if (edges & 1) != 0 else 0) if facing == 1 \
				else (-1 if (edges & 0x100) != 0 else 0)
			if (edges & 0x10) != 0:
				offset.x = 1
			elif (edges & 0x1000) != 0:
				offset.x = -1
			else:
				return null
		3, 7:
			offset.x = (-1 if (edges & 0x1000) != 0 else 0) if facing == 3 \
				else (1 if (edges & 0x10) != 0 else 0)
			if (edges & 1) != 0:
				offset.y = 1
			elif (edges & 0x100) != 0:
				offset.y = -1
			else:
				return null
		2:
			if (edges & 1) != 0:
				return Vector2i(1, 1)
			return Vector2i(-1, -1) if (edges & 0x1000) != 0 else null
		4:
			if (edges & 0x100) != 0:
				return Vector2i(1, -1)
			return Vector2i(-1, 1) if (edges & 0x1000) != 0 else null
		6:
			if (edges & 0x100) != 0:
				return Vector2i(-1, -1)
			return Vector2i(1, 1) if (edges & 0xfffff) != 0 else null
		8:
			if (edges & 1) != 0:
				return Vector2i(-1, 1)
			return Vector2i(1, -1) if (edges & 0xfffff) != 0 else null
	return offset


static func _direction_to(start: Vector2i, goal: Vector2i, mode: int) -> int:
	var dx := absi(goal.x - start.x)
	var dy := absi(goal.y - start.y)
	if mode == 4:
		# 4075C0四向模式的Y判断有-5px偏置，不能用八向结果直接除二。
		if start.x < goal.x:
			if goal.y < start.y - 5:
				return 2 if dy < dx else 1
			return 3 if dy < dx else 4
		if goal.y < start.y - 5:
			return 7 if dy < dx else 8
		return 6 if dy < dx else 5
	if mode == 8:
		if dy * 3 < dx:
			return 3 if start.x < goal.x else 7
		if dx * 3 < dy:
			return 1 if goal.y < start.y else 5
		if goal.y < start.y:
			return 2 if start.x < goal.x else 8
		return 4 if start.x < goal.x else 6
	return 0
