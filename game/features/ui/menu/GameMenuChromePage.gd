class_name GameMenuChromePage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_sidebar_surface()
	_draw_tabs()
	_draw_roster()

func _draw_tabs() -> void:
	for j in 6:
		_blit(74 + j if _state.page == j else 68 + j, 209 + 72 * j, 6)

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
