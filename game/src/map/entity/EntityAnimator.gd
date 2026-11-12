class_name EntityAnimator
extends Node
## 地图实体的帧动画组件：把「原版帧号语义」翻译成 AnimatedSprite2D 的播放指令。
##
## 设计依据（实测，见 docs/ARCH_REVIEW.md §2）：
##   JVG 解包后每帧就是普通 PNG（`assets/jvg/Cha/b147/f0000.png` 为 41×110 RGBA），
##   AnimatedSprite2D **不要求帧尺寸一致**；原版每帧的 x_off/y_off 就在 manifest 里，
##   接 frame_changed 逐帧设 offset 即 0px 还原。
##   因此不再需要「每题换 texture + 改 position」的手写循环。
##
## 本组件只负责三件事：
##   1. 把 d51/d53/d14 换算成「哪条序列、组内第几帧」（Cha 造型）；
##   2. 维护 Ani 推进语义（原版 sub_408704 的循环/停帧/随机停顿）；
##   3. 用 play + frame 表达 SetAni 的区间播放。

const TICK_SECONDS := 0.06
## 原版 d2 bit16：Ani 循环位。
const FLAG_ANI_LOOP := 0x10000

var animated: AnimatedSprite2D
var record: EntityRecord
var sequence: FrameSequence

var _anim_name := "walk1"
## { anim_name: Array[Vector2] }，frame_changed 时按当前 animation 取。
var _offsets: Dictionary = {}
var _ani_start := 0
var _ani_end := 0
var _loop := true
var _hold_last := false
var _cycle_wait := 0
var _paused := false
var _rng := RandomNumberGenerator.new()

func setup(node: AnimatedSprite2D, seq: FrameSequence, rec: EntityRecord) -> void:
	animated = node
	sequence = seq
	record = rec
	_rng.randomize()
	if animated == null:
		return
	# 原版 x_off/y_off 是「帧左上角相对脚底原点」，centered 必须关掉。
	animated.centered = false
	if not animated.frame_changed.is_connected(_on_frame_changed):
		animated.frame_changed.connect(_on_frame_changed)

## Cha 造型：建 8/4/1 条方向序列，停在 d14 对应的姿态。
func configure_character() -> bool:
	if animated == null or record == null or sequence == null:
		return false
	if record.uses_ani():
		return configure_ani()
	var built: Dictionary = sequence.build_all_directions("Cha", record.cha_block, record.dir_mode, "walk", true)
	if built.is_empty() or (built["names"] as Array).is_empty():
		return false
	animated.sprite_frames = built["sprite_frames"]
	_offsets = built["offsets"]
	_anim_name = _direction_name(record.direction, record.dir_mode)
	_play(_anim_name)
	# d14 是 Cha.JVG 全局帧号：减块基址得块内下标，再减去本方向组起点。
	var local: int = sequence.local_frame("Cha", record.cha_block, record.frame_global)
	var per_dir: int = int(built["per_direction"])
	var group := _group_index(record.direction, record.dir_mode)
	var in_group := clampi(local - group * per_dir, 0, maxi(0, per_dir - 1))
	if animated.sprite_frames.get_frame_count(_anim_name) > in_group:
		animated.pause()
		animated.frame = in_group
	return true

## Ani 造型（type 20 / d70==1）：整块一条序列，区间取 d67..d68。
func configure_ani() -> bool:
	if animated == null or record == null or sequence == null:
		return false
	var built: Dictionary = sequence.build("Ani", record.ani_block, "ani", 0, -1, true)
	if built.is_empty():
		return false
	animated.sprite_frames = built["sprite_frames"]
	_offsets = {"ani": built["offsets"]}
	var total: int = animated.sprite_frames.get_frame_count("ani")
	_ani_start = clampi(record.ani_start, 0, maxi(0, total - 1))
	_ani_end = clampi(record.ani_end, _ani_start, maxi(0, total - 1))
	_loop = (record.flags & FLAG_ANI_LOOP) != 0
	_hold_last = record.hold_last
	_cycle_wait = record.cycle_wait
	_anim_name = "ani"
	_play("ani")
	animated.frame = _ani_start
	animated.pause()
	return true

