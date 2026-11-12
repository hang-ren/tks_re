class_name ShopItemRow
extends HBoxContainer

signal selected(index: int)

var _index: int
@onready var button: Button = $Select
@onready var _icon: TextureRect = $IconFrame/Icon

func _ready() -> void:
	button.pressed.connect(_on_selected)

func configure(item_id: int, text_value: String, index: int) -> void:
	_index = index
	button.text = text_value
	var icon_id := int(GameData.item(item_id).get("icon", -1))
	_icon.texture = GameData.item_icon_texture(icon_id) if icon_id >= 0 else null
	_icon.visible = _icon.texture != null

func _on_selected() -> void:
	selected.emit(_index)
