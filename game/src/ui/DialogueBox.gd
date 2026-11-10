extends Control
class_name DialogueBox

signal advanced
signal choice_selected(index: int)
signal name_submitted(name: String)

var _panel: Panel
var _name_panel: Panel
var _name_label: Label
var _text_label: RichTextLabel
var _portrait_frame: Panel
var _portrait: TextureRect
var _hint_label: Label
var _center_label: Label
var _choice_panel: Panel
var _choice_question: Label
var _choice_scroll: ScrollContainer
var _choice_list: VBoxContainer
var _choice_buttons: Array = []
var _choice_active := false
var _choice_index := 0
var _name_entry_panel: Panel
var _name_entry_edit: LineEdit
var _name_entry_active := false

var _font: SystemFont
var _typing := false
var _type_progress := 0.0
var _type_total := 0
var _blink := 0.0
var _center_tween: Tween
var _voice: AudioStreamPlayer

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY

	_panel = Panel.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(18, 342)
	_panel.size = Vector2(604, 122)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.062, 0.075, 0.94)
	panel_style.border_color = Color(0.73, 0.58, 0.32, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(6)
	panel_style.shadow_color = Color(0, 0, 0, 0.45)
	panel_style.shadow_size = 6
	panel_style.content_margin_left = 16
	_panel.add_theme_stylebox_override("panel", panel_style)
	add_child(_panel)

	_name_panel = Panel.new()
	_name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_panel.position = Vector2(30, 321)
	_name_panel.size = Vector2(126, 30)
	var name_style := StyleBoxFlat.new()
	name_style.bg_color = Color(0.12, 0.105, 0.075, 0.98)
	name_style.border_color = Color(0.82, 0.66, 0.36, 1.0)
	name_style.set_border_width_all(1)
	name_style.set_corner_radius_all(4)
	_name_panel.add_theme_stylebox_override("panel", name_style)
	add_child(_name_panel)

	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.position = Vector2(10, 3)
	_name_label.size = Vector2(110, 24)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_override("font", _font)
	_name_label.add_theme_font_size_override("font_size", 16)
	_name_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.52))
	_name_panel.add_child(_name_label)

	_portrait_frame = Panel.new()
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.position = Vector2(14, 13)
	_portrait_frame.size = Vector2(96, 96)
	var portrait_style := StyleBoxFlat.new()
	portrait_style.bg_color = Color(0.09, 0.085, 0.07, 0.95)
	portrait_style.border_color = Color(0.62, 0.5, 0.3, 0.9)
	portrait_style.set_border_width_all(1)
	portrait_style.set_corner_radius_all(4)
	_portrait_frame.add_theme_stylebox_override("panel", portrait_style)
	_portrait_frame.visible = false
	_panel.add_child(_portrait_frame)

	_portrait = TextureRect.new()
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait.position = Vector2(3, 3)
	_portrait.size = Vector2(90, 90)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_portrait_frame.add_child(_portrait)

	_text_label = RichTextLabel.new()
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text_label.position = Vector2(18, 12)
	_text_label.size = Vector2(568, 96)
	_text_label.bbcode_enabled = true
	_text_label.fit_content = false
	_text_label.scroll_active = false
	_text_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_text_label.add_theme_font_override("normal_font", _font)
	_text_label.add_theme_font_size_override("normal_font_size", 16)
	_text_label.add_theme_color_override("default_color", GameData.fcolor(17))
	_text_label.add_theme_constant_override("line_separation", 6)
	_text_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_text_label.add_theme_constant_override("shadow_offset_x", 1)
	_text_label.add_theme_constant_override("shadow_offset_y", 1)
	_panel.add_child(_text_label)

	_hint_label = Label.new()
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.position = Vector2(440, 96)
	_hint_label.size = Vector2(146, 20)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.add_theme_font_override("font", _font)
	_hint_label.add_theme_font_size_override("font_size", 11)
	_hint_label.add_theme_color_override("font_color", Color(0.78, 0.68, 0.47))
	_hint_label.text = "左键 / 空格  继续"
	_panel.add_child(_hint_label)

	_center_label = Label.new()
	_center_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_label.position = Vector2(60, 190)
	_center_label.size = Vector2(520, 100)
	_center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_center_label.add_theme_font_override("font", _font)
	_center_label.add_theme_font_size_override("font_size", 18)
	_center_label.add_theme_color_override("font_color", Color(0.96, 0.9, 0.75))
	_center_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	_center_label.add_theme_constant_override("outline_size", 4)
	_center_label.visible = false
	add_child(_center_label)

	_build_choice_panel()
	_build_name_entry()

	hide()
	set_process(true)

