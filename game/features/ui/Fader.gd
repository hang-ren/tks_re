extends Control
class_name ScreenFader

class FadeOperation extends RefCounted:
	signal settled
	var finished := false

	func finish() -> void:
		if finished:
			return
		finished = true
		settled.emit()

@onready var _rect: ColorRect = %Rect
var _tween: Tween
var _operation: FadeOperation

func fade_out(color: Color, seconds: float) -> void:
	await _fade_to(color, 1.0, seconds)

func fade_in(color: Color, seconds: float) -> void:
	if await _fade_to(color, 0.0, seconds):
		_rect.visible = false

func _fade_to(color: Color, target_alpha: float, seconds: float) -> bool:
	var previous := _operation
	var operation := FadeOperation.new()
	_operation = operation
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_rect.visible = true
	var start := Color(color.r, color.g, color.b, _rect.color.a)
	_rect.color = start
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", target_alpha, maxf(seconds, 0.01))
	_tween.finished.connect(operation.finish, CONNECT_ONE_SHOT)
	# Tween.kill() never emits finished. Release the displaced caller only after
	# installing its replacement, so stale fade-in cleanup cannot hide it.
	if previous != null:
		previous.finish()
	if not operation.finished:
		await operation.settled
	return _operation == operation

func clear() -> void:
	var previous := _operation
	_operation = null
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
	_rect.color = Color(0, 0, 0, 0)
	_rect.visible = false
	if previous != null:
		previous.finish()
