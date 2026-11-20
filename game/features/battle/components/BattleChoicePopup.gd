class_name BattleChoicePopup
extends Panel
## 武功/物品列表的固定视图。上层负责可用性规则；视图仅发送条目编号。

signal entry_selected(entry_id: int)
signal back_requested

const CHOICE_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleChoiceButton.tscn")
const MENU_POSITION := Vector2(434, 169)
const MENU_WIDTH := 136.0
const ROW_HEIGHT := 28.0
const MAX_VISIBLE_ROWS := 10

var _font: Font

@onready var _inner: Panel = %Inner
@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %List

func configure(font: Font) -> void:
	_font = font

func begin() -> void:
	clear()
	position = MENU_POSITION
	size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0
	_resize_to_rows()
	visible = true

func add_entry(entry_id: int, text: String, disabled: bool = false, tooltip: String = "") -> void:
	var button: Button = CHOICE_BUTTON_SCENE.instantiate()
	button.set_meta("entry_id", entry_id)
	button.text = text
	button.add_theme_font_override("font", _font)
	button.custom_minimum_size = Vector2(MENU_WIDTH - 12.0, ROW_HEIGHT - 2.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = disabled
	button.tooltip_text = tooltip
	button.pressed.connect(_on_entry_pressed.bind(entry_id))
	_list.add_child(button)
	_resize_to_rows()

func clear() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

func _resize_to_rows() -> void:
	var visible_rows := clampi(_list.get_child_count(), 1, MAX_VISIBLE_ROWS)
	size = Vector2(MENU_WIDTH, ROW_HEIGHT * visible_rows)
	_inner.size = size - Vector2(8, 8)
	_scroll.custom_minimum_size = size - Vector2(8, 6)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			back_requested.emit()
			accept_event()

func _on_entry_pressed(entry_id: int) -> void:
	entry_selected.emit(entry_id)
