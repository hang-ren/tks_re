class_name PetEffectOverlay
extends Node2D
## Runtime player for the pet skill RGBA atlases.

const FRAME_COUNT := 8
const FRAME_SIZE := Vector2(256, 224)
const FRAME_SECONDS := 0.06

@onready var _sprite: Sprite2D = $Sprite
var _texture: Texture2D
var _elapsed := 0.0
var _frame := -1

func configure(texture: Texture2D, anchor: Vector2, scale_factor: float = 0.75,
		layer_z: int = 700) -> void:
	_texture = texture
	position = anchor
	z_index = layer_z
	scale = Vector2.ONE * scale_factor
	if _sprite == null or _texture == null:
		queue_free()
		return
	_sprite.texture = _texture
	_set_frame(0)

func _process(delta: float) -> void:
	if _sprite == null or _texture == null:
		return
	_elapsed += delta
	var next_frame := int(_elapsed / FRAME_SECONDS)
	if next_frame >= FRAME_COUNT:
		queue_free()
		return
	if next_frame != _frame:
		_set_frame(next_frame)

func _set_frame(frame: int) -> void:
	_frame = clampi(frame, 0, FRAME_COUNT - 1)
	_sprite.region_rect = Rect2(
		FRAME_SIZE.x * _frame, 0.0, FRAME_SIZE.x, FRAME_SIZE.y)
