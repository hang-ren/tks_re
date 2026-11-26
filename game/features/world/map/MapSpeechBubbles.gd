class_name MapSpeechBubbles
extends Node2D
## TalkA 的非阻塞气泡层，固定挂载于 MapScene.tscn。
## 依据原版 40A220/409F4C/40A9BC：入池、布局、60ms 拍倒计时独立于 VM。
## Cur.JVG 块20的原始边框与尾巴直接复用，不自行设计边框。

signal talk_b_confirmed

class Bubble extends RefCounted:
	var speaker: EntityRoot
	var segments: Array = []
	var size: Vector2i
	var text_offset: Vector2i
	var style: int
	var side: int
	var pool: int
	var ticks: int
	var frame_base: int
	var rect: Rect2i
	var tail_x: int
	var follow_busy: bool

const TICK_SECONDS := 0.06
const MAX_BUBBLES := 24
const MAX_TALK_BUBBLES := 16
const FONT_SIZE := 16
const TILE_SIZE := 16
const BORDER_ALPHA := 28.0 / 32.0
## 气泡中部填充 RGB = Cur 块20 边框瓷砖的中心像素 (49,60,82)。
## 中部与四边必须同色同 alpha（28/32），否则文字行后会出现一条明显的横带。
const FILL_R := 49
const FILL_G := 60
const FILL_B := 82

var _bubbles: Array[Bubble] = []
var _talk_bubbles: Array[Bubble] = []
var _tick_accumulator: float = 0.0
var _cursor_frames: Array[Dictionary] = []
var _bubble_frame_base: int = 0
var _textures: Dictionary = {}
var _talk_b_waiting := false

func show_bubble(speaker: Node2D, text_id: int, style: int, side: int,
		life_ticks: int, pool: int = 0) -> void:
	var entity := speaker as EntityRoot
	if not is_instance_valid(entity) or entity.record == null:
		return
	if entity.record.type not in [EntityRecord.TYPE_EVENT_OBJECT, EntityRecord.TYPE_CHARACTER]:
		return
	var target_pool: Array[Bubble] = _talk_bubbles if pool == 1 else _bubbles
	var pool_limit := MAX_TALK_BUBBLES if pool == 1 else MAX_BUBBLES
	# 40A220 满池拒绝新条目，不删除尚未过期/确认的旧条目。
	if target_pool.size() >= pool_limit:
		return
	var segments := GameData.display_segments(text_id)
	var text := GameData.segments_plain_text(segments)
	if text.is_empty():
		return
	_ensure_cursor_frames()
	var entry := Bubble.new()
	entry.speaker = entity
	entry.segments = segments
	entry.style = style
	entry.side = side
	entry.pool = 1 if pool == 1 else 0
	if side != 1 and side != 2:
		entry.side = 2 if entity.direction in [1, 2, 3, 4] else 1
	entry.ticks = life_ticks if entry.pool == 0 else 0
	entry.frame_base = 0 if style < 1 else _bubble_frame_base + (style - 1) * 12
	# 40A220 最小宽度6个半角单位；仅以原文本换行，不新增自动折行。
	var width := 0
	var lines := text.split("\n")
	for line in lines:
		width = maxi(width, MenuFont.text_width(line, FONT_SIZE))
	var minimum_width := 6 * FONT_SIZE / 2
	var centering := maxi(0, minimum_width - width) / 2
	var margin := Vector2i(20, 20) if style == 1 else Vector2i(8, 4)
	entry.size = Vector2i(maxi(width, minimum_width), lines.size() * FONT_SIZE) + margin
	entry.text_offset = Vector2i(10, 10) if style == 1 else Vector2i(4, 2)
	entry.text_offset.x += centering
	_layout(entry)
	target_pool.append(entry)
	queue_redraw()

func advance(delta: float) -> void:
	if _bubbles.is_empty() and _talk_bubbles.is_empty():
		return
	var moved_talk_bubble := false
	for entry in _talk_bubbles:
		if is_instance_valid(entry.speaker) and entry.follow_busy:
			_layout(entry)
			moved_talk_bubble = true
	if moved_talk_bubble:
		queue_redraw()
	if _talk_b_waiting:
		return
	if _bubbles.is_empty():
		return
	_tick_accumulator += maxf(0.0, delta)
	var steps := int(_tick_accumulator / TICK_SECONDS)
	if steps <= 0:
		return
	_tick_accumulator -= float(steps) * TICK_SECONDS
	var alive: Array[Bubble] = []
	for entry in _bubbles:
		if not is_instance_valid(entry.speaker):
			continue
		# 40A9BC 使用上次布局时保存的 busy 镜像决定是否重新定位。
		if entry.follow_busy:
			_layout(entry)
		entry.ticks -= steps
		if entry.ticks > 0:
			alive.append(entry)
	_bubbles = alive
	queue_redraw()

