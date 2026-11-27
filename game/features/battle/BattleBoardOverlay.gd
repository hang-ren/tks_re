class_name BattleBoardOverlay
extends Node2D
## sub_43A050 的 wm.JVG 地格绘制；仅接收投影数据，不访问战斗宿主。
var reachable: Array = []
var range_cells: Array = []
var targets: Array = []
var effect_cells: Array = []
var effect_targets: Array = []
var hover := Vector2i(-1, -1)
var active_cell := Vector2i(-1, -1)
var show_hover := false
var _cell_sprites: Dictionary = {}
var _frames: Array = []
var _traps: Array[Vector2] = []
var _obstacles: Array = []
var _treasures: Array[Vector2] = []

func _ready() -> void:
	var manifest: Dictionary = Assets.load_json("jvg/wm/manifest.json")
	var blocks: Array = manifest.get("blocks", [])
	if blocks.size() > 15:
		_frames = blocks[15].get("frames", [])

static func cell_to_px(gx: int, gy: int) -> Vector2:
	return Vector2(359.0 + 56.0 * (gx - 10) - 56.0 * (gy - 15), 365.0 + 28.0 * (gx - 10) + 28.0 * (gy - 15))

func update_markers(traps: Array, obstacles: Array, units: Array, treasure_revealed: bool) -> void:
	_traps.clear()
	for trap in traps:
		var cell: Vector2i = trap["cell"]
		_traps.append(cell_to_px(cell.x, cell.y) + Vector2(0, -28))
	_obstacles = obstacles
	_treasures.clear()
	if treasure_revealed:
		for unit in units:
			if not bool(unit["ally"]):
				var cell: Vector2i = unit["cell"]
				_treasures.append(cell_to_px(cell.x, cell.y) + Vector2(0, -28))

func _draw() -> void:
	# 43A050 的候选网格 952D54 用 +1/+7，效果网格 953154 用 +23/+10。
	for cell in range_cells:
		if not targets.has(cell):
			_cell_sprite(cell, 1)
	for cell in reachable:
		_cell_sprite(cell, 8)
	for cell in targets:
		_cell_sprite(cell, 7)
	for cell in effect_cells:
		if not effect_targets.has(cell):
			_cell_sprite(cell, 23)
	for cell in effect_targets:
		_cell_sprite(cell, 10)
	if active_cell.x >= 0:
		_cell_sprite(active_cell, 24)
	if show_hover and hover.x >= 0:
		_cell_sprite(hover, 24)
	for center in _traps:
		draw_circle(center, 9.0, Color(0.9, 0.55, 0.3, 0.75))
	for cell in _obstacles:
		_cell_sprite(cell, 22)
	for center in _treasures:
		draw_circle(center, 5.0, Color(1.0, 0.85, 0.4, 0.9))

func _cell_sprite(cell: Vector2i, frame: int) -> void:
	if frame < 0 or frame >= _frames.size():
		return
	var frame_data: Dictionary = _frames[frame]
	var texture: Texture2D = _cell_sprites.get(frame)
	if texture == null:
		texture = Assets.load_texture("jvg/wm/" + String(frame_data.get("png", "")))
		if texture == null:
			return
		_cell_sprites[frame] = texture
	# 原版 sub_4544EC 的逐帧锚点，不能用居中替代。
	var offset := Vector2(float(frame_data.get("x_off", 0)), float(frame_data.get("y_off", 0)))
	draw_texture(texture, cell_to_px(cell.x, cell.y) + offset)
