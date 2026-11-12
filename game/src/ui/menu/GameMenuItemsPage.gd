class_name GameMenuItemsPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_items()

func _draw_items() -> void:
	_blit(25, 221, 48)
	_blit(33, 216, 85)
	_panel(26, 246, 428, 10)
	_blit(206, 450, 430)
	for i in 6:
		_blit(i + 27, 61 * i + 229, 54)

	var rows := _inventory_rows(_state.item_category)
	_state.item_row = clampi(_state.item_row, 0, maxi(0, rows.size() - 1))
	_state.item_scroll = clampi(_state.item_scroll, 0, maxi(0, rows.size() - 10))
	if _state.item_row < _state.item_scroll:
		_state.item_scroll = _state.item_row
	if _state.item_row >= _state.item_scroll + 10:
		_state.item_scroll = _state.item_row - 9

	for row in mini(10, maxi(0, rows.size() - _state.item_scroll)):
		var item_id := int(rows[_state.item_scroll + row])
		var selected := _state.item_scroll + row == _state.item_row
		var icon := int(GameData.item(item_id).get("icon", -1))
		if icon >= 0:
			_blit(icon + 130, 235, 31 * row + 105)
		if selected:
			_blit(81, 281, 31 * row + 103, 15.0 / 32.0)
		var color := 2 if selected else 16
		_text(GameData.item_name(item_id), 285, 31 * row + 105, color)
		_text("x%d" % int(GameState.item_count(item_id)), 405, 31 * row + 105, color)

	if _state.item_scroll > 0:
		_blit(21, 598, 48)
	if _state.item_scroll + 10 < rows.size():
		_blit(22, 618, 53)

	_text(str(GameState.money), 528, 440, 19)
	if _state.detail_item >= 0 and rows.has(_state.detail_item):
		var row_index := rows.find(_state.detail_item) - _state.item_scroll
		var base_y := 31 * row_index + 103
		var box_y := base_y + 31
		if box_y > 360:
			box_y = base_y - 139
		_blit(158, 252, box_y)
		# 原版详情框 372×113、行高 16，约 6 行；超出的文字按原版行为裁切。
		MenuFont.draw_wrapped(self, GameData.item_description(_state.detail_item), 262, box_y + 8, 350, 16, MenuFont.palette(16), box_y + 111)
		_draw_item_extra(box_y)

## 独立的「附加属性」格：放在原版描述框正下方，不与原版文本混排。
## 内容来自 GameData.item_extra_description（只列原版描述没写到的加成）。

func _draw_item_extra(box_y: float) -> void:
	var extra := GameData.item_extra_description(_state.detail_item)
	if extra.strip_edges().is_empty():
		return
	var lines := extra.split("\n", false)
	var text_h := lines.size() * 16
	# 与原版描述框同一张图（Mu 158），只取上部 16+text_h+16 高，
	# 保证边框、底色与原版完全一致；不足一个完整框高时不拉伸。
	var panel_h := mini(113.0, 16.0 + text_h + 16.0)
	var panel_y := box_y + 113
	if panel_y + panel_h > 452:
		panel_y = maxf(38.0, box_y - panel_h)
	var texture := _mu(158)
	if texture != null:
		var region := Rect2(0, 0, texture.get_width(), panel_h)
		self.draw_texture_rect_region(texture, Rect2(252 + _mu_offset(158).x, panel_y + _mu_offset(158).y, texture.get_width(), panel_h), region)
	MenuFont.draw(self, "附加属性", 262, panel_y + 3, 16, MenuFont.palette(19))
	MenuFont.draw_wrapped(self, extra, 262, panel_y + 19, 350, 16, MenuFont.palette(16), panel_y + 19 + text_h + 4)