func clear() -> void:
	_bubbles.clear()
	_talk_bubbles.clear()
	_tick_accumulator = 0.0
	_talk_b_waiting = false
	queue_redraw()

func active_count() -> int:
	return _bubbles.size()

func talk_b_count() -> int:
	return _talk_bubbles.size()

func wait_for_talk_b() -> void:
	if _talk_bubbles.is_empty():
		return
	_talk_b_waiting = true
	while _talk_b_waiting and is_inside_tree():
		await get_tree().process_frame
	_talk_bubbles.clear()
	queue_redraw()

func cancel_talk_b() -> void:
	if not _talk_b_waiting:
		_talk_bubbles.clear()
		queue_redraw()
		return
	# 中止脚本时也必须让 40AEF4 的确认 await 返回，否则 VM 会永久占用
	# input lock；wait_for_talk_b() 恢复后会再次清池。
	_talk_b_waiting = false
	talk_b_confirmed.emit()

func is_waiting_for_talk_b() -> bool:
	return _talk_b_waiting

func confirm_talk_b() -> void:
	if _talk_b_waiting:
		_talk_b_waiting = false
		talk_b_confirmed.emit()

func consume_talk_b_input(event: InputEvent) -> bool:
	if not _talk_b_waiting:
		return false
	var confirm := false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		confirm = mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	elif event.is_action_pressed("ui_accept"):
		confirm = true
	elif event is InputEventKey:
		var key := event as InputEventKey
		confirm = key.pressed and not key.echo \
			and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]
	if confirm:
		confirm_talk_b()
	return confirm

func _layout(entry: Bubble) -> void:
	var entity := entry.speaker
	var anchor := Vector2i(to_local(entity.global_position))
	# +0x50 是 d20 碰撞盒宽；d22 的遮挡深度不能作为像素高度。
	if entry.style < 1:
		anchor.y += entity.record.bound_width >> 1
	# 40A09F4C 传入 Cur.JVG 的 frame_base+5，entry[7] 是该尾巴帧宽度。
	# 它不是说话者当前角色帧的宽度；角色帧只决定气泡的垂直锚点。
	var tail_width := int(_cursor_frame(entry.frame_base + 5).get("w", 0))
	var tail_x := entry.size.x * (2 if entry.side == 1 else 3) / 5
	var x := anchor.x - tail_x
	var y := anchor.y - _speaker_extent_height(entity) - (entry.size.y - 3)
	if entry.side == 1:
		tail_x -= tail_width
	if tail_x < 12:
		x -= 12 - tail_x
		tail_x = 12
	elif tail_x > entry.size.x - tail_width - 12:
		x += tail_x - (entry.size.x - tail_width - 12)
		tail_x = entry.size.x - tail_width - 12
	x += -8 if entry.side == 1 else 8
	# 原版 409F4C 只有 param_2==1 的 pool1/TalkB 进入屏幕边界夹取；
	# pool0/TalkA 保留世界坐标，不因相机视口改变气泡位置。
	if entry.pool == 1:
		var camera := get_viewport().get_camera_2d()
		var center := camera.get_screen_center_position() if camera != null else Vector2(320, 240)
		var screen_left := int(center.x - 320.0)
		var screen_top := int(center.y - 240.0)
		var local_x := x - screen_left
		var local_y := y - screen_top
		if local_x < 0:
			tail_x += local_x
			local_x = 0
			if tail_x < 12:
				tail_x = 12
		elif local_x + entry.size.x > 640:
			var overflow := local_x + entry.size.x - 640
			tail_x += overflow
			local_x = 640 - entry.size.x
			if tail_x > 640 - 13:
				tail_x = 640 - 13
		if local_y < 0:
			local_y = 0
		elif local_y + entry.size.y > 480:
			local_y = 480 - entry.size.y
		x = screen_left + local_x
		y = screen_top + local_y
	entry.rect = Rect2i(Vector2i(x, y), entry.size)
	entry.tail_x = tail_x
	entry.follow_busy = entity.record.busy

func _speaker_extent_height(entity: EntityRoot) -> int:
	var sprite := entity.sprite
	if sprite == null or sprite.sprite_frames == null:
		return -1 # 454418 对无效帧返回 -1，不臆造角色高度。
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if texture == null:
		return -1
	# extract_tks.py 把帧头 y_max 转为 y_off=y_max-h+1；454418
	# 返回 h-min(y_max,0)，因此需要先恢复 y_max，不能直接使用 y_off。
	# 2x 纹理 + scale 0.5：offset 是 2x 局部坐标，换算回 1x 逻辑高度。
	var height := int(round(float(texture.get_height()) / 2.0))
	var y_max := int(round(float(sprite.offset.y) / 2.0)) + height - 1
	return height - mini(y_max, 0)

