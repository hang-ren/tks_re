class_name WeatherStage
extends Node
## 常驻天气舞台：用 shader 分层绘制环境天气（不是原版 sub_405744 的逐线段粒子）。
##
## 结构见 WeatherStage.tscn，四层从远到近：
##   SkyBack/ParallaxLayer  —— 天色与云，motion_scale 0.1，相机走动时几乎不动
##   Fx/Veil                —— 远景雨幕：细、慢、淡
##   Fx/Streak              —— 近景雨丝：粗、快、亮
##   Fx/Haze                —— 烈阳热浪：读屏后按正弦偏移采样
##
## 层号 4/5：压在地图与世界内的头顶气泡之上（气泡是 Node2D，跟着角色走，
## 雨落在它前面是合理的），只低于 HoverHint(8) 与光标层(120)，UI 不会被糊住。
## 两档雨幕共用 weather_rain.gdshader，只换 uniform，所以"远近"是参数差不是两套实现；
## 真正的视差来自 ParallaxLayer 的滚动比（云层慢、雨层跟着画面）。
##
## 天候编号沿用原版 GameData.weather_state_for_skill 的 1..6：
##   1 烈阳 2 暴雨 3 风云 4 天阴 5 皓月 6 雷霆
## 这里只管"看起来像什么"，数值加成在 WeatherCombat 里（独立乘区，不动原版 WEATHER_BOOST）。

const SKY_LAYER_NAME := "Sky"

## 每种天候的三层参数。veil / streak 为 null 表示该层关闭。
## 数值都是美术口径（不透明度、列数、速度），不是战斗数值。
const WEATHER_TABLE := {
	1: {  # 烈阳：无云无雨，只压一层暖调
		"sky": {"density": 0.0, "tint": Color(1.00, 0.86, 0.62), "cloud": Color(0.98, 0.90, 0.74),
			"opacity": 0.13, "wash": 1.0, "speed": Vector2(0.003, 0.001)},
		"veil": null,
		"streak": null,
		"haze": {"strength": 1.0, "amplitude": 1.6, "wave_scale": 80.0, "wave_speed": 1.6},
	},
	2: {  # 暴雨：双档雨幕，不压暗（2.5D 平面不做全屏后处理）
		# opacity=0 表示天色层整体不参与：只留雨滴。
		"sky": {"density": 0.85, "tint": Color(0.14, 0.17, 0.24), "cloud": Color(0.30, 0.34, 0.42),
			"opacity": 0.0, "wash": 0.35, "speed": Vector2(0.012, 0.002)},
		"veil": {"columns": 460.0, "length": 0.030, "width": 0.60, "speed": 0.55,
			"slant": 0.16, "opacity": 0.30, "color": Color(0.72, 0.82, 0.95)},
		"streak": {"columns": 260.0, "length": 0.085, "width": 0.34, "speed": 1.15,
			"slant": 0.16, "opacity": 0.65, "color": Color(0.80, 0.88, 1.00)},
		"haze": null,
	},
	3: {  # 风云：少量云朵，跑得快
		# wash 必须低：=1 时云层退化成均匀洗色，看不出云形。
		"sky": {"density": 0.70, "tint": Color(0.70, 0.76, 0.90), "cloud": Color(0.62, 0.68, 0.80),
			"opacity": 0.26, "wash": 0.06, "speed": Vector2(0.040, 0.006)},
		"veil": null,
		"streak": null,
		"haze": null,
	},
	4: {  # 天阴：浓灰云，整体压暗
		"sky": {"density": 0.90, "tint": Color(0.24, 0.26, 0.30), "cloud": Color(0.42, 0.44, 0.48),
			"opacity": 0.18, "wash": 0.45, "speed": Vector2(0.006, 0.001)},
		"veil": null,
		"streak": null,
		"haze": null,
	},
	5: {  # 皓月：冷调，薄云
		"sky": {"density": 0.30, "tint": Color(0.30, 0.38, 0.58), "cloud": Color(0.44, 0.52, 0.72),
			"opacity": 0.26, "wash": 0.9, "speed": Vector2(0.004, 0.001)},
		"veil": null,
		"streak": null,
		"haze": null,
	},
	6: {  # 雷霆：暴雨的变体，雨略小、更斜（闪光留给后续 uniform）
		"sky": {"density": 0.92, "tint": Color(0.10, 0.12, 0.17), "cloud": Color(0.24, 0.26, 0.32),
			"opacity": 0.0, "wash": 0.30, "speed": Vector2(0.016, 0.003)},
		"veil": {"columns": 360.0, "length": 0.026, "width": 0.5, "speed": 0.6,
			"slant": 0.10, "opacity": 0.22, "color": Color(0.66, 0.72, 0.86)},
		"streak": {"columns": 180.0, "length": 0.065, "width": 0.28, "speed": 1.05,
			"slant": 0.10, "opacity": 0.48, "color": Color(0.74, 0.80, 0.92)},
		"haze": null,
	},
}

var kind := 0

@onready var _sky_rect: ColorRect = $SkyBack/Sky/Rect
@onready var _veil: ColorRect = $Fx/Veil
@onready var _streak: ColorRect = $Fx/Streak
@onready var _haze: ColorRect = $Fx/Haze
@onready var _sky_material: ShaderMaterial = _sky_rect.material
@onready var _veil_material: ShaderMaterial = _veil.material
@onready var _streak_material: ShaderMaterial = _streak.material
@onready var _haze_material: ShaderMaterial = _haze.material

func _ready() -> void:
	apply(0)

## 切换天候。0 表示关闭舞台（室内、或无环境天气）。
func apply(weather: int) -> void:
	kind = weather
	if weather <= 0 or not WEATHER_TABLE.has(weather):
		_sky_rect.visible = false
		_veil.visible = false
		_streak.visible = false
		_haze.visible = false
		return
	var spec: Dictionary = WEATHER_TABLE[weather]
	_apply_sky(spec["sky"])
	_apply_rain(_veil, _veil_material, spec["veil"])
	_apply_rain(_streak, _streak_material, spec["streak"])
	_apply_haze(spec.get("haze"))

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

func _apply_rain(rect: ColorRect, material: ShaderMaterial, spec: Variant) -> void:
	if spec == null:
		rect.visible = false
		return
	var rain: Dictionary = spec
	rect.visible = true
	material.set_shader_parameter("columns", float(rain["columns"]))
	material.set_shader_parameter("streak_length", float(rain["length"]))
	material.set_shader_parameter("streak_width", float(rain["width"]))
	material.set_shader_parameter("fall_speed", float(rain["speed"]))
	material.set_shader_parameter("slant", float(rain["slant"]))
	material.set_shader_parameter("opacity", float(rain["opacity"]))
	material.set_shader_parameter("rain_color", rain["color"])
