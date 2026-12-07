class_name PetEffectOverlay
extends Node2D
## Plays the baked PixelFX front/back layers around a battle unit's foot position.

const FRAME_COUNT := 32
const FRAME_COLUMNS := 8
const FRAME_SIZE := Vector2(256, 224)
const FRAME_ANCHOR := Vector2(128, 168)
const FRAME_SECONDS := 1.0 / 30.0

var playback_speed := 1.0

@onready var _sprite: Sprite2D = $Sprite
@onready var _back_sprite: Sprite2D = $BackSprite
var _texture: Texture2D
var _elapsed := 0.0
var _frame := -1
var _follow_unit: Node2D
var _follow_position := Vector2.ZERO

func configure(texture: Texture2D, anchor: Vector2, scale_factor: float = 0.75,
		layer_z: int = 700, back_texture: Texture2D = null) -> void:
	_texture = texture
	_elapsed = 0.0
	_frame = -1
	_follow_unit = null
	playback_speed = 1.0
	position = anchor
	z_index = layer_z
	scale = Vector2.ONE * scale_factor
	if _sprite == null or _texture == null:
		queue_free()
		return
	_sprite.texture = _texture
	_sprite.position = -FRAME_ANCHOR
	_back_sprite.texture = back_texture
	_back_sprite.position = -FRAME_ANCHOR
	_back_sprite.visible = back_texture != null
	_set_frame(0)

func follow_unit(unit: Node2D) -> void:
	_follow_unit = unit
	if is_instance_valid(unit):
		_follow_position = unit.position

func face_direction(from_position: Vector2, to_position: Vector2) -> void:
	if not is_equal_approx(from_position.x, to_position.x):
		scale.x = absf(scale.x) * (-1.0 if to_position.x < from_position.x else 1.0)

func _process(delta: float) -> void:
	if _sprite == null or _texture == null:
		return
	if is_instance_valid(_follow_unit):
		position += _follow_unit.position - _follow_position
		_follow_position = _follow_unit.position
		z_index = _follow_unit.z_index
	_elapsed += delta * playback_speed
	var next_frame := int(_elapsed / FRAME_SECONDS)
	if next_frame >= FRAME_COUNT:
		queue_free()
		return
	if next_frame != _frame:
		_set_frame(next_frame)

func _set_frame(frame: int) -> void:
	_frame = clampi(frame, 0, FRAME_COUNT - 1)
	var region := Rect2(
		FRAME_SIZE * Vector2(_frame % FRAME_COLUMNS, _frame / FRAME_COLUMNS),
		FRAME_SIZE)
	_sprite.region_rect = region
	_back_sprite.region_rect = region