## SetAni(block, start, end, current, speed, loop)：改块/区间/速度并跳到 current。
func set_ani(block: int, start: int, end: int, current: int,
		anim_speed: int = -1, loop: int = -1) -> void:
	if animated == null or sequence == null or record == null:
		return
	if block >= 0 and block != record.ani_block:
		record.ani_block = block
		var rebuilt: Dictionary = sequence.build("Ani", block, "ani", 0, -1, true)
		if rebuilt.is_empty():
			return
		record.ani_block = block
		animated.sprite_frames = rebuilt["sprite_frames"]
		_offsets = {"ani": rebuilt["offsets"]}
		_anim_name = "ani"
	var total: int = animated.sprite_frames.get_frame_count(_anim_name)
	if total <= 0:
		return
	if start >= 0:
		_ani_start = clampi(start, 0, total - 1)
	if end >= 0:
		_ani_end = clampi(end, _ani_start, total - 1)
	if loop >= 0:
		_loop = loop != 0
	if anim_speed > 0:
		# 原版 speed 是「每拍推进几帧」，换成 fps。
		animated.sprite_frames.set_animation_speed(
			_anim_name, maxf(1.0, 1.0 / (TICK_SECONDS * anim_speed)))
	if current >= 0:
		animated.frame = clampi(current, 0, total - 1)
	_play(_anim_name)
	animated.pause()

## 行走：按方向切序列并推进 ticks 拍（原版一拍一帧）。
func advance_walk(direction: int, ticks: int = 1) -> void:
	if animated == null or record == null or sequence == null or record.uses_ani():
		return
	var name := _direction_name(direction, record.dir_mode)
	if name != _anim_name:
		_anim_name = name
		_play(name)
		animated.frame = 0
	if not animated.is_playing():
		animated.play(_anim_name)
	var total: int = maxi(1, animated.sprite_frames.get_frame_count(_anim_name))
	animated.frame = posmod(animated.frame + maxi(1, ticks), total)

## 静止：停在当前方向组首帧。
func rest(direction: int) -> void:
	if animated == null or record == null or sequence == null or record.uses_ani():
		return
	var name := _direction_name(direction, record.dir_mode)
	if name != _anim_name:
		_anim_name = name
		_play(name)
	animated.pause()
	animated.frame = 0

## 每帧推进 Ani（原版 sub_408704 的越界分支）。
func tick_ani(_delta: float) -> void:
	if animated == null or not _is_ani_mode() or _paused:
		return
	var total: int = animated.sprite_frames.get_frame_count(_anim_name)
	if total <= 0:
		return
	if not _loop and animated.frame >= _ani_end:
		if _hold_last or _cycle_wait >= 0:
			return
	var span: int = maxi(1, _ani_end - _ani_start + 1)
	var next := _ani_start + posmod(animated.frame - _ani_start + 1, span)
	if not _loop and next == _ani_start:
		# 不循环：停在末帧，d66>=0 / d69 时不再回绕。
		animated.frame = _ani_end
		return
	animated.frame = next

func set_paused(on: bool) -> void:
	_paused = on
	if animated == null:
		return
	if on:
		animated.pause()
	else:
		animated.play(_anim_name)

func current_offsets() -> Array:
	return _offsets.get(_anim_name, [])

# ── 内部 ──────────────────────────────────────────────────────

func _is_ani_mode() -> bool:
	return _anim_name == "ani"

func _play(anim_name: String) -> void:
	if animated == null or not animated.sprite_frames.has_animation(anim_name):
		return
	animated.play(anim_name)

func _direction_name(direction: int, dir_mode: int) -> String:
	var groups := 1
	if dir_mode == 8:
		groups = 8
	elif dir_mode == 4:
		groups = 4
	if groups <= 1:
		return "walk1"
	return "walk%d" % (_group_index(direction, dir_mode) + 1)

func _group_index(direction: int, dir_mode: int) -> int:
	if dir_mode == 8:
		return clampi(direction - 1, 0, 7)
	if dir_mode == 4:
		return clampi((direction - 1) >> 1, 0, 3)
	return 0

func _on_frame_changed() -> void:
	if animated == null:
		return
	var list: Array = _offsets.get(animated.animation, [])
	if list.is_empty():
		return
	animated.offset = list[clampi(animated.frame, 0, list.size() - 1)]
