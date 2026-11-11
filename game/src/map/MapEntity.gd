extends Node2D
class_name MapEntity

signal walk_finished

const OCCLUSION_SHADER := preload("res://src/map/Occlusion.gdshader")
const SUBTRACT_SHADER := preload("res://src/map/SubtractBlend.gdshader")
## 原版 sub_412BE8 剧情地图主循环节流 0x3C=60ms；实体 tick（d4）以该帧为单位。
const TICK_SECONDS := 0.06

var map
var data: Dictionary
var entity_id: int = -1
var entity_type: int = 0
var cha_block: int = -1
var ani_block: int = -1
var dir_mode: int = 0
var direction: int = 1
var shadow_id: int = 0
var flags_value: int = 0

var frames: Array = []
var frame_index: int = -1
var frame_texture: Texture2D

var sprite: Sprite2D
var shadow: Sprite2D
var occlusion_material: ShaderMaterial
## d24 混合材质（加法/减法/翻转）；遮挡关闭时必须还原它而不是置空。
var base_material: Material

var enabled_state := false
var visible_state := false
var blocked := false
var moving := false
var manual_moving := false
var move_target := Vector2.ZERO
var speed := 95.0
var depth_dirty := true
var entity_depth := 1.0
var skip_occlusion := false

var anim_timer := 0.0
var ani_start := 0
var ani_end := 0
var ani_local := 0
## 原版 sub_405CBC:146-158：type 200 的 d70==1 走 Ani.JVG 动画，d70==0 才用 Cha.JVG 方向帧。
var moving_mode := 0
var use_ani := false
var tick_frames := 1
## type=200 站立帧：raw[14] 是 Cha.JVG 全局帧号，这里存换算后的块内下标。
var cha_base_frame := 0
## 原版 d24 混合模式 / d25 参数（sub_406864:39-69）。
var blend_mode := 0
var blend_param := 0
var cycle_wait := 0
var hold_last := false
var ani_wait_seconds := 0.0

var pickup_taken := false
var glint: Sprite2D
var glint_phase := 0.0
var priority_value := 0

var sprite_world := Vector2.ZERO
var sprite_size := Vector2.ONE
var hint_value := 0
var hint_enabled := false
var walk_mode := 0
## 原版 d8（偏移 32）= cursor_id：鼠标移上去时 sub_412390 交给 sub_411BA4 的
## Cur.JVG 块号。实测 2477 条 TKMat：type 110（可拾取物）恒为 4（张手抓取），
## type 10（出入口）多为 3（门），NPC 为 2（对话气泡），0 = 沿用默认箭头。
var cursor_id := 0

