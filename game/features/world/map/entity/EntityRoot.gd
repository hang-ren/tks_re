class_name EntityRoot
extends Node2D
## 地图实体场景的根：**只做编排**，具体能力在子节点组件里。
##
## 场景结构（MapEntity.tscn）：
##   MapEntity (EntityRoot)      ← 本脚本：状态、朝向、深度、对外 API
##     Shadow    (Sprite2D)      ← 原版 d55 阴影帧
##     Sprite    (AnimatedSprite2D) ← EntityAnimator 驱动（帧序列 + 逐帧 offset）
##     Glint     (Sprite2D)      ← 隐藏物品的拾取高光
##     Animator  (EntityAnimator) ← 原版 Cha / Ani 帧语义
##
## 与旧 MapEntity.gd 的区别：不再在这里 new 精灵、不再自己算帧下标、
## 不再把遮挡/混合/阴影/拾取混在一个文件里。节点树即结构，编辑器里可见可调。

const OCCLUSION_SHADER := preload("res://features/world/map/Occlusion.gdshader")
const SUBTRACT_SHADER := preload("res://features/world/map/SubtractBlend.gdshader")
## 原版 sub_412BE8 剧情地图主循环节流 0x3C=60ms；实体 tick（d4）以该帧为单位。
const TICK_SECONDS := 0.06
## 隐藏物品高光的呼吸节拍：与主循环同一拍（409618 的 60ms），不是渲染帧。
const GLINT_TICK_SECONDS := 0.06

signal walk_finished

## 原版 d24 混合模式常量。
const BLEND_ADD := 2
const BLEND_SUBTRACT := 3
const BLEND_FLIP := 5

var map: MapScene
var record: EntityRecord
var animator: EntityAnimator

var direction := 1
var enabled_state := false
var visible_state := false
var blocked := false
var moving := false
var manual_moving := false
var move_target := Vector2.ZERO
var speed := 95.0
var depth_dirty := true
var entity_depth := 1.0

var pickup_taken := false
var glint_phase := 0.0
var _glint_beat := -1.0
static var _shared_glint_texture: Texture2D
## 原版 d23：鼠标悬停提示 id（0 = 无提示）。由 set_hint 维护。
var hint_id: int = 0

var _base_material: Material
var _occlusion_material: ShaderMaterial

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: AnimatedSprite2D = $Sprite
@onready var glint: Sprite2D = $Glint
@onready var _animator: EntityAnimator = $Animator

func setup(rec: EntityRecord, owner_map: MapScene, sequence: FrameSequence) -> void:
	map = owner_map
	record = rec
	entity_id = rec.index
	entity_type = rec.type
	position = Vector2(rec.x, rec.y)
	entity_depth = rec.terrain_depth
	sprite.position = rec.draw_offset
	# HD 帧是 2x 纹理；0.5 缩放把尺寸还原为 1x 逻辑尺寸。
	sprite.scale = Vector2(0.5, 0.5)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	direction = rec.direction
	enabled_state = rec.enabled
	visible_state = rec.visible
	# The live flag tracks runtime SetBlock state. Static gate blocking is
	# represented by the L2 gate lines and is applied by MapScene.
	blocked = false
	pickup_taken = rec.picked
	if rec.is_character() and rec.busy:
		moving = true
		move_target = Vector2(rec.walk_target)
	speed = _default_speed()
	_apply_layer_z()
	_setup_shadow()
	if _shows_pickup_glint():
		_setup_glint()
		return
	# 原版406864先按d9选择JVG；d9=0的门/脚本/事件/遇敌区没有精灵。
	# 这些类型的d51是方向掩码，绝不能交给Cha块号解释。
	if rec.anim_set == 0:
		animator = null
		sprite.sprite_frames = null
		sprite.hide()
		shadow.hide()
		visible = visible_state
		return
	# 拾取物保持 animator == null；角色动画组件的结构由场景声明。
	animator = _animator
	animator.setup(sprite, sequence, rec)
	var ok: bool = animator.configure_character()
	if not ok:
		visible = false
		return
	sprite.show()
	_apply_blend_mode()
	_apply_occlusion()
	visible = visible_state
	shadow.visible = visible_state

## 兼容旧字段名（MapScene 里大量使用 entity_type / entity_id）。
var entity_id: int = -1
var entity_type: int = 0

## 旧字段名兼容：换装自检与调试打印按 cha_block / ani_block 取造型块。
var cha_block: int:
	get: return record.cha_block if record != null else -1
	set(value): 
		if record != null:
			record.cha_block = value
