extends CanvasLayer
class_name OpeningCutscene

signal finished

const FONT_NAMES := ["Kaiti SC", "STKaiti", "Songti SC", "PingFang SC", "Heiti SC"]

var _root: Control
var _backdrop: TextureRect
var _vignette: TextureRect
var _sage_layer: Control
var _hero_layer: Control
var _spark_layer: Control
var _array_layer: Control
var _caption: Label
var _prompt: Label
var _skip_hint: Label
var _font: SystemFont
var _brush: SystemFont
var _tween: Tween
var _waiting := false
var _skipped := false
var _advance_requested := false
var _elapsed := 0.0
var _hero_sprite: Sprite2D
var _sage_sprites: Array = []

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	hide()

func _build() -> void:
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(FONT_NAMES)
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_brush = SystemFont.new()
	_brush.font_names = PackedStringArray(["Kaiti SC", "STKaiti", "Songti SC"])
	_brush.font_weight = 600
	_brush.allow_system_fallback = true

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_backdrop = TextureRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.modulate = Color(0.72, 0.78, 0.92)
	_root.add_child(_backdrop)

	_vignette = TextureRect.new()
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.texture = _vignette_texture()
	_root.add_child(_vignette)

	_array_layer = _layer_node()
	_sage_layer = _layer_node()
	_hero_layer = _layer_node()
	_spark_layer = _layer_node()

	_caption = Label.new()
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.offset_left = 70
	_caption.offset_right = -70
	_caption.offset_top = 240
	_caption.offset_bottom = 340
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_caption.add_theme_font_override("font", _brush)
	_caption.add_theme_font_size_override("font_size", 22)
	_caption.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	_caption.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_caption.add_theme_constant_override("shadow_offset_x", 2)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.add_theme_constant_override("line_spacing", 10)
	_caption.visible = false
	_root.add_child(_caption)

	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt.offset_top = 420
	_prompt.offset_bottom = 450
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_override("font", _font)
	_prompt.add_theme_font_size_override("font_size", 12)
	_prompt.add_theme_color_override("font_color", Color(0.78, 0.7, 0.5))
	_prompt.text = "左键 / 空格  继续"
	_prompt.visible = false
	_root.add_child(_prompt)

	_skip_hint = Label.new()
	_skip_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_skip_hint.offset_left = -190
	_skip_hint.offset_top = -34
	_skip_hint.offset_right = -14
	_skip_hint.offset_bottom = -12
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_hint.add_theme_font_override("font", _font)
	_skip_hint.add_theme_font_size_override("font_size", 11)
	_skip_hint.add_theme_color_override("font_color", Color(0.7, 0.62, 0.46, 0.8))
	_skip_hint.text = "Esc  跳过"
	_root.add_child(_skip_hint)

func _layer_node() -> Control:
	var node := Control.new()
	node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(node)
	return node

func _vignette_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := absf(float(x) - 31.5) / 31.5
			var dy := absf(float(y) - 31.5) / 31.5
			var edge := clampf(maxf(dx, dy) * 1.15, 0.0, 1.0)
			image.set_pixel(x, y, Color(0.01, 0.012, 0.03, pow(edge, 2.2) * 0.92))
	return ImageTexture.create_from_image(image)

func _sprite(block: int, frame_index: int = 0) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var frames := GameData.cha_frames(block)
	if not frames.is_empty():
		var frame: Dictionary = frames[clampi(frame_index, 0, frames.size() - 1)]
		sprite.texture = Assets.load_texture("jvg/Cha/" + String(frame.get("png", "")))
		sprite.offset = Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0))) + _texture_size(sprite.texture) * 0.5
	return sprite

func _texture_size(texture: Texture2D) -> Vector2:
	if texture == null:
		return Vector2.ZERO
	return Vector2(float(texture.get_width()), float(texture.get_height()))

func _fx(block: int, frame_index: int) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var frames := GameData.ani_frames(block)
	if not frames.is_empty():
		var frame: Dictionary = frames[clampi(frame_index, 0, frames.size() - 1)]
		sprite.texture = Assets.load_texture("jvg/Ani/" + String(frame.get("png", "")))
		sprite.offset = Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0))) + _texture_size(sprite.texture) * 0.5
	return sprite

func play() -> void:
	_skipped = false
	_elapsed = 0.0
	show()
	await _play_sequence()
	if not _skipped:
		await _fade_caption(0.5)
	hide()
	finished.emit()

func _process(delta: float) -> void:
	if not visible:
		return
	_elapsed += delta
	if _prompt.visible:
		_prompt.modulate.a = 0.5 + 0.35 * sin(_elapsed * 4.0)
	if _spark_layer.visible:
		for child in _spark_layer.get_children():
			if child is Sprite2D:
				child.rotation += delta * 0.6
	if _sage_layer.visible:
		for sage in _sage_sprites:
			if sage is Sprite2D:
				sage.position.y += sin(_elapsed * 1.6 + sage.get_instance_id() % 7) * 0.05