func setup(record: Dictionary, owner_map: Node) -> void:
	map = owner_map
	data = record
	entity_id = int(record.get("index", -1))
	entity_type = int(record.get("type", 0))
	position = Vector2(float(record.get("x", 0)), float(record.get("y", 0)))
	flags_value = int(record.get("flags", 0))
	enabled_state = (flags_value & 0x1) != 0
	visible_state = (flags_value & 0x2) != 0
	pickup_taken = (flags_value & 0x100) != 0

	var raw: Array = record.get("raw", [])
	cha_block = int(raw[51]) if raw.size() > 51 else -1
	ani_block = int(raw[64]) if raw.size() > 64 else -1
	dir_mode = int(raw[53]) if raw.size() > 53 else 0
	direction = int(raw[13]) if raw.size() > 13 else 1
	priority_value = int(raw[22]) if raw.size() > 22 else 0
	blend_mode = int(raw[24]) if raw.size() > 24 else 0
	blend_param = int(raw[25]) if raw.size() > 25 else 0
	if direction < 1 or direction > 8:
		direction = 1
	shadow_id = int(raw[55]) if raw.size() > 55 else 0
	# 原版 d8（偏移 32）= cursor_id：Cur.JVG 块号，由 sub_412390 悬停时取用。
	cursor_id = int(raw[8]) if raw.size() > 8 else 0
	skip_occlusion = (flags_value & 0x4000) != 0
	moving_mode = int(raw[70]) if raw.size() > 70 else 0
	tick_frames = maxi(1, int(raw[4])) if raw.size() > 4 else 1
	cycle_wait = int(raw[66]) if raw.size() > 66 else 0
	hold_last = raw.size() > 69 and int(raw[69]) != 0

	if entity_type == 200:
		# 原版 sub_405CBC:146-158：d70==1 的角色用 Ani.JVG 循环动画，d70==0 用 Cha.JVG 方向帧。
		use_ani = moving_mode == 1 and ani_block > 0
		if use_ani:
			frames = GameData.ani_frames(ani_block)
		else:
			frames = GameData.cha_frames(cha_block)
			# d14 是 Cha.JVG 全局帧号，必须换算成块内下标，否则 973 个角色全部越界。
			cha_base_frame = GameData.cha_local_frame(cha_block, int(raw[14]) if raw.size() > 14 else 0)
		if use_ani:
			ani_start = int(raw[67]) if raw.size() > 67 else 0
			ani_end = int(raw[68]) if raw.size() > 68 else 0
			ani_start = clampi(ani_start, 0, maxi(0, frames.size() - 1))
			ani_end = clampi(ani_end, ani_start, maxi(0, frames.size() - 1))
		speed = 105.0
	elif entity_type == 20:
		use_ani = true
		frames = GameData.ani_frames(ani_block)
		ani_start = int(raw[67]) if raw.size() > 67 else 0
		ani_end = int(raw[68]) if raw.size() > 68 else 0
		ani_start = clampi(ani_start, 0, maxi(0, frames.size() - 1))
		ani_end = clampi(ani_end, ani_start, maxi(0, frames.size() - 1))
		speed = 80.0
	# 原版排序键 (sub_405CBC / sub_406444)：(d29 图层, 背景/前景标志, pos_y)。
	# Godot 里用 z_index 表达前两键、world 的 y_sort 表达 pos_y：
	#   背景层 flags&0x1000 → z=-1（永远最底）
	#   前景层 flags&0x2000 → z=+1（永远最顶）
	#   普通实体          → z=0，交给 y_sort 按脚下 Y 排
	# d29 在原版数据中恒为 0（实测 2477/2477），故不参与，仅保留注释备查。
	if (flags_value & 0x1000) != 0:
		z_index = -1
	elif (flags_value & 0x2000) != 0:
		z_index = 1
	else:
		z_index = 0

	_build_visuals()
	_update_frame(true)
	depth_dirty = true

func _build_visuals() -> void:
	if entity_type == 200:
		shadow = Sprite2D.new()
		shadow.centered = false
		shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		shadow.modulate = Color(0.0, 0.0, 0.0, 0.45)
		# 绝对层级：阴影永远贴在实体自身层级之下，不受父节点 z_index 叠加影响。
		shadow.z_as_relative = false
		shadow.z_index = z_index - 1
		add_child(shadow)
		_update_shadow()

	if entity_type == 110:
		_build_glint()
		visible = visible_state and not pickup_taken
		return

	if frames.is_empty():
		visible = false
		return

	sprite = Sprite2D.new()
	sprite.centered = false
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_apply_blend_mode()
	add_child(sprite)

	if not skip_occlusion and map != null and map.has_method("get_l1_texture"):
		var l1: Texture2D = map.get_l1_texture()
		if l1 != null:
			occlusion_material = ShaderMaterial.new()
			occlusion_material.shader = OCCLUSION_SHADER
			occlusion_material.set_shader_parameter("l1_tex", l1)
			occlusion_material.set_shader_parameter("map_size", map.map_size)
			sprite.material = occlusion_material

	visible = visible_state
	if shadow != null:
		shadow.visible = visible_state

