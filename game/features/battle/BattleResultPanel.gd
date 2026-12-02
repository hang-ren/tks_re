class_name BattleResultPanel
extends Control
## 原版战斗结算页 = `lm.gxp` 背景 + 43B2D4（一次性绘制）/ 43B648（每帧重绘的
## 物品列表与页码）/ 43BFE8（战场之上的「获胜/战败」滑入 + 幕布）。
##
## 全部坐标都来自对 `game_restored.exe` 的原版反汇编（本文件顶部逐条标注地址），
## 不使用「看着差不多」的居中/等距近似。可静态确认的常量都是原值；只有两处属于
## 明确近似，并在对应位置写明：
##   1) 文字字体：原版是 FONT9696 位图字体，43B2D4 用 `44AF7C(ctx,2,0x18,…)` =
##      FTYPE2@24，43B648 的物品数量/页码用 `44AF7C(ctx,4,0x10,…)` = FTYPE4@16；
##      重制版已改为 `BattleBitmapFont`（原生 24/16px + 原版投影），不再用系统黑体。
##   2) 原版结算页文字颜色来自运行时调色板 `[0xa2c528]`（44B028 的 0x10 号索引），
##      该表由 451F08 在 DirectDraw 初始化时生成，无法静态读出色值；这里取接近
##      lm.png 中「獲得物品」白字的 0.96 白。

