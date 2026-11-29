extends Control
class_name TitleScreen

signal new_game_requested
signal continue_requested
signal quit_requested

@onready var _new_button: Button = %NewButton
@onready var _continue_button: Button = %ContinueButton
var _menu_buttons: Array[Button] = []
@onready var _fade: ColorRect = %Fade
@onready var _ember_layer: Node2D = %EmberLayer
func _ready() -> void:
	$Background.texture = _load_art("res://art/title_bg.png")
	$Content/TitleArt.texture = _load_art("res://art/ui/title_ink.png")
	$Content/TitleArt.visible = $Content/TitleArt.texture != null
	$Content/TitleFallback.visible = not $Content/TitleArt.visible
	$EmberLayer/Embers.texture = _ember_texture()
	_menu_buttons.assign([_new_button, _continue_button, $Content/QuitButton])
	var entries := [
		["new", _on_new_game], ["cont", _on_continue], ["quit", _on_quit],
	]
	for i in entries.size():
		var button: Button = _menu_buttons[i]
		button.set_meta("idle", _load_art("res://art/ui/menu_idle_%s.png" % entries[i][0]))
		button.set_meta("hover", _load_art("res://art/ui/menu_hover_%s.png" % entries[i][0]))
		button.set_meta("art", button.get_node("Art"))
		button.pressed.connect(entries[i][1])
		for signal_name in ["focus_entered", "focus_exited", "mouse_entered", "mouse_exited"]:
			button.connect(signal_name, _update_brush.bind(button))
	_refresh_menu_focus()
	hide()

func _ember_texture() -> Texture2D:
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 16:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(8, 8)) / 8.0
			var alpha := clampf(1.0 - d, 0.0, 1.0)
			alpha = alpha * alpha
			image.set_pixel(x, y, Color(1.0, 0.92, 0.72, alpha))
	return ImageTexture.create_from_image(image)

func _load_art(path: String) -> Texture2D:
	var absolute := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(absolute):
		return null
	var image := Image.load_from_file(absolute)
	return ImageTexture.create_from_image(image) if image != null else null





func _update_brush(button: Button) -> void:
	var art: TextureRect = button.get_meta("art", null)
	if art == null:
		return
	var lit: bool = not button.disabled and (button.has_focus() or button.is_hovered())
	art.texture = button.get_meta("hover") if lit else button.get_meta("idle")
	# 1:1 摆放，不经缩放重采样，原版笔锋才不会被糊掉
	art.size = Vector2(art.texture.get_width(), art.texture.get_height())
	art.modulate = Color(0.45, 0.43, 0.39, 0.8) if button.disabled else Color(1, 1, 1)

func _refresh_menu_focus() -> void:
	# 原版只有两个按钮状态：新的遊戲总可选；繼續遊戲在没有存档时不可点；
	# 讀取存檔在原版是「繼續遊戲」的子流程，不单独占一行。
	var has_save := _latest_slot() >= 0
	_continue_button.disabled = not has_save
	var focusable: Array[Button] = []
	for button in _menu_buttons:
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		_update_brush(button)
		if not button.disabled:
			focusable.append(button)
	for i in focusable.size():
		var previous := focusable[(i - 1 + focusable.size()) % focusable.size()]
		var next := focusable[(i + 1) % focusable.size()]
		focusable[i].focus_neighbor_top = previous.get_path()
		focusable[i].focus_neighbor_bottom = next.get_path()









func open() -> void:
	show()
	_refresh_menu_focus()
	Audio.play_bgm(0)
	_fade.color = Color(0, 0, 0, 1)
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	_new_button.grab_focus()

func _latest_slot() -> int:
	var best := -1
	var best_time := -1
	for slot in range(1, 5):
		if not GameState.has_save(slot):
			continue
		var path := GameState.save_path(slot)
		if not FileAccess.file_exists(path):
			path = GameState.native_save_path(slot)
		var modified := int(FileAccess.get_modified_time(path))
		if modified > best_time:
			best_time = modified
			best = slot
	return best

func _on_new_game() -> void:
	hide()
	new_game_requested.emit()

func _on_continue() -> void:
	hide()
	continue_requested.emit()

func _on_quit() -> void:
	quit_requested.emit()
