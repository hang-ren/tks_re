class_name FrameSequence
extends Node
## 把 JVG 拆出来的 PNG 帧组装成 AnimatedSprite2D 用的 SpriteFrames。
##
## 为什么可以这样做：JVG 解包后每帧就是普通 PNG（`assets/jvg/Cha/b147/f0000.png`
## 是 41×110 RGBA）。AnimatedSprite2D **不要求帧尺寸一致**（实测 41×110 /
## 34×111 / 47×118 混排可正常播放），而原版每帧的 `x_off/y_off` 对齐数据
## 就在 manifest 里，接 `frame_changed` 逐帧设 `offset` 即可 0px 还原。
##
## 所以帧动画不再需要「每题换 texture + 改 position」的手写循环：
##   · 播放/暂停/区间  → AnimatedSprite2D.play(name, from, to)
##   · 速度            → SpriteFrames.set_animation_speed(name, fps)
##   · 逐帧对齐        → frame_changed → apply_offsets()
##
## 一个「序列」= 一组能被连续播放的帧。按原版语义切成：
##   · 静态块（dir_mode 0/1）：整块一条序列
##   · 多方向块（dir_mode 4/8）：每个方向组一条序列，如 walk_1 ... walk_8
## 序列名由调用方给（走路 = walk，攻击 = attack ...），这里只负责按索引切段。

const TICK_SECONDS := 0.06
## 原版 sub_412BE8 一拍 60ms；查表把「一拍 N 帧」换成 SpriteFrames 的 fps。
const FRAMES_PER_TICK := 1

## lib -> manifest（blocks: [{index, frames:[{w,h,x_off,y_off,png}]}]）
var _manifests: Dictionary = {}
var _cache: Dictionary = {}

func _manifest(lib: String) -> Dictionary:
	if _manifests.has(lib):
		return _manifests[lib]
	var manifest = Assets.load_json("jvg/%s/manifest.json" % lib)
	if manifest == null:
		manifest = {"blocks": []}
	_manifests[lib] = manifest
	return manifest

func block_frames(lib: String, block: int) -> Array:
	var blocks: Array = _manifest(lib).get("blocks", [])
	if block < 0 or block >= blocks.size():
		return []
	return blocks[block].get("frames", [])

## 某块在整库里的全局首帧号（原版 SetChaPic 写入的 d52）。
func block_base(lib: String, block: int) -> int:
	var blocks: Array = _manifest(lib).get("blocks", [])
	if block <= 0 or blocks.is_empty():
		return 0
	var base := 0
	for i in mini(block, blocks.size()):
		base += (blocks[i].get("frames", []) as Array).size()
	return base

## 全局帧号 -> 块内下标（TKMat 的 d14 对 type=200 存的是全局帧号）。
func local_frame(lib: String, block: int, global_frame: int) -> int:
	if global_frame < 0:
		return global_frame
	return global_frame - block_base(lib, block)

## 帧图像相对「节点原点」的左上角偏移。
func frame_offset(frame: Dictionary) -> Vector2:
	return Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0)))

## 组装一条（或整块）序列的 SpriteFrames。
##
## 参数：
##   lib         "Cha" / "Ani" / "Aa" / ...
##   block       块号
##   anim_name   序列名（AnimatedSprite2D 里 play 的名字）
##   from_index  块内起始帧（含）
##   to_index    块内结束帧（含）；<0 表示到块尾
##   loop        是否循环
##
## 返回 { "sprite_frames": SpriteFrames, "offsets": Array[Vector2], "name": String,
##        "library": String, "block": int, "from": int, "to": int }
## offsets[i] 是第 i 帧的左上角偏移，交给 apply_offset() 每次 frame_changed 时用。
## 同一 (lib, block, 区间) 但不同 anim_name 必须各自成条：不同方向组的帧
## 内容与 offset 都不同，只用 anim_name 做键会把方向 2..8 错接成方向 1 的缓存。
func build(lib: String, block: int, anim_name: String = "default",
		from_index: int = 0, to_index: int = -1, loop: bool = true) -> Dictionary:
	# 注意：GDScript 的 String % 不支持 %b（会把整串原样返回，导致所有键相同），
	# 布尔用 %s + str() 拼。
	var key := "%s:%d:%d:%d:%s" % [lib, block, from_index, to_index, str(loop)]
	if _cache.has(key):
		return _cache[key]
	var frames := block_frames(lib, block)
	if frames.is_empty():
		return {}
	var start := clampi(from_index, 0, frames.size() - 1)
	var end := frames.size() - 1 if to_index < 0 else clampi(to_index, start, frames.size() - 1)
	var sf := SpriteFrames.new()
	if sf.has_animation(anim_name):
		sf.remove_animation(anim_name)
	sf.add_animation(anim_name)
	sf.set_animation_loop(anim_name, loop)
	# 原版一拍 60ms 走 1 帧 → 60ms/帧 ≈ 16.67fps，与主循环一拍 60ms 一致。
	sf.set_animation_speed(anim_name, 1.0 / (TICK_SECONDS * maxi(1, FRAMES_PER_TICK)))
	var offsets: Array = []
	for i in range(start, end + 1):
		var frame: Dictionary = frames[i]
		var texture := Assets.load_texture("jvg/%s/" % lib + String(frame.get("png", "")), true)
		if texture == null:
			continue
		sf.add_frame(anim_name, texture)
		offsets.append(frame_offset(frame))
	var result := {
		"sprite_frames": sf, "offsets": offsets, "name": anim_name,
		"library": lib, "block": block, "from": start, "to": end,
	}
	_cache[key] = result
	return result

