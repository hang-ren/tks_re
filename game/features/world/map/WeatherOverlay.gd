class_name WeatherOverlay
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
##
## 贴图尺寸必须逐形态独立，不能共用一张再靠 scale 拉伸：
## 共用 3×32 竖线时实际渲染成 雨 32px / 雪 28.8px / 落叶 51px 的长条，
## 与原版线型全部不符（见 tests/weather_overlay_probe.gd 的逐项核对）。
## scale 一律 1.0，线长直接由贴图像素数表达；雨丝的 -13.3° 倾斜烘进贴图，
## 因此 angle 也归零——让每颗粒子的斜率与原版那条线段逐像素一致。
const KINDS := {
	1: {"amount": 150, "speed": Vector2(340.0, 520.0), "life": 1.9,
		"streak": Vector2i(5, 20),
		"color": Color(0.7, 0.8, 0.95, 0.5),
		"gravity": Vector2(-95.0, 420.0), "spread": 4.0, "direction": Vector2(-0.236, 1.0)},
	2: {"amount": 110, "speed": Vector2(18.0, 46.0), "life": 8.0,
		"streak": Vector2i(1, 14),
		"color": Color(0.94, 0.96, 1.0, 0.78),
		"gravity": Vector2(0.0, 26.0), "spread": 20.0, "direction": Vector2(0.0, 1.0)},
	3: {"amount": 46, "speed": Vector2(20.0, 40.0), "life": 10.0,
		"streak": Vector2i(4, 4),
		"color": Color(0.82, 0.58, 0.28, 0.72),
		"gravity": Vector2(-14.0, 22.0), "spread": 60.0, "direction": Vector2(0.0, 1.0)},
}

## 形态贴图按 kind 缓存：configure() 每次调用都会重设，但贴图只生成一次。
static var _textures: Dictionary = {}

var kind := 0

@onready var _particles: GPUParticles2D = $Particles
@onready var _material: ParticleProcessMaterial = _particles.process_material

func _ready() -> void:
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
	_particles.texture = _streak_texture(type)
	_material.direction = Vector3(spec["direction"].x, spec["direction"].y, 0.0)
	_material.spread = float(spec["spread"])
	_material.initial_velocity_min = speed.x
	_material.initial_velocity_max = speed.y
	_material.gravity = Vector3(spec["gravity"].x, spec["gravity"].y, 0.0)
	# 线长完全由贴图像素数表达，这里不再缩放，也不用 material.angle 造斜率：
	# 倾斜已烘进雨丝贴图，angle 必须为 0，否则斜率会被旋转叠加两次。
	_material.scale_min = 1.0
	_material.scale_max = 1.0
	_material.angle_min = 0.0
	_material.angle_max = 0.0
	_material.color = spec["color"]
	_particles.amount = int(spec["amount"])
	_particles.lifetime = float(spec["life"])
	# preprocess 让天气一打开就是满屏，而不是从空场慢慢填满。
	_particles.preprocess = float(spec["life"])
	_particles.emitting = true

## 单颗粒子的贴图：按 sub_405744 的线段画法逐像素生成。
##
## 原版不是贴图粒子，而是每颗粒子画一条线段：
##   雨   line(dx=-4.5, dy=+19)，1px Bresenham 斜线，线长 √(4.5²+19²) ≈ 19.53px
##   雪   14px 竖向短线
##   落叶 4×4 旋转菱形
## 所以贴图就是「那条线段本身」：1px 实心、无羽化、尺寸等于原版线段包围盒。
## 之前用 3px 宽带抗锯齿的竖线再靠 scale 拉长，线宽与线长两项都对不上原版。
func _streak_texture(type: int) -> Texture2D:
	if _textures.has(type):
		return _textures[type]
	var spec: Dictionary = KINDS[type]
	var size: Vector2i = spec["streak"]
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	match type:
		1:
			# 从右上到左下：dx=-4.5 → 5px 包围盒，dy=+19 → 20px（19.53 取整）。
			_bresenham(image, Vector2i(size.x - 1, 0), Vector2i(0, size.y - 1))
		2:
			# 竖向 1px 线，长度 14px。
			for y in size.y:
				image.set_pixel(0, y, Color(1, 1, 1, 1))
		3:
			# 4×4 菱形，行宽 2/4/4/2。
			for y in size.y:
				var half := 1 if (y == 0 or y == size.y - 1) else 2
				for x in range(2 - half, 2 + half):
					image.set_pixel(x, y, Color(1, 1, 1, 1))
	var texture := ImageTexture.create_from_image(image)
	_textures[type] = texture
	return texture

## 原版线段是 1px Bresenham，不是抗锯齿线。
func _bresenham(image: Image, from: Vector2i, to: Vector2i) -> void:
	var dx := absi(to.x - from.x)
	var dy := -absi(to.y - from.y)
	var sx := 1 if from.x < to.x else -1
	var sy := 1 if from.y < to.y else -1
	var err := dx + dy
	var current := from
	while true:
		image.set_pixel(current.x, current.y, Color(1, 1, 1, 1))
		if current == to:
			break
		var e2 := err * 2
		if e2 >= dy:
			err += dy
			current.x += sx
		if e2 <= dx:
			err += dx
			current.y += sy