func _build_choice_panel() -> void:
	_choice_panel = Panel.new()
	_choice_panel.position = Vector2(90, 70)
	_choice_panel.size = Vector2(460, 330)
	_choice_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.062, 0.075, 0.97)
	style.border_color = Color(0.82, 0.66, 0.36, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	_choice_panel.add_theme_stylebox_override("panel", style)
	_choice_panel.visible = false
	add_child(_choice_panel)

	_choice_question = Label.new()
	_choice_question.position = Vector2(18, 14)
	_choice_question.size = Vector2(424, 44)
	_choice_question.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_choice_question.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_choice_question.add_theme_font_override("font", _font)
	_choice_question.add_theme_font_size_override("font_size", 15)
	_choice_question.add_theme_color_override("font_color", Color(0.95, 0.89, 0.74))
	_choice_panel.add_child(_choice_question)

	_choice_scroll = ScrollContainer.new()
	_choice_scroll.position = Vector2(16, 64)
	_choice_scroll.size = Vector2(428, 248)
	_choice_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_choice_panel.add_child(_choice_scroll)

	_choice_list = VBoxContainer.new()
	_choice_list.custom_minimum_size = Vector2(408, 0)
	_choice_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_choice_list.add_theme_constant_override("separation", 4)
	_choice_scroll.add_child(_choice_list)

func _build_name_entry() -> void:
	_name_entry_panel = Panel.new()
	_name_entry_panel.position = Vector2(170, 170)
	_name_entry_panel.size = Vector2(300, 140)
	_name_entry_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.055, 0.062, 0.075, 0.98)
	style.border_color = Color(0.82, 0.66, 0.36, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	_name_entry_panel.add_theme_stylebox_override("panel", style)
	_name_entry_panel.visible = false
	add_child(_name_entry_panel)

	var title := Label.new()
	title.text = "請輸入姓名"
	title.position = Vector2(0, 16)
	title.size = Vector2(300, 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", _font)
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.95, 0.89, 0.74))
	_name_entry_panel.add_child(title)

	_name_entry_edit = LineEdit.new()
	_name_entry_edit.position = Vector2(40, 54)
	_name_entry_edit.size = Vector2(220, 32)
	_name_entry_edit.max_length = 8
	_name_entry_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_entry_edit.add_theme_font_override("font", _font)
	_name_entry_edit.add_theme_font_size_override("font_size", 17)
	_name_entry_edit.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	_name_entry_edit.text_submitted.connect(_submit_name)
	_name_entry_panel.add_child(_name_entry_edit)

	var ok := Button.new()
	ok.text = "確定"
	ok.position = Vector2(110, 96)
	ok.size = Vector2(80, 30)
	ok.add_theme_font_override("font", _font)
	ok.add_theme_font_size_override("font_size", 15)
	ok.pressed.connect(func(): _submit_name(_name_entry_edit.text))
	_name_entry_panel.add_child(ok)

