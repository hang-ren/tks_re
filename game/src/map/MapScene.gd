extends Node2D
class_name MapScene

signal scene_change_requested(scene_id: int, x: int, y: int, direction: int)
signal game_over_requested

const MapEntityScript := preload("res://src/map/MapEntity.gd")
const ScriptVMScript := preload("res://src/script/ScriptVM.gd")
const WeatherOverlayScript := preload("res://src/map/WeatherOverlay.gd")

var dialogue
var fader
var shop_ui
var battle_ui
var minigame_ui
var ending_ui
var scene_id: int = -1
var scene_info: Dictionary = {}
var map_size := Vector2(640, 480)
var l1_texture: Texture2D
var l2_image: Image
var l2_bytes: PackedByteArray
var l2_width: int = 0
var l2_height: int = 0

var background: Sprite2D
var world: Node2D
var entities: Dictionary = {}
var player: MapEntity
var camera: Camera2D

var vm_scripts: Dictionary = {}
var input_locks: Dictionary = {}
var input_locked := false
var completed_type5: Dictionary = {}
## A 链自动脚本已执行过的 "entity:define"。原版靠 cur_A 推进阶段避免重播，
## 这里按 define 记账，防止 End 模式未推进阶段时同一段剧情重入。
var completed_auto: Dictionary = {}
var trigger_armed: Dictionary = {}
var pending_portals: Dictionary = {}
var pending_scene_change: Dictionary = {}
var script_timer := 0.0
var move_target_active := false
var click_target := Vector2.ZERO
var pending_click_entity := -1
var camera_target: Node2D = null
var camera_slide: Dictionary = {}
var player_act := true
var state_timer := 0.0

var weather_layer: CanvasLayer
var weather_overlay
var _cursor_sprite: Sprite2D
var _cursor_group := 0
var _cursor_frame := 0
var _cursor_visible := false
var ambient_layer: CanvasLayer
var ambient_particles: CPUParticles2D
var toast_layer: CanvasLayer
var encounter_cooldowns: Dictionary = {}
var battle_requested := false

const INDOOR_KEYWORDS := [
	"住所", "住處", "民房", "王殿", "大廳", "客房", "密道", "密室", "主帳", "帳棚",
	"書房", "廂房", "牢房", "酒館", "酒樓", "茶樓", "客棧", "賭場", "天香閣",
	"書店", "藥店", "藥材店", "藥鋪", "武器店", "珠寶店", "飾品店", "馬廄",
	"村長家", "關羽家", "太史慈家", "許褚家", "張角家", "呂布宅府", "劉宅",
	"李府", "魯肅府", "馬良府", "太守府", "內城", "皇宮正殿", "道觀",
	"宗祠", "祠堂", "亭內", "破廟內", "玄穴", "羅浮穴", "括蒼穴", "石陣",
]

func setup(dialogue_box: Node, fade_node: Node, shop_node: Node = null, battle_node: Node = null, minigame_node: Node = null, ending_node: Node = null) -> void:
	dialogue = dialogue_box
	fader = fade_node
	shop_ui = shop_node
	battle_ui = battle_node
	minigame_ui = minigame_node
	ending_ui = ending_node
	set_process(true)
	set_process_unhandled_input(true)

func load_scene(id: int, spawn_pos: Vector2i = Vector2i(-1, -1), spawn_dir: int = 0) -> void:
	scene_id = id
	GameState.current_scene = id
	scene_info = GameData.scene(id)
	input_locks.clear()
	input_locked = false
	completed_type5.clear()
	trigger_armed.clear()
	pending_portals.clear()
	pending_scene_change.clear()
	move_target_active = false
	script_timer = 0.0
	camera_target = null
	camera_slide.clear()
	player_act = GameState.player_act
	_clear_scene()
	set_weather(0, false)
	_setup_ambient()

	map_size = Vector2(int(scene_info.get("width", 640)), int(scene_info.get("height", 480)))

	var bg_texture: Texture2D = null
	var hd_background := false
	if scene_info.has("image"):
		bg_texture = _load_hd_background(id)
		if bg_texture != null:
			hd_background = true
		else:
			bg_texture = Assets.load_texture("grp/sc/" + String(scene_info.image))
	if bg_texture != null:
		background = Sprite2D.new()
		background.centered = false
		background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if hd_background or id == 0 else CanvasItem.TEXTURE_FILTER_NEAREST
		background.texture = bg_texture
		if hd_background:
			# 高清背景按贴图实际尺寸回落到逻辑地图尺寸，而不是固定 0.5：
			# 2x 图（1600×1200 / 800×600）结果与原来一致，水彩重绘等非整 2 倍
			# 的贴图也能铺满而不留黑边、不错位（L1 遮挡与实体坐标都以逻辑尺寸为准）。
			background.scale = map_size / Vector2(bg_texture.get_width(), bg_texture.get_height())
		background.z_index = -100
		add_child(background)
	else:
		var fallback := ColorRect.new()
		fallback.color = Color.BLACK
		fallback.size = map_size
		fallback.z_index = -100
		add_child(fallback)

	l1_texture = null
	l2_image = null
	l2_bytes = PackedByteArray()
	if scene_info.has("l1"):
		var l1_image := Assets.load_image("grp/sc/" + String(scene_info.l1))
		if l1_image != null:
			if l1_image.get_format() != Image.FORMAT_L8:
				l1_image = l1_image.duplicate()
				l1_image.convert(Image.FORMAT_L8)
			l1_texture = ImageTexture.create_from_image(l1_image)
	if scene_info.has("l2"):
		l2_image = Assets.load_image("grp/sc/" + String(scene_info.l2))
		if l2_image != null:
			if l2_image.get_format() != Image.FORMAT_L8:
				l2_image = l2_image.duplicate()
				l2_image.convert(Image.FORMAT_L8)
			l2_width = l2_image.get_width()
			l2_height = l2_image.get_height()
			l2_bytes = l2_image.get_data()

	world = Node2D.new()
	world.name = "World"
	world.y_sort_enabled = true
	add_child(world)

	for record in GameData.scene_entities(scene_id):
		var entity_id := int(record.index)
		# 原版 sub_40BB70 SetScene：脚本可把实体改挂到别的场景
		var override: Dictionary = GameState.entity_overrides.get(entity_id, {})
		if override.has("scene") and int(override["scene"]) != scene_id:
			continue
		if entity_id == 0 and spawn_pos.x >= 0:
			record.x = spawn_pos.x
			record.y = spawn_pos.y
			if record.raw is Array and record.raw.size() > 13 and spawn_dir >= 1 and spawn_dir <= 8:
				record.raw[13] = spawn_dir
			record.dir = spawn_dir
		var entity: MapEntity = MapEntityScript.new()
		entity.name = "Entity%d" % entity_id
		world.add_child(entity)
		entity.setup(record, self)
		if entity_id != 0:
			_apply_entity_override(entity)
		elif GameState.entity_overrides.has(0):
			# 原版 #0 是全局实体，脚本用 SetVisible(0,*)/Disable(0)/Enable(0) 改它的
			# 可见与启用状态；这些状态必须跨场景生效（开场召唤前就是隐藏的）。
			var hero_override: Dictionary = GameState.entity_overrides[0]
			if hero_override.has("cha_pic"):
				entity.set_cha_pic(int(hero_override["cha_pic"]))
			if hero_override.has("visible"):
				entity.set_entity_visible(bool(hero_override["visible"]))
			if hero_override.has("enabled"):
				entity.set_entity_enabled(bool(hero_override["enabled"]))
		entities[entity_id] = entity

	# 原版 dword_755B5C：受控实体由 SetPlayer 写入、由 41103C 读档定位，未必是 #0。
	# 化妆后大地图会 SetPlayer(448)、三王回归 SetPlayer(1758)，之后脚本再 SetPlayer(0) 切回。
	var chosen: int = GameState.controlled_entity
	player = entities.get(chosen)
	if player == null:
		# 受控实体不在本场景（脚本切场景后还没执行 SetPlayer）时回落到 #0。
		player = entities.get(0)
		chosen = 0
	if player == null:
		push_error("MapScene: scene %d has no player entity" % scene_id)
		return
	GameState.controlled_entity = chosen


	if OS.get_environment("SANGUO_MAP_DEBUG") == "1":
		for entity in entities.values():
			if entity.entity_type == 110:
				print("[map] pickup ", entity.entity_id, " pos=", entity.position, " visible=", entity.visible, " taken=", entity.pickup_taken, " glint=", entity.glint != null,
					" glint_vis=", entity.glint.visible if entity.glint != null else false,
					" glint_pos=", entity.glint.global_position if entity.glint != null else Vector2.ZERO,
					" tex=", entity.glint.texture.get_size() if entity.glint != null and entity.glint.texture != null else Vector2.ZERO)

	for entity in entities.values():
		if entity.entity_type == 10 or entity.entity_type == 15:
			trigger_armed[entity.entity_id] = not _trigger_rect(entity).intersects(_player_foot_rect())
		elif entity.entity_type == 16:
			encounter_cooldowns[entity.entity_id] = float(int(entity.data.get("raw", [])[61] if entity.data.get("raw", []).size() > 61 else 0)) / 60.0

	_apply_gate_lines()

	camera = Camera2D.new()
	camera.name = "Camera"
	camera.position = player.position
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = int(map_size.x)
	camera.limit_bottom = int(map_size.y)
	camera.position_smoothing_enabled = false
	camera.process_callback = Camera2D.CAMERA2D_PROCESS_IDLE
	add_child(camera)
	camera.make_current()

