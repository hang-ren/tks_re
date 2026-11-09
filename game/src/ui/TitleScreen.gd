extends Control
class_name TitleScreen

signal new_game_requested
signal load_requested(slot: int)
signal quit_requested

var _font: SystemFont
var _brush_font: SystemFont
var _new_button: Button
var _continue_button: Button
var _load_button: Button
var _menu_buttons: Array[Button] = []
var _first_load: Button = null
var _slot_dim: ColorRect
var _slot_panel: Panel
var _slot_list: VBoxContainer
var _slot_back: Button
var _fade: ColorRect
var _content: Control
var _ember_layer: Node2D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_brush_font = SystemFont.new()
	_brush_font.font_names = PackedStringArray(["Kaiti SC", "STKaiti", "Songti SC", "PingFang SC"])
	_brush_font.font_weight = 600
	_build()
	hide()

func _build() -> void:
	_build_background()
	_build_motes()
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_build_title()
	_build_menu()
	_build_footer()
	_build_slot_panel()
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

func _build_background() -> void:
	var texture: Texture2D = null
	var path := ProjectSettings.globalize_path("res://art/title_bg.png")
	if FileAccess.file_exists(path):
		var image := Image.load_from_file(path)
		if image != null:
			texture = ImageTexture.create_from_image(image)
	if texture != null:
		var bg := TextureRect.new()
		bg.texture = texture
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
	else:
		var fallback := ColorRect.new()
		fallback.color = Color(0.09, 0.1, 0.09, 1.0)
		fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(fallback)

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 0.82, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.02, 0.02, 0.03, 0.62),
		Color(0.02, 0.02, 0.03, 0.18),
		Color(0.03, 0.025, 0.02, 0.22),
		Color(0.02, 0.017, 0.012, 0.68),
		Color(0.015, 0.012, 0.01, 0.9),
	])
	var gradient_texture := GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.width = 16
	gradient_texture.height = 64
	gradient_texture.fill_from = Vector2(0, 0)
	gradient_texture.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = gradient_texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)

func _build_motes() -> void:
	_ember_layer = Node2D.new()
	add_child(_ember_layer)
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in 16:
		for x in 16:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(8, 8)) / 8.0
			var alpha := clampf(1.0 - d, 0.0, 1.0)
			alpha = alpha * alpha
			image.set_pixel(x, y, Color(1.0, 0.92, 0.72, alpha))
	var texture := ImageTexture.create_from_image(image)
	var particles := CPUParticles2D.new()
	particles.texture = texture
	particles.position = Vector2(320, 250)
	particles.amount = 44
	particles.lifetime = 9.0
	particles.preprocess = 9.0
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(330, 250)
	particles.direction = Vector2(0, -1)
	particles.spread = 24.0
	particles.gravity = Vector2(0, -5)
	particles.initial_velocity_min = 3.0
	particles.initial_velocity_max = 9.0
	particles.scale_amount_min = 0.3
	particles.scale_amount_max = 0.85
	particles.color = Color(1.0, 0.86, 0.58, 0.5)
	particles.modulate = Color(1, 1, 1, 0.8)
	_ember_layer.add_child(particles)