## 原版 sub_406864:39-69 主精灵混合模式（d24 / d25）。
## 地图场景里 129 个实体用模式 2（加法饱和）、91 个用 3（减法压暗）、19 个用 4（亮度 alpha）。
## 其中全屏光效/乌云（Ani 块 1/2/4/5/6/7/8/9/20/28/29）都是模式 2：
## 若按普通贴图绘制，2% 不透明的暗色像素会变成实心黑块糊住画面。
func _apply_blend_mode() -> void:
	if sprite == null:
		return
	match blend_mode:
		2:
			# sub_4559D0 加法饱和：min(dst + src, MAX)。d25 为 1..31 时按比例缩放。
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			base_material = mat
			sprite.material = mat
			if blend_param >= 1 and blend_param <= 31:
				sprite.modulate = Color(1, 1, 1, float(blend_param) / 32.0)
		3:
			# sub_45871C 减法压暗：max(dst - src, 0)。
			var mat := ShaderMaterial.new()
			mat.shader = SUBTRACT_SHADER
			base_material = mat
			sprite.material = mat
		5:
			# sub_458D08 水平翻转。
			sprite.flip_h = true

func _update_shadow() -> void:
	if shadow == null:
		return
	var shadow_frames := GameData.cha_frames(0)
	var index := clampi(shadow_id, 0, shadow_frames.size() - 1)
	if shadow_id <= 0 or shadow_frames.is_empty():
		shadow.visible = false
		return
	var frame: Dictionary = shadow_frames[index]
	shadow.texture = Assets.load_texture("jvg/Cha/" + String(frame.png))
	shadow.position = Vector2(float(frame.x_off), float(frame.y_off))
	shadow.visible = visible_state

func _build_glint() -> void:
	if glint != null:
		return
	glint = Sprite2D.new()
	glint.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glint.texture = _sparkle_texture()
	glint.position = Vector2(0, -14)
	glint.z_as_relative = false
	glint.z_index = 40
	add_child(glint)
	glint.visible = visible_state and not pickup_taken

func _sparkle_texture() -> Texture2D:
	var size := 21
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := (size - 1) * 0.5
	for y in size:
		for x in size:
			var dx := absf(float(x) - center) / center
			var dy := absf(float(y) - center) / center
			var star := maxf(0.0, 1.0 - pow(dx * 0.62 + dy * 0.62, 0.75))
			var core := maxf(0.0, 1.0 - sqrt(dx * dx + dy * dy))
			var alpha := clampf(maxf(star, core * 0.85), 0.0, 1.0)
			var tint := Color(1.0, 0.94, 0.62, alpha).lerp(Color(1, 1, 1, alpha), core * 0.7)
			image.set_pixel(x, y, tint)
	return ImageTexture.create_from_image(image)

func _process_glint(delta: float) -> void:
	if glint == null:
		return
	if pickup_taken or not visible_state:
		glint.visible = false
		return
	var player = map.player if map != null else null
	var near: bool = player != null and is_instance_valid(player) and position.distance_to(player.position) < 96.0
	glint.visible = near
	if not near:
		return
	glint_phase += delta
	glint.scale = Vector2.ONE * (0.8 + 0.2 * sin(glint_phase * 3.6))
	glint.rotation = sin(glint_phase * 1.3) * 0.12
	glint.modulate.a = 0.6 + 0.4 * (0.5 + 0.5 * sin(glint_phase * 2.6))

func _process(delta: float) -> void:
	if entity_type == 200:
		# 脚本 SetWalk 驱动的 NPC 走位：原版 sub_409618 每 tick 推进一步并推进行走帧。
		if moving:
			_advance_walk(delta)
		elif manual_moving:
			# 玩家手动/点击行走：换帧由 set_manual_motion 按 tick 推进，
			# 与 MapScene 的位移量化保持同一节拍（见 _handle_player_movement）。
			pass
		elif use_ani:
			# 原版 sub_409618：仅对 flags bit0 置位的实体每帧调 sub_408704 推进 Ani 帧。
			if enabled_state:
				_advance_ani(delta)
		else:
			anim_timer = 0.0
			ani_local = 0
	elif entity_type == 20:
		if enabled_state and not frames.is_empty():
			_advance_ani(delta)
	elif entity_type == 110:
		_process_glint(delta)
	_update_frame()
	_update_occlusion_state()