func _is_outdoor() -> bool:
	var scene_name := String(scene_info.get("name", ""))
	for keyword in INDOOR_KEYWORDS:
		if scene_name.contains(keyword):
			return false
	return true

func _setup_ambient() -> void:
	if ambient_layer != null:
		ambient_layer.queue_free()
		ambient_layer = null
		ambient_particles = null
	var outdoor := _is_outdoor()
	ambient_layer = CanvasLayer.new()
	ambient_layer.name = "Ambient"
	ambient_layer.layer = 4
	add_child(ambient_layer)
	ambient_particles = CPUParticles2D.new()
	ambient_particles.position = Vector2(320, 250)
	ambient_particles.amount = 30 if outdoor else 12
	ambient_particles.lifetime = 7.0
	ambient_particles.preprocess = 3.0
	ambient_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ambient_particles.emission_rect_extents = Vector2(340, 260)
	ambient_particles.direction = Vector2(0, -1)
	ambient_particles.spread = 30.0
	ambient_particles.gravity = Vector2(0, -3)
	ambient_particles.initial_velocity_min = 3.0
	ambient_particles.initial_velocity_max = 8.0
	ambient_particles.scale_amount_min = 0.18
	ambient_particles.scale_amount_max = 0.5
	ambient_particles.color = Color(1.0, 0.88, 0.6, 0.4 if outdoor else 0.18)
	ambient_particles.texture = _ambient_dot()
	ambient_layer.add_child(ambient_particles)

func _ambient_dot() -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var dx := float(x) - 3.5
			var dy := float(y) - 3.5
			var alpha := clampf(1.0 - sqrt(dx * dx + dy * dy) / 4.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha * alpha))
	return ImageTexture.create_from_image(image)

func _load_hd_background(id: int) -> Texture2D:
	for ext in ["png", "webp"]:
		var path := ProjectSettings.globalize_path("res://art/hd/%03d.%s" % [id, ext])
		if not FileAccess.file_exists(path):
			continue
		var image := Image.load_from_file(path)
		if image == null:
			continue
		return ImageTexture.create_from_image(image)
	return null

func _clear_scene() -> void:
	input_locks.clear()
	input_locked = false
	for vm in vm_scripts.values():
		if is_instance_valid(vm):
			vm.queue_free()
	vm_scripts.clear()
	if is_instance_valid(world):
		remove_child(world)
		world.queue_free()
	world = null
	if is_instance_valid(background):
		remove_child(background)
		background.queue_free()
	background = null
	entities.clear()
	player = null
	encounter_cooldowns.clear()
	battle_requested = false
	if toast_layer != null:
		toast_layer.queue_free()
		toast_layer = null

func set_walk_cursor(group: int, frame: int, visible: bool) -> void:
	# 原版 sub_411BA4 装载 Cur.JVG 光标：脚本 SetCursor(1,3,0/1) 切换显隐。
	# group = -1 表示还原默认行走光标（TKD 数据里的 SetCursor(-1,1,*)）。
	if group < 0:
		_cursor_group = 0
		_cursor_frame = 1
	else:
		_cursor_group = group
		_cursor_frame = frame
	_cursor_visible = visible
	if not visible:
		if _cursor_sprite != null:
			_cursor_sprite.visible = false
		return
	if _cursor_sprite == null:
		var frames := GameData.cursor_frames(_cursor_group)
		if frames.is_empty():
			return
		_cursor_sprite = Sprite2D.new()
		_cursor_sprite.centered = true
		_cursor_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_cursor_sprite.z_index = 4096
		add_child(_cursor_sprite)
	var manifest_frames := GameData.cursor_frames(_cursor_group)
	if manifest_frames.is_empty():
		return
	var frame_data: Dictionary = manifest_frames[clampi(_cursor_frame, 0, manifest_frames.size() - 1)]
	_cursor_sprite.texture = Assets.load_texture("jvg/Cur/" + String(frame_data.get("png", "")))
	_cursor_sprite.offset = Vector2(float(frame_data.get("x_off", 0)), float(frame_data.get("y_off", 0)))
	_cursor_sprite.visible = true

