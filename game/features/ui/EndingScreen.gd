extends Control
class_name EndingScreen

signal closed
signal _video_wait_completed

## 原版 4128AC：片尾后依次显示四图，每图逐句等待确认。
## 4E805A 为每图句数，412A27 的绘字起点为 (33,340)，字号24、色16。
const ENDING_PAGES := {
	1: {"first_image": 0, "first_text": 28727, "counts": [2, 1, 2, 4]},
	2: {"first_image": 4, "first_text": 28714, "counts": [1, 5, 4, 3]},
}
## 片尾视频基名：仓库只保留转码后的 .ogv（AVI 不受 Godot 支持且体积过大）。
const ENDING_VIDEO_BASE := "res://assets/video/TKObj"
## GamepadControls 合成的键盘事件标记；结局页只让手柄 A 翻页，不动原键盘语义。
const GAMEPAD_EVENT_META := &"from_gamepad"

@onready var _bg: TextureRect = %Bg
@onready var _video: VideoStreamPlayer = %Video
var _ending_id := 0
var _closing := false
var _waiting_video := false
var _page_index := 0
var _line_index := 0
var _text_id := 0
var _active_touch_index := -1

func _ready() -> void:
	hide()

func _load_texture(path: String) -> Texture2D:
	return Assets.load_texture(path)

func show_ending(ending_id: int) -> void:
	_ending_id = clampi(ending_id, 0, 2)
	_closing = false
	_page_index = 0
	_line_index = 0
	_text_id = 0
	_active_touch_index = -1
	_bg.texture = null
	modulate.a = 1.0
	queue_redraw()
	show()
	await _play_video()
	if _closing:
		hide()
		return
	if _ending_id == 0:
		_close()
		hide()
		return
	_text_id = int(ENDING_PAGES[_ending_id]["first_text"])
	_show_page()
	await closed
	hide()

func _show_page() -> void:
	var image_id := int(ENDING_PAGES[_ending_id]["first_image"]) + _page_index
	_bg.texture = _load_texture("gxp/%02d.png" % image_id)
	queue_redraw()

func _advance() -> void:
	var counts: Array = ENDING_PAGES[_ending_id]["counts"]
	_line_index += 1
	if _line_index >= int(counts[_page_index]):
		_page_index += 1
		_line_index = 0
		if _page_index >= counts.size():
			_close()
			return
		_show_page()
	_text_id += 1
	queue_redraw()

func _draw() -> void:
	if _bg.texture == null:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	elif _text_id > 0:
		MenuFont.draw(self, GameData.segments_plain_text(
			GameData.display_segments(_text_id)), 33, 340, 24, MenuFont.palette(16))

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
	# AVI(MPEG-4/ADPCM) 不受 Godot 支持，仓库只保留转码后的 .ogv；
	# 因此这里只看 .ogv 是否存在，不能要求原始 AVI 也在仓库里。
	var ogg_path := ENDING_VIDEO_BASE + ".ogv"
	if not FileAccess.file_exists(ogg_path):
		return null
	var stream := VideoStreamTheora.new()
	stream.file = ogg_path
	return stream

func _close() -> void:
	if not visible or _closing:
		return
	_closing = true
	if _video != null and _waiting_video:
		_video.stop()
	closed.emit()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		get_viewport().set_input_as_handled()
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT and _can_advance():
			_advance()
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _active_touch_index < 0:
				_active_touch_index = touch.index
				if not touch.canceled and _can_advance():
					_advance()
		elif touch.index == _active_touch_index:
			_active_touch_index = -1
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
			if key.pressed and not key.echo \
					and key.has_meta(GAMEPAD_EVENT_META) \
					and key.keycode in [KEY_ENTER, KEY_KP_ENTER] \
					and _can_advance():
				_advance()
			get_viewport().set_input_as_handled()

func _can_advance() -> bool:
	return not _closing and not _waiting_video and _text_id > 0
