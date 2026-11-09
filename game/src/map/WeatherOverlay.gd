extends Node2D

## 原版 sub_405744：粒子生成矩形 = 画布 640×480 各外扩 150/40，
## 即 940×560 的生成区（左右各 150、上下各 40），行距 1712（1600 补丁后）。
## 因此粒子必须落在屏幕外的这圈缓冲带里，边缘才不会突然出现/消失。
const MARGIN_X := 150.0
const MARGIN_Y := 40.0
const AREA_W := 640.0 + MARGIN_X * 2.0
const AREA_H := 480.0 + MARGIN_Y * 2.0
const ORIGIN := Vector2(-MARGIN_X, -MARGIN_Y)

var kind := 0
var _drops: Array = []
var _time := 0.0

func configure(type: int) -> void:
	kind = type
	_drops.clear()
	_time = 0.0
	match type:
		1:
			for i in 150:
				_drops.append([randf() * AREA_W, randf() * AREA_H, randf_range(340.0, 520.0)])
		2:
			for i in 110:
				_drops.append([randf() * AREA_W, randf() * AREA_H, randf_range(18.0, 46.0), randf() * TAU])
		3:
			for i in 46:
				_drops.append([randf() * AREA_W, randf() * AREA_H, randf_range(20.0, 40.0), randf() * TAU, randf_range(-1.2, -0.3)])
	set_process(type > 0)
	queue_redraw()

func _process(delta: float) -> void:
	if kind == 0:
		return
	_time += delta
	match kind:
		1:
			for drop in _drops:
				drop[1] += float(drop[2]) * delta
				drop[0] -= float(drop[2]) * 0.28 * delta
				if drop[1] > AREA_H:
					drop[1] = -16.0
					drop[0] = randf() * AREA_W
				if drop[0] < -12.0:
					drop[0] = AREA_W
		2:
			for drop in _drops:
				drop[1] += float(drop[2]) * delta
				drop[0] += sin(_time * 0.7 + float(drop[3])) * 14.0 * delta
				if drop[1] > AREA_H:
					drop[1] = -10.0
					drop[0] = randf() * AREA_W
		3:
			for drop in _drops:
				drop[1] += float(drop[2]) * delta
				drop[0] += (sin(_time * 1.1 + float(drop[3])) * 22.0 + float(drop[4]) * 14.0) * delta
				if drop[1] > AREA_H or drop[0] < -20.0:
					drop[1] = -12.0
					drop[0] = randf() * AREA_W
	queue_redraw()

func _draw() -> void:
	match kind:
		1:
			for drop in _drops:
				var from := ORIGIN + Vector2(float(drop[0]), float(drop[1]))
				draw_line(from, from + Vector2(-4.5, 19.0), Color(0.7, 0.8, 0.95, 0.5), 1.2)
		2:
			for drop in _drops:
				var radius := clampf(float(drop[2]) * 0.062, 1.0, 3.0)
				draw_circle(ORIGIN + Vector2(float(drop[0]), float(drop[1])), radius, Color(0.94, 0.96, 1.0, 0.78))
		3:
			for drop in _drops:
				var pos := ORIGIN + Vector2(float(drop[0]), float(drop[1]))
				var angle := _time * 1.4 + float(drop[3])
				draw_set_transform(pos, angle, Vector2.ONE)
				draw_colored_polygon(
					PackedVector2Array([
						Vector2(0, -4), Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0),
					]),
					Color(0.82, 0.58, 0.28, 0.72)
				)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
