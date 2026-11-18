class_name BattleChoicePopup
extends Panel
## 武功/物品列表的固定视图。上层负责可用性规则；视图仅发送条目编号。

signal entry_selected(entry_id: int)
signal back_requested

const CHOICE_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleChoiceButton.tscn")

var _font: Font

@onready var _title: Label = %Title
@onready var _box: VBoxContainer = $Box
@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %List
@onready var _back: Button = %Back

func configure(font: Font) -> void:
	_font = font
	_title.add_theme_font_override("font", font)
	_back.add_theme_font_override("font", font)
	_back.pressed.connect(back_requested.emit)

func begin(title: String, scroll_height: float) -> void:
	clear()
	_title.text = title
	# VBoxContainer overwrites child size; preserve the requested view bounds
	# as minimum sizes so the spell/item list cannot collapse to zero height.
	_title.custom_minimum_size = Vector2(280, 24)
	_scroll.custom_minimum_size = Vector2(280, scroll_height)
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0
	_back.custom_minimum_size = Vector2(88, 28)
	_box.queue_sort()
	visible = true

func add_entry(entry_id: int, text: String, disabled: bool = false, tooltip: String = "") -> void:
	var button: Button = CHOICE_BUTTON_SCENE.instantiate()
	button.set_meta("entry_id", entry_id)
	button.text = text
	button.add_theme_font_override("font", _font)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.disabled = disabled
	button.tooltip_text = tooltip
	button.pressed.connect(_on_entry_pressed.bind(entry_id))
	_list.add_child(button)

func clear() -> void:
	for child in _list.get_children():
		child.queue_free()

func _on_entry_pressed(entry_id: int) -> void:
	entry_selected.emit(entry_id)