func _build_title() -> void:
	var title := Label.new()
	title.text = "三国群侠传"
	title.position = Vector2(0, 54)
	title.size = Vector2(640, 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _brush_font)
	title.add_theme_font_size_override("font_size", 58)
	title.add_theme_color_override("font_color", Color(0.97, 0.88, 0.64))
	title.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.85))
	title.add_theme_color_override("font_outline_color", Color(0.16, 0.1, 0.04, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.add_theme_constant_override("outline_size", 8)
	_content.add_child(title)

	var seal_row := HBoxContainer.new()
	seal_row.position = Vector2(230, 145)
	seal_row.size = Vector2(180, 24)
	seal_row.alignment = BoxContainer.ALIGNMENT_CENTER
	seal_row.add_theme_constant_override("separation", 10)
	_content.add_child(seal_row)
	seal_row.add_child(_rule(34))
	var seal := Label.new()
	seal.text = "重 制 版"
	seal.add_theme_font_override("font", _brush_font)
	seal.add_theme_font_size_override("font_size", 16)
	seal.add_theme_color_override("font_color", Color(0.82, 0.33, 0.24))
	seal.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	seal.add_theme_constant_override("shadow_offset_x", 1)
	seal.add_theme_constant_override("shadow_offset_y", 1)
	seal_row.add_child(seal)
	seal_row.add_child(_rule(34))

	var tagline := Label.new()
	tagline.text = "群雄逐鹿 · 侠义长歌"
	tagline.position = Vector2(0, 176)
	tagline.size = Vector2(640, 24)
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.add_theme_font_override("font", _font)
	tagline.add_theme_font_size_override("font_size", 14)
	tagline.add_theme_color_override("font_color", Color(0.84, 0.76, 0.58, 0.85))
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	tagline.add_theme_constant_override("shadow_offset_x", 1)
	tagline.add_theme_constant_override("shadow_offset_y", 2)
	_content.add_child(tagline)

func _rule(width: int) -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Color(0.72, 0.57, 0.32, 0.7)
	rule.custom_minimum_size = Vector2(width, 1)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return rule

func _build_menu() -> void:
	var menu := VBoxContainer.new()
	menu.position = Vector2(196, 232)
	menu.size = Vector2(248, 160)
	menu.add_theme_constant_override("separation", 9)
	_content.add_child(menu)

	var entries := [
		["新 的 旅 程", _on_new_game],
		["继 续 游 戏", _on_continue],
		["读 取 存 档", _open_slots],
		["离 开 游 戏", _on_quit],
	]
	var first: Button = null
	for entry in entries:
		var button := _menu_button(String(entry[0]), entry[1])
		menu.add_child(button)
		_menu_buttons.append(button)
		if first == null:
			first = button
			_new_button = button
		if String(entry[0]) == "继 续 游 戏":
			_continue_button = button
		elif String(entry[0]) == "读 取 存 档":
			_load_button = button
	_refresh_menu_focus()

func _menu_button(text_value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text_value
	button.custom_minimum_size = Vector2(248, 34)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color(0.9, 0.85, 0.72))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.6))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.6))
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.51, 0.44, 0.8))
	button.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.9))
	button.add_theme_constant_override("outline_size", 4)
	button.add_theme_stylebox_override("normal", _menu_style(0.0, 0.0))
	button.add_theme_stylebox_override("hover", _menu_style(0.55, 0.9))
	button.add_theme_stylebox_override("focus", _menu_style(0.45, 0.75))
	button.add_theme_stylebox_override("pressed", _menu_style(0.7, 1.0))
	button.pressed.connect(callback)
	return button

func _refresh_menu_focus() -> void:
	var has_save := _latest_slot() >= 0
	_continue_button.disabled = not has_save
	_load_button.disabled = not has_save
	var focusable: Array[Button] = []
	for button in _menu_buttons:
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		if not button.disabled:
			focusable.append(button)
	for i in focusable.size():
		var previous := focusable[(i - 1 + focusable.size()) % focusable.size()]
		var next := focusable[(i + 1) % focusable.size()]
		focusable[i].focus_neighbor_top = previous.get_path()
		focusable[i].focus_neighbor_bottom = next.get_path()

func _menu_style(alpha: float, border_alpha: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.048, 0.036, alpha)
	style.border_color = Color(0.75, 0.6, 0.34, border_alpha)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(2)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

func _build_footer() -> void:
	var credits := Label.new()
	credits.text = "原作 漢堂國際 · 逆向资料 TKSSuite（CC BY-NC-SA 4.0）· 非商业同人重制"
	credits.position = Vector2(0, 452)
	credits.size = Vector2(640, 18)
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_font_override("font", _font)
	credits.add_theme_font_size_override("font_size", 10)
	credits.add_theme_color_override("font_color", Color(0.66, 0.6, 0.48, 0.75))
	_content.add_child(credits)

	var version := Label.new()
	version.text = "v0.2"
	version.position = Vector2(576, 14)
	version.size = Vector2(48, 18)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.add_theme_font_override("font", _font)
	version.add_theme_font_size_override("font_size", 11)
	version.add_theme_color_override("font_color", Color(0.7, 0.64, 0.5, 0.8))
	_content.add_child(version)

