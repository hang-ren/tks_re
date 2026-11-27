extends Node
## 天气粒子形态与原版 sub_405744 的逐项核对。
##
## 原版不是贴图粒子，而是逐像素画线段（逆向记录）：
##   雨   line(dx=-4.5, dy=+19) → 倾角 ≈ -13.3°，线长 √(4.5²+19²) ≈ 19.53px
##   雪   更短、几乎竖直 → 14px
##   落叶 旋转菱形 4×4
## 生成区 = 画布 640×480 各外扩 150/40 → 940×560，粒子只落在屏幕外缓冲带里。
##
## 本探针把「贴图尺寸 × ParticleProcessMaterial.scale」还原成实际渲染的线长/尺寸，
## 与上面的原版数字逐项对比，偏差超过 1px 即 FAIL。
const WEATHER_SCENE := preload("res://features/world/map/WeatherOverlay.tscn")

## 原版线型规格（来自 sub_405744 的线段画法，单位 px）。
## bbox = 线段的包围盒；opaque = 实心像素数。
## 1px Bresenham 线段的实心像素数等于线长（取整），所以 opaque 能同时锁住
## 「线长对不对」和「线宽是不是 1px」——3px 宽带线会让 opaque 变成约 3 倍。
const EXPECT := {
	1: {"bbox": Vector2i(5, 20), "opaque": 20, "opaque_tolerance": 2},
	2: {"bbox": Vector2i(1, 14), "opaque": 14, "opaque_tolerance": 1},
	3: {"bbox": Vector2i(4, 4), "opaque": 12, "opaque_tolerance": 2},
}

var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var overlay := WEATHER_SCENE.instantiate()
	add_child(overlay)
	await get_tree().process_frame

	_check_spawn_area(overlay)
	for kind in [1, 2, 3]:
		overlay.configure(kind)
		await get_tree().process_frame
		_check_kind(overlay, kind)

	var output := OS.get_environment("SANGUO_WEATHER_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify({
			"checks": _checks,
			"errors": _errors,
			"kinds": _kind_table(overlay),
		}, "\t") + "\n")
	for error in _errors:
		push_error(error)
	print("WEATHER_OVERLAY ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks)
	get_tree().quit(0 if _errors.is_empty() else 1)

## 生成区必须覆盖 640×480 外扩 150/40 的缓冲带。
func _check_spawn_area(overlay: Node) -> void:
	var particles: GPUParticles2D = overlay.get_node("Particles")
	var material: ParticleProcessMaterial = particles.process_material
	var extents := material.emission_box_extents
	var center := particles.position
	var min_x := center.x - extents.x
	var max_x := center.x + extents.x
	var min_y := center.y - extents.y
	var max_y := center.y + extents.y
	_expect("生成区左边界", min_x, -150.0, 0.5)
	_expect("生成区右边界", max_x, 790.0, 0.5)
	_expect("生成区上边界", min_y, -40.0, 0.5)
	_expect("生成区下边界", max_y, 520.0, 0.5)

## 单形态：贴图像素尺寸 = 原版线段包围盒，且必须 1:1 渲染（scale 锁死 1.0）。
func _check_kind(overlay: Node, kind: int) -> void:
	var particles: GPUParticles2D = overlay.get_node("Particles")
	var material: ParticleProcessMaterial = particles.process_material
	var texture: Texture2D = particles.texture
	if texture == null:
		_push("kind %d：particles.texture 为空" % kind)
		return
	var image := texture.get_image()
	if image == null:
		_push("kind %d：贴图无法取出 Image" % kind)
		return
	var size := image.get_size()
	var spec: Dictionary = EXPECT[kind]
	var bbox: Vector2i = spec["bbox"]
	_expect("kind %d 包围盒宽(px)" % kind, float(size.x), float(bbox.x), 0.5)
	_expect("kind %d 包围盒高(px)" % kind, float(size.y), float(bbox.y), 0.5)
	# 贴图必须 1:1 上屏，否则线长又被 scale 改掉，包围盒核对就失去意义。
	_expect("kind %d scale_min" % kind, float(material.scale_min), 1.0, 0.001)
	_expect("kind %d scale_max" % kind, float(material.scale_max), 1.0, 0.001)
	# 倾斜已烘进贴图；material.angle 必须为 0，否则斜率被叠加两次。
	_expect("kind %d angle" % kind, float(material.angle_min), 0.0, 0.01)
	var opaque := _opaque_pixels(image)
	_expect("kind %d 实心像素" % kind, float(opaque), float(spec["opaque"]), float(spec["opaque_tolerance"]))

func _kind_table(overlay: Node) -> Array:
	var rows: Array = []
	var particles: GPUParticles2D = overlay.get_node("Particles")
	var material: ParticleProcessMaterial = particles.process_material
	for kind in [1, 2, 3]:
		overlay.configure(kind)
		var texture: Texture2D = particles.texture
		var image: Image = texture.get_image() if texture != null else null
		var size := image.get_size() if image != null else Vector2i.ZERO
		rows.append({
			"kind": kind,
			"texture": [size.x, size.y],
			"scale": float(material.scale_min),
			"angle": float(material.angle_min),
			"amount": particles.amount,
			"lifetime": particles.lifetime,
			"opaque_px": _opaque_pixels(image) if image != null else 0,
		})
	overlay.configure(1)
	return rows

func _opaque_pixels(image: Image) -> int:
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.05:
				count += 1
	return count

func _expect(label: String, actual: float, expected: float, tolerance: float) -> void:
	_checks += 1
	if absf(actual - expected) > tolerance:
		_push("%s：实测 %.2f，原版 %.2f（容差 %.2f）" % [label, actual, expected, tolerance])

func _push(message: String) -> void:
	_errors.append(message)
