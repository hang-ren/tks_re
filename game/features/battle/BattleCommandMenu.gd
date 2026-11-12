class_name BattleCommandMenu
extends Control
## 原版 sub_452658 命令矩形 (434,129,136,28*n)；只呈现指令并向上发送选择。
signal command_selected(command: StringName)

const ROW_HEIGHT := 28
const COMMAND_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleCommandButton.tscn")

var _font: Font

@onready var _panel: Panel = $Panel
@onready var _inner: Panel = $Inner
@onready var _commands: Control = $Commands

func configure(font: Font) -> void:
	_font = font

func show_commands(commands: Array) -> void:
	clear()
	_draw_panel(Rect2(434, 129, 136, commands.size() * ROW_HEIGHT + 10))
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
	button.pressed.connect(callback)
	_commands.add_child(button)
