extends Control
class_name EndingScreen

signal closed

## 原版 sub_4128AC：TheEnd(0/1/2) → word_951940 = 100/101/102
## → 先播 TKObj.dat（片尾动画）→ 再显示 00.gxp / 04.gxp / 05.gxp 结局图。
## 结局图里已内嵌对话框与文字，游戏不再自绘结局文案。
const ENDING_GXP := {
	0: "gxp/00.png",
	1: "gxp/04.png",
	2: "gxp/05.png",
}
const ENDING_VIDEO := "res://assets/video/TKObj.avi"

var _bg: TextureRect
var _video: VideoStreamPlayer
var _button: Button
var _ending_id := 0
var _closing := false
var _waiting_video := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	hide()

func _build() -> void:
	_bg = TextureRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_bg)

	_video = VideoStreamPlayer.new()
	_video.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_video.expand = true
	_video.visible = false
	add_child(_video)

	_button = Button.new()
	_button.text = "返 回 标 题"
	_button.position = Vector2(245, 442)
	_button.size = Vector2(150, 34)
	_button.add_theme_font_size_override("font_size", 15)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.08, 0.065, 0.05, 0.85)
	normal.border_color = Color(0.72, 0.58, 0.34, 0.85)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.16, 0.12, 0.08, 0.95)
	hover.border_color = Color(0.9, 0.74, 0.42, 1.0)
	_button.add_theme_stylebox_override("normal", normal)
	_button.add_theme_stylebox_override("hover", hover)
	_button.add_theme_stylebox_override("focus", hover)
	_button.add_theme_stylebox_override("pressed", hover)
	_button.pressed.connect(_close)
	add_child(_button)

func _load_texture(path: String) -> Texture2D:
	return Assets.load_texture(path)

func show_ending(ending_id: int) -> void:
	_ending_id = clampi(ending_id, 0, 2)
	_closing = false
	modulate.a = 0.0
	show()
	await _play_video()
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
	_video.play()
	await _video.finished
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
