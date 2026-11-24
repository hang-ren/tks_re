class_name BattleCommandMenu
extends Control
## 原版 sub_452658 命令矩形 (434,129,136,28*n)；只呈现指令并向上发送选择。
signal command_selected(command: StringName)

const ROW_HEIGHT := 28
const LABEL_COLUMN_WIDTH := 52.0
const LABEL_COLUMN_POSITIONS := [Vector2(8, -2), Vector2(59, -2)]
const LABEL_NORMAL := Color(0.96, 0.95, 0.9, 1)
const LABEL_HOVER := Color(0.45, 0.95, 0.92, 1)
const COMMAND_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleCommandButton.tscn")

var _font: Font

@onready var _panel: Panel = $Panel
@onready var _inner: Panel = $Inner
@onready var _commands: Control = $Commands
@onready var _backdrop: Control = $Panel/Backdrop
@onready var _description: Label = $Description

func configure(font: Font) -> void:
	_font = font
	_description.add_theme_font_override("font", font)

func show_commands(commands: Array) -> void:
	clear()
	_draw_panel(Rect2(434, 129, 136, commands.size() * ROW_HEIGHT))
	for row in commands.size():
		var command := StringName(commands[row][0])
		var description := ""
		if String(command).begins_with("skill:"):
			description = GameData.skill_description(int(String(command).trim_prefix("skill:")))
		elif command == &"item" or command == &"escape":
			description = GameData.skill_description(99 if command == &"item" else 98)
		_add_command(String(commands[row][1]), row,
			_on_command_selected.bind(command), description)

func clear() -> void:
	_panel.visible = false
	_inner.visible = false
	_description.text = ""
	for child in _commands.get_children():
		_commands.remove_child(child)
		child.queue_free()

func _on_command_selected(command: StringName) -> void:
	command_selected.emit(command)

func _draw_panel(rect: Rect2) -> void:
	_panel.position = rect.position
	_panel.size = rect.size
	_panel.visible = true
	_backdrop.update_layout(int(rect.size.y / ROW_HEIGHT))

func _add_command(text: String, row: int, callback: Callable, description: String = "") -> void:
	var button: Button = COMMAND_BUTTON_SCENE.instantiate()
	button.text = text
	button.set_meta("description", description)
	button.size = Vector2(124, ROW_HEIGHT - 2)
	button.position = Vector2(440, 132 + row * ROW_HEIGHT)
	button.add_theme_font_override("font", _font)
	var transparent_text := Color(0, 0, 0, 0)
	button.add_theme_color_override("font_color", transparent_text)
	button.add_theme_color_override("font_hover_color", transparent_text)
	button.add_theme_color_override("font_pressed_color", transparent_text)
	var compact_text := text.replace(" ", "")
	var left_count := (compact_text.length() + 1) / 2
	var labels: Array[Label] = []
	for entry in [
		["LeftText", compact_text.substr(0, left_count)],
		["RightText", compact_text.substr(left_count)],
	]:
		var label := button.get_node_or_null(String(entry[0])) as Label
		if label == null:
			continue
		label.text = String(entry[1])
		label.add_theme_font_override("font", _font)
		labels.append(label)
	button.mouse_entered.connect(_set_command_label_color.bind(labels, LABEL_HOVER))
	button.mouse_exited.connect(_set_command_label_color.bind(labels, LABEL_NORMAL))
	button.mouse_entered.connect(_set_hover_row.bind(row))
	button.mouse_exited.connect(_set_hover_row.bind(-1))
	button.pressed.connect(callback)
	_commands.add_child(button)

func _set_command_label_color(labels: Array[Label], color: Color) -> void:
	for label in labels:
		label.add_theme_color_override("font_color", color)

func _set_hover_row(row: int) -> void:
	_backdrop.update_layout(_commands.get_child_count(), row)
	_description.text = String(_commands.get_child(row).get_meta("description", "")) \
		if row >= 0 else ""