## 43B2D4：队伍行（每行一个单位）
##   portrait 4544EC(0x951934, 0x58, 42*i+0x4f, 2*portrait+1, dst, -1)
##   exp      44E8E0(0x95193c, 0xfd, 42*i+0x5a, dst, "%d", 9D6F20[i])   ← 右对齐
##   jp       44E8E0(0x95193c, 0x17b, 42*i+0x5a, dst, "%d", 9D6F38[i])  ← 右对齐
const PORTRAIT_X := 88.0
const ROW_Y0 := 79.0
const ROW_PITCH := 42.0
const EXP_RIGHT := 253.0
const JP_RIGHT := 379.0
## 数字框顶部相对行首的偏移：0x5a - 0x4f = 11。
const NUMBER_DY := 11.0
## 43BFE8 循环里的升级闪烁：4544EC(0x951938, 0x31, 42*i+0x62, 9D6F6A, dst, -1)，
## 9D6F6A 是 wm.JVG 块14（41×15 的「Lv Up」）。每 60ms 帧切换一次显隐。
const LVUP_X := 49.0
const LVUP_DY := 19.0
## 43B2D4 末尾：44E8E0(0x95193c, 0x23b, 0x137, dst, "%d", 9D6F1C) 金钱。
const MONEY_RIGHT := 571.0
const MONEY_Y := 311.0
## 43B648：物品列表，每页 7 行；行首 y 从 0x4b(75) 起，行距 0x1f(31)。
##   icon  4544EC(0x755af4=Mu.JVG, 0x1a3, y, item.icon, dst, -1)
##   name  44E49C(0x95193c, 4067E8(item.name_id), 0x1b9, y+6, dst, 0)
##   count 44E8E0(0x95193c, 0x241, y+0xe, dst, "%d", item.count)  ← 右对齐
const ITEM_ROWS := 7
const ITEM_ICON_X := 419.0
const ITEM_NAME_X := 441.0
const ITEM_QTY_RIGHT := 577.0
const ITEM_Y0 := 75.0
const ITEM_PITCH := 31.0
const ITEM_NAME_DY := 6.0
const ITEM_QTY_DY := 14.0
## 43B648 末尾：页数 > 1 时 44E8A8(0x95193c, 0x229, 0x3c, dst, "%d/%d", 页+1, 页数)。
const PAGE_X := 553.0
const PAGE_Y := 60.0
## 43BFE8：标题两字的**绝对**落点。滑入 11 帧（每帧 60ms、每帧 28px）：
##   x0 = 28*f - 0x92(146)   → f=10 时 134
##   x1 = 0x28c(652) - 28*f  → f=10 时 372
## y 固定 0x9f(159)；彩色帧 454D24(..., alpha=0x1c=28/32)，投影帧 458020 与彩色帧
## **同原点**（投影偏移烘在帧内容里，不要再加 -6/-6）。
const TITLE_Y := 159.0
const TITLE_X0 := 134.0
const TITLE_X1 := 372.0
const TITLE_ALPHA := 28.0 / 32.0
const TITLE_SLIDE_FRAMES := 11
const TITLE_FRAME_SECONDS := 0.06
const TITLE_SHADOW_OFFSET := Vector2.ZERO
## 43BFE8 的幕布：**不是整面淡入**，而是战场上下两条纯色带逐帧收拢。
##   0x43c216 `CMP word[EBP-0x2],0x7; JGE` → f<7 走「每帧变高」，f>=7 走「固定高度」
##   f<7：顶带 `452658(&rect,0,0,0x280,f*6)`（0x43c22b 的 `LEA EDX,[EDX+EDX*2]` + `ADD EDX,EDX`
##        = f*6）；底带 `452658(&rect,0,0x1e0-f*12,0x280,f*12)`（0x43c2a4 的 `0x1e0-f*12`）
##   f>=7：顶带 `452658(&rect,0,0,0x280,0x2a)`、底带 `452658(&rect,0,0x18c,0x280,0x54)`
##   填色走 0x44f4c4（`IDirectDrawSurface::Blt` + `DDBLT_COLORFILL|DDBLT_WAIT`，
##   dwFillColor = 第 6 个参数）：
##     胜利 0x43c059 `MOV word[EBP-0xa],0` → 纯黑；
##     战败 0x43c095 `MOV DX,word[0xa2c530]` → 451FA0 用 451F08(0x80,0,0) 建的表项
##       （0x451fd8 `PUSH 0x80; PUSH 0; PUSH 0`）→ RGB(128,0,0)，16 位面量化后仍是 128。
##       **没有幕布素材块**：填色是 DirectDraw 纯色填充，所以用 ColorRect，不用 wm 图块。
##   录像实测（640x480 游戏坐标）：576.08s 起 6 步长到 41/82 px，576.48s 后一直停在
##   42/84 直到 578.72s 硬切回大地图，全程中间战场可见、**从不全屏**。
##   层次：原版每帧先画标题（0x43c14d/0x43c1b8）再画幕布（0x43c236/0x43c2aa），但两者
##   矩形永远不相交（标题 y=159..~306，幕布 0..42 / 396..480），所以场景里把
##   幕布带放在 TitleRow **之前**（画在标题下面），标题永远可见。
const CURTAIN_TOP_STEP := 6.0
const CURTAIN_BOTTOM_STEP := 12.0
const CURTAIN_TOP_FINAL := 42.0
const CURTAIN_BOTTOM_FINAL := 84.0
const CURTAIN_TOP_FINAL_Y := 0.0
## 0x43c2bb `PUSH 0x18c`：底带固定上沿 396。
const CURTAIN_BOTTOM_FINAL_Y := 396.0
const CURTAIN_COLOR_WIN := Color(0, 0, 0, 1)
const CURTAIN_COLOR_LOSE := Color8(128, 0, 0)

## 战斗结算页文字的原版位图字体（FONT9696 + 1px 黑投影）。
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")
## 43B324/43B6F6 `44B028(0x10=16)` → FCOLOR17 米白；43B75B `44B028(0x13=19)` →
## FCOLOR20 纯黄（物品数量）；43B7B5 `44B028(0x12=18)` → FCOLOR19 纯红（页码）。
const COLOR_TEXT := 16
const COLOR_COUNT := 19
const COLOR_PAGE := 18

var waiting := false
var confirmed := false
var _wait_generation := 0

