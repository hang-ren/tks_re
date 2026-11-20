class_name GameMenuSkillsPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_skills()

func _draw_skills() -> void:
	var character := _character()
	var rows := _learnable_skills(_state.skill_category, _state.skill_focus)
	_state.skill_row = clampi(_state.skill_row, 0, maxi(0, rows.size() - 1))
	_state.skill_scroll = clampi(_state.skill_scroll, 0, maxi(0, rows.size() - 10))
	_state.skill_scroll = mini(_state.skill_scroll, _state.skill_row)
	if _state.skill_row >= _state.skill_scroll + 10:
		_state.skill_scroll = _state.skill_row - 9

	_panel(16, 247, 67, 15)
	_panel(8, 209, 45, 10)
	_blit(7, 210, 50)
	_panel(11, 214, 55, 13)
	_panel(12, 220, 139, 15)
	_panel(13, 452, 303, 15)
	_panel(14, 335, 59, 15)

	for i in 4:
		if _state.skill_focus == i:
			_blit(20, 42 * i + 219, 98)
			_blit(58 + i, 42 * i + 220, 99)
		else:
			_blit(58 + i, 42 * i + 220, 99)
			_blit(17, 42 * i + 220, 99, 15.0 / 32.0)

	var slots: Array = character.get("skill_slots", [])
	for i in 6:
		if _state.skill_focus == i + 4:
			_blit(20, 443, 35 * i + 65)
		_blit(SKILL_SLOT_ICONS[i], 445, 35 * i + 65)
		var skill_id := int(slots[i]) if i < slots.size() else -1
		if skill_id >= 0:
			var slot_skill_type := int(GameData.skill(skill_id).get("type", 0))
			var color := 1 if slot_skill_type != GameState.skill_slot_type(i) else 16
			_panel(15, 485, 35 * i + 69, 10)
			_text(GameData.skill_name(skill_id), 486, 35 * i + 70, color)

	_text("技能点数", 235, 60, 16)
	_text("%6d" % int(character.get("jp", 0)), 331, 60, 16)

	var visible_rows := mini(10, maxi(0, rows.size() - _state.skill_scroll))
	for row in visible_rows:
		var entry: Array = rows[_state.skill_scroll + row]
		var skill_id := int(entry[0])
		var state := int(entry[1])
		var selected := _state.skill_scroll + row == _state.skill_row
		if selected:
			_blit(80, 228, 31 * row + 143, 15.0 / 32.0)
		var disabled := state == 30
		if _state.skill_focus < 4:
			disabled = int(_character().get("jp", 0)) \
				< GameState.learn_skill_cost(_member_id(), skill_id)
		var color := 2 if selected else 16
		# 组头（sub_count>0，如「武术技能」）在原版列表里固定用红色标题行
		if int(GameData.skill(skill_id).get("sub_count", -1)) > 0:
			color = 2
		if disabled:
			color = 1
		var name := GameData.skill_display_name(skill_id)
		if _state.skill_focus < 4:
			var cost := GameState.learn_skill_cost(_member_id(), skill_id)
			_text(_skill_name_field(name), 240, 31 * row + 145, color)
			_text_right(str(cost), 408, 31 * row + 145, color)
		else:
			_text(name, 240, 31 * row + 145, color)

	if _state.skill_scroll > 0:
		_blit(21, 390, 98)
	if _state.skill_scroll + 10 < rows.size():
		_blit(22, 410, 103)

	var desc_id := -1
	if _state.skill_row >= 0 and _state.skill_row < rows.size():
		desc_id = int(rows[_state.skill_row][0])
	if desc_id >= 0:
		var record := GameData.skill(desc_id)
		if not record.is_empty():
			MenuFont.draw_wrapped(self, GameData.skill_description(desc_id), 453, 305, 150, 16, MenuFont.palette(16), 452)
	if _state.pending_skill_id >= 0:
		_draw_skill_confirmation()

func _draw_skill_confirmation() -> void:
	var skill_id := _state.pending_skill_id
	var cost := GameState.learn_skill_cost(_member_id(), skill_id)
	_blit(158, 134, 184)
	MenuFont.draw_wrapped(self, "是否学习%s？　消耗%d点技能点数" % [
		GameData.skill_display_name(skill_id), cost,
	], 154, 201, 330, 16, MenuFont.palette(16), 235)
	_text("学习", 236, 252, 2 if _state.skill_confirm_choice == 0 else 16, 16)
	_text("取消", 340, 252, 2 if _state.skill_confirm_choice == 1 else 16, 16)

## 原版 sub_418C90：`wvsprintfA("%-10.10s%4d")` —— 名字按字节补空格到 10 字节，
## 消耗占 4 位紧跟其后（名字全/半角不同→消耗列随字节数浮动）。这里按字符近似补齐。
func _skill_name_field(name: String) -> String:
	var used := 0
	var out := ""
	for ch in name:
		var width := 1 if ch.unicode_at(0) < 0x80 else 2
		if used + width > 10:
			break
		out += ch
		used += width
	while used < 10:
		out += " "
		used += 1
	return out + " "
