class_name GameMenuChromePage
extends GameMenuPage

const TAB_X := 192.0
const TAB_Y := 6.0
const TAB_STEP := 64.0
const TAB_WIDTH := 62.0
const TAB_HEIGHT := 32.0

func _draw() -> void:
	if _state == null:
		return
	if _sprites != null and _sprites.handpainted != null:
		_draw_handpainted_tabs()
		_draw_handpainted_roster(_state.party_index)
	else:
		_draw_tabs()
		_draw_roster()

func _draw_handpainted_tabs() -> void:
	var labels := ["状 态", "技 能", "物 品", "装 备", "队 伍", "宠 物", "系 统"]
	for index in labels.size():
		var selected := _state.page == index
		var rect := Rect2(TAB_X + TAB_STEP * index, TAB_Y,
			TAB_WIDTH, TAB_HEIGHT)
		_paint_nine("tab_selected" if selected else "tab_%d" % mini(index, 5),
			rect, 18)
		_paint_centered_text(labels[index],
			rect.position + Vector2(rect.size.x * 0.5, 17),
			12, HandpaintedUI.GOLD_BRIGHT if selected else HandpaintedUI.INK,
			"title")

func _draw_tabs() -> void:
	var labels := ["狀態", "技能", "物品", "裝備", "隊伍", "寵物", "系統"]
	for j in labels.size():
		var selected := _state.page == j
		var rect := Rect2(TAB_X + TAB_STEP * j, TAB_Y, TAB_WIDTH, TAB_HEIGHT)
		var tab_frame := mini(j, 5)
		var texture := _mu(74 + tab_frame if selected else 68 + tab_frame)
		if texture != null:
			draw_texture_rect_region(texture, rect, Rect2(2, 2, 4, 30))
		draw_rect(rect, Color("#7894a3") if selected else Color("#aaa9a2"), false, 1.0)
		var label: String = labels[j]
		var width := MenuFont.text_width(label, 24) * MENU_TEXT_SCALE
		_text(label, rect.position.x + (rect.size.x - width) * 0.5,
			rect.position.y + 5, 16)

func _draw_roster() -> void:
	_portrait_begin()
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
			_portrait_blit(portrait, 7, y + 4)
		else:
			_text(name, 76, y + 8, 16)
			_text("生命", 80, y + 27, 16)
			_text("内力", 80, y + 50, 16)
			_text(str(hp), 128, y + 27, hp_color)
			_text(str(mp), 128, y + 50, mp_color)
			_blit(0, 3, y + 7, 10.0 / 32.0)
			_portrait_blit(portrait, 3, y + 8, 15.0 / 32.0)
