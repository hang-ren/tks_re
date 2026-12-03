class_name GameMenuPartyPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_party()

func _draw_party() -> void:
	_portrait_begin()
	if _state.team_tab == 0:
		_panel(42, 365, 210, 15)
		_panel(39, 210, 55, 15)
		_panel(40, 220, 94, 15)
		_panel(41, 430, 97, 15)
		_blit(49, 215, 56, 10.0 / 32.0)
		for i in 4:
			_text_frame_blit(50 + i, 60 * i + 215, 56)

		var members := _team_members()
		for i in 5:
			_blit(43, 420, 35 * i + 270, 15.0 / 32.0)
			if i < members.size():
				var member_id := int(members[i])
				_text(GameData.character_name(member_id), 425, 35 * i + 273, 16)
				_text("%3d" % int(GameState.character(member_id).get("level", 1)), 522, 35 * i + 273, 16)
			_blit(44, 560, 35 * i + 270, 15.0 / 32.0)
			_text_frame_blit(54, 560, 35 * i + 270)

		var wins := GameState.get_counter(GameState.COUNTER_WINS)
		var losses := GameState.get_counter(GameState.COUNTER_LOSSES)
		var kills := GameState.get_counter(GameState.COUNTER_KILLS)
		var left_stats := [["胜场数", 100, wins], ["败场数", 130, losses], ["杀敌数", 160, kills]]
		for entry in left_stats:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 230, int(entry[1]), 16)
		var tasks := [
			["完成任务", 250, _collection_percent(GameState.get_counter(GameState.COUNTER_QUEST))],
			["特殊物品", 280, _collection_percent(GameState.get_counter(GameState.COUNTER_SPECIAL))],
			["收纳灵魂", 400, GameState.get_counter(GameState.COUNTER_SOULS)],
			["收纳兽元", 430, GameState.get_counter(GameState.COUNTER_BEASTS)],
		]
		for entry in tasks:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 230, int(entry[1]), 16)

		var totals := [0, 0, 0, 0]
		for member_id in members:
			var character := GameState.character(int(member_id))
			totals[0] += int(character.get("wisdom", 0))
			totals[1] += int(character.get("benevolence", 0))
			totals[2] += int(character.get("courage", 0))
			totals[3] += int(character.get("medicine", 0))
		totals[0] = maxi(0, totals[0])
		totals[1] = maxi(0, totals[1])
		totals[2] = maxi(0, totals[2])
		totals[3] = mini(100, totals[3])
		var attrs := [["智慧", 110, totals[0]], ["仁德", 145, totals[1]], ["勇气", 180, totals[2]], ["医术", 215, totals[3]]]
		for entry in attrs:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 440, int(entry[1]), 16)
		return

	_panel(55, 290, 140, 15)
	_panel(39, 210, 55, 15)
	_panel(56, 217, 92, 15)
	for i in 4:
		if _state.team_tab == i:
			_blit(49, 60 * i + 215, 56, 10.0 / 32.0)
		_text_frame_blit(50 + i, 60 * i + 215, 56)

	if _state.team_tab == 3:
		var record := GameData.warpc(_member_id())
		var raw: Array = record.get("_raw16", [])
		var history_id := int(raw[262]) if raw.size() > 262 else 0
		if history_id == 0:
			history_id = 9050 + _member_id()
		var segments := GameData.display_segments(history_id, 16)
		var line_count := MenuFont.wrapped_line_count(segments, 340, 16)
		var visible_lines := 21
		_state.journal_scroll = clampi(_state.journal_scroll, 0,
			maxi(0, line_count - visible_lines))
		MenuFont.draw_wrapped_segments_window(self, segments, 237, 108, 340, 16,
			MenuFont.palette(16), _state.journal_scroll, visible_lines)
		if line_count > visible_lines:
			_text("%d/%d" % [_state.journal_scroll + 1,
				line_count - visible_lines + 1], 525, 60, 16)
		return

	var entries := _journal_entries(_state.team_tab)
	var pages := maxi(1, (entries.size() + 2) / 3)
	_state.journal_scroll = 0
	_state.journal_page = clampi(_state.journal_page, 0, pages - 1)
	for slot in 3:
		var index := _state.journal_page * 3 + slot
		if index >= entries.size():
			break
		var record: Dictionary = entries[index]
		var text_id := int(record.get("text_id", 0))
		MenuFont.draw_wrapped_segments(self, GameData.display_segments(text_id, 16), 237, [108, 225, 339][slot], 340, 16, MenuFont.palette(16), [210, 325, 452][slot])
	_blit(57, 250, 210)
	_blit(57, 250, 325)
	if _state.journal_page > 0:
		_blit(21, 460, 50)
	if _state.journal_page < pages - 1:
		_blit(22, 480, 55)
	if not entries.is_empty():
		_text("%3d/%3d" % [_state.journal_page + 1, pages], 525, 60, 16)
