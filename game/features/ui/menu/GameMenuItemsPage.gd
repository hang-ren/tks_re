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
	_draw_category_tabs(["藥品", "道具", "武器", "防具", "飾品", "特殊"],
		_state.item_category, 229, 53)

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
		var color := 1 if _inventory_item_disabled(item_id) else (2 if selected else 16)
		_text(GameData.item_name(item_id), 285, 31 * row + 105, color)
		# 419458 的 "%-24.24s%3d" 数量段位于 285 + 24*12。
		_text("%3d" % int(GameState.item_count(item_id)), 573, 31 * row + 105, color)

	if _state.item_scroll > 0:
		_blit(21, 598, 48)
	if _state.item_scroll + 10 < rows.size():
		_blit(22, 618, 53)

	_text(str(GameState.money), 528, 440, 19)
	if _state.detail_item >= 0 and rows.has(_state.detail_item):
		var row_index := rows.find(_state.detail_item) - _state.item_scroll
		# 说明框只在目标行确实可见时画：右键说明常驻后，列表可能被滚走，
		# 越界行会把 Mu 158 面板画到列表外面（原版说明框永远贴着可见行）。
		if row_index >= 0 and row_index < mini(10, rows.size()):
			_draw_item_description(_state.detail_item, row_index, 103)