@onready var title_row: Control = %TitleRow
@onready var background: TextureRect = %Background
@onready var rows_root: Control = %Rows
@onready var items_root: Control = %Items
@onready var money_label: Label = %Money
@onready var page_label: Label = %Page
@onready var curtain_top: ColorRect = %CurtainTop
@onready var curtain_bottom: ColorRect = %CurtainBottom

var _drops: Array = []
var _page := 0
var _page_count := 1
var _blink_accum := 0.0
var _blink_visible := true

func configure(font: Font) -> void:
	background.texture = Assets.load_texture("gxp/lm.png")
	# Exp / JP / 金钱 / 物品名：43B2D4 与 43B648 的 `CALL 0x44AF7C` 都是
	# FTYPE2@24 + 投影，颜色 `44B028(16)` = FCOLOR17 米白。
	for row in rows_root.get_children():
		BATTLE_FONT.apply(row.get_node("Exp"), &"text24", BATTLE_FONT.palette(COLOR_TEXT))
		BATTLE_FONT.apply(row.get_node("Jp"), &"text24", BATTLE_FONT.palette(COLOR_TEXT))
	for item in items_root.get_children():
		BATTLE_FONT.apply(item.get_node("Name"), &"text24",
			BATTLE_FONT.palette(COLOR_TEXT))
		# 物品数量 43B788 `44E8E0(...)` 的 ctx 是 FTYPE4@16（half=0/wrap=0 →
		# ASCII 步进 16），颜色 `44B028(19)` = FCOLOR20 黄。
		BATTLE_FONT.apply(item.get_node("Count"), &"digit16",
			BATTLE_FONT.palette(COLOR_COUNT), 16)
	BATTLE_FONT.apply(money_label, &"text24", BATTLE_FONT.palette(COLOR_TEXT))
	# 页码 43B7EE 沿用同一 FTYPE4@16 ctx，颜色 43B7B5 `44B028(18)` = FCOLOR19 红。
	BATTLE_FONT.apply(page_label, &"digit16", BATTLE_FONT.palette(COLOR_PAGE), 16)
	_clear_page()

## 43BFE8：结算标题在**战场画面之上**滑入。lm.gxp 结算页此时还没有出现。
## 标题阶段就打开等待（原版 43BFE8 的循环每帧都检查确认键，可提前跳过开场）。
func play_title_intro(block: int) -> void:
	_wait_generation += 1
	var generation := _wait_generation
	visible = true
	confirmed = false
	waiting = true
	_clear_page()
	background.visible = false
	rows_root.visible = false
	items_root.visible = false
	money_label.visible = false
	page_label.visible = false
	title_row.visible = true
	_place_title(block)
	# 幕布颜色随块号：块12「获胜」= 黑，块13「战败」= 深红（见顶部常量注释）。
	var curtain_color := CURTAIN_COLOR_LOSE if block == 13 else CURTAIN_COLOR_WIN
	curtain_top.color = curtain_color
	curtain_bottom.color = curtain_color
	# 同一帧 f 同时决定标题 x 与幕布高度（43BFE8 每帧先画标题、再画幕布）。
	_set_curtain(0)
	for frame_index in TITLE_SLIDE_FRAMES:
		var step := float(frame_index)
		_set_title_x(28.0 * step - 146.0, 652.0 - 28.0 * step)
		_set_curtain(frame_index)
		if frame_index < TITLE_SLIDE_FRAMES - 1:
			await get_tree().create_timer(TITLE_FRAME_SECONDS).timeout
			# 旧开场被新的 begin_result/play_title_intro 作废后立即退出，
			# 不能继续改新面板的可见性（bug078 的「旧结算不能影响新结算」）。
			if generation != _wait_generation:
				return

