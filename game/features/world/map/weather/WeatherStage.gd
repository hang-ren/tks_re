class_name WeatherStage
extends Node2D
## 常驻天气舞台：大地图、室外小地图、战场共用同一份实现。
##
## 结构（WeatherStage.tscn）：
##   Sky             —— 全屏天色/云 shader（远景氛围）
##   Fx/Veil         —— 远景淡雨幕 shader（暴雨/雷霆）
##   Fx/Haze         —— 烈阳热浪
##   Fx/Streak       —— 历史近景 shader 雨丝；整改后**不再使用**，保留节点兼容旧引用
##   RainParticles   —— 复用 WeatherOverlay 的 5×20 雨丝粒子，承担近景雨层
##
## 粒子契约（第 11.2 节）：
##   · 暴雨上限 150 颗、雷霆上限 110 颗，其余天气关闭；
##   · 同一天气重复 apply 幂等，不重启粒子、不重复连接信号；
##   · 关闭天气立即 visible=false 并停止发射，尾粒子不留在画面上；
##   · 每个宿主一份实例；ShaderMaterial / ParticleProcessMaterial 全部实例隔离。
##
## 天候编号沿用 1..6：1 烈阳 2 暴雨 3 风云 4 天阴 5 皓月 6 雷霆。

const SKY_SIZE := Vector2(640.0, 480.0)

## 每种天候的三层参数。veil / streak 为 null 表示该层关闭。
## 数值都是美术口径（不透明度、列数、速度），不是战斗数值。
const WEATHER_TABLE := {
	1: {  # 烈阳
		"sky": {"density": 0.0, "tint": Color(1.00, 0.86, 0.62), "cloud": Color(0.98, 0.90, 0.74),
			"opacity": 0.13, "wash": 1.0, "speed": Vector2(0.003, 0.001)},
		"veil": null,
		"haze": {"strength": 1.0, "amplitude": 1.6, "wave_scale": 80.0, "wave_speed": 1.6},
		"rain": null,
	},
	2: {  # 暴雨：远景淡雨幕 + 近景 GPU 雨粒子（150）
		"sky": {"density": 0.85, "tint": Color(0.14, 0.17, 0.24), "cloud": Color(0.30, 0.34, 0.42),
			"opacity": 0.0, "wash": 0.35, "speed": Vector2(0.012, 0.002)},
		"veil": {"columns": 460.0, "length": 0.030, "width": 0.60, "speed": 0.55,
			"slant": 0.16, "opacity": 0.55, "color": Color(0.72, 0.82, 0.95)},
		"haze": null,
		"rain": {"particle_kind": 1, "amount": 150, "lifetime": 1.9, "velocity": Vector2(340, 520), "opacity": 1.0},
	},
	3: {  # 风云
		"sky": {"density": 0.70, "tint": Color(0.70, 0.76, 0.90), "cloud": Color(0.62, 0.68, 0.80),
			"opacity": 0.26, "wash": 0.06, "speed": Vector2(0.040, 0.006)},
		"veil": null,
		"haze": null,
		"rain": null,
	},
	4: {  # 天阴
		"sky": {"density": 0.90, "tint": Color(0.24, 0.26, 0.30), "cloud": Color(0.42, 0.44, 0.48),
			"opacity": 0.18, "wash": 0.45, "speed": Vector2(0.006, 0.001)},
		"veil": null,
		"haze": null,
		"rain": null,
	},
	5: {  # 皓月
		"sky": {"density": 0.30, "tint": Color(0.30, 0.38, 0.58), "cloud": Color(0.44, 0.52, 0.72),
			"opacity": 0.26, "wash": 0.9, "speed": Vector2(0.004, 0.001)},
		"veil": null,
		"haze": null,
		"rain": null,
	},
	6: {  # 雷霆：远景雨幕 + 更少的近景雨粒子（110）
		"sky": {"density": 0.92, "tint": Color(0.10, 0.12, 0.17), "cloud": Color(0.24, 0.26, 0.32),
			"opacity": 0.0, "wash": 0.30, "speed": Vector2(0.016, 0.003)},
		"veil": {"columns": 360.0, "length": 0.026, "width": 0.5, "speed": 0.6,
			"slant": 0.10, "opacity": 0.42, "color": Color(0.66, 0.72, 0.86)},
		"haze": null,
		"rain": {"particle_kind": 1, "amount": 110, "lifetime": 1.9, "velocity": Vector2(340, 520), "opacity": 1.0},
	},
}

## 当前表现天候；0=关闭。
var kind := 0
## 地图 host 提供的相机；用于天空 shader 的 0.1 视差偏移。战场不设。
var parallax_camera: Camera2D = null

var _applied := false
var _host_active := true
## 低端降级：环境变量开启时按比例降低粒子数（不改贴图/生成区/速度）。
const LOW_END_PARTICLE_SCALE := 0.5
var _low_end := OS.get_environment("SANGUO_WEATHER_LOW_END") == "1"

@onready var _sky_rect: ColorRect = $Sky
@onready var _veil: ColorRect = $Fx/Veil
@onready var _streak: ColorRect = $Fx/Streak
@onready var _haze: ColorRect = $Fx/Haze
@onready var _rain: WeatherOverlay = $RainParticles
@onready var _sky_material: ShaderMaterial = _sky_rect.material
@onready var _veil_material: ShaderMaterial = _veil.material
@onready var _haze_material: ShaderMaterial = _haze.material