func _process(delta: float) -> void:
	if player == null:
		return
	_debug_dump_ani()
	_update_camera(delta)
	_advance_debug_walk(delta)
	_handle_player_movement(delta)
	_run_auto_scripts(delta)
	_update_triggers()
	_update_encounters(delta)
	_handle_skip(delta)
	_update_walk_cursor()
	state_timer += delta
	if state_timer >= 0.4:
		state_timer = 0.0
		# 存档里的玩家坐标应取自受控实体，而不是永远取 #0。
		var protagonist = player if player != null and is_instance_valid(player) else entities.get(0)
		if protagonist != null and is_instance_valid(protagonist):
			GameState.player_pos = Vector2i(roundi(protagonist.position.x), roundi(protagonist.position.y))
			GameState.player_dir = protagonist.direction

func _debug_dump_ani() -> void:
	if OS.get_environment("SANGUO_ANI_DEBUG") != "1" or Engine.get_process_frames() % 20 != 0:
		return
	for entity in entities.values():
		if entity.entity_type == 200 and entity.use_ani:
			print("[ani] id=", entity.entity_id, " ani=", entity.ani_block, " local=", entity.ani_local,
				" frame=", entity.frame_index, " range=", entity.ani_start, "-", entity.ani_end,
				" enabled=", entity.enabled_state)

func _update_walk_cursor() -> void:
	if _cursor_sprite == null or not _cursor_visible:
		return
	_cursor_sprite.position = get_global_mouse_position() + Vector2(0, 8)

func _update_camera(delta: float) -> void:
	if camera == null:
		return
	if not camera_slide.is_empty():
		var elapsed := float(camera_slide["elapsed"]) + delta
		var duration := maxf(0.01, float(camera_slide["duration"]))
		var weight := clampf(elapsed / duration, 0.0, 1.0)
		var from: Vector2 = camera_slide["from"]
		var to: Vector2 = camera_slide["to"]
		camera.position = from.lerp(to, weight)
		camera_slide["elapsed"] = elapsed
		if weight >= 1.0:
			camera_slide.clear()
		return
	var target_node: Node2D = camera_target if camera_target != null and is_instance_valid(camera_target) else player
	if target_node == null:
		return
	var target := target_node.position
	var weight := clampf(delta * 9.0, 0.0, 1.0)
	camera.position = camera.position.lerp(target, weight)

func set_camera_target(entity_id: int) -> void:
	if entity_id <= 0:
		camera_target = null
		return
	camera_target = entities.get(entity_id)

func set_camera_position(x: float, y: float) -> void:
	if camera == null:
		return
	camera_slide.clear()
	camera.position = Vector2(x, y)

func slide_camera(x: float, y: float, frames: int) -> void:
	if camera == null:
		return
	var duration := maxf(0.05, float(maxi(1, frames)) / 60.0)
	camera_slide = {
		"from": camera.position,
		"to": Vector2(x, y),
		"duration": duration,
		"elapsed": 0.0,
	}
	await get_tree().create_timer(duration).timeout
	camera_slide.clear()

## 原版 sub_40C7CC：实参必须 < 6000 且该实体 type==200，否则报 Species error 直接返回。
## 写入 dword_755B5C 后在场景切换/存档间保持，直到脚本再 SetPlayer 回去。
func set_player_entity(entity_id: int) -> void:
	if entity_id < 0 or entity_id >= 6000:
		return
	var entity = entities.get(entity_id)
	if entity == null:
		# 实体不在本场景时原版同样拿不到表项，按 Species error 处理。
		return
	if entity.entity_type != 200:
		return
	player = entity
	GameState.controlled_entity = entity_id
	move_target_active = false
	if camera_target == null:
		camera.position = player.position

func set_weather(kind: int, enabled: bool) -> void:
	if weather_overlay != null:
		weather_overlay.kind = kind if enabled else 0
		weather_overlay.configure(kind if enabled else 0)
	if kind <= 0 or not enabled:
		if weather_layer != null:
			weather_layer.visible = false
		return
	if weather_layer == null:
		weather_layer = CanvasLayer.new()
		weather_layer.name = "Weather"
		weather_layer.layer = 5
		add_child(weather_layer)
		weather_overlay = WeatherOverlayScript.new()
		weather_layer.add_child(weather_overlay)
	weather_layer.visible = true
	weather_overlay.configure(kind)

func set_entity_block(entity_id: int, blocked: bool) -> void:
	GameState.set_entity_state(entity_id, "block", blocked)
	var entity = entities.get(entity_id)
	if entity != null:
		entity.blocked = blocked
	if entity == null or entity.entity_type != 10:
		return
	_draw_gate_lines(entity, blocked)

func is_entity_blocked(entity_id: int) -> bool:
	var override: Dictionary = GameState.entity_overrides.get(entity_id, {})
	return bool(override.get("block", false))

func _apply_gate_lines() -> void:
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity) or entity.entity_type != 10:
			continue
		var raw: Array = entity.data.get("raw", [])
		if raw.size() < 88 or int(raw[62]) <= 0:
			continue
		# 原版 405CBC 在场景初始化时按封锁写入路径线；若存档里记录过
		# SetBlock(x,0) 造成的开放状态，则按开放恢复。
		var override: Dictionary = GameState.entity_overrides.get(entity.entity_id, {})
		var blocked := not override.has("block") or bool(override.block)
		_draw_gate_lines(entity, blocked)

func _draw_gate_lines(entity, blocked: bool) -> void:
	var raw: Array = entity.data.get("raw", [])
	if l2_bytes.is_empty() or raw.size() < 88:
		return
	for i in 5:
		var base := 63 + 5 * i
		var marker := int(raw[base])
		if marker == 0:
			continue
		_l2_draw_line(int(raw[base + 1]), int(raw[base + 2]), int(raw[base + 3]), int(raw[base + 4]), 0 if blocked else marker)

func _l2_draw_line(x1: int, y1: int, x2: int, y2: int, value: int) -> void:
	var dx := absi(x2 - x1)
	var dy := -absi(y2 - y1)
	var sx := 1 if x1 < x2 else -1
	var sy := 1 if y1 < y2 else -1
	var err := dx + dy
	var x := x1
	var y := y1
	while true:
		_l2_write(x, y, value)
		if x == x2 and y == y2:
			return
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x += sx
		if e2 <= dx:
			err += dx
			y += sy

func _l2_write(x: int, y: int, value: int) -> void:
	if l2_bytes.is_empty() or x < 0 or y < 0 or x >= l2_width or y >= l2_height:
		return
	l2_bytes[y * l2_width + x] = value