## 按帧号 f 设置上下幕布带（`43BFE8` 0x43c216..0x43c2eb）：
##   f=0 不画（0x43c20a `CMP word[EBP-0x2],0x0; JZ` 直接跳到帧尾）；
##   f=1..6 顶带 6f、底带 12f（底带上沿 = 480−12f）；
##   f>=7 固定顶 42 / 底 84（上沿 396），之后一直保持到切场景。
func _set_curtain(frame_index: int) -> void:
	if frame_index <= 0:
		curtain_top.visible = false
		curtain_bottom.visible = false
		return
	var top_h := minf(float(frame_index) * CURTAIN_TOP_STEP, CURTAIN_TOP_FINAL)
	var bottom_h := minf(float(frame_index) * CURTAIN_BOTTOM_STEP, CURTAIN_BOTTOM_FINAL)
	curtain_top.visible = true
	curtain_bottom.visible = true
	curtain_top.position = Vector2(0.0, CURTAIN_TOP_FINAL_Y)
	curtain_top.size = Vector2(640.0, top_h)
	curtain_bottom.position = Vector2(0.0, 480.0 - bottom_h)
	curtain_bottom.size = Vector2(640.0, bottom_h)

func _set_curtain_visible(showing: bool) -> void:
	if not showing:
		curtain_top.visible = false
		curtain_bottom.visible = false

## 标题之后：只有胜利才切到 lm.gxp 结算页（0x43c31f `CMP word[EBP+0x8],0x1` 才调
## `FUN_0043b7fc`）。43B7FC 每帧只画 43B2D4/43B648，**不再画幕布**（该函数里没有
## 0x452658/0x44f4c4 的调色填充），所以这里把幕布带直接撤掉，是硬切而不是淡入淡出。
## 页面的所有元素在 43B7FC 里是**一次画完**的，没有逐行淡入，故这里也不淡入。
func enter_page(rows: Array, money: int, drops: Array) -> void:
	var generation := _wait_generation
	# 43BFE8 在进入 43B7FC 前已经把标题阶段的那次确认消费掉；结算页必须重新
	# 等待自己的确认，不能沿用标题阶段的 confirmed。
	confirmed = false
	waiting = true
	_set_curtain_visible(false)
	title_row.visible = false
	background.visible = true
	rows_root.visible = true
	items_root.visible = true
	money_label.visible = true
	_show_rows(rows)
	money_label.text = "%d" % money
	_drops = drops.duplicate(true)
	_page = 0
	_page_count = maxi(1, int(ceil(float(_drops.size()) / float(ITEM_ROWS))))
	_refresh_items()
	await get_tree().process_frame
	if generation != _wait_generation:
		return

func begin_result() -> void:
	_wait_generation += 1
	visible = true
	confirmed = false
	waiting = true
	background.visible = true
	rows_root.visible = true
	items_root.visible = true
	money_label.visible = true
	title_row.visible = false
	_set_curtain_visible(false)
	_clear_page()

## 兼容旧探针（tests/bug078_battle_reentry_probe.gd 只用它确认协程能返回）。
## 原版的页面内容由 show_page/enter_page 提供；这里保持空页。
func show_lines(_block: int, _experience: Array, _drops: Array, _lines: Array) -> void:
	begin_result()

## hide_on_finish=false 用于 43BFE8 的标题阶段：确认后仍保留标题/幕布，
## 让调用方进入 43B7FC 结算页；结算页自己的等待仍使用默认隐藏。
func wait_for_confirmation(wait_limit: float = -1.0, hide_on_finish: bool = true) -> void:
	var generation := _wait_generation
	var waited := 0.0
	while generation == _wait_generation and not confirmed:
		if wait_limit > 0.0 and waited >= wait_limit:
			break
		await get_tree().process_frame
		waited += get_process_delta_time()
	if generation != _wait_generation:
		return
	if hide_on_finish:
		waiting = false
		visible = false

func cancel_wait() -> void:
	_wait_generation += 1
	confirmed = true
	waiting = false
	visible = false

func reset() -> void:
	cancel_wait()