func show_name_input(current_name: String) -> String:
	show()
	_panel.visible = false
	_name_panel.visible = false
	_center_label.visible = false
	_choice_panel.visible = false
	_name_entry_panel.visible = true
	_name_entry_active = true
	_name_entry_edit.text = current_name
	_name_entry_edit.grab_focus()
	_name_entry_edit.select_all()
	var result: String = await name_submitted
	_name_entry_active = false
	_name_entry_panel.visible = false
	_panel.visible = true
	hide()
	return result

func _submit_name(value: String) -> void:
	if not _name_entry_active:
		return
	var trimmed := value.strip_edges()
	if trimmed.is_empty():
		trimmed = "天翔"
	name_submitted.emit(trimmed)

func _portrait_for_entity(entity_id: int) -> Texture2D:
	if entity_id < 0:
		return null
	var character_id := GameData.character_for_entity(entity_id)
	if character_id >= 0:
		var portrait_id := int(GameData.warpc(character_id).get("portrait", 0))
		if portrait_id > 0:
			var manifest = Assets.load_json("jvg/Fa/manifest.json")
			if manifest != null:
				var blocks: Array = manifest.get("blocks", [])
				var block := portrait_id * 2
				if block > 0 and block < blocks.size():
					var frames: Array = blocks[block].get("frames", [])
					if not frames.is_empty():
						return Assets.load_texture("jvg/Fa/" + String(frames[0].get("png", "")))
	return null

func _set_portrait(entity_id: int) -> void:
	var texture := _portrait_for_entity(entity_id)
	_portrait.texture = texture
	_portrait_frame.visible = texture != null
	if texture != null:
		_text_label.position = Vector2(118, 12)
		_text_label.size = Vector2(466, 96)
	else:
		_text_label.position = Vector2(18, 12)
		_text_label.size = Vector2(568, 96)

func show_line(speaker: String, text: String, portrait_entity: int = -1, voice_text_id: int = -1) -> void:
	show()
	_name_panel.visible = not speaker.is_empty()
	_name_label.text = speaker
	_set_portrait(portrait_entity)
	# 原版 sub_44E49C 按 FCOLOR 分段上色：TKT 里的关键词（人名/九鼎等）本来就是红的。
	var segments := GameData.display_segments(voice_text_id) if voice_text_id >= 0 else []
	if segments.is_empty():
		segments = [{"text": text, "color": 17}]
	_text_label.text = GameData.segments_to_bbcode(segments)
	_type_total = _text_label.get_total_character_count()
	_type_progress = 0.0
	_typing = _type_total > 0
	_text_label.visible_characters = 0 if _typing else -1
	_hint_label.visible = not _typing
	_blink = 0.0
	_play_voice(voice_text_id)

## 开场等关键场景的配音按台词文本 ID 存放（assets/audio/voice/<id>.wav）。
## 没有对应文件的台词静默跳过，不影响原有流程。
func _play_voice(text_id: int) -> void:
	if text_id < 0:
		return
	var path := Assets.file_path("audio/voice/%d.wav" % text_id)
	if not FileAccess.file_exists(path):
		return
	var stream := AudioStreamWAV.load_from_file(path)
	if stream == null:
		return
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		_voice.bus = "Master"
		_voice.volume_db = -4.0
		add_child(_voice)
	_voice.stream = stream
	_voice.play()

func stop_voice() -> void:
	if _voice != null and _voice.playing:
		_voice.stop()

func show_and_wait(speaker: String, text: String, portrait_entity: int = -1) -> void:
	show_line(speaker, text, portrait_entity)
	await advanced

func show_choice(text: String, options: Array) -> int:
	show()
	_choice_active = true
	_typing = false
	_panel.visible = false
	_name_panel.visible = false
	_center_label.visible = false
	_choice_panel.visible = true
	_choice_question.text = text
	_choice_question.visible = not text.strip_edges().is_empty()
	for child in _choice_list.get_children():
		_choice_list.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()
	for i in options.size():
		var button := Button.new()
		button.text = "%d．%s" % [i + 1, String(options[i])]
		button.custom_minimum_size = Vector2(400, 28)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_font_override("font", _font)
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color(0.93, 0.9, 0.82))
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.62))
		button.add_theme_color_override("font_focus_color", Color(1.0, 0.9, 0.62))
		button.pressed.connect(_choose.bind(i))
		_choice_list.add_child(button)
		_choice_buttons.append(button)
	_choice_index = clampi(_choice_index, 0, maxi(0, _choice_buttons.size() - 1))
	_focus_choice()
	var result: int = await choice_selected
	_choice_active = false
	_choice_panel.visible = false
	_panel.visible = true
	hide()
	return result