func _ui_modal_open() -> bool:
	if ending_ui != null and is_instance_valid(ending_ui) and ending_ui.visible:
		return true
	if minigame_ui != null and is_instance_valid(minigame_ui) and minigame_ui.visible:
		return true
	return false

func _handle_player_movement(delta: float) -> void:
	if input_locked or not player_act or _ui_modal_open() or (dialogue != null and dialogue.visible):
		player.set_manual_motion(Vector2.ZERO)
		return

	var input_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_vec.length_squared() > 0.001:
		move_target_active = false
		pending_click_entity = -1
		var step := input_vec.normalized() * player.speed * delta
		_move_player(step)
		player.set_manual_motion(input_vec)
		return

	if move_target_active:
		var to := click_target - player.position
		if to.length() <= 4.0:
			move_target_active = false
			player.set_manual_motion(Vector2.ZERO)
			_finish_click_walk()
			return
		var step := to.normalized() * player.speed * delta
		if step.length() > to.length():
			step = to
		var before := player.position
		_move_player(step)
		if player.position.distance_to(before) < 0.2:
			move_target_active = false
			player.set_manual_motion(Vector2.ZERO)
			_finish_click_walk()
		else:
			player.set_manual_motion(to)
		return

	player.set_manual_motion(Vector2.ZERO)

func _finish_click_walk() -> void:
	var target = entities.get(pending_click_entity)
	pending_click_entity = -1
	if target == null or not is_instance_valid(target):
		return
	if target.pickup_taken or not target.visible:
		return
	if not within_interact_range(target):
		return
	player.set_direction_value(MapEntity.dir_from_vector(target.position - player.position))
	_interact_with(target)

func _move_player(step: Vector2) -> void:
	var moved := false
	var next_x := player.position + Vector2(step.x, 0.0)
	if can_walk(next_x, player):
		player.position.x = next_x.x
		moved = true
	var next_y := player.position + Vector2(0.0, step.y)
	if can_walk(next_y, player):
		player.position.y = next_y.y
		moved = true
	if moved:
		player.depth_dirty = true
	# 原版 sub_4075C0：按住方向键就先转向，位移被地形挡住也一样。
	# 传送点的方向掩码 d51 只认特定朝向（例如桃源鄉去南华住所的门只接受
	# 上/右上/左上），玩家靠「贴着门按方向键转身」触发；只在移动成功时改朝向
	# 会让这类门永远打不开。
	if step.length_squared() > 0.0001:
		player.set_direction_value(MapEntity.dir_from_vector(step))

func _unhandled_input(event: InputEvent) -> void:
	if player == null:
		return
	if dialogue != null and dialogue.visible:
		return
	if input_locked or not player_act or _ui_modal_open():
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			handle_world_click(get_global_mouse_position())
			get_viewport().set_input_as_handled()

func handle_world_click(click_world: Vector2) -> void:
	if player == null:
		return
	var target_entity := entity_at(click_world)
	if target_entity != null and target_entity != player:
		if within_interact_range(target_entity):
			player.set_direction_value(MapEntity.dir_from_vector(target_entity.position - player.position))
			_interact_with(target_entity)
			return
		pending_click_entity = target_entity.entity_id
		click_target = target_entity.position + Vector2(0, 16)
		move_target_active = true
		return
	pending_click_entity = -1
	move_target_active = true
	click_target = click_world

## 调试用：按玩家方向键的方式逐帧走向目标（BFS 求格路径，再逐格 _move_player）。
## 不瞬移、不绕过 can_walk，所以卡住的位置照样会卡住，能真实反映可玩性。
var _walk_path: Array = []
var _walk_path_index := 0
var _walk_stall := 0.0
var _walk_allowed_portal := -1
var _walk_start_portal := -1

func debug_walk_towards(target: Vector2) -> void:
	if player == null or l2_bytes.is_empty():
		return
	var start := Vector2i(int(player.position.x), int(player.position.y))
	var goal := Vector2i(int(target.x), int(target.y))
	if l2_at(goal.x, goal.y) == 0:
		# 目标落在不可走格（如传送区中心的墙）时，就近取最近的可走格。
		var best := goal
		var best_d := INF
		for dy in range(-24, 25, 2):
			for dx in range(-24, 25, 2):
				var c := goal + Vector2i(dx, dy)
				if l2_at(c.x, c.y) == 0:
					continue
				var d := Vector2(c - goal).length()
				if d < best_d:
					best_d = d
					best = c
		goal = best
	_walk_allowed_portal = _portal_at(goal)
	_walk_start_portal = _portal_at(start)
	_walk_path = _find_grid_path(start, goal)
	_walk_path_index = 0
	_walk_stall = 0.0
	if _walk_path.is_empty():
		print("[walkto] no path from ", start, " to ", goal)
		return
	print("[walkto] path cells=", _walk_path.size(), " ", start, " -> ", goal,
		" start_portal=", _walk_start_portal, " goal_portal=", _walk_allowed_portal)
	if OS.get_environment("SANGUO_WALK_DEBUG") == "1":
		var bad := 0
		for c in _walk_path:
			var pid := _portal_at(c)
			if pid >= 0 and pid != _walk_allowed_portal and pid != _walk_start_portal:
				bad += 1
		print("[walkto] cells inside forbidden portals: ", bad, "/", _walk_path.size())

## 诊断用：某格作为脚底中心时，会踩进哪个传送盒（-1 表示不会踩到）。
## 判定用脚底矩形（20×16），必须与 _update_triggers 里的 intersects 一致：
## 只判单点会漏掉「中心在盒外、脚底边缘已探进盒子」的情况（实测被于吉住处抓走）。
func _portal_at(cell: Vector2i) -> int:
	var foot := Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity) or entity.entity_type != 10:
			continue
		if _trigger_rect(entity).intersects(foot):
			return entity.entity_id
	return -1

func walk_in_progress() -> bool:
	return _walk_path_index < _walk_path.size()

