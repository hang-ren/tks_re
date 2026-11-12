class_name BattleIntro
extends Control
## 原版 wm.JVG 块11的开战标题，固定节点负责播放与收起。

@onready var _glyph: TextureRect = $TitleGlyph

func play(texture: Texture2D) -> void:
	_glyph.texture = texture
	_glyph.visible = texture != null
	if texture != null:
		_glyph.size = Vector2(texture.get_width(), texture.get_height())
	modulate.a = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.18)
	var remaining := 0.8
	while remaining > 0.0:
		await get_tree().process_frame
		remaining -= get_process_delta_time()
	tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.22)
	await tween.finished
	hide()
