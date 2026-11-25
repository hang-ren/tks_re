class_name BattleFloatText
extends Label
## 战斗「通用飘字」——原版 `FUN_00433a38`（0x00433A38）的复刻。
##
## ── 原版依据（`game_restored.exe`，反编译缓存在
##    `game/docs/evidence/original_tks_rea/corpus/game_restored/functions/00433a38.*`）──
## 它和伤害数字通道是**两条**通道：`sub_433D44` 画队列里的伤害数字，`sub_433A38`
## 画「一次事件一条、跟随某个单位头顶」的通用消息。`FUN_00433a38(obj, text, palette)`
## 有 3 个真实参数（每处调用点都是 `PUSH palette / PUSH text / PUSH obj号`）：
##
##   X：`0x433CDC ADD EDX,ECX`（+帧计数）、`0x433CDD ADD EDX,-0x3c`（−60）
##      → 文本左边缘 = 单位屏幕 x + 帧计数 − 60。固定 −60 说明原版按「5 个 24px
##      全宽字」居中的，2 字文案（「定身」）在原版同样偏左 36px，本实现照搬。
##   Y：`0x433CC0` 取 `[EBP-0xa]`（= `sub_454418` 返回值 + 0x1E，即精灵顶点上方
##      30px），`0x433CCD MOVSX EAX,byte[EDX]` 取静态曲线表，`0x433CCA ADD ECX,EAX`。
##      曲线表基址 `0x4EB730`（`0x433A92 MOV dword[EBP-0x24],0x4eb730`），每帧
##      `0x433D30 INC dword[EBP-0x24]`，取第 0..17 项。而伤害数字 `sub_433D44`
##      用 `0x4EB72F + 1..18` —— **同一条表的同一段 18 个值**，所以两种飘字的上浮
##      曲线逐帧一致。
##   帧数：`0x433D33 CMP word[EBP-0x4],0x12` → **18 帧**；节拍 60ms
##      （战斗主循环 `GetTickCount()-DAT_004E7CD0 < 0x3C`），合计 1.08s。
##   字形：`0x433C8C..0x433C9F` 压 `1,0,0,1,0x18,0x4` 调 `sub_44AF7C` →
##      **FTYPE4 @ 24px**、half=0（ASCII 全宽步进 24）、投影=1
##      （`sub_44C6A4` 膨胀 + `sub_44CDB0` 画在 (x−1,y−1)，已烘进图集）。
##   颜色：`0x433CAC PUSH [EBP+0x10]; PUSH ctx; CALL sub_44B028` —— 调色板索引由
##      **调用点**给，不是通道内固定。实测调用点取值：
##        0x1a = 26 (128,255,64) 黄绿 —— 状态名（「定身」「沈睡」「迷戀」「誤導」）
##        0x12 = 18 (255,0,0)   红   —— 失败提示（「指令失敗」「行動失敗」「召喚失敗」）
##        0x1d = 29 (64,128,255) 天蓝 —— 「法術反彈」「打點無效」
##      32 色调色板由 `FUN_00451FA0` 用 `FUN_00451F08(r,g,b)` 逐项填（本轮完整解出）。
##   文案：.data 里的 Big5 常量，如 0x4EBA04「迷戀」、0x4EBA25「指令失敗」、
##      0x4EBC21「法術反彈」、0x4EBA2E「陷阱解除」（后者走 16px 的
##      `FUN_00434D7C` 变体，颜色按 帧计数%5+16 闪烁，未在本组件使用）。
##
## ── 与重制版其余部分的接缝 ──
## `BattleScene._popup()`（受保护，本组件不改它）仍以 `foot + (-40, -132)` 作为
## origin 传入，其中 foot 是单位脚底屏幕坐标。因此本组件把 origin 还原回原版的
## 参照系：文本左边缘 = origin.x + 40 − 60 = `origin.x - LEFT_SHIFT`，竖直从
## origin.y 起按原版曲线逐帧上浮。`play()` 的 `font` 参数保留只为不动调用方，
## 实际字形一律走 `BattleBitmapFont` 的 `numtext24`（FTYPE4@24 位图字 + 烘进
## 图集的 1px 黑投影）；缺字由 FontFile 的 `fallbacks`（系统黑体）兜底，不空白。