func _advance_debug_walk(delta: float) -> void:
	if _walk_path.is_empty() or _walk_path_index >= _walk_path.size():
		return
	if player == null or input_locked or not player_act or _ui_modal_open() \
			or (dialogue != null and dialogue.visible):
		return
	var cell: Vector2i = _walk_path[_walk_path_index]
	var before := player.position
	# 以「所在格」判到达，不要求贴到格中心：玩家坐标是浮点，且 _move_player
	# 分轴推进，强求中心点会永远差几个像素而卡住。
	if Vector2i(int(player.position.x), int(player.position.y)) == cell:
		_walk_path_index += 1
		_walk_stall = 0.0
		if _walk_path_index >= _walk_path.size():
			print("[walkto] arrived at ", player.position)
			_walk_path.clear()
		return
	var delta_pos := Vector2(cell) - player.position
	var step := delta_pos.normalized() * player.speed * delta
	if step.length() > delta_pos.length():
		step = delta_pos
	# 斜向移动会同时推进两轴，可能切进 BFS 明确避开的传送盒（桃源鄉去大地图
	# 时被于吉住处的门抓走）。落点若落在「本次不允许的门」里，就只沿单轴推进。
	var next_pos := player.position + step
	var avoided := _portal_at(Vector2i(int(next_pos.x), int(next_pos.y)))
	if avoided >= 0 and avoided != _walk_allowed_portal and avoided != _walk_start_portal:
		step = Vector2(step.x, 0.0) if absf(step.x) >= absf(step.y) else Vector2(0.0, step.y)
	_move_player(step)
	if player.position.distance_to(before) < 0.01:
		_walk_stall += delta
		if _walk_stall > 1.5:
			print("[walkto] STUCK at ", player.position, " heading cell ", cell,
				" l2=", l2_at(cell.x, cell.y))
			_walk_path.clear()
	else:
		_walk_stall = 0.0

func _find_grid_path(from: Vector2i, to: Vector2i) -> Array:
	var queue: Array = [from]
	var prev: Dictionary = {from: from}
	var head := 0
	var found := false
	# 目标格所在的传送盒（若目标就是某扇门）视为可达；其它传送盒一律绕开，
	# 否则走到半路会被别的门抓走（桃源鄉去大地图时踩进于吉住处实测）。
	var goal_portal := -1
	var portal_mask := PackedInt32Array()
	portal_mask.resize(int(map_size.x) * int(map_size.y))
	var w := int(map_size.x)
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity) or entity.entity_type != 10:
			continue
		var rect := _trigger_rect(entity)
		if rect.has_point(Vector2(to) + Vector2(0.5, 0.5)):
			goal_portal = entity.entity_id
		# 掩码按脚底矩形外扩（半宽 10 / 半高 8）：某格被判定为「在门内」，
		# 是「以该格为脚底中心时脚底矩形与门盒相交」，不是中心点落在门盒里。
		var x0 := maxi(0, int(rect.position.x) - 10)
		var y0 := maxi(0, int(rect.position.y) - 8)
		var x1 := mini(w - 1, int(rect.position.x + rect.size.x) + 10)
		var y1 := mini(int(map_size.y) - 1, int(rect.position.y + rect.size.y) + 8)
		for yy in range(y0, y1 + 1):
			var row := yy * w
			for xx in range(x0, x1 + 1):
				portal_mask[row + xx] = entity.entity_id + 1
	# 起点所在的传送盒允许离开（玩家本来就站在门里，例如从南华住所返回桃源鄉时
	# 出生点整个压在竹屋平台的传送区上），否则 BFS 第一步就被自己的门挡住。
	var start_portal := portal_mask[from.y * w + from.x] - 1
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == to:
			found = true
			break
		for d in [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]:
			var nx: Vector2i = cur + d
			if nx.x < 0 or nx.y < 0 or nx.x >= w or nx.y >= int(map_size.y):
				continue
			if l2_at(nx.x, nx.y) == 0 or prev.has(nx):
				continue
			var owner_id := portal_mask[nx.y * w + nx.x] - 1
			if owner_id >= 0 and owner_id != goal_portal and owner_id != start_portal:
				continue
			prev[nx] = cur
			queue.append(nx)
	if not found:
		return []
	var path: Array = []
	var node := to
	while node != from:
		path.push_front(node)
		node = prev[node]
	return path

func interact_distance(entity) -> int:
	var raw: Array = entity.data.get("raw", [])
	if raw.size() <= 15:
		return 0
	return int(raw[15])

func within_interact_range(entity) -> bool:
	var limit := interact_distance(entity)
	if limit <= 0:
		return true
	var delta: Vector2 = entity.position - player.position
	return absf(delta.x) + absf(delta.y) <= float(limit)

func entity_at(world_pos: Vector2) -> MapEntity:
	var best: MapEntity = null
	var best_y := -INF
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if not entity.visible:
			continue
		if entity.sprite == null and entity.entity_type != 110:
			continue
		if entity.get_click_rect().has_point(world_pos):
			if entity.position.y > best_y:
				best = entity
				best_y = entity.position.y
	return best

func debug_interact(entity_id: int) -> void:
	var entity = entities.get(entity_id)
	print("[debug] interact entity ", entity_id, " found=", entity != null)
	if entity != null:
		_interact_with(entity)

func _interact_with(entity: MapEntity) -> void:
	if entity.entity_type == 110:
		await _pickup_entity(entity)
		return
	var define_id := interaction_define_for(entity.entity_id)
	print("[interact] entity=", entity.entity_id, " define=", define_id, " stage=", _current_stage(entity.entity_id, 0))
	if define_id > 0:
		_start_script(define_id, entity.entity_id)
	elif entity.entity_type == 200:
		if dialogue != null:
			lock_input(self)
			dialogue.show_line(GameData.speaker_name(entity.entity_id), "……")
			await dialogue.advanced
			unlock_input(self)

func _pickup_entity(entity: MapEntity) -> void:
	if entity.pickup_taken:
		return
	var raw: Array = entity.data.get("raw", [])
	var gained: Array = []
	var total_qty := 0
	for group in 3:
		var base := 53 + group * 4
		if raw.size() <= base + 3:
			continue
		var item_min := int(raw[base])
		var item_max := int(raw[base + 1])
		var qty_min := int(raw[base + 2])
		var qty_max := int(raw[base + 3])
		if item_min <= 0:
			continue
		var item_id := item_min
		if item_max > item_min:
			item_id = randi_range(item_min, item_max)
		var qty := qty_min
		if qty_max > qty_min:
			qty = randi_range(qty_min, qty_max)
		if qty <= 0:
			continue
		if OS.get_environment("SANGUO_MAP_DEBUG") == "1":
			print("[pickup] entity=", entity.entity_id, " item=", item_id, " qty=", qty)
		GameState.add_item(item_id, qty)
		gained.append([item_id, qty])
		total_qty += qty
	if total_qty > 0:
		var define_id := interaction_define_for(entity.entity_id)
		if define_id > 0:
			_start_script(define_id, entity.entity_id)
		else:
			GameState.add_counter(GameState.COUNTER_SPECIAL, total_qty)
	var mode := int(raw[52]) if raw.size() > 52 else 1
	entity.pickup_taken = true
	entity.mark_pickup_taken()
	GameState.set_entity_state(entity.entity_id, "taken", true)
	GameState.set_entity_state(entity.entity_id, "visible", false)
	if mode != 2:
		GameState.set_entity_state(entity.entity_id, "enabled", false)
	if gained.is_empty():
		return
	_show_pickup_toast(gained)
	lock_input(self)
	await get_tree().create_timer(0.9).timeout
	unlock_input(self)

