class_name GameMenuSystemPage
extends GameMenuPage
## 系统页：sub_41A940 渲染 + sub_41FAAC(case 5) 交互。

## 两行音频选项的 y（sub_41A940：0x64=100 / 0xa5=165）。
const AUDIO_ROWS := [100, 165]
## 5 个系统选项行的 y（0x64 + 0x41*i = 100 + 65*i）。
const OPTION_ROWS := [100, 165, 230, 295, 360]

func _draw() -> void:
	if _state == null:
		return
	if _sprites != null and _sprites.handpainted != null:
		_draw_system_handpainted()
	else:
		_draw_system()

func _draw_system() -> void:
	# 开关/音量一律以 GameState 为准，绘制与点击读同一份状态，不另设显示用缺省值。
	var audio_rows := [
		[clampi(GameState.get_var(1), 1, 5), GameState.get_switch(1) != 0],
		[clampi(GameState.get_var(2), 1, 5), GameState.get_switch(2) != 0],
	]

	# 严格按 sub_41A940 L14-35 的顺序绘制：
	#   ① 两行音频控件（音量条 → 帧86 选中块 → ON/OFF 文字帧）
	#   ② 装饰帧 42、标题面板帧 84（半透明，会把 ① 压暗一点）
	#   ③ 5 条半透明选项行（帧85/87 + 图标 94..98）
	# 反过来的话按钮不被半透明面板覆盖 → 整片按钮全亮，与原版不符。
	for i in 2:
		var y: int = AUDIO_ROWS[i]
		# 帧 88+vol（89..93）是 5 档音量条，条内的亮格位置即档位。
		_blit(88 + int(audio_rows[i][0]), 340, y - 5)
		# 帧 86（65x29）是原版选中块，画在 ON 或 OFF 一侧。
		_panel(86, 440 if bool(audio_rows[i][1]) else 540, y + 3, 10)
		# 帧 99 = 「ON」、帧 100 = 「OFF」，都是 66x35，只有文字笔画不透明。
		_blit(99, 440, y)
		_blit(100, 540, y)
	_blit(42, 550, 200)
	_panel(84, 215, 57, 10)
	for i in 5:
		var y: int = OPTION_ROWS[i]
		_panel(85, 240, y, 10)
		_panel(87, 240, y, 15)
		# 手柄/键盘光标：系统页原本只有鼠标悬停时的 ON/OFF 选中块，
		# 这里给可操作的三个选项行补同一帧 86 的高亮。
		if i >= 2 and Rect2(240, y, 66, 35).has_point(_state.hover):
			_panel(86, 240, y + 3, 10)
		_blit(94 + i, 240, y)

func _draw_system_handpainted() -> void:
	_paint_page("系 统", "", "seal_party")
	var rows := [
		["音乐", clampi(GameState.get_var(1), 1, 5),
			GameState.get_switch(1) != 0],
		["音效", clampi(GameState.get_var(2), 1, 5),
			GameState.get_switch(2) != 0],
	]
	for i in 2:
		var y := 97.0 + 67.0 * i
		_paint_card(Rect2(150, y - 2, 460, 38))
		_paint_text(String(rows[i][0]), Vector2(166, y + 23), 14,
			HandpaintedUI.INK, "title", true)
		_paint_text("音量", Vector2(306, y + 23), 9,
			HandpaintedUI.INK_SOFT, "body")
		for volume in 5:
			var cell := Rect2(345 + 13 * volume, y + 10, 10, 17)
			draw_rect(cell, Color("#D8C6A2"))
			if volume < int(rows[i][1]):
				draw_rect(Rect2(cell.position + Vector2(1, 1),
					Vector2(cell.size.x - 2, cell.size.y - 2)),
					HandpaintedUI.CINNABAR)
			draw_rect(cell, Color("#5C4933"), false, 1.0)
		_paint_paper_button(Rect2(441, y + 4, 64, 25), "开",
			bool(rows[i][2]))
		_paint_paper_button(Rect2(541, y + 4, 64, 25), "关",
			not bool(rows[i][2]))

	var options := ["存 档", "读 取", "离 开"]
	for i in 3:
		var y := 229.0 + 65.0 * i
		var active := Rect2(240, y, 66, 35).has_point(_state.hover)
		_paint_paper_button(Rect2(240, y + 1, 66, 33), options[i],
			active)
	_paint_card(Rect2(430, 220, 180, 211))
	_paint_section_label("操作", Vector2(445, 242), 62)
	_paint_text("方向键  调整音量", Vector2(445, 272), 10,
		HandpaintedUI.INK_SOFT, "body")
	_paint_text("Enter   确认", Vector2(445, 294), 10,
		HandpaintedUI.INK_SOFT, "body")
	_paint_text("Esc     返回", Vector2(445, 316), 10,
		HandpaintedUI.INK_SOFT, "body")
	_paint_divider(Vector2(520, 336), 140, 0.55)
	_paint_text("音声设置会随存档保留", Vector2(445, 360), 9,
		HandpaintedUI.CINNABAR, "body")
