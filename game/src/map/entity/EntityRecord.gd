extends RefCounted
## TKMat 一条实体记录的**只读**视图。
##
## 原来这些字段散落在一个 600 行的实体脚本里，且用 `raw[53]` 这类裸下标直接取值，
## 读代码时无法判断 53 是「方向组数」还是别的偏移。这里集中一次换算，
## 上层只读具名字段。
##
## 字段来源：`warpc_schema` 与 `mat_editor` 的 TKMat 记录布局（DWORD 索引）。
## 注意 TKMat 的 raw 数组是 **DWORD 索引**（不是字节偏移），与本文件下标一致。

const TYPE_SCRIPT_OBJECT := 5
const TYPE_PORTAL := 10
const TYPE_EVENT_ZONE := 15
const TYPE_ENCOUNTER := 16
const TYPE_EVENT_OBJECT := 20
const TYPE_PICKUP := 110
const TYPE_CHARACTER := 200

var index: int = -1
var type: int = 0
var flags: int = 0
var x: float = 0.0
var y: float = 0.0
var direction: int = 1

## d1 = 方向组数（8/4/1），决定 Cha.JVG 一条块里的分组方式。
var dir_mode: int = 0
## d51 = Cha.JVG 造型块。
var cha_block: int = -1
## d64 = Ani.JVG 块。
var ani_block: int = -1
## d14 = 帧号；type=200 时是 **Cha.JVG 全局帧号**，需减去块基址才是块内下标。
var frame_global: int = 0
## d67/d68 = Ani 播放区间。
var ani_start: int = 0
var ani_end: int = 0
## d70 = 1 时 type=200 改用 Ani.JVG 循环动画。
var moving_mode: int = 0
## d4 = tick 上限。
var tick_frames: int = 1
## d66 = 循环停顿（>0 时随机停留）。
var cycle_wait: int = 0
## d69 = 非 0 时停在末帧。
var hold_last: bool = false
## d55 = 阴影帧号（0 = 无阴影）。
var shadow_id: int = 0
## d24/d25 = 混合模式与参数。
var blend_mode: int = 0
var blend_param: int = 0
## d8 = 鼠标悬停时的 Cur.JVG 块号。
var cursor_id: int = 0
## d15 = 交互距离（曼哈顿，0 = 无限）。
var interact_distance: int = 0
## d18..d21 = 触发/碰撞盒。
var box := Rect2()

## flags 位（原版 d2）。
var enabled: bool:
	get: return (flags & 0x1) != 0
var visible: bool:
	get: return (flags & 0x2) != 0
## 0x100 = 已拾取（type 110 用）。
var picked: bool:
	get: return (flags & 0x100) != 0
## 0x1000 / 0x2000 = 背景层 / 前景层。
var background_layer: bool:
	get: return (flags & 0x1000) != 0
var foreground_layer: bool:
	get: return (flags & 0x2000) != 0
## 0x4000 = 跳过 L1 前景遮挡。
var skip_occlusion: bool:
	get: return (flags & 0x4000) != 0

## 原始字典仍保留：脚本命令（SetBlock 的路径线、type 16 的遇敌组等）
## 需要按裸下标访问，强行字段化反而绕。
var raw_record: Dictionary = {}
var raw: Array = []

static func from_dict(record: Dictionary):
	var r = new()
	r.raw_record = record
	r.index = int(record.get("index", -1))
	r.type = int(record.get("type", 0))
	r.flags = int(record.get("flags", 0))
	r.x = float(record.get("x", 0))
	r.y = float(record.get("y", 0))
	r.raw = record.get("raw", [])
	var raw: Array = r.raw
	r.direction = r._at(raw, 13, 1)
	if r.direction < 1 or r.direction > 8:
		r.direction = 1
	r.dir_mode = r._at(raw, 53, 0)
	r.cha_block = r._at(raw, 51, -1)
	r.ani_block = r._at(raw, 64, -1)
	r.frame_global = r._at(raw, 14, 0)
	r.ani_start = r._at(raw, 67, 0)
	r.ani_end = r._at(raw, 68, 0)
	r.moving_mode = r._at(raw, 70, 0)
	r.tick_frames = maxi(1, r._at(raw, 4, 1))
	r.cycle_wait = r._at(raw, 66, 0)
	r.hold_last = r._at(raw, 69, 0) != 0
	r.shadow_id = r._at(raw, 55, 0)
	r.blend_mode = r._at(raw, 24, 0)
	r.blend_param = r._at(raw, 25, 0)
	r.cursor_id = r._at(raw, 8, 0)
	r.interact_distance = r._at(raw, 15, 0)
	if raw.size() > 21:
		r.box = Rect2(r._at(raw, 18, 0), r._at(raw, 19, 0),
			r._at(raw, 20, 0), r._at(raw, 21, 0))
	return r

static func _at(raw: Array, index: int, fallback: int) -> int:
	if index < 0 or index >= raw.size():
		return fallback
	return int(raw[index])

## 原版 sub_405CBC:146-158：d70==1 的角色改用 Ani.JVG。
func uses_ani() -> bool:
	if type == TYPE_EVENT_OBJECT:
		return true
	if type == TYPE_CHARACTER:
		return moving_mode == 1 and ani_block > 0
	return false

## 该实体是否需要「按方向组换帧」（只有 Cha 造型的角色需要）。
func uses_direction_frames() -> bool:
	return type == TYPE_CHARACTER and not uses_ani()

func is_character() -> bool:
	return type == TYPE_CHARACTER

func is_pickup() -> bool:
	return type == TYPE_PICKUP
