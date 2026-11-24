class_name BattlePartySlot
extends TextureRect
## 439D34 的行动队列，头像使用 Fa 奇数块，框使用 wm 第 9 块。

@onready var _face: TextureRect = $Face
@onready var _marker: Label = $Marker

func configure(face: Texture2D, border: Texture2D, rank: int, font: Font) -> void:
	texture = border
	size = border.get_size() if border != null else Vector2(42, 37)
	_face.texture = face
	_marker.add_theme_font_override("font", font)
	_marker.text = str(rank)
	_marker.visible = rank > 0