## 原版飘字字族：FTYPE4@24 全字集（`art/font/battle_numtext24`）。
const FAMILY: StringName = &"numtext24"
## 0x433D33 `CMP word[EBP-0x4],0x12`：18 帧。
const FRAME_COUNT := 18
## 战斗逐帧节拍 0x3C ms（与 BattleDamageText.FRAME_MS 同源）。
const FRAME_MS := 60.0
## .data 静态表 0x4EB72F/0x4EB730 第 1..18 项（= 0x4EB730 第 0..17 项）。
## 与 BattleDamageText.Y_CURVE 逐项相同，是同一个物理通道的两种用法。
const Y_CURVE: Array[int] = [-10, -30, -55, -35, -20, 0, -13, -22, -30, -25, -15, 0,
	-8, 0, -4, 0, -2, 0]
## 0x433CDD `ADD EDX,-0x3c`：文本左边缘相对单位屏幕 x 的偏移（含原版 5 字居中假设）。
const LEFT_SHIFT := 60.0
## `BattleScene._popup` 传入的 origin.x = 单位屏幕 x − 40（右对齐到 Label 原宽 80 的中点）。
const ORIGIN_TO_UNIT_X := 40.0
## Label 宽度取够长的定值：原版不裁字（左对齐直接画），这里也不能裁。
const LABEL_WIDTH := 240.0
const LABEL_HEIGHT := 26.0

var _origin := Vector2.ZERO
var _frame := 0
var _elapsed := 0.0
var _playing := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	autowrap_mode = TextServer.AUTOWRAP_OFF
	clip_text = false
	horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	vertical_alignment = VERTICAL_ALIGNMENT_TOP
	set_process(false)


## `font` 参数不再使用（保留签名以兼容 `BattleScene._popup` 的调用）。
## 颜色 = 原版调色板换算后的值，由调用点决定（见文件头 §颜色）。
func play(font: Font, message: String, color: Color, origin: Vector2) -> void:
	text = message
	_origin = origin
	BattleBitmapFont.apply(self, FAMILY, color)
	size = Vector2(LABEL_WIDTH, LABEL_HEIGHT)
	_frame = 0
	_elapsed = 0.0
	_playing = true
	_place(0)
	set_process(true)


func _process(delta: float) -> void:
	if not _playing:
		set_process(false)
		return
	_elapsed += delta * 1000.0
	while _elapsed >= FRAME_MS:
		_elapsed -= FRAME_MS
		_frame += 1
	# 0x433ED6 侧的同款回收：第 18 帧画完即消失（原版不淡出，直接不再绘制）。
	if _frame >= FRAME_COUNT:
		_playing = false
		set_process(false)
		queue_free()
		return
	_place(_frame)


## 第 `frame` 帧的落点：X = 单位x + frame − 60，Y = origin.y + 曲线[frame]。
func _place(frame: int) -> void:
	var step := clampi(frame, 0, FRAME_COUNT - 1)
	position = Vector2(
		_origin.x + ORIGIN_TO_UNIT_X - LEFT_SHIFT + float(step),
		_origin.y + float(Y_CURVE[step]))


## 探针用：当前帧序号（0..17，未播放时为 -1）。
func current_frame() -> int:
	return _frame if _playing else -1


## 探针用：第 frame 帧应当落在的位置（不依赖真实渲染）。
func frame_position(frame: int) -> Vector2:
	var step := clampi(frame, 0, FRAME_COUNT - 1)
	return Vector2(
		_origin.x + ORIGIN_TO_UNIT_X - LEFT_SHIFT + float(step),
		_origin.y + float(Y_CURVE[step]))
