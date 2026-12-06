class_name PetFollower
extends Node2D
## Map-only follower rendered from the original WarPC Awt/Awk JVG frames.

const FOLLOW_DISTANCE := 38.0
const SAMPLE_DISTANCE := 5.0
const MAX_TRAIL_POINTS := 160
const FRAME_SECONDS := 0.06
const TARGET_HEIGHTS := {
	129: 44.0,
	132: 48.0,
	133: 58.0,
	134: 54.0,
	135: 58.0,
	136: 46.0,
	137: 42.0,
	138: 50.0,
	140: 42.0,
}

@onready var sprite: Sprite2D = $Sprite

var _player: EntityRoot
var _sequence: FrameSequence
var _pet_uid := -1
var _warpc_id := -1
var _idle_frames: Array = []
var _move_frames: Array = []
var _direction := 5
var _frame_index := 0
var _frame_accum := 0.0
var _sprite_scale := 0.5
var _last_texture_path := ""
var _trail: Array[Vector2] = []
var _last_player_position := Vector2.ZERO
var _moving := false

func _ready() -> void:
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(true)

func configure(pet: Dictionary, sequence: FrameSequence) -> void:
	var species := BeastCatalog.species(int(pet.get("species_id", -1)))
	var warpc_id := int(species.get("warpc_id", -1))
	var pet_uid := int(pet.get("pet_uid", -1))
	if _pet_uid == pet_uid and _warpc_id == warpc_id:
		return
	_pet_uid = pet_uid
	_warpc_id = warpc_id
	_sequence = sequence
	var block := warpc_id + 12
	_idle_frames = sequence.block_frames("Awt", block)
	_move_frames = sequence.block_frames("Awk", block)
	if _move_frames.is_empty():
		_move_frames = _idle_frames
	_sprite_scale = _calculate_sprite_scale(_idle_frames, warpc_id)
	_frame_index = 0
	_frame_accum = 0.0
	_refresh_frame(true)

func bind_player(player: EntityRoot) -> void:
	_player = player
	_trail.clear()
	if _player == null or not is_instance_valid(_player):
		hide()
		return
	var forward := _direction_vector(_player.direction)
	var player_position := _player.global_position
	_last_player_position = player_position
	_trail.append(player_position - forward * FOLLOW_DISTANCE)
	_trail.append(player_position)
	global_position = player_position - forward * FOLLOW_DISTANCE
	_direction = _player.direction
	_moving = false
	_frame_index = 0
	_refresh_frame(true)
	show()

func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		hide()
		return
	var player_position := _player.global_position
	var moved := player_position.distance_to(_last_player_position)
	_last_player_position = player_position
	if moved > 160.0:
		bind_player(_player)
		return
	if _trail.is_empty() or player_position.distance_to(_trail.back()) >= SAMPLE_DISTANCE:
		_trail.append(player_position)
		while _trail.size() > MAX_TRAIL_POINTS:
			_trail.pop_front()
	var target := _trailing_position(player_position)
	var distance := global_position.distance_to(target)
	_moving = distance > 1.0
	if _moving:
		global_position = global_position.move_toward(target, 150.0 * delta)
		var facing := MapClickWalk._direction_to(
			Vector2i(global_position.round()),
			Vector2i(target.round()),
			8
		)
		if facing > 0:
			_direction = facing
	else:
		_direction = _player.direction
	_frame_accum += delta
	while _frame_accum >= FRAME_SECONDS:
		_frame_accum -= FRAME_SECONDS
		_advance_frame()

func _trailing_position(player_position: Vector2) -> Vector2:
	var remaining := FOLLOW_DISTANCE
	var segment_end := player_position
	for index in range(_trail.size() - 1, -1, -1):
		var point := _trail[index]
		var segment_length := segment_end.distance_to(point)
		if segment_length >= remaining and segment_length > 0.0:
			return segment_end.lerp(point, remaining / segment_length)
		remaining -= segment_length
		segment_end = point
	return _trail.front() if not _trail.is_empty() else player_position

func _advance_frame() -> void:
	var frames := _move_frames if _moving else _idle_frames
	var frame_count := int(frames.size() / 4)
	if frame_count <= 1:
		_frame_index = 0
	else:
		_frame_index = posmod(_frame_index + 1, frame_count)
	_refresh_frame(false)

func _refresh_frame(force: bool) -> void:
	var frames := _move_frames if _moving else _idle_frames
	if frames.is_empty():
		sprite.texture = null
		return
	var per_direction := maxi(1, int(frames.size() / 4))
	var direction_group := clampi((_direction - 1) >> 1, 0, 3)
	var local_frame := posmod(_frame_index, per_direction)
	var frame_index := clampi(direction_group * per_direction + local_frame, 0, frames.size() - 1)
	var frame: Dictionary = frames[frame_index]
	var library := "Awk" if _moving else "Awt"
	var texture_path := "jvg/%s/%s" % [library, String(frame.get("png", ""))]
	if force or texture_path != _last_texture_path:
		sprite.texture = Assets.load_texture(texture_path)
		_last_texture_path = texture_path
	sprite.position = Vector2(
		float(frame.get("x_off", 0)),
		float(frame.get("y_off", 0))
	) * _sprite_scale
	sprite.scale = Vector2.ONE * _sprite_scale

func _calculate_sprite_scale(frames: Array, warpc_id: int) -> float:
	var source_height := 0.0
	for frame: Dictionary in frames:
		source_height = maxf(source_height, float(frame.get("h", 0)))
	if source_height <= 0.0:
		return 0.5
	var target_height := float(TARGET_HEIGHTS.get(warpc_id, 46.0))
	return clampf(target_height / source_height, 0.25, 0.75)

func _direction_vector(direction: int) -> Vector2:
	var direction_index := clampi(direction - 1, 0, MapClickWalk.DIRECTIONS.size() - 1)
	return MapClickWalk.DIRECTIONS[direction_index].normalized()