## 原版 sub_408704:0x408A61-0x408B21 的越界分支（逐条对照反汇编）：
##   flags & 0x10000（循环位）    → 回到 d67，d66>0 时随机停顿 rand(0..d66) tick
##   否则 d66 >= 0               → 停在 d68（末帧）
##   否则 d69 != 0               → 停在末帧
##   否则                        → 回到 d67 循环
## 换装特效（307/1206：d66=0 且无循环位）本应停在末帧，末帧是空帧即「特效消失」；
## 旧实现把 d66<0 当成停帧，正好反了，特效就会无限循环不回收。
func _advance_ani(delta: float) -> void:
	if frames.is_empty():
		return
	if ani_wait_seconds > 0.0:
		ani_wait_seconds -= delta
		return
	anim_timer += delta
	var step := TICK_SECONDS * float(tick_frames)
	if anim_timer < step:
		return
	anim_timer -= step
	var count := ani_end - ani_start + 1
	if count <= 0:
		count = 1
	if ani_local + 1 < count:
		ani_local += 1
		return
	var looping := (flags_value & 0x10000) != 0
	if looping:
		ani_local = 0
		if cycle_wait > 0:
			ani_wait_seconds = float(randi_range(0, cycle_wait)) * TICK_SECONDS
		return
	if cycle_wait >= 0 or hold_last:
		ani_local = count - 1
		return
	ani_local = 0

func _advance_walk(delta: float) -> void:
	var to := move_target - position
	if to.length() <= 1.5:
		position = move_target
		moving = false
		depth_dirty = true
		walk_finished.emit()
		return
	var dir_vec := to.normalized()
	direction = MapEntity.dir_from_vector(dir_vec)
	# 原版一拍 60ms 走一格并换一帧：位移与换帧必须同拍，否则人动腿不动。
	anim_timer += delta
	if anim_timer >= TICK_SECONDS:
		var ticks := int(anim_timer / TICK_SECONDS)
		anim_timer -= TICK_SECONDS * float(ticks)
		var step := dir_vec * speed * TICK_SECONDS * float(ticks)
		if step.length() > to.length():
			step = to
		position += step
		ani_local += ticks
	depth_dirty = true

func _update_frame(force: bool = false) -> void:
	if sprite == null or frames.is_empty():
		return
	var index := _resolve_frame_index()
	if index != frame_index or force:
		frame_index = index
		var frame: Dictionary = frames[clampi(index, 0, frames.size() - 1)]
		frame_texture = Assets.load_texture(_frame_path(frame))
		sprite.texture = frame_texture
		sprite.position = Vector2(float(frame.x_off), float(frame.y_off))
		if frame_texture != null:
			sprite_size = Vector2(frame_texture.get_width(), frame_texture.get_height())

func _frame_path(frame: Dictionary) -> String:
	if entity_type == 200 and not use_ani:
		return "jvg/Cha/" + String(frame.png)
	return "jvg/Ani/" + String(frame.png)

func _resolve_frame_index() -> int:
	if frames.is_empty():
		return 0
	if entity_type == 20 or use_ani:
		var count := ani_end - ani_start + 1
		if count <= 0:
			count = 1
		return clampi(ani_start + (ani_local % count), 0, frames.size() - 1)

	var groups := 1
	if dir_mode == 8:
		groups = 8
	elif dir_mode == 4:
		groups = 4
	var per_dir := int(frames.size() / groups)
	if per_dir <= 0:
		return 0
	if groups == 1:
		# d53=0 静态实体：d14 就是唯一帧。
		return clampi(cha_base_frame, 0, frames.size() - 1)
	var group := 0
	if groups == 8:
		group = clampi(direction - 1, 0, 7)
	elif groups == 4:
		group = clampi((direction - 1) >> 1, 0, 3)
	# 原版 sub_4077E4：frame = block_base + per_dir*(dir_group)，即每个方向组的**首帧**。
	# 数据里 d14 与「读档时的方向组首帧」一致（如主角 3384 = 147 块基址 + 9*7），
	# 因此换方向后不能沿用 d14 在组内的偏移，否则会停在组中间的行走姿势。
	var local := 0
	if moving or manual_moving:
		local = posmod(ani_local, per_dir)
	return clampi(group * per_dir + local, 0, frames.size() - 1)

