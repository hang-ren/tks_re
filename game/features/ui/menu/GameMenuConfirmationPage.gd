class_name GameMenuConfirmationPage
extends GameMenuPage
## 41DD98 / 41E034 / 41EFA8 的学习与使用确认。

const CONFIRM_RECT := Rect2(310, 187, 99, 43)
const CANCEL_RECT := Rect2(349, 231, 99, 43)

static func choice_at(pos: Vector2) -> int:
	if CONFIRM_RECT.has_point(pos):
		return 0
	if CANCEL_RECT.has_point(pos):
		return 1
	return -1

func _draw() -> void:
	if _state == null or _state.confirmation_kind == 0:
		return
	var base_frame := 123 if _state.confirmation_kind == 1 else 126
	_blit(base_frame, 300, 180)
	if _state.confirmation_choice == 0:
		_blit(base_frame + 1, 310, 188)
	else:
		_blit(125, 349, 232)