## 43B7FC 的翻页：PgUp/PgDn（原版 0x21/0x22 键）与滚轮。返回 true 表示已消费。
func handle_page_key(event: InputEvent) -> bool:
	if not waiting or _page_count <= 1:
		return false
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return false
	var key := (event as InputEventKey).keycode
	if key == KEY_PAGEUP:
		_turn_page(-1)
		get_viewport().set_input_as_handled()
		return true
	if key == KEY_PAGEDOWN:
		_turn_page(1)
		get_viewport().set_input_as_handled()
		return true
	return false

## 原版是「按键/点击继续」：任意鼠标键、任意键盘键、任意手柄键都算确认。
func _gui_input(event: InputEvent) -> void:
	if not waiting:
		return
	if event is InputEventMouseButton and event.pressed:
		var button := (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			_turn_page(-1)
			accept_event()
			return
		if button == MOUSE_BUTTON_WHEEL_DOWN:
			_turn_page(1)
			accept_event()
			return
		confirmed = true
		accept_event()
	elif event is InputEventKey and event.pressed and not event.echo:
		confirmed = true
		accept_event()
	elif event is InputEventJoypadButton and event.pressed:
		confirmed = true
		accept_event()
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		confirmed = true
		accept_event()

## 升级闪烁（原版 43BFE8 的 bVar1 隔帧画 wm 块14）。
func _process(delta: float) -> void:
	if not waiting or not visible or not rows_root.visible:
		return
	_blink_accum += delta
	if _blink_accum < 0.06:
		return
	_blink_accum = 0.0
	_blink_visible = not _blink_visible
	for row in rows_root.get_children():
		var lvup: TextureRect = row.get_node("LvUp")
		lvup.visible = _blink_visible and lvup.texture != null

func _show_rows(rows: Array) -> void:
	for index in rows_root.get_child_count():
		var row_node: Control = rows_root.get_node("Row%d" % index)
		var portrait: TextureRect = row_node.get_node("Portrait")
		var exp_label: Label = row_node.get_node("Exp")
		var jp_label: Label = row_node.get_node("Jp")
		var lvup: TextureRect = row_node.get_node("LvUp")
		portrait.texture = null
		exp_label.text = ""
		jp_label.text = ""
		lvup.texture = null
		lvup.visible = false
	for entry: Dictionary in rows:
		var slot := int(entry.get("slot", -1))
		if slot < 0 or slot >= rows_root.get_child_count():
			continue
		var row_node: Control = rows_root.get_node("Row%d" % slot)
		var portrait: TextureRect = row_node.get_node("Portrait")
		portrait.texture = _face_texture(int(entry.get("portrait", -1)))
		(row_node.get_node("Exp") as Label).text = "%d" % int(entry.get("exp", 0))
		(row_node.get_node("Jp") as Label).text = "%d" % int(entry.get("jp", 0))
		if bool(entry.get("leveled", false)):
			var lvup: TextureRect = row_node.get_node("LvUp")
			lvup.texture = Assets.load_texture("jvg/wm/b014/f0000.png")
			lvup.visible = true

## Fa.JVG：2*portrait = 70×70 大头像，2*portrait+1 = 35×35 小头像（43B2D4 取 +1）。
func _face_texture(portrait: int) -> Texture2D:
	if portrait < 0:
		return null
	var manifest: Dictionary = Assets.load_json("jvg/Fa/manifest.json")
	var blocks: Array = manifest.get("blocks", [])
	var block := portrait * 2 + 1
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frames.is_empty():
		return null
	var png := String(frames[0].get("png", ""))
	if png.is_empty():
		return null
	return Assets.load_texture("jvg/Fa/" + png)

func _refresh_items() -> void:
	for index in ITEM_ROWS:
		var row_node: Control = items_root.get_node("Item%d" % index)
		var icon: TextureRect = row_node.get_node("Icon")
		var name_label: Label = row_node.get_node("Name")
		var count_label: Label = row_node.get_node("Count")
		var drop_index := _page * ITEM_ROWS + index
		if drop_index >= _drops.size():
			icon.texture = null
			name_label.text = ""
			count_label.text = ""
			continue
		var entry: Dictionary = _drops[drop_index]
		var item_id := int(entry.get("item_id", -1))
		# 43B648 的帧号 = 物品记录里的图标字（运行时 = 原值 +130，见
		# item_editor 字段说明与菜单 _blit(icon+130) 的同源用法）。
		var icon_value := int(GameData.item(item_id).get("icon", -1))
		icon.texture = null if icon_value < 0 else GameData.item_icon_texture(icon_value)
		name_label.text = GameData.item_name(item_id)
		count_label.text = "%d" % int(entry.get("count", 1))
	page_label.visible = _page_count > 1
	page_label.text = "%d/%d" % [_page + 1, _page_count]

func _turn_page(direction: int) -> void:
	if _page_count <= 1:
		return
	_page = clampi(_page + direction, 0, _page_count - 1)
	_refresh_items()

func _clear_page() -> void:
	for row in rows_root.get_children():
		(row.get_node("Portrait") as TextureRect).texture = null
		(row.get_node("Exp") as Label).text = ""
		(row.get_node("Jp") as Label).text = ""
		var lvup: TextureRect = row.get_node("LvUp")
		lvup.texture = null
		lvup.visible = false
	for item in items_root.get_children():
		(item.get_node("Icon") as TextureRect).texture = null
		(item.get_node("Name") as Label).text = ""
		(item.get_node("Count") as Label).text = ""
	money_label.text = ""
	page_label.text = ""
	page_label.visible = false
	_drops = []
	_page = 0
	_page_count = 1

## 标题：wm 块 12 =「获胜」、块 13 =「战败」，每字 = 彩色帧(偶) + 投影帧(奇)。
func _place_title(block: int) -> void:
	for index in 2:
		var shadow_rect: TextureRect = title_row.get_node("G%dShadow" % index)
		var color_rect: TextureRect = title_row.get_node("G%dColor" % index)
		shadow_rect.visible = false
		color_rect.visible = false
		shadow_rect.texture = null
		color_rect.texture = null
	var glyphs := _title_glyph_pairs(block)
	for index in glyphs.size():
		var glyph: Dictionary = glyphs[index]
		var color: Texture2D = glyph["color"]
		var shadow: Texture2D = glyph["shadow"]
		var shadow_rect: TextureRect = title_row.get_node("G%dShadow" % index)
		var color_rect: TextureRect = title_row.get_node("G%dColor" % index)
		if shadow != null:
			shadow_rect.texture = shadow
			shadow_rect.size = Vector2(shadow.get_width(), shadow.get_height())
			shadow_rect.position = TITLE_SHADOW_OFFSET
			shadow_rect.modulate.a = 1.0
			shadow_rect.visible = true
		color_rect.texture = color
		color_rect.size = Vector2(color.get_width(), color.get_height())
		color_rect.modulate.a = TITLE_ALPHA
		color_rect.visible = true
	# 先放到滑入的起始位置，随后由 play_title_intro 逐帧推进。
	_set_title_x(-146.0, 652.0)

func _set_title_x(x0: float, x1: float) -> void:
	var positions := [x0, x1]
	for index in 2:
		var shadow_rect: TextureRect = title_row.get_node("G%dShadow" % index)
		var color_rect: TextureRect = title_row.get_node("G%dColor" % index)
		var position := Vector2(float(positions[index]), TITLE_Y)
		color_rect.position = position
		shadow_rect.position = position + TITLE_SHADOW_OFFSET

func _title_glyph_pairs(block: int) -> Array:
	var result: Array = []
	for index in 2:
		var color := _title_texture(block, index * 2)
		if color == null:
			break
		result.append({"color": color, "shadow": _title_texture(block, index * 2 + 1)})
	return result

func _title_texture(block: int, frame: int) -> Texture2D:
	var manifest: Dictionary = Assets.load_json("jvg/wm/manifest.json")
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	var png := String(frames[frame].get("png", ""))
	if png.is_empty():
		return null
	return Assets.load_texture("jvg/wm/" + png)
