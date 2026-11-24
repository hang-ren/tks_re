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

@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %List
@onready var _backdrop: Control = $Backdrop
@onready var _title: Label = $Title
@onready var _description: Label = $Description
@onready var _icon: TextureRect = $ItemIcon
@onready var _count: Label = $ItemCount

func configure(font: Font) -> void:
	_font = font
	for label: Label in [_title, _description, _count]:
		label.add_theme_font_override("font", font)

func begin(title: String = "") -> void:
	clear()
	_title.text = title
	_title.visible = not title.is_empty()
	position = MENU_POSITION
	size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0
	_resize_to_rows()
	visible = true

func add_entry(entry_id: int, text: String, disabled: bool = false,
		description: String = "", icon: Texture2D = null, count: int = -1) -> void:
	var button: Button = CHOICE_BUTTON_SCENE.instantiate()
	button.set_meta("entry_id", entry_id)
	button.text = text
	button.add_theme_font_override("font", _font)
	button.custom_minimum_size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = disabled
	button.set_meta("description", description)
	button.set_meta("icon", icon)
	button.set_meta("count", count)
	button.get_node("RowBackground").texture = Assets.load_texture("jvg/wm/b008/f0004.png")
	button.mouse_entered.connect(_on_entry_hovered.bind(button, true))
	button.mouse_exited.connect(_on_entry_hovered.bind(button, false))
	button.pressed.connect(_on_entry_pressed.bind(entry_id))
	_list.add_child(button)
	_resize_to_rows()

func clear() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_description.text = ""
	_icon.texture = null
	_count.text = ""

func _resize_to_rows() -> void:
	var visible_rows := clampi(_list.get_child_count(), 1, MAX_VISIBLE_ROWS)
	size = Vector2(MENU_WIDTH, ROW_HEIGHT * visible_rows)
	_scroll.custom_minimum_size = size
	_backdrop.draw_rows = false
	_backdrop.update_layout(visible_rows, -1, not _title.text.is_empty())

func _on_entry_hovered(button: Button, hovered: bool) -> void:
	var background: TextureRect = button.get_node("RowBackground")
	background.texture = Assets.load_texture(
		"jvg/wm/b008/f0006.png" if hovered else "jvg/wm/b008/f0004.png")
	if not hovered:
		_description.text = ""
		_icon.texture = null
		_count.text = ""
		return
	_description.text = String(button.get_meta("description", ""))
	var count := int(button.get_meta("count", -1))
	var item := count >= 0
	_description.position = Vector2(-398, 231) if item else Vector2(-418, -33)
	_description.size = Vector2(380, 72)
	_icon.texture = button.get_meta("icon") if button.has_meta("icon") else null
	_count.text = str(count) if item else ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			back_requested.emit()
			accept_event()

func _on_entry_pressed(entry_id: int) -> void:
	entry_selected.emit(entry_id)