var ani_block: int:
	get: return record.ani_block if record != null else -1
var dir_mode: int:
	get: return record.dir_mode if record != null else 0
var shadow_id: int:
	get: return record.shadow_id if record != null else 0
var blend_mode: int:
	get: return record.blend_mode if record != null else 0
var cursor_id: int:
	get: return record.cursor_id if record != null else 0
var frame_index: int:
	get: return sprite.frame if sprite != null else -1
var use_ani: bool:
	get: return record.uses_ani() if record != null else false
var frames: Array:
	get:
		if record == null:
			return []
		return sequence_block_frames()

## 旧代码用 entity.frames 的大小判断「有没有帧」，这里给出等价视图。
func sequence_block_frames() -> Array:
	if record == null or animator == null or animator.sequence == null:
		return []
	if record.uses_ani():
		return animator.sequence.block_frames("Ani", record.ani_block)
	return animator.sequence.block_frames("Cha", record.cha_block)

func _default_speed() -> float:
	if record == null:
		return 95.0
	if record.type == 200:
		return 105.0
	if record.type == 20:
		return 80.0
	return 95.0

## 原版排序键 (sub_405CBC / sub_406444)：(d29 图层, 前景/背景标志, pos_y)。
## d29 在原版数据里恒为 0（实测 2477/2477），故只用后两键。
func _apply_layer_z() -> void:
	if record == null:
		z_index = 0
	elif record.background_layer:
		z_index = -1
	elif record.foreground_layer:
		z_index = 1
	else:
		z_index = 0

func _setup_shadow() -> void:
	if record == null or not record.is_character() or record.shadow_id <= 0:
		shadow.visible = false
		return
	var shadow_frames := GameData.cha_frames(0)
	if shadow_frames.is_empty():
		shadow.visible = false
		return
	var frame: Dictionary = shadow_frames[clampi(record.shadow_id, 0, shadow_frames.size() - 1)]
	shadow.texture = Assets.load_texture("jvg/Cha/" + String(frame.png))
	shadow.position = record.draw_offset + Vector2(float(frame.x_off), float(frame.y_off))
	shadow.z_index = z_index - 1

## 原版 sub_406864:39-69 主精灵混合（d24/d25）。
## 地图里 129 个实体用加法、91 个用减法压暗、19 个用翻转：
## 若按普通贴图绘制，2% 不透明的暗色像素会变成实心黑块糊住画面。
func _apply_blend_mode() -> void:
	if sprite == null or record == null:
		return
	_base_material = null
	sprite.material = null
	sprite.modulate = Color.WHITE
	sprite.flip_h = false
	match record.blend_mode:
		BLEND_ADD:
			var mat := CanvasItemMaterial.new()
			mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			_base_material = mat
			sprite.material = mat
			if record.blend_param >= 1 and record.blend_param <= 31:
				sprite.modulate = Color(1, 1, 1, float(record.blend_param) / 32.0)
		BLEND_SUBTRACT:
			var mat := ShaderMaterial.new()
			mat.shader = SUBTRACT_SHADER
			_base_material = mat
			sprite.material = mat
		BLEND_FLIP:
			sprite.flip_h = true

func _apply_occlusion() -> void:
	if record == null or record.skip_occlusion:
		return
	if map == null or not map.has_method("get_l1_texture"):
		return
	var l1: Texture2D = map.get_l1_texture()
	if l1 == null:
		return
	_occlusion_material = ShaderMaterial.new()
	_occlusion_material.shader = OCCLUSION_SHADER
	_occlusion_material.set_shader_parameter("l1_tex", l1)
	_occlusion_material.set_shader_parameter("map_size", map.map_size)
	sprite.material = _occlusion_material
	_update_occlusion()
	# setup之后地图还会应用门线；保留首拍重算，同时让首帧材质已有正确参数。
	depth_dirty = true

