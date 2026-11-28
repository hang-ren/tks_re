class_name WeatherForecastHud
extends CanvasLayer
## 地图左下角的当前天气图标与时辰。

const BALANCE_PATH := "data/weather_balance.json"
const MARGIN := 8.0

var _weathers: Dictionary = {}
@onready var _bar: Control = %Bar
@onready var _icon: ColorRect = %Icon
@onready var _hour_label: Label = %Hour
@onready var _tooltip: PanelContainer = %Tooltip
@onready var _tooltip_label: Label = %TooltipLabel
var _current_weather := 0
var _hour_refresh_elapsed := 0.0

func _ready() -> void:
	layer = 7
	_weathers = _load_balance()
	_build()
	refresh_forecast([])

func _load_balance() -> Dictionary:
	var data: Dictionary = Assets.load_json(BALANCE_PATH)
	return data.get("weathers", {}) if not data.is_empty() else {}

func _build() -> void:
	_tooltip.visible = false
	_bar.mouse_entered.connect(_show_tooltip)
	_bar.mouse_exited.connect(_hide_tooltip)

func refresh_forecast(forecast: Array) -> void:
	if forecast.is_empty() or _weathers.is_empty():
		_bar.visible = false
		return
	_bar.visible = true
	_current_weather = int(forecast[0])
	var spec: Dictionary = _weathers.get(str(_current_weather), {})
	if spec.is_empty():
		_bar.visible = false
		return
	var material: ShaderMaterial = _icon.material
	material.set_shader_parameter("kind", int(spec.get("icon", 0)))
	material.set_shader_parameter("tint", Color.html(String(spec.get("color", "#ffffff"))))
	material.set_shader_parameter("dim", 0.0)
	material.set_shader_parameter("alpha", 1.0)
	_hour_label.text = _current_shichen()

func _current_shichen() -> String:
	return Weather.current_shichen() if Weather != null else "卯時"

func _process(delta: float) -> void:
	if not _bar.visible:
		return
	_hour_refresh_elapsed += delta
	if _hour_refresh_elapsed < 1.0:
		return
	_hour_refresh_elapsed = 0.0
	_hour_label.text = _current_shichen()

func _show_tooltip() -> void:
	var spec: Dictionary = _weathers.get(str(_current_weather), {})
	if spec.is_empty():
		return
	_tooltip_label.text = "%s\n%s" % [
		String(spec.get("name", "")), String(spec.get("summary", ""))]
	_tooltip.visible = true
	_tooltip.reset_size()
	var size := _tooltip.size
	_tooltip.position = Vector2(MARGIN, _bar.position.y - size.y - 4.0)

func _hide_tooltip() -> void:
	_tooltip.visible = false

func tooltip_text_for(index: int) -> String:
	if index != 0:
		return ""
	var spec: Dictionary = _weathers.get(str(_current_weather), {})
	return "%s\n%s" % [String(spec.get("name", "")), String(spec.get("summary", ""))]