func _focus_choice() -> void:
	for i in _choice_buttons.size():
		var button: Button = _choice_buttons[i]
		button.modulate = Color(1, 1, 1) if i == _choice_index else Color(0.78, 0.78, 0.78)
	if _choice_index >= 0 and _choice_index < _choice_buttons.size():
		_choice_buttons[_choice_index].grab_focus()
		_choice_scroll.ensure_control_visible(_choice_buttons[_choice_index])

func _choose(index: int) -> void:
	if not _choice_active or index < 0 or index >= _choice_buttons.size():
		return
	_choice_active = false
	choice_selected.emit(index)

func _move_choice(step: int) -> void:
	if _choice_buttons.is_empty():
		return
	_choice_index = posmod(_choice_index + step, _choice_buttons.size())
	_focus_choice()

func cancel_choice() -> void:
	if not _choice_active:
		return
	_choice_active = false
	choice_selected.emit(-1)

func _process(delta: float) -> void:
	if not visible:
		return
	if _typing:
		_type_progress += delta * 42.0
		_text_label.visible_characters = int(_type_progress)
		if _type_progress >= float(_type_total):
			_finish_typing()
	else:
		_blink += delta
		_hint_label.modulate.a = 0.45 + 0.35 * sin(_blink * 3.4)

func _finish_typing() -> void:
	_typing = false
	_text_label.visible_characters = -1
	_hint_label.visible = true

func advance_now() -> void:
	if not visible:
		return
	if _name_entry_active:
		# 自动推进/调试模式下没人按确认键，直接用当前输入框内容提交，
		# 否则 SetCursor(0) 之后的整条剧情会永久卡在命名面板。
		_submit_name(_name_entry_edit.text)
		return
	if _choice_active:
		# 同理：MenuTalk 选项面板也需要一次确认，自动模式下按当前焦点项提交，
		# 否则九鼎七齐的「选将」等剧情会永久停在这里。
		if _choice_index >= 0 and _choice_index < _choice_buttons.size():
			_choose(_choice_index)
		return
	if _typing:
		_finish_typing()
		return
	stop_voice()
	hide()
	advanced.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _name_entry_active:
		return
	if _choice_active:
		_handle_choice_input(event)
		return
	var advance_event := false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		advance_event = mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	elif event.is_action_pressed("ui_accept"):
		advance_event = true
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER):
			advance_event = true
	if not advance_event:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_finish_typing()
		return
	hide()
	advanced.emit()

func _handle_choice_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var key := key_event.keycode
	if key >= KEY_1 and key <= KEY_9:
		_choose(key - KEY_1)
	elif key == KEY_UP or key == KEY_W:
		_move_choice(-1)
	elif key == KEY_DOWN or key == KEY_S:
		_move_choice(1)
	elif key == KEY_ENTER or key == KEY_KP_ENTER or key == KEY_SPACE:
		_choose(_choice_index)
	else:
		return
	get_viewport().set_input_as_handled()

func show_center(text: String, duration: float = 1.8) -> void:
	_center_label.text = text
	_center_label.visible = true
	_center_label.modulate.a = 1.0
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	_center_tween = create_tween()
	_center_tween.tween_interval(duration)
	_center_tween.tween_property(_center_label, "modulate:a", 0.0, 0.35)
	_center_tween.tween_callback(func(): _center_label.visible = false)
	await _center_tween.finished