## 隐藏物品（type 110）的拾取高光。**原版没有这个高光**，证据：
##   · `sub_408B30`（00408b30.c）只有掉落随机（+0xd4..+0x100）、`flags |= 0x100`、
##     `sub_40CE30`(GetItem) 和 `sub_40B1B4`(提示)，全文没有任何绘制调用；
##   · `sub_406864`（00406864.c:20）取的是 `dword_755AC0[该实体自己的 d9(anim_set)]`，
##     不是玩家 anim_set；而 50 条 type110 的 anim_set 恒为 0，且 00411624.asm:11
##     启动时 `dword_755AC0[0] = 0`，所以 `if (DAT_00754814 != 0)` 直接跳过——
##     原版 type110 既不画精灵也不画高光。
## 因此这里的高光是复刻端为「可发现性」新增的表现，不是原版元素：
## 只要实体可见且未拾取就常闪（不受玩家距离影响），呼吸节拍仍按 60ms 主循环拍。
func _setup_glint() -> void:
	glint.texture = _sparkle_texture()
	glint.visible = enabled_state and visible_state and not pickup_taken
	sprite.visible = false

## 高光覆盖两类「原版什么都不画、但能拿到东西」的实体：
##   · type 110：拾取物（408B30 无绘制调用，d9 恒 0）；
##   · type 5/20 的隐形脚本物品（DEFINE 只走位 + GetItem + Disable），例如
##     左慈住所 #1794（麒麟魂×2）、于吉住處 #1795（金鹏魂×1）。
## 判定由 GameData 按原始数据算好，这里只查表。
func _shows_pickup_glint() -> bool:
	if record == null:
		return false
	return record.is_pickup() or GameData.is_hidden_item_pickup(entity_id)

func _sparkle_texture() -> Texture2D:
	if _shared_glint_texture != null:
		return _shared_glint_texture
	var size: int = 21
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
	_shared_glint_texture = ImageTexture.create_from_image(image)
	return _shared_glint_texture

func _process(delta: float) -> void:
	if record == null:
		return
	if _shows_pickup_glint():
		_process_glint(delta)
		return
	# 正式地图的动画/移动只由实体门控推进，不能再随渲染帧独立计时。
	if map == null and record.uses_ani() and enabled_state and animator != null:
		animator.tick_ani(delta)
	if depth_dirty:
		_update_occlusion()
		depth_dirty = false

func _process_glint(delta: float) -> void:
	if glint == null:
		return
	# enabled 也要参与：脚本物品拿完后由 Disable(-2) 关掉启用位，
	# 只在拾取那一刻清一次高光不够（重挂载/重进图会重新点亮）。
	if pickup_taken or not visible_state or not enabled_state:
		glint.visible = false
		_glint_beat = -1.0
		return
	# 原版 type110 不绘制任何东西，见下面对 406864/408B30 的说明；高光是
	# 复刻端为可读性新增的表现，因此不按玩家距离做门限：只要实体可见且
	# 尚未拾取就常闪，离得远也看得见。
	glint.visible = true
	glint_phase += delta
	# 呼吸/闪烁节拍量化到主循环 60ms 一拍（与 409618 的拍长一致），
	# 避免高帧率下相位连续推进导致「频率随帧率变化」。
	var beat := floorf(glint_phase / GLINT_TICK_SECONDS) * GLINT_TICK_SECONDS
	if is_equal_approx(beat, _glint_beat):
		return
	_glint_beat = beat
	glint.scale = Vector2.ONE * (0.8 + 0.2 * sin(beat * 3.6))
	glint.rotation = sin(beat * 1.3) * 0.12
	glint.modulate.a = 0.6 + 0.4 * (0.5 + 0.5 * sin(beat * 2.6))

func _update_occlusion() -> void:
	if _occlusion_material == null or sprite == null:
		return
	if depth_dirty:
		entity_depth = float(map.compute_entity_depth(self)) if map != null else 1.0
		depth_dirty = false
	if entity_depth <= 1.0:
		# 关掉遮挡时必须还原混合材质；置 null 会把加法/减法混合丢成普通贴图，
		# 全屏乌云（Ani 5/6/7/8/9）就会变成实心黑块挡住三仙。
		sprite.material = _base_material
		sprite.flip_h = record.blend_mode == BLEND_FLIP
		return
	sprite.material = _occlusion_material
	# 406864在深度分支把模式0/1/2/4/5统一交给459EF4，模式5此时不翻转。
	sprite.flip_h = false
	_occlusion_material.set_shader_parameter("entity_depth", entity_depth)
	# VERTEX包含逐帧offset与centered；MODEL_MATRIX包含节点缩放/旋转。
	# 再转回地图局部坐标，避免相机、地图变换及实体绘制偏移改变L1采样位置。
	var inverse := map.global_transform.affine_inverse()
	_occlusion_material.set_shader_parameter("map_inverse_x", inverse.x)
	_occlusion_material.set_shader_parameter("map_inverse_y", inverse.y)
	_occlusion_material.set_shader_parameter("map_inverse_origin", inverse.origin)