func _show_pickup_toast(gained: Array) -> void:
	if toast_layer == null:
		toast_layer = CanvasLayer.new()
		toast_layer.name = "Toasts"
		toast_layer.layer = 8
		add_child(toast_layer)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	font.allow_system_fallback = true
	var offset := 0.0
	for entry in gained:
		var item_id := int(entry[0])
		var qty := int(entry[1])
		var label := Label.new()
		label.text = "得到 %s ×%d" % [GameData.item_name(item_id), qty]
		label.add_theme_font_override("font", font)
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", Color(0.62, 1.0, 0.62))
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		label.add_theme_constant_override("outline_size", 4)
		label.position = Vector2(220, 214 + offset)
		label.modulate.a = 0.0
		toast_layer.add_child(label)
		var tween := create_tween()
		tween.tween_property(label, "modulate:a", 1.0, 0.16)
		tween.tween_interval(1.1)
		tween.tween_property(label, "modulate:a", 0.0, 0.4)
		tween.tween_callback(label.queue_free)
		offset += 22.0


func interaction_define_for(entity_id: int) -> int:
	for chain in [1, 0, 2]:
		if GameData.entity_max_stage(entity_id, chain) <= 0:
			continue
		var define_id := _current_define_for_chain(entity_id, chain)
		if define_id > 0:
			return define_id
	return -1

func _current_stage(entity_id: int, chain: int) -> int:
	var fallback := GameData.entity_raw_value(entity_id, 33 + chain)
	return GameState.get_entity_stage(entity_id, chain, fallback)

func _current_define_for_chain(entity_id: int, chain: int) -> int:
	var stage := _current_stage(entity_id, chain)
	if stage <= 0:
		return -1
	return GameData.entity_stage_define(entity_id, chain, stage)

## 原版 sub_409618：每 tick 遍历场景实体，flags bit0（enable）置位且 cur_A>0 时
## 调用 sub_40EBD4 执行 A 链脚本。cur_A>0 是唯一的“自动执行”条件（见 0x4097B1
## 处 `mov ecx,[edx+0x84]; test ecx,ecx; je 跳过`），与实体类型无关。
func _run_auto_scripts(delta: float) -> void:
	script_timer += delta
	if script_timer < 0.35:
		return
	script_timer = 0.0
	if input_locked or _ui_modal_open():
		return
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.entity_type == 0 or not entity.enabled_state:
			continue
		if vm_scripts.has(entity.entity_id):
			continue
		var define_id := _current_define_for_chain(entity.entity_id, 0)
		if OS.get_environment("SANGUO_WALK_DEBUG") == "1":
			print("[auto] check entity=", entity.entity_id, " type=", entity.entity_type,
				" enabled=", entity.enabled_state, " curA=", _current_stage(entity.entity_id, 0),
				" define=", define_id,
				" done=", completed_auto.has("%d:%d" % [entity.entity_id, define_id]))
		if define_id <= 0 or completed_auto.has("%d:%d" % [entity.entity_id, define_id]):
			continue
		_start_script(define_id, entity.entity_id)

func _start_script(define_id: int, entity_id: int) -> void:
	var vm: Node = ScriptVMScript.new()
	vm.name = "Script%d" % entity_id
	add_child(vm)
	vm.setup(self, dialogue, fader, shop_ui, battle_ui, minigame_ui, ending_ui)
	vm_scripts[entity_id] = vm
	vm.finished.connect(_on_script_finished.bind(entity_id))
	vm.run(define_id, entity_id)

func _on_script_finished(mode: int, entity_id: int) -> void:
	var vm = vm_scripts.get(entity_id)
	vm_scripts.erase(entity_id)
	if is_instance_valid(vm):
		vm.queue_free()
	var entity = entities.get(entity_id)
	if entity != null and entity.entity_type != 5:
		var played := _current_define_for_chain(entity_id, 0)
		if played > 0:
			completed_auto["%d:%d" % [entity_id, played]] = true
	_advance_script_stage(entity, entity_id, mode)
	if pending_portals.erase(entity_id) and entity != null:
		_request_portal_change(entity)
	if player != null:
		input_locked = not input_locks.is_empty()
	if vm_scripts.is_empty() and not pending_scene_change.is_empty():
		_emit_scene_change()

func _advance_script_stage(entity, entity_id: int, mode: int) -> void:
	var chain := -1
	var clear := false
	match mode:
		1, 2, 3:
			chain = mode - 1
		4, 5, 6:
			chain = mode - 4
			clear = true
		-1:
			# 原版 End(-1)：恢复 saved PC（此处等价于保持当前阶段并标记已完成）
			if entity != null and entity.entity_type == 5:
				completed_type5[entity_id] = true
			return
		-4:
			# 原版 End(-4)：递增 C 链并清零（数据里仅 1 处）
			chain = 2
			clear = true
	if chain < 0:
		if mode < 0 and entity != null and entity.entity_type == 5:
			completed_type5[entity_id] = true
		return
	if clear:
		GameState.set_entity_stage(entity_id, chain, 0)
		if entity != null and entity.entity_type == 5:
			completed_type5[entity_id] = true
		return
	var max_stage := GameData.entity_max_stage(entity_id, chain)
	var base_stage := GameData.entity_raw_value(entity_id, 33 + chain)
	var current := GameState.advance_entity_stage(entity_id, chain, max_stage, base_stage)
	if entity != null and entity.entity_type == 5 and (mode != 1 or current == 0):
		completed_type5[entity_id] = true

func _update_triggers() -> void:
	if player == null or input_locked or _ui_modal_open():
		return
	var foot := _player_foot_rect()
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.entity_type != 10 and entity.entity_type != 15 and entity.entity_type != 16:
			continue
		if not entity.enabled_state:
			continue
		if entity.entity_type == 10 and entity.blocked:
			continue
		var inside := _trigger_rect(entity).intersects(foot)
		if OS.get_environment("SANGUO_WALK_DEBUG") == "1" and entity.entity_type == 10:
			print("[trig] id=", entity.entity_id, " inside=", inside,
				" armed=", trigger_armed.get(entity.entity_id, false),
				" cond_ok=", _portal_condition_ok(entity),
				" depth=", _player_priority(), " dir=", player.direction,
				" pos=", player.position, " box=", _trigger_rect(entity))
		if not inside:
			trigger_armed[entity.entity_id] = true
			continue
		if entity.entity_type == 16:
			continue
		if entity.entity_type == 10:
			# 传送点：槽位初始为「已消费」。这样从别的场景传送落在门盒正中心时
			# （场景 3 → 场景 2 的落点 (504,155) 就是门盒中心）不会立刻被弹回去，
			# 玩家走出门盒后再进来（或原地转身让朝向满足）才生效。
			if not bool(trigger_armed.get(entity.entity_id, false)):
				if OS.get_environment("SANGUO_WALK_DEBUG") == "1" and entity.entity_id == 9:
					print("[portal] id=9 inside but NOT armed")
				continue
			if not _portal_condition_ok(entity):
				continue
			trigger_armed[entity.entity_id] = false
			_trigger_portal(entity)
			return
		# 事件区（type=15）：进区触发一次，离开后重新布防。
		if not bool(trigger_armed.get(entity.entity_id, true)):
			continue
		trigger_armed[entity.entity_id] = false
		_trigger_event_zone(entity)
		return

