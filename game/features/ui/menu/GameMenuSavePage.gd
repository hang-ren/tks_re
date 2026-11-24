class_name GameMenuSavePage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_save_page()

func _draw_save_page() -> void:
	if _sprites.save_background != null:
		self.draw_texture_rect(_sprites.save_background, Rect2(0, 0, 640, 480), false)
	_draw_page_surface(Color("#d4b06a"))
	_text("第%d页 共3页" % (_state.save_page + 1), 450, 10, 16)
	for row in 3:
		var slot := 3 * _state.save_page + row + 1
		var y := 150 * row
		_blit(273, 9, y + 40, 10.0 / 32.0)
		if GameState.has_save(slot):
			var summary := GameState.save_summary(slot)
			var data := _save_index(slot)
			var party: Array = data.get("party", [])
			for v in mini(6, party.size()):
				var member_id := int(party[v])
				if member_id < 0:
					break
				var frame := _portrait_frame(member_id)
				if frame >= 0:
					_blit(frame, 71 * v + 16, y + 46)
				var levels: Array = data.get("levels", [])
				var level := int(levels[v]) if v < levels.size() else 1
				_text("Lv%2d" % level, 71 * v + 16, y + 110, 20)
			var stamp := int(data.get("time", 0))
			var datetime := Time.get_datetime_dict_from_unix_time(stamp)
			_text("%02d年%02d月%02d日" % [datetime.get("year", 0) % 100, datetime.get("month", 1), datetime.get("day", 1)], 450, y + 50, 16)
			_text("%02d:%02d:%02d" % [datetime.get("hour", 0), datetime.get("minute", 0), datetime.get("second", 0)], 450, y + 80, 16)
			_blit(206, 300, y + 125)
			_text(str(int(data.get("gold", 0))), 390, y + 135, 16)
			_text(String(summary.get("scene", "")), 20, y + 135, 16)
		else:
			_text("0", 390, y + 135, 16)
		_text("存档", 460, y + 130, 16)
		_text("取消", 528, y + 130, 16)
	_blit(21, 613, 190)
	_blit(22, 613, 240)
