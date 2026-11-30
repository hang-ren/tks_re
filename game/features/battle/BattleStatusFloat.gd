class_name BattleStatusFloat
extends Node2D
## 战斗「状态/被动图标」飘层。
##
## 原版 `FUN_00433690`（0x433690）在状态被写入/刷新时调用：
##   · 先按单位屏幕坐标取精灵顶点（`sub_454418` 返回值 + 0x1E），
##   · 再把本状态槽的 Mu2 图标画在 `y = 顶点 − 30 + 曲线[frame]`，
##     曲线表基址 `0x4EB730`、18 帧、60ms/帧；
##   · 新写入的状态槽先显示 `1`（写入时），移除时用 `draw_icon=0` 只刷新不飘。
## 因此被动/状态图标和伤害数字**共用同一条 18 帧 Y 曲线**，不是原地静止。
##
## 重制版的单位状态行在 BattleUnitHud 的 HBox 里（布局每帧会重置子节点位置），
## 不能直接给行内图标做位移动画；这里用独立的 Node2D 飘层在单位上方复制一次
## 图标，既保留 HUD 状态行，又复现原版的「图标跃动」。

const FRAME_COUNT := 18
const FRAME_MS := 60.0
## 同一张 .data 表 0x4EB72F[1..18]（见 BattleDamageText / BattleFloatText）。
const Y_CURVE: Array[int] = [-10, -30, -55, -35, -20, 0, -13, -22, -30, -25, -15, 0,
	-8, 0, -4, 0, -2, 0]
## 0x433D9D `ADD AX,0x1e`：精灵顶点之上 30px。
const BASE_Y := 30
static var _scene: PackedScene
static var _layer: Node2D = null

var _records: Array = []

static func ensure(hud: CanvasItem) -> Node2D:
	if is_instance_valid(_layer) and _layer.get_parent() == hud:
		return _layer
	if _scene == null:
		_scene = load("res://features/battle/BattleStatusFloat.tscn") as PackedScene
	_layer = _scene.instantiate()
	_layer.name = "BattleStatusFloat"
	_layer.z_index = 0
	hud.add_child(_layer)
	return _layer


static func popup(hud: CanvasItem, unit_node: Node2D, sprite: Sprite2D,
		texture: Texture2D) -> void:
	if hud == null or unit_node == null or texture == null:
		return
	ensure(hud).push(unit_node, sprite, texture)


func push(unit_node: Node2D, sprite: Sprite2D, texture: Texture2D) -> void:
	_records.append({
		"node": unit_node,
		"top": _top_distance(unit_node, sprite),
		"texture": texture,
		"frame": 0,
		"elapsed": 0.0,
	})
	set_process(true)
	queue_redraw()


func clear_all() -> void:
	_records.clear()
	set_process(false)
	queue_redraw()


static func clear(hud: CanvasItem) -> void:
	if is_instance_valid(_layer) and _layer.get_parent() == hud:
		_layer.clear_all()


func _top_distance(unit_node: Node2D, sprite: Sprite2D) -> float:
	if sprite == null or not is_instance_valid(sprite):
		return 0.0
	var anchor: Vector2 = unit_node.global_position
	var top: float = sprite.global_position.y
	if sprite.centered and sprite.texture != null:
		top -= sprite.texture.get_height() * 0.5
	return anchor.y - top


func _process(delta: float) -> void:
	if _records.is_empty():
		set_process(false)
		return
	var alive: Array = []
	for record in _records:
		var node: Node2D = record["node"]
		if not is_instance_valid(node):
			continue
		record["elapsed"] = float(record["elapsed"]) + delta * 1000.0
		while float(record["elapsed"]) >= FRAME_MS:
			record["elapsed"] = float(record["elapsed"]) - FRAME_MS
			record["frame"] = int(record["frame"]) + 1
		if int(record["frame"]) < FRAME_COUNT:
			alive.append(record)
	_records = alive
	queue_redraw()


func draw_list() -> Array:
	var out: Array = []
	for record in _records:
		var node: Node2D = record["node"]
		if not is_instance_valid(node):
			continue
		var frame := clampi(int(record["frame"]), 0, FRAME_COUNT - 1)
		var anchor: Vector2 = to_local(node.global_position)
		var texture: Texture2D = record["texture"]
		var size := texture.get_size()
		var origin := Vector2(
			round(anchor.x - size.x * 0.5),
			round(anchor.y - float(record["top"]) - BASE_Y + float(Y_CURVE[frame])))
		out.append({"texture": texture, "dst": Rect2(origin, size)})
	return out


func _draw() -> void:
	for quad in draw_list():
		draw_texture_rect(quad["texture"], quad["dst"], false)


## 探针用。
func active_count() -> int:
	return _records.size()


func records() -> Array:
	return _records
