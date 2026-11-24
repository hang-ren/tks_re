class_name BattleResultPanel
extends Control
## 原版 lm.gxp 背景与 wm.JVG 12/13 胜负标题。只管理呈现、淡入与确认状态。
const TEXT_COLOR := Color(0.93, 0.9, 0.83)
const TITLE_GLYPH_SCENE: PackedScene = preload("res://features/battle/components/BattleTitleGlyph.tscn")

var waiting := false
var confirmed := false
var _wait_generation := 0

@onready var title_row: Control = %TitleRow
@onready var exp_label: RichTextLabel = %Experience
@onready var items_label: RichTextLabel = %Items
@onready var log_label: RichTextLabel = %BattleLog
@onready var hint: Label = %Hint
@onready var background: TextureRect = %Background

func configure(font: Font) -> void:
	background.texture = Assets.load_texture("gxp/lm.png")
	for label in [exp_label, items_label, log_label]:
		label.add_theme_font_override("normal_font", font)
		label.add_theme_color_override("default_color", TEXT_COLOR)
	hint.add_theme_font_override("font", font)

func begin_result() -> void:
	_wait_generation += 1
	visible = true
	confirmed = false
	waiting = true
	for child in title_row.get_children():
		title_row.remove_child(child)
		child.queue_free()
	exp_label.text = ""
	items_label.text = ""
	exp_label.modulate.a = 1.0
	items_label.modulate.a = 1.0
	log_label.modulate.a = 1.0

func show_lines(block: int, experience: Array, drops: Array, lines: Array) -> void:
	var generation := _wait_generation
	exp_label.text = "\n".join(experience)
	var items: Array = []
	for drop in drops:
		items.append("[color=#dfe6c0]%s[/color]" % String(drop))
	items_label.text = "\n".join(items)
	if lines.size() > 3:
		lines = lines.slice(lines.size() - 3)
	log_label.text = "\n".join(lines)
	if block >= 0:
		_place_title(block)
		exp_label.modulate.a = 0.0
		items_label.modulate.a = 0.0
		log_label.modulate.a = 0.0
		var delay_completed: bool = await _delay(1.0, generation)
		if not delay_completed:
			return
		if not confirmed:
			var tween := create_tween()
			tween.tween_property(exp_label, "modulate:a", 1.0, 0.25)
			tween.tween_property(items_label, "modulate:a", 1.0, 0.25)
			tween.tween_property(log_label, "modulate:a", 1.0, 0.25)

func wait_for_confirmation(wait_limit: float) -> void:
	var generation := _wait_generation
	var waited := 0.0
	while generation == _wait_generation and not confirmed and waited < wait_limit:
		await get_tree().process_frame
		waited += get_process_delta_time()
	if generation != _wait_generation:
		return
	waiting = false
	visible = false

func cancel_wait() -> void:
	_wait_generation += 1
	confirmed = true
	waiting = false
	visible = false

func reset() -> void:
	cancel_wait()

func _gui_input(event: InputEvent) -> void:
	if waiting and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		confirmed = true
		accept_event()

func _place_title(block: int) -> void:
	for child in title_row.get_children():
		title_row.remove_child(child)
		child.queue_free()
	var glyphs: Array = []
	var max_h := 0
	for i in 4:
		var tex := _title_texture(block, i)
		if tex == null:
			continue
		glyphs.append(tex)
		max_h = maxi(max_h, tex.get_height())
	var total := 0
	for tex in glyphs:
		total += tex.get_width()
	var x := roundf(320.0 - total * 0.5)
	for tex in glyphs:
		var sprite: TextureRect = TITLE_GLYPH_SCENE.instantiate()
		sprite.texture = tex
		sprite.position = Vector2(x, max_h - tex.get_height())
		sprite.size = Vector2(tex.get_width(), tex.get_height())
		title_row.add_child(sprite)
		x += tex.get_width()
	title_row.position = Vector2(0, 88)

func _title_texture(block: int, frame: int) -> Texture2D:
	var manifest: Dictionary = Assets.load_json("jvg/wm/manifest.json")
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	return Assets.load_texture("jvg/wm/" + String(frames[frame].get("png", "")))

func _delay(seconds: float, generation: int) -> bool:
	var remaining := maxf(0.0, seconds)
	while remaining > 0.0:
		await get_tree().process_frame
		if generation != _wait_generation:
			return false
		remaining -= get_process_delta_time()
	return true
