class_name WeatherForecastHud
extends CanvasLayer
## 地图左下角的天候预报：当前 + 后三个时辰，共 4 格动态图标。
##
## 数据来自 WeatherClock.forecast()（槽位顺序 0=当前），显示名/颜色/效果文案
## 全部读 assets/data/weather_balance.json —— 和战斗数值共用同一份表，
## 避免"UI 说 +20%、实际算 +10%"这类口径分裂。
##
## 图标不占美术资源：weather_icon.gdshader 用 kind 程序化绘制六种天候并自带动画。

const BALANCE_PATH := "data/weather_balance.json"
const SLOT_COUNT := 4
const ICON_SIZE := 30.0
const SLOT_GAP := 4.0
const MARGIN := 6.0
const SLOT_TOP := 12.0

## 槽位标签：相对时辰，避免在没有真实历法的情况下硬套子丑寅卯。
const SLOT_LABELS := ["當前", "+1", "+2", "+3"]

var _weathers: Dictionary = {}
var _slots: Array = []
var _icons: Array = []
var _labels: Array = []
var _tooltip: PanelContainer
var _tooltip_label: Label
var _bar: Control

func _ready() -> void:
	layer = 7
	_weathers = _load_balance()
	_build()
	refresh_forecast([])

func _load_balance() -> Dictionary:
	var data: Dictionary = Assets.load_json(BALANCE_PATH)
	if data.is_empty():
		push_error("WeatherForecastHud: 读不到 " + BALANCE_PATH)
		return {}
	return data.get("weathers", {})

func _build() -> void:
	_bar = Control.new()
	_bar.name = "Bar"
	_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_bar)

	# 底板：地图地面常常很亮，没有它图标和文字会被底下的木质/草地吃掉。
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color(0.04, 0.05, 0.07, 0.55)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.position = Vector2(-4.0, SLOT_TOP - 13.0)
	var slots_width := SLOT_COUNT * ICON_SIZE + (SLOT_COUNT - 1) * SLOT_GAP
	backdrop.size = Vector2(slots_width + 8.0, ICON_SIZE + 18.0)
	_bar.add_child(backdrop)

	for i in SLOT_COUNT:
		var slot := Control.new()
		slot.name = "Slot%d" % i
		slot.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		slot.size = Vector2(ICON_SIZE, ICON_SIZE)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		slot.position = Vector2(i * (ICON_SIZE + SLOT_GAP), SLOT_TOP)
		_bar.add_child(slot)

		var icon := ColorRect.new()
		icon.name = "Icon"
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = preload("res://features/world/map/weather/weather_icon.gdshader")
		icon.material = material
		slot.add_child(icon)

		var label := Label.new()
		label.name = "Label"
		label.text = SLOT_LABELS[i]
		label.position = Vector2(0.0, -2.0)
		label.add_theme_font_size_override("font_size", 9)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(label)

		slot.mouse_entered.connect(_show_tooltip.bind(i))
		slot.mouse_exited.connect(_hide_tooltip)

		_slots.append(slot)
		_icons.append(icon)
		_labels.append(label)

	_tooltip = PanelContainer.new()
	_tooltip.name = "Tooltip"
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_label = Label.new()
	_tooltip_label.add_theme_font_size_override("font_size", 10)
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_child(_tooltip_label)
	add_child(_tooltip)

	_layout()

## 端口：refreshing 时按新预报填图标；形状变化（跨时辰）时播一次左移滚动。
func refresh_forecast(forecast: Array) -> void:
	if forecast.is_empty() or _weathers.is_empty():
		for i in SLOT_COUNT:
			_icons[i].visible = false
			_labels[i].visible = false
		_bar.visible = false
		return
	_bar.visible = true
	for i in SLOT_COUNT:
		var weather := int(forecast[i]) if i < forecast.size() else 0
		var spec: Dictionary = _weathers.get(str(weather), {})
		var icon: ColorRect = _icons[i]
		var label: Label = _labels[i]
		if spec.is_empty():
			icon.visible = false
			label.visible = false
			continue
		icon.visible = true
		label.visible = true
		var material: ShaderMaterial = icon.material
		material.set_shader_parameter("kind", int(spec.get("icon", 0)))
		material.set_shader_parameter("tint", Color.html(String(spec.get("color", "#ffffff"))))
		# 当前时辰最亮，后面的预告依次压暗，一眼能分清"现在"。
		material.set_shader_parameter("dim", 0.0 if i == 0 else minf(0.35 + i * 0.15, 0.75))
		material.set_shader_parameter("alpha", 1.0)
		label.text = SLOT_LABELS[i]
		_slots[i].set_meta("weather", weather)
	_play_scroll()

## 跨时辰时整条预报从右滑入落位，提示"时间走了一格"。
## 不能向左滑：槽 0 贴着左边界，左移会把图标推出画面。
func _play_scroll() -> void:
	if not is_inside_tree():
		return
	_bar.position.x = MARGIN + 8.0
	var tween := create_tween()
	tween.tween_property(_bar, "position:x", MARGIN, 0.28) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _layout() -> void:
	# 左下角：槽位在 _bar 内 y=12 起、高 ICON_SIZE，
	# 所以 _bar 的 y 必须让 12+ICON_SIZE 落在画布内并留出 MARGIN。
	_bar.position = Vector2(MARGIN, 480.0 - MARGIN - ICON_SIZE - SLOT_TOP)

func _show_tooltip(index: int) -> void:
	if index < 0 or index >= _slots.size():
		return
	var weather := int(_slots[index].get_meta("weather", 0))
	var spec: Dictionary = _weathers.get(str(weather), {})
	if spec.is_empty():
		return
	_tooltip_label.text = "%s\n%s" % [String(spec.get("name", "")), String(spec.get("summary", ""))]
	_tooltip.visible = true
	_tooltip.reset_size()
	var slot_pos: Vector2 = _slots[index].global_position
	var size := _tooltip.size
	var x := clampf(slot_pos.x, MARGIN, 640.0 - size.x - MARGIN)
	var y := slot_pos.y - size.y - 4.0
	if y < MARGIN:
		y = slot_pos.y + ICON_SIZE + 4.0
	_tooltip.position = Vector2(x, clampf(y, MARGIN, 480.0 - size.y - MARGIN))

func _hide_tooltip() -> void:
	_tooltip.visible = false

func tooltip_text_for(index: int) -> String:
	var weather := int(_slots[index].get_meta("weather", 0))
	var spec: Dictionary = _weathers.get(str(weather), {})
	if spec.is_empty():
		return ""
	return "%s\n%s" % [String(spec.get("name", "")), String(spec.get("summary", ""))]
