class_name BattleFloatText
extends Label
## 头顶战斗浮字；实例生命周期与补间归属于此场景。

func play(font: Font, message: String, color: Color, origin: Vector2) -> void:
	text = message
	var initial_height := get_combined_minimum_size().y
	add_theme_font_override("font", font)
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", color)
	position = origin
	size = Vector2(80, maxf(22, initial_height))
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "position:y", position.y - 26.0, 0.7)
	tween.tween_property(self, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tween.chain().tween_callback(queue_free)
