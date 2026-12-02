extends CanvasLayer
class_name GameCursor

## 原版鼠标指针：Cur.JVG + sub_411BA4 / sub_411D18。
##
## 逆向依据（TKS.exe 解包镜像，逐条对照反汇编）：
##   sub_411BA4(块号, 间隔) 0x411BA4
##       · 块号 < 0 → 直接返回（不改块，脚本 SetCursor(-1,1,*) 用它只动显隐）
##       · 块号与 0x8242C8 相同 → 跳过（不重取帧）
##       · 否则写 0x8242C8=块号、0x8242CC=间隔，并 sub_45408C 取块首帧、
##         sub_4540E8 取块帧数写入 0x8242D4/0x8242D8，同时清零帧计数 0x8242D0/0x8242DC
##   sub_411C0C(显隐)       0x411C0C — 写 dword_4E7CF0（.data 初值 = 1）
##   sub_411D18(目标面)     0x411D18
##       · `if (!dword_4E7CF0) return`（脚本关掉指针就完全不画）
##       · `sub_4544EC(Cur.JVG, 鼠标X, 鼠标Y, 当前帧, 目标面, -1)`：
##         帧头 word0/word1 = x_max/y_max，blit 从 (X+x_max, Y+y_max) 向左上回填，
##         故精灵左上角 = 鼠标 + (x_max-w+1, y_max-h+1) = manifest 的 x_off/y_off
##       · 每画一次 0x8242D0 += 1，达到 0x8242CC 就清零并 0x8242D4 += 1；
##         帧号超过 0x8242D8 就回卷到 0 并减回去（块内循环）
##
## 该节点 process_mode = ALWAYS：原版菜单/对话把主循环切走后 sub_412390 不再被调用，
## 但各页面自己的绘制流程仍会调用 sub_411D18，指针继续跟随鼠标、块号保持最后值。

const TICK_SECONDS := 0.06
## 原版默认箭头块号（Cur.JVG 块 1）。
const DEFAULT_BLOCK := 1

## 当前块号（原版 0x8242C8）。1=默认箭头、0=禁止符、2=对话气泡、3=门、4=张手抓取。
var block := 1
var frame := 0
## 原版 dword_4E7CF0（脚本 SetCursor 第 3 参数控制），.data 初值 1。
var shown := true
## 只有地图场景在跑时才接管指针：原版 sub_411D18 由各页面绘制流程调用，
## 但重制版的标题/菜单仍用系统指针（更易点选），所以把「是否接管」独立出来，
## 避免标题页出现无指针可用的情况。
var active := false

@onready var _sprite: Sprite2D = %Sprite
var _tick := 0.0
var _interval := 3
var _applied_block := -999
var _applied_frame := -1
## 调试用：把指针坐标钉在屏幕某点（相当于鼠标停在那里）。
var _override_screen := Vector2(-1, -1)

func _ready() -> void:
	_apply_mouse_mode()

func set_block(new_block: int, interval: int = 3) -> void:
	if new_block < 0:
		return
	if interval > 0:
		_interval = interval
	if new_block == _applied_block:
		return
	block = new_block
	frame = 0
	_tick = 0.0

## 接管/交还系统指针：只有地图场景在跑时由 MapScene 打开。
func set_active(on: bool) -> void:
	if active == on:
		return
	active = on
	_apply_mouse_mode()
	if not on:
		_sprite.visible = false

func set_shown(on: bool) -> void:
	if shown == on:
		return
	shown = on
	_apply_mouse_mode()
	if not on:
		_sprite.visible = false

func set_override_screen(pos: Vector2) -> void:
	_override_screen = pos
	_apply_mouse_mode()

func clear_override_screen() -> void:
	_override_screen = Vector2(-1, -1)
	_apply_mouse_mode()

func mouse_position() -> Vector2:
	if _override_screen.x >= 0.0:
		return _override_screen
	return get_viewport().get_mouse_position()

## 显示自制指针时必须收起系统指针，否则两个箭头叠在一起。原版同样是
## ShowCursor(0) 收起 Windows 指针、全部画面都用 Cur.JVG 绘制（sub_411D18）。
func _apply_mouse_mode() -> void:
	if TouchControls.is_touch_enabled() and _override_screen.x < 0.0:
		return
	var want := Input.MOUSE_MODE_HIDDEN if (active and shown) else Input.MOUSE_MODE_VISIBLE
	if Input.get_mouse_mode() != want:
		Input.set_mouse_mode(want)

func _process(delta: float) -> void:
	# 菜单/对话等模态把主循环暂停后，地图的 `_update_walk_cursor()` 不再执行，
	# 指针会一直保留打开菜单前的块号（门口=3 门、可拾取=4 抓取手、NPC=2 气泡、
	# 不可走格=0 禁止符）。原版菜单里画的是默认箭头（Cur 块 1），所以暂停期间
	# 强制回默认箭头。这一步必须在下面的 active/shown 早退之前执行——
	# 否则被隐藏的指针仍会把旧块号留在 current_state() 里。
	if get_tree().paused and block != DEFAULT_BLOCK:
		block = DEFAULT_BLOCK
		frame = 0
		_tick = 0.0
	if not active or not shown \
			or (TouchControls.is_touch_enabled() and _override_screen.x < 0.0):
		if _sprite.visible:
			_sprite.visible = false
		_apply_mouse_mode()
		return
	var frames := GameData.cursor_frames(block)
	if frames.is_empty():
		_sprite.visible = false
		return
	if frames.size() > 1:
		_tick += delta
		var step := TICK_SECONDS * float(maxi(1, _interval))
		if _tick >= step:
			_tick = fmod(_tick, step)
			frame = (frame + 1) % frames.size()
	var index := clampi(frame, 0, frames.size() - 1)
	if block != _applied_block or index != _applied_frame:
		var data_load: Dictionary = frames[index]
		_sprite.texture = Assets.load_texture("jvg/Cur/" + String(data_load.get("png", "")))
		_applied_block = block
		_applied_frame = index
	var current: Dictionary = frames[index]
	_sprite.position = mouse_position() + Vector2(
		float(current.get("x_off", 0)), float(current.get("y_off", 0)))
	_sprite.visible = true

## 验收用：当前实际画出的指针块/帧/显隐。
func current_state() -> Dictionary:
	return {
		"block": block,
		"frame": frame,
		"shown": shown,
		"sprite_visible": _sprite.visible if _sprite != null else false,
		"pos": _sprite.position if _sprite != null else Vector2.ZERO,
	}