func _trigger_portal(entity) -> void:
	if OS.get_environment("SANGUO_WALK_DEBUG") == "1":
		var raw_dbg: Array = entity.data.get("raw", [])
		print("[portal] TRIGGER id=", entity.entity_id, " cond=", raw_dbg[50] if raw_dbg.size() > 50 else -1,
			" dirmask=", raw_dbg[51] if raw_dbg.size() > 51 else -1,
			" -> scene ", raw_dbg[52] if raw_dbg.size() > 52 else -1,
			" player=", player.position if player != null else Vector2.ZERO,
			" dir=", player.direction if player != null else -1)
	var define_id := _current_define_for_chain(entity.entity_id, 1)
	if define_id > 0 and not GameData.define_body(define_id).contains("ChangeScene"):
		pending_portals[entity.entity_id] = true
		_start_script(define_id, entity.entity_id)
		return
	_request_portal_change(entity)

## 原版 sub_4081F8：d50>0 时必须等于玩家实时 d22（sub_406E50 从 L2 求的深度），
## d51 是方向掩码，只认玩家当前朝向对应的那一位。
func _portal_condition_ok(entity) -> bool:
	var raw: Array = entity.data.get("raw", [])
	if raw.size() <= 51:
		return true
	var cond := int(raw[50])
	if cond > 0 and cond != _player_priority():
		return false
	var dir_mask := int(raw[51])
	if dir_mask != 0 and player != null:
		var d := player.direction
		if d < 1 or d > 8:
			return false
		if (dir_mask & (1 << (d - 1))) == 0:
			return false
	return true

## 玩家实时 d22（sub_406E50）：脚下 L2 网格里 >1 的最小值。无值时为 1。
func _player_priority() -> int:
	if player == null:
		return 1
	return compute_entity_depth(player)

func _request_portal_change(entity) -> void:
	var target_scene := int(entity.data.get("raw", [])[52]) if entity.data.get("raw", []).size() > 56 else -1
	var target_x := int(entity.data.get("raw", [])[53]) if entity.data.get("raw", []).size() > 56 else -1
	var target_y := int(entity.data.get("raw", [])[54]) if entity.data.get("raw", []).size() > 56 else -1
	var target_dir := int(entity.data.get("raw", [])[56]) if entity.data.get("raw", []).size() > 56 else 0
	if target_scene < 0 or target_x < 0 or target_y < 0:
		return
	request_scene_change(target_scene, target_x, target_y, target_dir)

func _trigger_event_zone(entity) -> void:
	var define_id := _current_define_for_chain(entity.entity_id, 1)
	if define_id > 0:
		_start_script(define_id, entity.entity_id)

func _update_encounters(delta: float) -> void:
	if battle_requested or battle_ui == null or player == null:
		return
	if input_locked or not player_act or _ui_modal_open() or not vm_scripts.is_empty():
		return
	var evasion := _encounter_evasion_flags()
	if evasion & 4:
		return
	var roll_range := 100
	var cooldown_scale := 1.0
	if evasion & 2:
		roll_range = 200
		cooldown_scale = 2.0
	elif evasion & 1:
		roll_range = 140
		cooldown_scale = 1.5
	var foot := _player_foot_rect()
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.entity_type != 16 or not entity.enabled_state:
			continue
		var raw: Array = entity.data.get("raw", [])
		if raw.size() < 63:
			continue
		var remaining := float(encounter_cooldowns.get(entity.entity_id, 0.0))
		remaining = maxf(0.0, remaining - delta)
		encounter_cooldowns[entity.entity_id] = remaining
		if remaining > 0.0:
			continue
		if not _trigger_rect(entity).intersects(foot):
			continue
		var cond := int(raw[50])
		if cond > 0 and cond != _player_priority():
			continue
		var dir_mask := int(raw[51])
		if dir_mask != 0 and (dir_mask & (1 << (player.direction - 1))) == 0:
			continue
		var chosen := 0
		for group in 3:
			var battle_id := int(raw[52 + group * 2])
			var threshold := int(raw[53 + group * 2])
			if battle_id <= 0 or threshold <= 0:
				continue
			if randi_range(0, roll_range - 1) < threshold:
				chosen = battle_id
				break
		var cooldown_frames := maxi(1, int(raw[60]))
		encounter_cooldowns[entity.entity_id] = float(cooldown_frames) * cooldown_scale / 60.0
		if chosen > 0:
			_start_encounter(chosen)
			return

func debug_encounter(entity_id: int) -> void:
	var entity = entities.get(entity_id)
	if entity == null or entity.entity_type != 16:
		print("[debug] encounter entity ", entity_id, " invalid")
		return
	var raw: Array = entity.data.get("raw", [])
	for group in 3:
		var battle_id := int(raw[52 + group * 2])
		if battle_id > 0:
			print("[debug] encounter zone ", entity_id, " battle=", battle_id, " terrain=", int(raw[62]))
			_start_encounter(battle_id)
			return
	print("[debug] encounter zone ", entity_id, " has no battle")

func _encounter_evasion_flags() -> int:
	var flags := 0
	for character_id in GameState.party:
		var character := GameState.character(int(character_id))
		for item_id in character.get("equipment", []):
			if int(item_id) <= 0:
				continue
			flags |= int(GameData.item(int(item_id)).get("extra_flags", 0))
	return flags

func _start_encounter(battle_id: int) -> void:
	if battle_ui == null or not battle_ui.has_method("open"):
		return
	battle_requested = true
	lock_input(self)
	cancel_all_walks()
	var result: int = await battle_ui.open(battle_id)
	unlock_input(self)
	battle_requested = false
	if result < 0:
		request_game_over()

func _trigger_rect(entity) -> Rect2:
	var raw: Array = entity.data.get("raw", [])
	if raw.size() > 21:
		var x := int(raw[18])
		var y := int(raw[19])
		var w := int(raw[20])
		var h := int(raw[21])
		if w > 0 and h > 0:
			return Rect2(x, y, w, h)
	return Rect2(entity.position - Vector2(20, 16), Vector2(40, 32))

