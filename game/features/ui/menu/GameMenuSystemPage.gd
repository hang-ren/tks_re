class_name GameMenuSystemPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_page_surface(Color("#b18ac7"))
	_draw_system()

func _draw_system() -> void:
	_blit(42, 550, 200)
	_panel(84, 215, 57, 10)
	var bgm_on := GameState.get_switch(1) != 0
	var bgm_volume := clampi(GameState.get_var(1), 1, 5)
	var sfx_on := GameState.get_switch(2) != 0
	var sfx_volume := clampi(GameState.get_var(2), 1, 5)
	var audio_rows := [[100, bgm_volume, bgm_on], [165, sfx_volume, sfx_on]]

	# 原版顺序: 先画旋钮/滑块/按钮(不透明), 最后画半透明选项行覆盖其上
	for i in 2:
		var y := int(audio_rows[i][0])
		_blit(88 + int(audio_rows[i][1]), 340, y - 5)
		_blit(99, 440, y)
		_blit(100, 540, y)
	for i in 5:
		var y: int = 100 + 65 * i
		_panel(85, 240, y, 10)
		_panel(87, 240, y, 15)
		_blit(94 + i, 240, y)
	for i in 2:
		var y := int(audio_rows[i][0])
		var enabled := bool(audio_rows[i][2])
		_panel(86, 440 if enabled else 540, y + 3, 10)