## 407AA8：wait/tick门控通过后按d50预算走一拍；不依赖精灵是否存在。
func advance_walk_tick() -> void:
	if not moving or record == null or not record.is_character() or map == null:
		return
	var result := MapClickWalk.step(Vector2i(position), Vector2i(move_target),
		direction, record.walk_step_pixels,
		Rect2i(Vector2i.ZERO, Vector2i(map.map_size)), _script_walk_edges)
	set_map_position(Vector2(result.position))
	if not bool(result.moving):
		if record.raw.size() > 59:
			record.raw[59] = 0
		stop_walk()
	elif animator != null:
		animator.advance_walk(direction)

func _script_walk_edges(point: Vector2i) -> int:
	return map._walk_edge_flags_at(Vector2(point), get_box_size())

## 玩家手动/点击行走：位移由 MapScene 量化到一拍，这里只推进帧。
func set_manual_motion(motion: Vector2, tick_seconds: float = -1.0) -> void:
	if animator == null:
		return
	var moving_now := motion.length_squared() > 0.001
	manual_moving = moving_now
	if tick_seconds < 0.0 and moving_now:
		return
	if moving_now:
		direction = _dir_from_vector_local(motion)
		animator.advance_walk(direction, maxi(1, roundi(tick_seconds / TICK_SECONDS)))
	else:
		animator.rest(direction)

func walk_to(target_x: float, target_y: float, move_speed: float = -1.0) -> void:
	if record == null or not record.is_character():
		return
	var destination := Vector2(Vector2i(int(target_x), int(target_y)))
	# 40701C对当前位置不改busy/目标，已有移动也保持原目标。
	if position == destination:
		return
	move_target = destination
	moving = true
	record.walk_target = Vector2i(destination)
	record.busy = true
	var facing := MapClickWalk._direction_to(Vector2i(position),
		Vector2i(destination), record.dir_mode)
	set_direction_value(facing)
	if move_speed > 0.0:
		speed = move_speed

func stop_walk(dir: int = 0) -> void:
	var was_moving := moving
	moving = false
	manual_moving = false
	if record != null and record.is_character():
		record.busy = false
	if dir >= 1 and dir <= 8:
		direction = dir
	if animator != null:
		animator.rest(direction)
	if was_moving:
		walk_finished.emit()

func set_pos(x: float, y: float, dir: int = 0) -> void:
	set_map_position(Vector2(x, y))
	set_direction_value(dir)

func set_map_position(at: Vector2) -> void:
	position = at
	if record != null:
		record.move_to(at)
	depth_dirty = true

func set_direction_value(dir: int) -> void:
	if dir < 1 or dir > 8:
		return
	direction = dir
	if record != null:
		record.direction = dir
		if record.raw.size() > 13:
			record.raw[13] = dir
		record.sync_character_frame(true)
	if animator != null:
		animator.face(direction)

## 从 TKMat Frame1 的运行时快照恢复实体；场景节点本身保持稳定，
## 由记录刷新位置、方向、显隐、脚本等待和动画派生字段。
func apply_runtime_raw(values: Array) -> void:
	if record == null:
		return
	record.apply_raw_snapshot(values)
	position = Vector2(record.x, record.y)
	direction = record.direction
	moving = record.is_character() and record.busy
	move_target = Vector2(record.walk_target) if moving else Vector2.ZERO
	enabled_state = record.enabled
	visible_state = record.visible
	pickup_taken = record.picked
	entity_depth = record.terrain_depth
	_apply_layer_z()
	visible = visible_state
	if _shows_pickup_glint():
		if glint != null:
			glint.visible = enabled_state and visible_state and not pickup_taken
		return
	if animator != null:
		animator.configure_character()
	_apply_blend_mode()
	_occlusion_material = null
	_apply_occlusion()
	_setup_shadow()
	depth_dirty = true

