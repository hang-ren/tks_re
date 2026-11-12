class_name BattlePartySlot
extends Panel
## 队伍头像槽：视图只接收头像、阵营、存活与当前行动标记。

@onready var _face: TextureRect = $Face
@onready var _marker: Label = $Marker

func configure(texture: Texture2D, ally: bool, alive: bool, active: bool, font: Font) -> void:
	var style: StyleBoxFlat = get_theme_stylebox("panel")
	style.border_color = Color(0.10, 0.16, 0.85, 1.0) if ally else Color(0.72, 0.08, 0.10, 1.0)
	_face.texture = texture
	modulate = Color.WHITE if alive else Color(0.35, 0.3, 0.3, 0.9)
	var initial_height := _marker.get_combined_minimum_size().y
	_marker.add_theme_font_override("font", font)
	_marker.add_theme_font_size_override("font_size", 14)
	_marker.size = Vector2(18, maxf(22, initial_height))
	_marker.visible = active
