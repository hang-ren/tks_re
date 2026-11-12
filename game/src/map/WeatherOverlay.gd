extends Node2D
## 地图天气（原版 sub_405744 / sub_40D2A0 的粒子绘制）。
##
## 用引擎组件而不是手写粒子：
##   · 生成区、初速、生命周期、重力、散布角 → `GPUParticles2D` 的导出属性
##   · 单颗粒子的外观 → `ParticleProcessMaterial`（或每形态一套贴图）
##   · 每帧推进 `_drops[i][1] += v*delta` 与 `queue_redraw()` 的循环整段删除
##
## 保真依据：原版 sub_405744 的粒子生成矩形 = 画布 640×480 各外扩 150/40，
## 即 940×560 的生成区（左右各 150、上下各 40），行距 1712（16:9 补丁后）。
## 所以粒子必须落在屏幕外这一圈缓冲带里，边缘才不会突然出现/消失。
##
## 注意：脚本库里实际只出现 `SetWeather(1, on)`（全库 4 处），即雨。
## kind 2（雪）与 3（落叶）保留形态但同样走 GPUParticles2D，
## 不再为它们维护三套手写数组。

const MARGIN_X := 150.0
const MARGIN_Y := 40.0
const AREA_W := 640.0 + MARGIN_X * 2.0
const AREA_H := 480.0 + MARGIN_Y * 2.0
const ORIGIN := Vector2(-MARGIN_X, -MARGIN_Y)

## 原版三种形态的粒子数与速度区间（照抄逆向记录，不臆造）。
## 形态参数全部来自原版 sub_405744 的线段画法：
##   雨 line(dx=-4.5, dy=+19) → 倾角 atan(-4.5/19) ≈ -13.3°，线长 19.5px
##   雪 更短、几乎竖直（14px）
##   落叶 旋转菱形 4×4
const KINDS := {
	1: {"amount": 150, "speed": Vector2(340.0, 520.0), "life": 1.9,
		"width": 1.0, "angle": -13.3,
		"color": Color(0.7, 0.8, 0.95, 0.5),
		"gravity": Vector2(-95.0, 420.0), "spread": 4.0, "direction": Vector2(-0.236, 1.0)},
	2: {"amount": 110, "speed": Vector2(18.0, 46.0), "life": 8.0,
		"width": 0.9, "angle": 0.0,
		"color": Color(0.94, 0.96, 1.0, 0.78),
		"gravity": Vector2(0.0, 26.0), "spread": 20.0, "direction": Vector2(0.0, 1.0)},
	3: {"amount": 46, "speed": Vector2(20.0, 40.0), "life": 10.0,
		"width": 1.6, "angle": 0.0,
		"color": Color(0.82, 0.58, 0.28, 0.72),
		"gravity": Vector2(-14.0, 22.0), "spread": 60.0, "direction": Vector2(0.0, 1.0)},
}

var kind := 0

var _particles: GPUParticles2D
var _material: ParticleProcessMaterial

func _ready() -> void:
	_material = ParticleProcessMaterial.new()
	_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# 原版生成矩形 = 940×560 缓冲带；Box 形状的 extents 是半宽半高。
	_material.emission_box_extents = Vector3(AREA_W, AREA_H, 1.0) * 0.5
	_material.particle_flag_align_y = false
	_material.gravity = Vector3.ZERO
	_material.scale_min = 1.0
	_material.scale_max = 1.0

	_particles = GPUParticles2D.new()
	_particles.position = ORIGIN + Vector2(AREA_W, AREA_H) * 0.5
	_particles.emitting = false
	_particles.local_coords = false
	_particles.process_material = _material
	_particles.texture = _dot_texture()
	_particles.z_index = 1
	add_child(_particles)
	_apply(0)

func configure(type: int) -> void:
	_apply(type)

func _apply(type: int) -> void:
	kind = type
	if type <= 0 or not KINDS.has(type):
		_particles.emitting = false
		return
	var spec: Dictionary = KINDS[type]
	var speed: Vector2 = spec["speed"]
	_material.direction = Vector3(spec["direction"].x, spec["direction"].y, 0.0)
	_material.spread = float(spec["spread"])
	_material.initial_velocity_min = speed.x
	_material.initial_velocity_max = speed.y
	_material.gravity = Vector3(spec["gravity"].x, spec["gravity"].y, 0.0)
	# ParticleProcessMaterial 的 scale 是各向同性的，没法只拉长 y：
	# 所以「细长」由贴图本身的宽高比表达（3×32 的竖线），scale 只控制整体大小。
	_material.scale_min = float(spec["width"])
	_material.scale_max = float(spec["width"])
	# 让线段沿运动方向倾斜（原版雨丝是斜的，不是竖直的）。
	_material.angle_min = float(spec["angle"])
	_material.angle_max = float(spec["angle"])
	_material.color = spec["color"]
	_particles.amount = int(spec["amount"])
	_particles.lifetime = float(spec["life"])
	# preprocess 让天气一打开就是满屏，而不是从空场慢慢填满。
	_particles.preprocess = float(spec["life"])
	_particles.emitting = true

## 单颗粒子的贴图。
##
## 原版 sub_405744 不是贴图粒子，而是逐像素画线段：
## 雨/雪都是 `draw_line` 式的斜线（雨 [-4.5, +19]、雪更短），落叶是旋转菱形。
## 所以这里的贴图必须是**竖直细线 + 透明底**，再靠 ParticleProcessMaterial
## 的 direction/旋转把线拉成原版的斜向；用圆点会看起来像雪。
func _dot_texture() -> Texture2D:
	var height := 32
	var width := 3
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	# 一条 1px 宽、带抗锯齿边缘的竖线，落在贴图中轴上（3px 宽留 1px 抗锯齿余量）。
	var cx := (width - 1) * 0.5
	for y in height:
		# 两端淡出，避免雨丝突然出现/消失。
		var edge := minf(float(y) / 4.0, float(height - 1 - y) / 4.0)
		var alpha := clampf(edge, 0.0, 1.0)
		for x in width:
			var dx := absf(float(x) - cx)
			var line := clampf(1.0 - dx, 0.0, 1.0)
			if line > 0.0:
				image.set_pixel(x, y, Color(1, 1, 1, alpha * line))
	return ImageTexture.create_from_image(image)