## 多方向块的每方向帧数（原版 d16）。
func frames_per_direction(lib: String, block: int, dir_mode: int) -> int:
	var frames := block_frames(lib, block)
	var groups := _direction_groups(dir_mode)
	if groups <= 0:
		return frames.size()
	return int(frames.size() / groups)

func _direction_groups(dir_mode: int) -> int:
	if dir_mode == 8:
		return 8
	if dir_mode == 4:
		return 4
	return 1

## 组装「某方向组」的序列。direction 用原版 1..8 编号。
## dir_mode=8：组号 = direction-1；dir_mode=4：组号 = (direction-1)>>1。
func build_direction(lib: String, block: int, direction: int, dir_mode: int,
		anim_name: String = "default", loop: bool = true) -> Dictionary:
	var groups := _direction_groups(dir_mode)
	if groups <= 0:
		return build(lib, block, anim_name, 0, -1, loop)
	var group := 0
	if groups == 8:
		group = clampi(direction - 1, 0, 7)
	elif groups == 4:
		group = clampi((direction - 1) >> 1, 0, 3)
	var frames := block_frames(lib, block)
	var per_dir := int(frames.size() / groups)
	if per_dir <= 0:
		return {}
	var start := group * per_dir
	return build(lib, block, anim_name, start, start + per_dir - 1, loop)

## 把逐帧 offset 应用到一个 AnimatedSprite2D（接在 frame_changed 上）。
## centered 必须为 false：原版 x_off/y_off 是「帧左上角相对脚底原点」的位移。
func apply_offset(animated: AnimatedSprite2D, offsets: Array) -> void:
	if animated == null or offsets.is_empty():
		return
	var index := clampi(animated.frame, 0, offsets.size() - 1)
	animated.offset = offsets[index]

## 多方向块一次装成**同一份** SpriteFrames（多个 animation），
## 而不是每个方向各建一份再合并——合并会把帧复制一遍、白占内存，
## 且 AnimatedSprite2D 换方向时本来就是在同一份 sprite_frames 里切 animation。
##
## 返回 { "sprite_frames": SpriteFrames, "offsets": { anim_name: Array[Vector2] },
##        "names": [anim_name...] }
##   · dir_mode>=4 时 names = ["walk1"..."walk8"]（或 4 组）
##   · dir_mode<=1 时 names = ["walk1"]
func build_all_directions(lib: String, block: int, dir_mode: int,
		prefix: String = "walk", loop: bool = true) -> Dictionary:
	var key := "all:%s:%d:%d:%s:%s" % [lib, block, dir_mode, prefix, str(loop)]
	if _cache.has(key):
		return _cache[key]
	var frames := block_frames(lib, block)
	if frames.is_empty():
		return {}
	var groups := _direction_groups(dir_mode)
	var per_dir := int(frames.size() / groups) if groups > 0 else frames.size()
	if per_dir <= 0:
		return {}
	var sf := SpriteFrames.new()
	var offsets := {}
	var names: Array = []
	for group in groups:
		var name := "%s%d" % [prefix, group + 1]
		if sf.has_animation(name):
			sf.remove_animation(name)
		sf.add_animation(name)
		sf.set_animation_loop(name, loop)
		# 原版一拍 60ms 走一帧 → 16.67fps。
		sf.set_animation_speed(name, 1.0 / TICK_SECONDS)
		var start := group * per_dir
		var list: Array = []
		for i in range(start, start + per_dir):
			if i >= frames.size():
				break
			var frame: Dictionary = frames[i]
			var texture := Assets.load_texture("jvg/%s/" % lib + String(frame.get("png", "")), true)
			if texture == null:
				continue
			sf.add_frame(name, texture)
			list.append(frame_offset(frame))
		offsets[name] = list
		names.append(name)
	var result := {
		"sprite_frames": sf, "offsets": offsets, "names": names,
		"library": lib, "block": block, "per_direction": per_dir,
	}
	_cache[key] = result
	return result

## 兼容旧调用：返回 { anim_name: {...} } 形状。
func build_directions(lib: String, block: int, dir_mode: int,
		prefix: String = "dir", loop: bool = true) -> Dictionary:
	var all := build_all_directions(lib, block, dir_mode, prefix, loop)
	if all.is_empty():
		return {}
	var out := {}
	for name in all["names"]:
		out[name] = {
			"sprite_frames": all["sprite_frames"],
			"offsets": all["offsets"][name],
			"name": name,
		}
	return out

