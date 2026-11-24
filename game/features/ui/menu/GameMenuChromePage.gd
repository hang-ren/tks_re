class_name GameMenuChromePage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_sidebar_surface()
	_draw_tabs()
	_draw_roster()

func _draw_tabs() -> void:
	var labels := ["狀態", "技能", "物品", "裝備", "隊伍", "系統"]
	for j in 6:
		var selected := _state.page == j
		var rect := Rect2(209 + 72 * j, 6, 70, 34)
		draw_rect(rect, Color("#24404a") if selected else Color("#172830"))
		draw_rect(rect, Color("#65c4bd") if selected else Color("#45616a"), false, 1.0)
		if selected:
			draw_rect(Rect2(rect.position.x + 1, rect.end.y - 3, rect.size.x - 2, 2), Color("#d5b86e"))
		var label: String = labels[j]
		var width := MenuFont.text_width(label, 24) * MENU_TEXT_SCALE
		_text(label, rect.position.x + (rect.size.x - width) * 0.5,
			rect.position.y + 5, 16)

func _draw_roster() -> void:
	var party := GameState.party
	for row in mini(party.size(), 6):
		var member_id := int(party[row])
		var character := GameState.character(member_id)
		var name := GameData.character_name(member_id)
		var hp := int(character.get("hp", 0))
		var max_hp := maxi(1, int(character.get("max_hp", 1)))
		var mp := int(character.get("mp", 0))
		var max_mp := maxi(1, int(character.get("max_mp", 1)))
		var hp_color := _hpmp_color(hp, max_hp)
		var mp_color := _hpmp_color(mp, max_mp)
		var y := 79 * row
		var portrait := _portrait_frame(member_id)
		if row == _state.party_index:
			_blit(0, 7, y + 3)
			_blit(row + 1, 208, 42)
			_text(name, 80, y + 4, 19, 24, true)
			_text("生命", 80, y + 27, 20, 24, true)
			_text("内力", 80, y + 50, 21, 24, true)
			_text(str(hp), 128, y + 27, hp_color, 24, true)
			_text(str(mp), 128, y + 50, mp_color, 24, true)
			_blit(portrait, 7, y + 4)
		else:
			_text(name, 76, y + 8, 16)
			_text("生命", 80, y + 27, 16)
			_text("内力", 80, y + 50, 16)
			_text(str(hp), 128, y + 27, hp_color)
			_text(str(mp), 128, y + 50, mp_color)
			_blit(0, 3, y + 7, 10.0 / 32.0)
			_blit(portrait, 3, y + 8, 15.0 / 32.0)
