extends Control
class_name ScreenFader

var _rect: ColorRect
var _tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.color = Color(0, 0, 0, 0)
	add_child(_rect)

func fade_out(color: Color, seconds: float) -> void:
	await _fade_to(color, 1.0, seconds)

func fade_in(color: Color, seconds: float) -> void:
	await _fade_to(color, 0.0, seconds)
	_rect.visible = false

func _fade_to(color: Color, target_alpha: float, seconds: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_rect.visible = true
	var start := Color(color.r, color.g, color.b, _rect.color.a)
	_rect.color = start
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", target_alpha, maxf(seconds, 0.01))
	await _tween.finished

func clear() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_rect.color = Color(0, 0, 0, 0)
	_rect.visible = false