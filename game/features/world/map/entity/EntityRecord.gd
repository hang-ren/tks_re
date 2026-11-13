class_name EntityRecord
extends RefCounted
## TKMat 一条实体记录的具名视图；运行时造型与提示状态也由本视图维护。
##
## 原来这些字段散落在一个 600 行的实体脚本里，且用 `raw[53]` 这类裸下标直接取值，
## 读代码时无法判断 53 是「方向组数」还是别的偏移。这里集中一次换算，
## 上层只读具名字段。
##
## 字段来源：`docs/mat_editor/` 的 TKMat 记录布局与各 type 的逆向报告。
## 注意 TKMat 的 raw 数组是 **DWORD 索引**（不是字节偏移），与本文件下标一致。

class GateLine extends RefCounted:
	var marker: int
	var start: Vector2i
	var end: Vector2i

class EncounterGroup extends RefCounted:
	var battle_id: int
	var threshold: int

class PickupGroup extends RefCounted:
	var item_min: int
	var item_max: int
	var quantity_min: int
	var quantity_max: int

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

## d53 = 方向组数（8/4/1），决定 Cha.JVG 一条块里的分组方式。
var dir_mode: int = 0
## d51 = Cha.JVG 造型块。
var cha_block: int = -1
## d64 = Ani.JVG 块。
var ani_block: int = -1
## d14 = 帧号；type=200 时是 **Cha.JVG 全局帧号**，需减去块基址才是块内下标。
var frame_global: int = 0
## d67/d68 = Ani 播放区间。
var ani_current: int = 0
var ani_start: int = 0
var ani_end: int = 0
## d70 = 1 时 type=200 改用 Ani.JVG 循环动画。
var moving_mode: int = 0
## d4 = tick 上限。
var tick_frames: int = 1
## 原版 sub_409618 的脚本调度运行态。
##
## 这些字段与 EntityAnimator 的 Ani 播放时钟必须分开维护：原版实体结构在
## 不同调用路径里复用同一记录，但复刻端不能让 Ani 的停顿/帧推进改变剧情
## 脚本的 wait/tick/PC 门控。
var script_wait_ticks: int = 0
var script_tick_count: int = 0
var script_pc: int = -1
var script_saved_pc: int = -1
## 原版 d44：当前链阶段解析出的 TKDefUnit 索引。
var script_defunit_idx: int = -1
## 当前运行中的复刻 VM 对应的 DEFINE。原版 d44 是 DefUnit 索引；这里单独
## 保存 DEFINE ID，只用于检测阶段切换后不能误用旧 AST PC，不写入原始 raw。
var script_define_id: int = -1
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
var box: Rect2 = Rect2()
## d22 是运行时深度；d26/d27 是实体绘制偏移（不同于帧自身的 x_off/y_off）。
var terrain_depth: int = 1
var draw_offset := Vector2.ZERO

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
## flags bit4：原版主循环的 busy/resume 分支。忙碌实体本拍不进入 A 链。
var busy: bool:
	get: return (flags & 0x10) != 0

## 原始 DWORD 数组仅由此解码层与独立回归探针访问。
var raw: Array = []

## 字段复用依 type 区分，不能把 d51 一律解释成角色造型。
## 通用字段：场景渲染管线-逆向分析报告.md（405CBC/410B74/412390）。
var anim_set: int:
	get: return _at(raw, 9, 0)
var hint_id: int:
	get: return _at(raw, 23, 0)
	set(value):
		if raw.size() > 23:
			raw[23] = value
var sort_layer: int:
	get: return _at(raw, 29, 0)
var depth_condition: int:
	get: return _at(raw, 50, 0)
## type200行走时d50复用为每拍像素预算（407AA8）；不是每秒速度。
var walk_step_pixels: int:
	get: return _at(raw, 50, 0)
var direction_mask: int:
	get: return _at(raw, 51, 0)
var has_trigger_conditions: bool:
	get: return raw.size() > 51

## type 10：传送点字段语义分析.md，4081F8.c:32 的 d52/d53/d54/d56。
var has_portal_destination: bool:
	get: return raw.size() > 56
var portal_scene: int:
	get: return _at(raw, 52, -1)
var portal_position: Vector2i:
	get: return Vector2i(_at(raw, 53, -1), _at(raw, 54, -1))