func _player_foot_rect() -> Rect2:
	return Rect2(player.position - Vector2(10, 8), Vector2(20, 16))

func _apply_entity_override(entity) -> void:
	var override: Dictionary = GameState.entity_overrides.get(entity.entity_id, {})
	if override.is_empty():
		return
	if override.has("enabled"):
		entity.enabled_state = bool(override.enabled)
	if override.has("visible"):
		entity.set_entity_visible(bool(override.visible))
	if override.has("x") and override.has("y"):
		entity.position = Vector2(float(override.x), float(override.y))
	if override.has("dir"):
		entity.set_direction_value(int(override.dir))
	if override.has("block"):
		entity.blocked = bool(override.block)
	if override.has("taken") and entity.entity_type == 110:
		entity.pickup_taken = true
		entity.mark_pickup_taken()
	entity.depth_dirty = true

func _handle_skip(_delta: float) -> void:
	if Input.is_action_just_pressed("skip_cutscene") and not vm_scripts.is_empty():
		var running: Array = vm_scripts.values()
		for vm in running:
			if is_instance_valid(vm) and vm.has_method("abort"):
				vm.abort()
		if fader != null and fader.has_method("clear"):
			fader.clear()

func lock_input(source: Object) -> void:
	input_locks[source] = true
	input_locked = true

func unlock_input(source: Object) -> void:
	input_locks.erase(source)
	input_locked = not input_locks.is_empty()

func enable_entity(id: int) -> void:
	GameState.set_entity_state(id, "enabled", true)
	GameState.set_entity_state(id, "visible", true)
	var entity = entities.get(id)
	if entity != null:
		entity.set_entity_enabled(true)
		entity.set_entity_visible(true)

func disable_entity(id: int) -> void:
	GameState.set_entity_state(id, "enabled", false)
	GameState.set_entity_state(id, "visible", false)
	var entity = entities.get(id)
	if entity != null:
		entity.set_entity_enabled(false)
		entity.set_entity_visible(false)

func restore_entity_at_origin(id: int) -> void:
	var record := GameData.entity(id)
	if record.is_empty():
		return
	var x := float(record.get("x", 0))
	var y := float(record.get("y", 0))
	var dir := int(record.get("dir", 1))
	GameState.set_entity_state(id, "enabled", true)
	GameState.set_entity_state(id, "visible", true)
	GameState.set_entity_state(id, "x", x)
	GameState.set_entity_state(id, "y", y)
	GameState.set_entity_state(id, "dir", dir)
	var entity = entities.get(id)
	if entity != null:
		entity.set_entity_enabled(true)
		entity.set_entity_visible(true)
		entity.set_pos(x, y, dir)

func set_entity_enabled_state(id: int, on: bool) -> void:
	GameState.set_entity_state(id, "enabled", on)
	var entity = entities.get(id)
	if entity != null:
		entity.set_entity_enabled(on)

func set_entity_visible_state(id: int, on: bool) -> void:
	GameState.set_entity_state(id, "visible", on)
	var entity = entities.get(id)
	if entity != null:
		entity.set_entity_visible(on)

func set_entity_position(id: int, x: float, y: float, direction: int) -> void:
	var entity = entities.get(id)
	if entity != null:
		entity.set_pos(x, y, direction)
		GameState.set_entity_state(id, "x", x)
		GameState.set_entity_state(id, "y", y)
		if direction >= 1 and direction <= 8:
			GameState.set_entity_state(id, "dir", direction)

func cancel_all_walks() -> void:
	for entity in entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.moving:
			entity.stop_walk()
			entity.walk_finished.emit()

func get_l1_texture() -> Texture2D:
	return l1_texture

func l2_at(x: int, y: int) -> int:
	if l2_bytes.is_empty() or x < 0 or y < 0 or x >= l2_width or y >= l2_height:
		return 1
	return l2_bytes[y * l2_width + x]

func can_walk(pos: Vector2, exclude: MapEntity) -> bool:
	if l2_bytes.is_empty():
		return true
	# 原版只按 L2 地形网格判定（sub_410B74），网格边缘本身就是 0。
	# 不能用固定边距卡住：脚本 ChangeScene(0,1692,2995) 的出生点距地图底边仅 5px，
	# 旧实现用 map_size-6 判定，导致开局后任何一步都不可走（单击主角不移动的根因）。
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= map_size.x or pos.y >= map_size.y:
		if OS.get_environment("SANGUO_WALK_DEBUG") == "1":
			print("[can_walk] OUT OF BOUNDS pos=", pos, " map=", map_size)
		return false
	# 只按脚底所在的那一格判定，与原版 sub_410B74 读单个 L2 格子的行为一致。
	# 不能用 ±8/±6 的九宫格探针：角色贴着墙时探针会同时伸出墙外，整条贴边的
	# 路都被封死（实测南华住所内主角贴南墙走到 (415,496) 后，向下/向左全卡住，
	# 而同一位置的脚底格子是可走的）。
	var v := l2_at(int(pos.x), int(pos.y))
	if v == 0:
		if OS.get_environment("SANGUO_WALK_DEBUG") == "1":
			print("[can_walk] BLOCKED pos=", pos, " cell=(", int(pos.x), ",", int(pos.y), ")")
		return false
	# NPC 不阻挡玩家：原版判定只看地形网格。
	return true

func compute_entity_depth(entity: MapEntity) -> int:
	if l2_bytes.is_empty():
		return 1
	var size: Vector2 = entity.get_box_size()
	var half := size * 0.5
	var left := int(entity.position.x - half.x)
	var top := int(entity.position.y - half.y)
	var right := int(entity.position.x + half.x)
	var bottom := int(entity.position.y + half.y)
	var minimum := 1000
	var step := 3
	var y := top
	while y <= bottom:
		var x := left
		while x <= right:
			var value := l2_at(x, y)
			if value > 1 and value < minimum:
				minimum = value
			x += step
		y += step
	var center_value := l2_at(int(entity.position.x), int(entity.position.y))
	if center_value > 1 and center_value < minimum:
		minimum = center_value
	if minimum == 1000:
		return 1
	return minimum

func request_scene_change(target_scene: int, x: int, y: int, direction: int) -> void:
	pending_scene_change = {
		"scene": target_scene,
		"x": x,
		"y": y,
		"dir": direction,
	}
	if vm_scripts.is_empty():
		_emit_scene_change()

func request_game_over() -> void:
	game_over_requested.emit()

func _emit_scene_change() -> void:
	if pending_scene_change.is_empty():
		return
	var change := pending_scene_change.duplicate()
	pending_scene_change.clear()
	scene_change_requested.emit(int(change.scene), int(change.x), int(change.y), int(change.dir))