func _speaker_extent_width(entity: EntityRoot) -> int:
	var sprite := entity.sprite
	if sprite == null or sprite.sprite_frames == null:
		return -1
	var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	return int(round(float(texture.get_width()) / 2.0)) if texture != null else -1

func _draw() -> void:
	for entry in _bubbles:
		if not is_instance_valid(entry.speaker):
			continue
		_draw_background(entry)
		_draw_text(entry)
	for entry in _talk_bubbles:
		if not is_instance_valid(entry.speaker):
			continue
		_draw_background(entry)
		_draw_text(entry)

func _draw_background(entry: Bubble) -> void:
	var pos := Vector2(entry.rect.position)
	var size := entry.size
	# 40A9BC 的 style=1 顺序**必须照抄**，否则会出现接缝：
	#   ① 上下两条 16px 瓷砖（先画，随后被 ② 覆盖大半，只在上/下留 2px 亮边）
	#   ② `local_58` = `local_48` 左右各 +10/−10，**上下不变**，`44F8B4` 填充
	#   ③ 左右两条瓷砖  ④ 四角  ⑤ 尾巴(side+3)
	# 中部填充的高度必须是整块，只按 10px 上下内缩会在字行上下留出
	# 与边框不同色的横带——就是用户报的「字体段落背景」。
	var fill := Color(FILL_R / 255.0, FILL_G / 255.0, FILL_B / 255.0, BORDER_ALPHA)
	if entry.style == 0:
		draw_rect(Rect2(entry.rect), fill)
		return
	if entry.style != 1:
		return # 40A9BC 只有 style=0/1 绘制背景，其余仅绘制文字。
	for i in maxi(0, (size.x - 20 + 15) / TILE_SIZE):
		_draw_frame(entry.frame_base + 6, pos + Vector2(10 + i * TILE_SIZE, -2), BORDER_ALPHA)
		_draw_frame(entry.frame_base + 9, pos + Vector2(10 + i * TILE_SIZE, size.y - 10), BORDER_ALPHA)
	draw_rect(Rect2(pos + Vector2(10, 0), Vector2(size.x - 20, size.y)), fill)
	for i in maxi(0, (size.y - 20 + 15) / TILE_SIZE):
		_draw_frame(entry.frame_base + 7, pos + Vector2(-2, 10 + i * TILE_SIZE), BORDER_ALPHA)
		_draw_frame(entry.frame_base + 8, pos + Vector2(size.x - 10, 10 + i * TILE_SIZE), BORDER_ALPHA)
	_draw_frame(entry.frame_base, pos + Vector2(-2, -2), BORDER_ALPHA)
	_draw_frame(entry.frame_base + 1, pos + Vector2(size.x - 10, -2), BORDER_ALPHA)
	_draw_frame(entry.frame_base + 2, pos + Vector2(-2, size.y - 10), BORDER_ALPHA)
	_draw_frame(entry.frame_base + 3, pos + Vector2(size.x - 10, size.y - 10), BORDER_ALPHA)
	_draw_frame(entry.frame_base + entry.side + 3, pos + Vector2(entry.tail_x, size.y), 1.0)

func _draw_text(entry: Bubble) -> void:
	var origin := Vector2(entry.rect.position + entry.text_offset)
	var cursor := origin
	for segment in entry.segments:
		var lines := String(segment.get("text", "")).split("\n")
		var color := GameTextParser.fcolor(int(segment.get("color", 17)))
		for i in lines.size():
			if i > 0:
				cursor = Vector2(origin.x, cursor.y + FONT_SIZE)
			MenuFont.draw(self, lines[i], cursor.x, cursor.y, FONT_SIZE, color)
			cursor.x += MenuFont.text_width(lines[i], FONT_SIZE)

func _ensure_cursor_frames() -> void:
	if not _cursor_frames.is_empty():
		return
	var manifest = Assets.load_json("jvg/Cur/manifest.json")
	if manifest == null:
		return
	for block in manifest.get("blocks", []):
		if int(block.get("index", -1)) == 20:
			_bubble_frame_base = _cursor_frames.size()
		for frame: Dictionary in block.get("frames", []):
			_cursor_frames.append(frame)

func _cursor_frame(global_frame: int) -> Dictionary:
	return _cursor_frames[global_frame] if global_frame >= 0 and global_frame < _cursor_frames.size() else {}

func _draw_frame(global_frame: int, at: Vector2, alpha: float) -> void:
	var frame := _cursor_frame(global_frame)
	if frame.is_empty():
		return
	var path := "jvg/Cur/" + String(frame.get("png", ""))
	if not _textures.has(path):
		_textures[path] = Assets.load_texture(path)
	var texture: Texture2D = _textures[path]
	if texture != null:
		var offset := Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0)))
		draw_texture(texture, at + offset, Color(1, 1, 1, alpha))