func _ready() -> void:
	# 实例隔离：子资源在两个 host 同时存在时绝不能共享。
	_sky_material = _sky_material.duplicate() as ShaderMaterial
	_veil_material = _veil_material.duplicate() as ShaderMaterial
	_haze_material = _haze_material.duplicate() as ShaderMaterial
	_sky_rect.material = _sky_material
	_veil.material = _veil_material
	_haze.material = _haze_material
	# 历史近景 shader 层不再上屏；粒子层接替近景。
	_streak.visible = false
	# WeatherOverlay 的材质按场景实例隔离，其配置脚本持有同一材质引用。
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)
	apply(0)

## 切换天候。0 表示关闭舞台（室内、无天气、宿主隐藏）。
func apply(weather: int) -> void:
	weather = weather if WEATHER_TABLE.has(weather) else 0
	if weather == kind and _applied:
		_sync_activity()
		return
	kind = weather
	_applied = true
	if weather <= 0 or not WEATHER_TABLE.has(weather):
		_sky_rect.visible = false
		_veil.visible = false
		_streak.visible = false
		_haze.visible = false
		_stop_rain()
		set_process(false)
		return
	var spec: Dictionary = WEATHER_TABLE[weather]
	_apply_sky(spec["sky"])
	_apply_rain_veil(spec["veil"])
	_apply_haze(spec.get("haze"))
	_sync_activity()
	if is_processing():
		_update_parallax()

func set_parallax_camera(camera: Camera2D) -> void:
	parallax_camera = camera
	_sync_activity()

## 宿主隐藏/显示时停止或恢复粒子发射，避免隐藏宿主继续逐帧处理。
func set_host_active(active: bool) -> void:
	_host_active = active
	_sync_activity()

func _process(_delta: float) -> void:
	if parallax_camera != null:
		_update_parallax()

## 天空视差：云采样按相机位置 0.1 滚动比偏移（不再依赖 ParallaxBackground）。
func _update_parallax() -> void:
	var offset := -parallax_camera.global_position * 0.1 / SKY_SIZE
	_sky_material.set_shader_parameter("camera_offset", offset)

func _on_visibility_changed() -> void:
	_sync_activity()

func _sync_activity() -> void:
	var active := _host_active and is_visible_in_tree() and kind > 0
	set_process(active and is_instance_valid(parallax_camera))
	if not active:
		_stop_rain()
		return
	_apply_rain_particles(WEATHER_TABLE[kind].get("rain"))

func _stop_rain() -> void:
	_rain.visible = false
	_rain.configure(0)
	var particles: GPUParticles2D = _rain.get_node("Particles")
	particles.emitting = false
	# GPUParticles2D.amount 最小为 1；隐藏 + 停止发射已经立即清掉可见尾粒子。
	particles.amount = 1

func _apply_sky(sky: Dictionary) -> void:
	_sky_rect.visible = float(sky["opacity"]) > 0.0
	_sky_material.set_shader_parameter("cloud_density", float(sky["density"]))
	_sky_material.set_shader_parameter("sky_tint", sky["tint"])
	_sky_material.set_shader_parameter("cloud_color", sky["cloud"])
	_sky_material.set_shader_parameter("opacity", float(sky["opacity"]))
	_sky_material.set_shader_parameter("wash_base", float(sky["wash"]))
	_sky_material.set_shader_parameter("cloud_speed", sky["speed"])

func _apply_haze(spec: Variant) -> void:
	if spec == null:
		_haze.visible = false
		_haze_material.set_shader_parameter("strength", 0.0)
		return
	var haze: Dictionary = spec
	_haze.visible = true
	_haze_material.set_shader_parameter("strength", float(haze["strength"]))
	_haze_material.set_shader_parameter("amplitude", float(haze["amplitude"]))
	_haze_material.set_shader_parameter("wave_scale", float(haze["wave_scale"]))
	_haze_material.set_shader_parameter("wave_speed", float(haze["wave_speed"]))

func _apply_rain_veil(spec: Variant) -> void:
	if spec == null:
		_veil.visible = false
		return
	var rain: Dictionary = spec
	_veil.visible = true
	_veil_material.set_shader_parameter("columns", float(rain["columns"]))
	_veil_material.set_shader_parameter("streak_length", float(rain["length"]))
	_veil_material.set_shader_parameter("streak_width", float(rain["width"]))
	_veil_material.set_shader_parameter("fall_speed", float(rain["speed"]))
	_veil_material.set_shader_parameter("slant", float(rain["slant"]))
	_veil_material.set_shader_parameter("opacity", float(rain["opacity"]))
	_veil_material.set_shader_parameter("rain_color", rain["color"])

## 近景雨层：复用 WeatherOverlay 的雨丝粒子；数量/透明度由本表集中配置。
func _apply_rain_particles(spec: Variant) -> void:
	if spec == null:
		_stop_rain()
		return
	var rain: Dictionary = spec
	if int(rain.get("particle_kind", 0)) != 1:
		_stop_rain()
		return
	_rain.visible = true
	if _rain.kind != 1:
		_rain.configure(1)
	var particles: GPUParticles2D = _rain.get_node("Particles")
	var amount := int(rain["amount"])
	if _low_end:
		amount = maxi(1, int(round(float(amount) * LOW_END_PARTICLE_SCALE)))
	if particles.amount != amount:
		particles.amount = amount
	particles.lifetime = float(rain.get("lifetime", 1.9))
	particles.preprocess = particles.lifetime
	# 近景雨丝颜色/透明度/速度由共享配置给出；贴图、生成区仍沿用 WeatherOverlay。
	var material: ParticleProcessMaterial = particles.process_material
	var velocity: Vector2 = rain.get("velocity", Vector2(340, 520))
	material.initial_velocity_min = velocity.x
	material.initial_velocity_max = velocity.y
	material.color = Color(0.78, 0.86, 0.98, float(rain.get("opacity", 1.0)))
	particles.modulate = Color(1, 1, 1, 1)
	particles.emitting = true