func _update_occlusion_state() -> void:
	if sprite == null:
		return
	if occlusion_material == null:
		return
	if depth_dirty:
		entity_depth = float(map.compute_entity_depth(self))
		depth_dirty = false
	if entity_depth <= 1.0:
		# 关掉遮挡时必须还原 d24 混合材质；置 null 会把加法/减法混合丢成普通贴图，
		# 全屏乌云（Ani 5/6/7/8/9）就会变成实心黑块挡住三仙。
		sprite.material = base_material
		return
	sprite.material = occlusion_material
	occlusion_material.set_shader_parameter("entity_depth", entity_depth)
	sprite_world = sprite.global_position
	sprite_size = Vector2(sprite.texture.get_width(), sprite.texture.get_height()) if sprite.texture != null else Vector2.ONE
	occlusion_material.set_shader_parameter("sprite_world", sprite_world)
	occlusion_material.set_shader_parameter("sprite_size", sprite_size)

func walk_to(target_x: float, target_y: float, move_speed: float = -1.0) -> void:
	move_target = Vector2(target_x, target_y)
	if move_speed > 0.0:
		speed = move_speed
	var delta := move_target - position
	if delta.length() <= 1.5:
		moving = false
		ani_local = 0
		walk_finished.emit.call_deferred()
		return
	direction = MapEntity.dir_from_vector(delta)
	moving = true
	manual_moving = false
	anim_timer = 0.0
	ani_local = 0

func stop_walk(dir: int = 0) -> void:
	moving = false
	manual_moving = false
	ani_local = 0
	if dir >= 1 and dir <= 8:
		direction = dir

## 原版每拍（60ms）推进一次行走帧；调用方按 tick 频率传入 ticks，避免
## 「位移按渲染帧连续、换帧按 60ms」造成的滑行+抽搐。
func set_manual_motion(motion: Vector2, ticks: float = -1.0) -> void:
	if motion.length_squared() < 0.0001:
		manual_moving = false
		ani_local = 0
		return
	manual_moving = true
	direction = MapEntity.dir_from_vector(motion)
	if ticks > 0.0:
		# 一拍走一格：位移与换帧在同一拍内一起前进。
		ani_local += 1

func set_pos(x: float, y: float, dir: int = 0) -> void:
	moving = false
	manual_moving = false
	position = Vector2(x, y)
	if dir >= 1 and dir <= 8:
		direction = dir
	depth_dirty = true

func set_direction_value(dir: int) -> void:
	if dir >= 1 and dir <= 8:
		direction = dir

func set_entity_visible(on: bool) -> void:
	visible_state = on
	visible = on
	if shadow != null:
		shadow.visible = on
	if glint != null:
		glint.visible = on and not pickup_taken

func mark_pickup_taken() -> void:
	pickup_taken = true
	visible_state = false
	visible = false
	if shadow != null:
		shadow.visible = false
	if glint != null:
		glint.visible = false

func set_entity_enabled(on: bool) -> void:
	enabled_state = on