func _play_sequence() -> void:
	# 首页图（三仙 + 九鼎）会与紧接着的「三仙议事」台词重复，
	# 开场第一幕单独用「时空崩裂·中原错乱」的全景过场图。
	_backdrop.texture = _load_texture("res://art/opening_bg.png")
	if _backdrop.texture == null:
		_backdrop.texture = _load_texture("res://art/title_bg.png")
	_backdrop.modulate = Color(1.0, 1.0, 1.0)
	_vignette.modulate.a = 1.0

	await _show_caption("东汉末年，天下将乱。\n南华、左慈、于吉三位散仙，以「九龙逆天大法」妄改天命，\n却令时空崩裂——中原大地，人物错乱。", 0.9, 4.4)
	if _skipped:
		return

	await _crossfade_backdrop(_scene_art(34), 0.45)
	_spawn_council()
	await _show_caption("睢阳·李府密室。\n三仙终于议定：召唤一名来自未来、熟知三国因果的凡人，\n托付他寻回九鼎、令天命归位。", 0.7, 4.6)
	if _skipped:
		return
	await _dissolve_council()

	await _crossfade_backdrop(_scene_art_2_high(), 0.4)
	await _show_caption("翌日清晨·桃源乡。\n屋外空地上，挪空换体之阵已然布成。", 0.7, 3.6)
	if _skipped:
		return
	_caption.visible = false

func _scene_art(scene_id: int) -> Texture2D:
	for ext in ["webp", "png"]:
		var path := ProjectSettings.globalize_path("res://art/hd/%03d.%s" % [scene_id, ext])
		if FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image != null:
				return ImageTexture.create_from_image(image)
	var record := GameData.scene(scene_id)
	if record.has("image"):
		return Assets.load_texture("grp/sc/" + String(record.image))
	return null

func _scene_art_2_high() -> Texture2D:
	var texture := _scene_art(2)
	if texture != null:
		return texture
	return _load_texture("res://art/opening_bg.png")

func _load_texture(path: String) -> Texture2D:
	var absolute := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(absolute):
		return null
	var image := Image.load_from_file(absolute)
	if image == null:
		return null
	return ImageTexture.create_from_image(image)

func _crossfade_backdrop(texture: Texture2D, seconds: float) -> void:
	if texture == null:
		return
	_backdrop.texture = texture
	_backdrop.modulate = Color(1, 1, 1, 0.0)
	var tween := create_tween()
	tween.tween_property(_backdrop, "modulate:a", 1.0, seconds)
	await tween.finished

func _spawn_council() -> void:
	_sage_sprites.clear()
	for child in _sage_layer.get_children():
		child.queue_free()
	var layout := [
		{"block": 33, "pos": Vector2(240, 300), "flip": false},
		{"block": 32, "pos": Vector2(400, 292), "flip": true},
		{"block": 34, "pos": Vector2(552, 304), "flip": false},
	]
	for entry in layout:
		var sprite := _sprite(int(entry.block), 16)
		sprite.position = entry.pos
		sprite.scale = Vector2(1.35, 1.35)
		_sage_layer.add_child(sprite)
		_sage_sprites.append(sprite)
	var fx := _fx(27, 0)
	fx.position = Vector2(400, 300)
	fx.scale = Vector2(1.5, 1.5)
	fx.modulate = Color(0.75, 0.85, 1.0, 0.0)
	_sage_layer.add_child(fx)
	var tween := create_tween()
	tween.tween_property(fx, "modulate:a", 0.55, 1.2)
	_sage_layer.visible = true

func _dissolve_council() -> void:
	_vignette.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_property(_sage_layer, "modulate:a", 0.0, 0.6)
	await tween.finished
	_sage_layer.visible = false
	_sage_layer.modulate.a = 1.0

func _show_caption(text: String, fade_in: float, hold: float) -> void:
	_caption.text = text
	_caption.visible = true
	_caption.modulate.a = 0.0
	_prompt.visible = false
	_waiting = false
	var tween := create_tween()
	tween.tween_property(_caption, "modulate:a", 1.0, maxf(0.05, fade_in))
	await tween.finished
	await _await_advance(hold)

func _await_advance(min_seconds: float) -> void:
	_waiting = true
	var waited := 0.0
	while waited < min_seconds and not _skipped:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_prompt.visible = true
	_advance_requested = false
	while not _skipped and not _advance_requested:
		await get_tree().process_frame
	_prompt.visible = false
	_waiting = false

func _fade_caption(seconds: float) -> void:
	var tween := create_tween()
	tween.tween_property(_caption, "modulate:a", 0.0, seconds)
	await tween.finished
	_caption.visible = false

func _skip() -> void:
	if _skipped:
		return
	_skipped = true
	_caption.visible = false
	_prompt.visible = false
	_sage_layer.visible = false
	_hero_layer.visible = false
	_spark_layer.visible = false
	_array_layer.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("skip_cutscene"):
		get_viewport().set_input_as_handled()
		_skip()
		return
	if not _waiting:
		return
	var advance := false
	if event is InputEventMouseButton:
		advance = (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	elif event.is_action_pressed("ui_accept"):
		advance = true
	elif event is InputEventKey:
		var key := event as InputEventKey
		advance = key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER)
	if advance:
		get_viewport().set_input_as_handled()
		_advance_requested = true
		_waiting = false