func _build_slot_panel() -> void:
	_slot_dim = ColorRect.new()
	_slot_dim.color = Color(0.01, 0.01, 0.015, 0.58)
	_slot_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_slot_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_slot_dim.hide()
	_content.add_child(_slot_dim)

	_slot_panel = Panel.new()
	_slot_panel.position = Vector2(104, 78)
	_slot_panel.size = Vector2(432, 324)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.048, 0.04, 0.98)
	style.border_color = Color(0.72, 0.57, 0.32, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.shadow_color = Color(0, 0, 0, 0.65)
	style.shadow_size = 12
	_slot_panel.add_theme_stylebox_override("panel", style)
	_slot_panel.hide()
	_content.add_child(_slot_panel)

	var title := Label.new()
	title.text = "读 取 存 档"
	title.position = Vector2(22, 14)
	title.size = Vector2(280, 30)
	title.add_theme_font_override("font", _brush_font)
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.95, 0.84, 0.56))
	_slot_panel.add_child(title)

	var divider := ColorRect.new()
	divider.color = Color(0.55, 0.44, 0.26, 0.7)
	divider.position = Vector2(20, 50)
	divider.size = Vector2(392, 1)
	_slot_panel.add_child(divider)

	_slot_list = VBoxContainer.new()
	_slot_list.position = Vector2(20, 62)
	_slot_list.size = Vector2(392, 204)
	_slot_list.add_theme_constant_override("separation", 7)
	_slot_panel.add_child(_slot_list)

	_slot_back = Button.new()
	_slot_back.text = "返 回"
	_slot_back.position = Vector2(20, 274)
	_slot_back.size = Vector2(110, 30)
	_style_slot_button(_slot_back)
	_slot_back.pressed.connect(_close_slots)
	_slot_panel.add_child(_slot_back)

	var hint := Label.new()
	hint.text = "Esc 返回"
	hint.position = Vector2(300, 280)
	hint.size = Vector2(112, 18)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.6, 0.56, 0.47))
	_slot_panel.add_child(hint)

func _style_slot_button(button: Button) -> void:
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.9, 0.86, 0.76))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.6))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.6))
	button.add_theme_color_override("font_disabled_color", Color(0.5, 0.47, 0.41))
	button.add_theme_stylebox_override("normal", _menu_style(0.25, 0.5))
	button.add_theme_stylebox_override("hover", _menu_style(0.55, 0.9))
	button.add_theme_stylebox_override("focus", _menu_style(0.45, 0.75))
	button.add_theme_stylebox_override("pressed", _menu_style(0.7, 1.0))

func open() -> void:
	show()
	_refresh_slots()
	_refresh_menu_focus()
	_slot_panel.hide()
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

func _refresh_slots() -> void:
	for child in _slot_list.get_children():
		_slot_list.remove_child(child)
		child.queue_free()
	_first_load = null
	for slot in range(1, 5):
		var summary := GameState.save_summary(slot)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var text := "存档 %d　　空" % slot
		if not summary.is_empty():
			text = "存档 %d　　%s　Lv.%d　%s" % [
				slot,
				String(summary.get("scene", "")),
				int(summary.get("level", 1)),
				_format_time(float(summary.get("time", 0.0))),
			]
		var label := Label.new()
		label.text = text
		label.custom_minimum_size = Vector2(296, 26)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", _font)
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(0.84, 0.81, 0.73))
		row.add_child(label)
		var button := Button.new()
		button.text = "读取"
		button.custom_minimum_size = Vector2(72, 26)
		button.disabled = summary.is_empty()
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		_style_slot_button(button)
		button.pressed.connect(_load_slot.bind(slot))
		row.add_child(button)
		_slot_list.add_child(row)
		if not summary.is_empty():
			if _first_load == null:
				_first_load = button
			button.focus_neighbor_top = _slot_back.get_path()
	_slot_back.focus_neighbor_bottom = _first_load.get_path() if _first_load != null else _slot_back.get_path()

func _format_time(seconds: float) -> String:
	var total := int(seconds)
	return "%02d:%02d" % [total / 3600, (total / 60) % 60]

func _open_slots() -> void:
	_refresh_slots()
	_slot_dim.show()
	_slot_panel.show()
	if _first_load != null:
		_first_load.grab_focus()
	else:
		_slot_back.grab_focus()

func _close_slots() -> void:
	_slot_dim.hide()
	_slot_panel.hide()
	_load_button.grab_focus()

func _load_slot(slot: int) -> void:
	_slot_dim.hide()
	_slot_panel.hide()
	hide()
	load_requested.emit(slot)

func _on_new_game() -> void:
	hide()
	new_game_requested.emit()

func _on_continue() -> void:
	var slot := _latest_slot()
	if slot < 0:
		return
	_load_slot(slot)

func _on_quit() -> void:
	quit_requested.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE and _slot_panel.visible:
			_close_slots()
			get_viewport().set_input_as_handled()