## 原版 sub_40B650 SetHint(entity, hint, flag)：写 d23（悬停提示 id），
## 并把 flags 的 bit3 置位/清除（bit3 = 该实体参与「鼠标悬停显示提示」）。
##
## 两条调用路径都走这里：
##   · 脚本 `SetHint(id, hint, flag)`（script_command_mapping 第 6 条）
##   · 地图指针悬停 `sub_4070E0`（MapScene._hover_hint → set_hint）
## 提示文字的绘制在原版是 sub_4070E0 画在鼠标上方；重制版还没做那层渲染，
## 这里先只维护状态，保证脚本与悬停判定拿到的值与原版一致（不会再报错）。
func set_hint(hint: int, enabled: bool = true) -> void:
	if record == null:
		return
	hint_id = maxi(0, hint)
	# d23 是 flags 之外的独立字段：原版把提示 id 写在记录里，
	# 这里同步进 record.raw 让裸下标读的调用方也看到同一个值。
	record.hint_id = hint_id
	record.flags = (record.flags | 0x8) if enabled else (record.flags & ~0x8)
	if record.raw.size() > 2:
		record.raw[2] = record.flags

func set_entity_visible(on: bool) -> void:
	if record != null:
		record.flags = (record.flags | 2) if on else (record.flags & ~2)
		if record.raw.size() > 2:
			record.raw[2] = record.flags
	visible_state = on
	visible = on
	if shadow != null:
		shadow.visible = on and record != null and record.shadow_id > 0
	if glint != null and _shows_pickup_glint():
		# 与 _setup_glint/_process_glint 同一条件：显隐必须同步，否则
		# set_entity_visible(false) 之后 glint 还会被 _process_glint 重新点亮。
		glint.visible = on and enabled_state and not pickup_taken

func set_entity_enabled(on: bool) -> void:
	if record != null:
		record.flags = (record.flags | 1) if on else (record.flags & ~1)
		if record.raw.size() > 2:
			record.raw[2] = record.flags
	enabled_state = on
	# 隐形脚本物品拿完后走 Disable(-2)，高光必须跟着启用位一起灭。
	if glint != null and _shows_pickup_glint():
		glint.visible = on and visible_state and not pickup_taken

func mark_pickup_taken() -> void:
	pickup_taken = true
	if glint != null:
		glint.visible = false

## SetAni(block, start, end, current, hold_last, loop)。
func set_ani(block: int, start: int, end: int, current: int,
		hold_last_value: int = -1, loop: int = -1) -> void:
	if animator != null:
		animator.set_ani(block, start, end, current, hold_last_value, loop)

func set_tick(value: int) -> void:
	if record != null:
		record.tick_frames = maxi(1, value)
		if record.raw.size() > 4:
			record.raw[4] = record.tick_frames

func set_shadow(value: int) -> void:
	if record == null:
		return
	record.shadow_id = value
	if record.raw.size() > 55:
		record.raw[55] = value
	_setup_shadow()

func set_walk_mode(mode: int) -> void:
	if record == null or not record.is_character() or mode not in [0, 1] or record.moving_mode == mode:
		return
	if animator != null and sprite != null:
		record.ani_current = sprite.frame if mode == 1 else 0
	record.moving_mode = mode
	if record.raw.size() > 70:
		record.raw[70] = mode
		record.raw[9] = 4 if mode == 1 else 1
	if animator != null:
		animator.configure_character()
		if mode == 0:
			animator.rest(direction)
	depth_dirty = true

## 原版 sub_40D0CC SetChaPic：换整组造型（d51/d52/d16/d17/d14 五个字段联动）。
func set_cha_pic(block: int) -> void:
	if record == null or not record.is_character():
		return
	record.cha_block = block
	record.frame_global = 0
	if record.raw.size() > 51:
		record.raw[51] = block
	if record.raw.size() > 14:
		record.raw[14] = 0
	record.sync_character_frame()
	if animator != null:
		animator.configure_character()
		_apply_blend_mode()
		_apply_occlusion()
	depth_dirty = true

func get_box_size() -> Vector2:
	if record == null:
		return Vector2(16, 10)
	var size: Vector2 = record.box.size
	if size.x <= 0.0 or size.y <= 0.0:
		return Vector2(16, 10)
	return size

func _dir_from_vector_local(v: Vector2) -> int:
	return dir_from_vector(v)

## 原版 sub_4075C0：1=上 2=右上 3=右 4=右下 5=下 6=左下 7=左 8=左上。
static func dir_from_vector(v: Vector2) -> int:
	if v.length_squared() < 0.0001:
		return 5
	var dx := absf(v.x)
	var dy := absf(v.y)
	if dy * 3.0 < dx:
		return 3 if v.x > 0.0 else 7
	if dx * 3.0 < dy:
		return 5 if v.y > 0.0 else 1
	if v.y < 0.0:
		return 2 if v.x > 0.0 else 8
	return 4 if v.x > 0.0 else 6
