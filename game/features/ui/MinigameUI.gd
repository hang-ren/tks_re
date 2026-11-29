extends Control
class_name MinigameUI

signal closed

const BoardScript = preload("res://features/ui/minigames/MinigameBoard.gd")
const BOARD_SCENES := {
	1: preload("res://features/ui/minigames/Type1.tscn"),
	2: preload("res://features/ui/minigames/Type2.tscn"),
	3: preload("res://features/ui/minigames/Type3.tscn"),
	4: preload("res://features/ui/minigames/Type4.tscn"),
	5: preload("res://features/ui/minigames/Type5.tscn"),
	6: preload("res://features/ui/minigames/Type6.tscn"),
	7: preload("res://features/ui/minigames/Type7.tscn"),
}
const EMPTY_BOARD_SCENE: PackedScene = preload("res://features/ui/minigames/EmptyBoard.tscn")

## 原版每个小游戏的 GXP 背景（sub_40E97C 按类型加载）
const MG_BACKGROUND := {
	1: "gxp/MG_WA.png",
	2: "gxp/MG_EIGHT.png",
	3: "gxp/MG_Eighteen.png",
	4: "gxp/MG_Ball.png",
	5: "gxp/MG_44.png",
	6: "gxp/MG_rotate.png",
	7: "gxp/MG_reverse.png",
}

@onready var _body_host: Control = %BodyHost
@onready var _bg: TextureRect = %Bg
@onready var _panel: Panel = %Panel
@onready var _title: Label = %Title
@onready var _hint: Label = %Hint
@onready var _status: Label = %Status
var _body: BoardScript
@onready var _close_button: Button = %CloseButton
var _type := 0
var _result := 0
var _failed := false

func _ready() -> void:
	_close_button.pressed.connect(_on_close)
	hide()

func get_active_board() -> BoardScript:
	return _body

func open(type: int) -> int:
	_type = type
	_result = 0
	_failed = false
	_status.text = ""
	_bg.texture = Assets.load_texture(String(MG_BACKGROUND.get(type, "")))
	var original_board := type == 2
	_panel.self_modulate.a = 0.0 if original_board else 1.0
	for decoration in [_title, _hint, _status, _close_button, _panel.get_node("ColorRect1")]:
		decoration.visible = not original_board
	_clear_body()
	var board_scene: PackedScene = BOARD_SCENES.get(type, EMPTY_BOARD_SCENE)
	_body = board_scene.instantiate() as BoardScript
	_body_host.add_child(_body)
	_body.status_changed.connect(_on_board_status_changed)
	_body.finishing.connect(_on_board_finishing)
	_body.completed.connect(_on_board_completed)
	_body.initialize()
	_title.text = _body.title_text
	_hint.text = _body.hint_text
	show()
	if OS.get_environment("SANGUO_MG_AUTO") == "1":
		await get_tree().create_timer(0.4).timeout
		_body.succeed(1)
	await closed
	hide()
	return _result

func _on_board_status_changed(text: String) -> void:
	_status.text = text

func _on_board_finishing() -> void:
	_failed = true

func _on_board_completed(result: int) -> void:
	_result = result
	closed.emit()

func _finish(result: int) -> void:
	if _failed:
		return
	_body.finish(result)

func _clear_body() -> void:
	for child in _body_host.get_children():
		_body_host.remove_child(child)
		child.queue_free()
	_body = null

func _on_close() -> void:
	_finish(0)

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _failed:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			_finish(0)
			get_viewport().set_input_as_handled()
