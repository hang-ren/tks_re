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
