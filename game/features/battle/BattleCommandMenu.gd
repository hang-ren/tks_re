class_name BattleCommandMenu
extends Control
## 原版 sub_452658 命令矩形 (434,129,136,28*n)；只呈现指令并向上发送选择。
signal command_selected(command: StringName)

const ROW_HEIGHT := 28
const LABEL_COLUMN_WIDTH := 52.0
const LABEL_COLUMN_POSITIONS := [Vector2(8, -2), Vector2(59, -2)]
const LABEL_NORMAL := Color(0.96, 0.95, 0.9, 1)
const LABEL_HOVER := Color(1, 0.94, 0.42, 1)
const COMMAND_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleCommandButton.tscn")

var _font: Font

@onready var _panel: Panel = $Panel
@onready var _inner: Panel = $Inner
@onready var _commands: Control = $Commands

func configure(font: Font) -> void:
	_font = font

func show_commands(commands: Array) -> void:
	clear()
	_draw_panel(Rect2(434, 129, 136, commands.size() * ROW_HEIGHT))
	for row in commands.size():
		_add_command(String(commands[row][1]), row, _on_command_selected.bind(StringName(commands[row][0])))

func clear() -> void:
	_panel.visible = false
	_inner.visible = false
	for child in _commands.get_children():
		child.queue_free()

func _on_command_selected(command: StringName) -> void:
	command_selected.emit(command)

func _draw_panel(rect: Rect2) -> void:
	_panel.position = rect.position
	_panel.size = rect.size
	_panel.visible = true
	# 原版金框内还有一圈紫色细线
	_inner.position = rect.position + Vector2(4, 4)
	_inner.size = rect.size - Vector2(8, 8)
	_inner.visible = true

func _add_command(text: String, row: int, callback: Callable) -> void:
	var button: Button = COMMAND_BUTTON_SCENE.instantiate()
	button.text = text
	button.size = Vector2(124, ROW_HEIGHT - 2)
	button.position = Vector2(440, 132 + row * ROW_HEIGHT)
	button.add_theme_font_override("font", _font)
	var transparent_text := Color(0, 0, 0, 0)
	button.add_theme_color_override("font_color", transparent_text)
	button.add_theme_color_override("font_hover_color", transparent_text)
	button.add_theme_color_override("font_pressed_color", transparent_text)
	var compact_text := text.replace(" ", "")
	var left_count := (compact_text.length() + 1) / 2
	var labels: Array[Label] = [
		_add_command_label(button, "LeftText", compact_text.substr(0, left_count), 0),
		_add_command_label(button, "RightText", compact_text.substr(left_count), 1),
	]
	button.mouse_entered.connect(_set_command_label_color.bind(labels, LABEL_HOVER))
	button.mouse_exited.connect(_set_command_label_color.bind(labels, LABEL_NORMAL))
	button.pressed.connect(callback)
	_commands.add_child(button)

func _add_command_label(button: Button, node_name: String, text: String, column: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.position = LABEL_COLUMN_POSITIONS[column]
	label.size = Vector2(LABEL_COLUMN_WIDTH, ROW_HEIGHT - 2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", LABEL_NORMAL)
	button.add_child(label)
	return label

func _set_command_label_color(labels: Array[Label], color: Color) -> void:
	for label in labels:
		label.add_theme_color_override("font_color", color)