## 原版 sub_40C1A4（0x40C249-0x40C381），参数 (entity, pic, start, end, cur, speed, loop)：
##   pic <= 0   → 不切动画块，只改范围字段（0x40C253 `cmp [ebp+0xc],0; jle`）
##   start/end  → 写 d67/d68；cur → 写 d17；speed → 写 d69；loop → 写 flags bit16
## 参数为 -1 的项原版一律跳过（各字段单���比较 <0 后不写）。
## 脚本里 SetAni(20,0,5,9,-1,-1,-1) 的 0 是「沿用当前块」而非 Ani 块 0：
## 若按块 0 取帧，南华老仙会被换成 block0 的阴影椭圆（实机截图里的灰色椭圆）。
func set_ani(block: int, start: int, end: int, current: int, anim_speed: int = -1, loop: int = -1) -> void:
	if block > 0 and block != ani_block:
		ani_block = block
		use_ani = true
		frames = GameData.ani_frames(ani_block)
		frame_index = -1
		ani_start = 0
		ani_end = maxi(0, frames.size() - 1)
		ani_local = 0
	if frames.is_empty():
		return
	if start >= 0:
		ani_start = clampi(start, 0, frames.size() - 1)
	if end >= 0:
		ani_end = clampi(end, ani_start, maxi(0, frames.size() - 1))
	if current >= 0:
		# d17 是块内绝对帧号，ani_local 存相对 ani_start 的偏移。
		ani_local = clampi(current - ani_start, 0, maxi(0, ani_end - ani_start))
	if anim_speed >= 0:
		# 原版 d69（+0x114）：非 0 时动画到末帧停住，0 时按 d66 规则循环。
		hold_last = anim_speed != 0
	if loop >= 0:
		if loop != 0:
			flags_value |= 0x10000
		else:
			flags_value &= ~0x10000
	anim_timer = 0.0
	_update_frame(true)

func set_tick(value: int) -> void:
	tick_frames = maxi(1, value)

func set_shadow(value: int) -> void:
	shadow_id = value
	_update_shadow()

## 原版 sub_40B650：设置交互提示并切换 flags bit3。
func set_hint(value: int, enabled: bool) -> void:
	hint_value = value
	hint_enabled = enabled
	if enabled:
		flags_value |= 0x8
	else:
		flags_value &= ~0x8

## 原版 sub_40CB90：mode=1 切 Ani.JVG 行走动画，mode=0 切回 Cha.JVG 方向帧（仅 type=200）。
func set_walk_mode(mode: int) -> void:
	if entity_type != 200:
		return
	walk_mode = mode
	moving_mode = 1 if mode == 1 else 0
	var next_use_ani := moving_mode == 1 and ani_block > 0
	if next_use_ani != use_ani:
		use_ani = next_use_ani
		frames = GameData.ani_frames(ani_block) if use_ani else GameData.cha_frames(cha_block)
		if use_ani:
			var raw: Array = data.get("raw", [])
			ani_start = clampi(int(raw[67]) if raw.size() > 67 else 0, 0, maxi(0, frames.size() - 1))
			ani_end = clampi(int(raw[68]) if raw.size() > 68 else 0, ani_start, maxi(0, frames.size() - 1))
		frame_index = -1
		ani_local = 0
		anim_timer = 0.0
		ani_wait_seconds = 0.0

func set_cha_pic(block: int) -> void:
	if block < 0 or block == cha_block:
		return
	cha_block = block
	if use_ani:
		return
	frames = GameData.cha_frames(cha_block)
	frame_index = -1
	ani_local = 0
	if frames.is_empty():
		if sprite != null:
			sprite.visible = false
		return
	if sprite == null:
		_build_visuals()
	elif visible_state:
		sprite.visible = true
	_update_frame(true)

func get_click_rect() -> Rect2:
	if entity_type == 110:
		return Rect2(position - Vector2(16, 14), Vector2(32, 28))
	if sprite == null or sprite.texture == null:
		return Rect2(position - Vector2(12, 12), Vector2(24, 24))
	return Rect2(sprite.global_position, Vector2(sprite.texture.get_width(), sprite.texture.get_height()))

func get_box_size() -> Vector2:
	var raw: Array = data.get("raw", [])
	var w := 16
	var h := 10
	if raw.size() > 21:
		var bw := int(raw[20])
		var bh := int(raw[21])
		if bw > 0 and bh > 0:
			w = bw
			h = bh
	return Vector2(w, h)

## 原版 sub_4075C0：1=上、2=右上、3=右、4=右下、5=下、6=左下、7=左、8=左上。
## 屏幕坐标 y 向下，故 1..8 从“上”开始顺时针编号。
static func dir_from_vector(v: Vector2) -> int:
	if v.length_squared() < 0.0001:
		return 1
	var deg := rad_to_deg(atan2(v.y, v.x))
	var clockwise := wrapf(deg + 90.0, 0.0, 360.0)
	var steps := int(round(clockwise / 45.0)) % 8
	return steps + 1
