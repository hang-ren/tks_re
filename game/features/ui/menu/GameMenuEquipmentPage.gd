class_name GameMenuEquipmentPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_equip()

func _draw_equip() -> void:
	_portrait_begin()
	var character := _character()
	_panel(38, 465, 64, 15)
	_blit(34, 215, 48)
	_panel(35, 478, 55, 12)

	var equipment: Array = character.get("equipment", [])
	for i in 4:
		var frame: int = 2 * [0, 1, 2, 2][i] + 62
		if _state.equip_slot == i:
			_blit(83, 480, 39 * i + 58, 15.0 / 32.0)
		_portrait_blit(frame, 483, 39 * i + 60)
		var item_id := int(equipment[i]) if i < equipment.size() else -1
		_text("空" if item_id <= 0 else GameData.item_name(item_id), 512, 39 * i + 60, 1 if item_id <= 0 else 16)

	var category: int = [2, 3, 4, 4][clampi(_state.equip_slot, 0, 3)]
	var slot_index: int = _state.equip_slot if _state.equip_slot != 3 else 2
	_draw_category_tabs(["武器", "防具", "飾品"], slot_index, 230, 51,
		_state.hover_equip_tab)

	var rows := _equip_candidates(category)
	_state.equip_row = clampi(_state.equip_row, 0, maxi(0, rows.size() - 1))
	_state.equip_scroll = clampi(_state.equip_scroll, 0, maxi(0, rows.size() - 12))
	if _state.equip_row < _state.equip_scroll:
		_state.equip_scroll = _state.equip_row
	if _state.equip_row >= _state.equip_scroll + 12:
		_state.equip_scroll = _state.equip_row - 11

	for row in mini(12, maxi(0, rows.size() - _state.equip_scroll)):
		var item_id := int(rows[_state.equip_scroll + row])
		var selected := _state.equip_scroll + row == _state.equip_row
		var icon := int(GameData.item(item_id).get("icon", -1))
		if icon >= 0:
			_blit(icon + 130, 225, 31 * row + 85)
		if selected:
			_blit(82, 261, 31 * row + 83, 15.0 / 32.0)
		_text(GameData.item_name(item_id), 265, 31 * row + 85, 2 if selected else 16)

	if _state.equip_scroll > 0:
		_blit(21, 426, 42)
	if _state.equip_scroll + 12 < rows.size():
		_blit(22, 446, 47)

	var selected_index := _state.equip_row
	var selected_item := int(rows[selected_index]) \
		if selected_index >= 0 and selected_index < rows.size() else -1
	var current_id := int(equipment[clampi(_state.equip_slot, 0, 3)])
	for i in 8:
		# 422268：同件装备差值为零，无候选时也显示零。
		var delta := _item_stat(selected_item, i) - _item_stat(current_id, i) \
			if selected_item > 0 else 0
		_text(String(STAT_LABELS[i][0]) + ":", 486, 240 + 28 * i, 16)
		_text("%+d" % delta if delta != 0 else "0", 556, 240 + 28 * i, 16)
		if delta > 0:
			_blit(36, 610, 28 * i + 246)
		elif delta < 0:
			_blit(37, 610, 28 * i + 246)

	if _state.detail_item >= 0 and rows.has(_state.detail_item):
		var row_index := rows.find(_state.detail_item) - _state.equip_scroll
		# 同物品页：右键说明常驻后列表可能滚走，越界行不画 Mu 158 面板。
		if row_index >= 0 and row_index < mini(12, rows.size()):
			_draw_item_description(_state.detail_item, row_index, 83)
