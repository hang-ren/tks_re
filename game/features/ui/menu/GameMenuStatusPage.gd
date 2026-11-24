class_name GameMenuStatusPage
extends GameMenuPage

func _draw() -> void:
	if _state == null:
		return
	_draw_page_surface(Color("#54c7c0"))
	_draw_status()

func _draw_status() -> void:
	var character := _character()
	_panel(10, 460, 61, 15)
	_panel(8, 209, 45, 10)
	_panel(9, 214, 55, 13)
	_blit(7, 210, 50)

	var equipment: Array = character.get("equipment", [])
	for i in 4:
		_blit([62, 64, 66, 66][i], 450, 80 + 35 * i)
		var item_id := int(equipment[i]) if i < equipment.size() else -1
		if item_id > 0:
			_text(GameData.item_name(item_id), 480, 80 + 35 * i, 16)

	var slots: Array = character.get("skill_slots", [])
	for i in 6:
		_blit(SKILL_SLOT_ICONS[i], 450, 240 + 36 * i)
		var skill_id := int(slots[i]) if i < slots.size() else -1
		if skill_id >= 0:
			_text(GameData.skill_name(skill_id), 490, 36 * i + 247, 16)

	var hp := int(character.get("hp", 0))
	var max_hp := maxi(1, int(character.get("max_hp", 1)))
	var mp := int(character.get("mp", 0))
	var max_mp := maxi(1, int(character.get("max_mp", 1)))
	var rows := [
		["等级:", 60, str(int(character.get("level", 1)))],
		["生命:", 83, "%d/%d" % [hp, max_hp]],
		["内力:", 106, "%d/%d" % [mp, max_mp]],
		["经验:", 129, str(int(character.get("exp", 0)))],
		["升级:", 152, str(int(character.get("exp_next", 1)))],
	]
	for entry in rows:
		_text(String(entry[0]), 220, int(entry[1]), 21)
		_text(String(entry[2]), 280, int(entry[1]), 16)

	for i in 8:
		_text(String(STAT_LABELS[i][0]) + ":", 220, int(STAT_LABELS[i][1]), 20)
		_text(str(int(character.get(STAT_KEYS[i], 0))), 280, int(STAT_LABELS[i][1]), 16)
	_text("技能点数", 220, 428, 20)
	_text("%6d" % int(character.get("jp", 0)), 316, 428, 16)

	var raw: Array = GameData.warpc(_member_id()).get("_raw16", [])
	var shown := 0
	if raw.size() >= 51:
		for k in 8:
			var packed := int(raw[43 + k]) & 0xFFFF
			var icon_id := packed & 0xFF
			var flag := (packed >> 8) & 0xFF
			if icon_id == 0 or flag == 0:
				continue
			if shown < 4:
				_blit(icon_id + 241, 40 * shown + 280, 175)
			else:
				_blit(icon_id + 241, 40 * shown + 120, 210)
			shown += 1