var portal_direction: int:
	get: return _at(raw, 56, -1)
var has_gate_lines: bool:
	get: return raw.size() >= 88
var gate_block_mode: int:
	get: return _at(raw, 62, 0)

## type 16：随机战斗机制逆向分析.md，4084E0.c 的三组 ID/概率与冷却。
var has_encounter_data: bool:
	get: return raw.size() >= 63
var encounter_initial_cooldown: int:
	get: return _at(raw, 61, 0)
var encounter_interval: int:
	get: return maxi(1, _at(raw, 60, 0))
var encounter_background: int:
	get: return _at(raw, 62, 0)

## type 110：Type110特殊机关字段完整逆向分析.md，408B30.c 的三组掉落。
var pickup_mode: int:
	get: return _at(raw, 52, 1)


static func from_dict(record: Dictionary) -> EntityRecord:
	var r := EntityRecord.new()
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
	r.ani_current = r._at(raw, 17, 0)
	r.ani_start = r._at(raw, 67, 0)
	r.ani_end = r._at(raw, 68, 0)
	r.moving_mode = r._at(raw, 70, 0)
	r.tick_frames = maxi(1, r._at(raw, 4, 1))
	r.script_wait_ticks = maxi(0, r._at(raw, 3, 0))
	r.script_tick_count = maxi(0, r._at(raw, 5, 0))
	r.script_pc = r._at(raw, 42, -1)
	r.script_saved_pc = r._at(raw, 43, -1)
	r.script_defunit_idx = r._at(raw, 44, -1)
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
	r.terrain_depth = r._at(raw, 22, 1)
	r.draw_offset = Vector2(r._at(raw, 26, 0), r._at(raw, 27, 0))
	return r

## 原版407070：移动后同步坐标与碰撞框；奇数宽高采用整数右移取半。
func move_to(at: Vector2) -> void:
	x = at.x
	y = at.y
	box.position = Vector2(int(at.x) - (int(box.size.x) >> 1),
		int(at.y) - (int(box.size.y) >> 1))
	if raw.size() > 21:
		raw[10] = int(x)
		raw[11] = int(y)
		raw[18] = int(box.position.x)
		raw[19] = int(box.position.y)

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

## type 10：场景渲染管线-逆向分析报告.md §路径线，405CBC.c:101-116。
## 与原调用方一致：记录缺少五整段时，不绘制任何线。
func gate_lines() -> Array[GateLine]:
	var lines: Array[GateLine] = []
	if raw.size() < 88:
		return lines
	for group in 5:
		var base := 63 + group * 5
		var line := GateLine.new()
		line.marker = int(raw[base])
		line.start = Vector2i(int(raw[base + 1]), int(raw[base + 2]))
		line.end = Vector2i(int(raw[base + 3]), int(raw[base + 4]))
		lines.append(line)
	return lines

func encounter_groups() -> Array[EncounterGroup]:
	var groups: Array[EncounterGroup] = []
	for group in 3:
		var base := 52 + group * 2
		if raw.size() <= base + 1:
			continue
		var entry := EncounterGroup.new()
		entry.battle_id = int(raw[base])
		entry.threshold = int(raw[base + 1])
		groups.append(entry)
	return groups

func pickup_groups() -> Array[PickupGroup]:
	var groups: Array[PickupGroup] = []
	for group in 3:
		var base := 53 + group * 4
		if raw.size() <= base + 3:
			continue
		var entry := PickupGroup.new()
		entry.item_min = int(raw[base])
		entry.item_max = int(raw[base + 1])
		entry.quantity_min = int(raw[base + 2])
		entry.quantity_max = int(raw[base + 3])
		groups.append(entry)
	return groups

## 场景进入的主角落点：维持原字典与 raw d13 同步的既有语义。
static func apply_spawn(record: Dictionary, position: Vector2i, direction: int) -> void:
	record.x = position.x
	record.y = position.y
	var values: Array = record.get("raw", [])
	if values.size() > 21:
		values[10] = position.x
		values[11] = position.y
		values[18] = position.x - (int(values[20]) >> 1)
		values[19] = position.y - (int(values[21]) >> 1)
	if values.size() > 13 and direction >= 1 and direction <= 8:
		values[13] = direction
	record.dir = direction
