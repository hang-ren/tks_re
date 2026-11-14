extends Control
class_name EndingScreen

signal closed
signal _video_wait_completed

## 原版 sub_4128AC：TheEnd(0/1/2) → word_951940 = 100/101/102
## → 先播 TKObj.dat（片尾动画）→ 再显示 00.gxp / 04.gxp / 05.gxp 结局图。
## 结局图里已内嵌对话框与文字，游戏不再自绘结局文案。
const ENDING_GXP := {
	0: "gxp/00.png",
	1: "gxp/04.png",
	2: "gxp/05.png",
}
const ENDING_VIDEO := "res://assets/video/TKObj.avi"

@onready var _bg: TextureRect = %Bg
@onready var _video: VideoStreamPlayer = %Video
@onready var _button: Button = %Button
var _ending_id := 0
var _closing := false
var _waiting_video := false

func _ready() -> void:
	_button.pressed.connect(_close)
	hide()

func _load_texture(path: String) -> Texture2D:
	return Assets.load_texture(path)

func show_ending(ending_id: int) -> void:
	_ending_id = clampi(ending_id, 0, 2)
	_closing = false
	modulate.a = 0.0
	show()
	await _play_video()
	if _closing:
		hide()
		return
	_bg.texture = _load_texture(String(ENDING_GXP.get(_ending_id, ENDING_GXP[0])))
	_button.grab_focus()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	await closed
	hide()

## 原版先播 TKObj.dat；Godot 仅在 Ogg Theora 可用时解码，失败则直接进入结局图。
func _play_video() -> void:
	if _video == null:
		return
	var stream := _load_video()
	if stream == null:
		return
	_waiting_video = true
	_video.stream = stream
	_video.visible = true
	var finish_wait := func() -> void:
		_video_wait_completed.emit()
	_video.finished.connect(finish_wait, CONNECT_ONE_SHOT)
	closed.connect(finish_wait, CONNECT_ONE_SHOT)
	_video.play()
	await _video_wait_completed
	if _video.finished.is_connected(finish_wait):
		_video.finished.disconnect(finish_wait)
	if closed.is_connected(finish_wait):
		closed.disconnect(finish_wait)
	_video.visible = false
	_video.stop()
	_waiting_video = false

func _load_video() -> VideoStream:
	var absolute := ProjectSettings.globalize_path(ENDING_VIDEO)
	if not FileAccess.file_exists(absolute):
		return null
	# AVI(MPEG-4/ADPCM) 不受 Godot 支持；只有当视频被转码成 .ogv 时才播放。
	var ogg_path := ENDING_VIDEO.get_basename() + ".ogv"
	if not FileAccess.file_exists(ProjectSettings.globalize_path(ogg_path)):
		return null
	var loaded := load(ogg_path)
	return loaded as VideoStream

func _close() -> void:
	if not visible or _closing:
		return
	_closing = true
	if _video != null and _waiting_video:
		_video.stop()
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible or _waiting_video:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER or key.keycode == KEY_SPACE or key.keycode == KEY_ESCAPE):
			_close()
			get_viewport().set_input_as_handled()
