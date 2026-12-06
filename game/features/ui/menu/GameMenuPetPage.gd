class_name GameMenuPetPage
extends GameMenuPage

const PET_LIST_RECT := Rect2(210, 130, 140, 150)
const PET_LIST_TOP := 137.0
const PET_LIST_STEP := 47.0
const PET_ROW_HEIGHT := 42.0
const ACTIVE_RECT := Rect2(210, 289, 44, 28)
const UPGRADE_RECT := Rect2(258, 289, 44, 28)
const RELEASE_RECT := Rect2(306, 289, 44, 28)
const HEAL_RECT := Rect2(210, 315, 44, 22)
const SKILL_LIST_RECT := Rect2(210, 342, 140, 96)
const SKILL_ROW_TOP := 351.0
const SKILL_ROW_STEP := 18.0
const EQUIPMENT_CARD_RECT := Rect2(358, 292, 267, 146)
const EQUIPMENT_ROW_TOP := 329.0
const EQUIPMENT_ROW_STEP := 34.0

func _draw() -> void:
	if _state == null:
		return
	_portrait_begin()
	if _sprites != null and _sprites.handpainted != null:
		_draw_handpainted()
	else:
		_draw_original_style()

static func pet_row_at(pos: Vector2) -> int:
	if pos.x < PET_LIST_RECT.position.x or pos.x > PET_LIST_RECT.end.x:
		return -1
	for index in PetRoster.MAX_PETS:
		var row := Rect2(PET_LIST_RECT.position.x, PET_LIST_TOP + PET_LIST_STEP * index,
			PET_LIST_RECT.size.x, PET_ROW_HEIGHT)
		if row.has_point(pos):
			return index
	return -1

static func action_at(pos: Vector2) -> int:
	if ACTIVE_RECT.has_point(pos):
		return 0
	if UPGRADE_RECT.has_point(pos):
		return 1
	if RELEASE_RECT.has_point(pos):
		return 2
	if HEAL_RECT.has_point(pos):
		return 3
	return -1

static func skill_row_at(pos: Vector2) -> int:
	if not SKILL_LIST_RECT.has_point(pos):
		return -1
	var row := int((pos.y - SKILL_ROW_TOP) / SKILL_ROW_STEP)
	return row if row >= 0 and row < 5 else -1

static func equipment_slot_at(pos: Vector2) -> int:
	if pos.x < EQUIPMENT_CARD_RECT.position.x or pos.x > EQUIPMENT_CARD_RECT.end.x:
		return -1
	if pos.y < EQUIPMENT_ROW_TOP or pos.y >= EQUIPMENT_ROW_TOP + EQUIPMENT_ROW_STEP * 3:
		return -1
	return int((pos.y - EQUIPMENT_ROW_TOP) / EQUIPMENT_ROW_STEP)

static func equipment_unequip_at(pos: Vector2) -> int:
	var slot := equipment_slot_at(pos)
	if slot < 0 or pos.x < 602:
		return -1
	return slot

static func skill_options(pet: Dictionary) -> Array[int]:
	if pet.is_empty():
		return []
	var options: Array[int] = PetSkills.universal_skill_ids()
	options.append(PetSkills.exclusive_skill_for_species(int(pet["species_id"])))
	return options

func _draw_original_style() -> void:
	var pet := _selected_pet()
	draw_rect(Rect2(210, 124, 140, 314), Color("#e7dfcf", 0.86))
	draw_rect(Rect2(358, 124, 267, 158), Color("#e7dfcf", 0.86))
	draw_rect(Rect2(358, 292, 267, 146), Color("#e7dfcf", 0.86))
	draw_rect(Rect2(210, 124, 140, 314), Color("#857c69"), false, 1.0)
	draw_rect(Rect2(358, 124, 267, 158), Color("#857c69"), false, 1.0)
	draw_rect(Rect2(358, 292, 267, 146), Color("#857c69"), false, 1.0)
	_text("宠物栏", 215, 98, 16, 16)
	_text("兽元 %d" % GameState.get_counter(GameState.COUNTER_BEASTS), 515, 98, 16, 16)
	_draw_pet_rows(false)
	_draw_action_buttons(false)
	if pet.is_empty():
		_text("尚未收服灵兽", 380, 166, 16, 16)
		return
	_draw_stats(pet, false)
	_draw_skills(pet, false)
	_draw_equipment(pet, false)

func _draw_handpainted() -> void:
	var pet := _selected_pet()
	_paint_page("灵兽", "兽元 · %d" % GameState.get_counter(GameState.COUNTER_BEASTS),
		"seal_party")
	_paint_card(Rect2(210, 124, 140, 314))
	_paint_card(Rect2(358, 124, 267, 158))
	_draw_pet_rows(true)
	_draw_action_buttons(true)
	if pet.is_empty():
		_paint_text("尚未收服灵兽", Vector2(380, 174), 13,
			HandpaintedUI.INK_SOFT, "body")
		return
	_draw_stats(pet, true)
	_paint_card(SKILL_LIST_RECT)
	_paint_section_label("灵兽技能", Vector2(215, 347), 90)
	_draw_skills(pet, true)
	_paint_card(EQUIPMENT_CARD_RECT)
	_paint_section_label("装备", Vector2(373, 309), 82)
	_draw_equipment(pet, true)

func _draw_pet_rows(handpainted: bool) -> void:
	for index in PetRoster.MAX_PETS:
		var rect := Rect2(PET_LIST_RECT.position.x + 4,
			PET_LIST_TOP + PET_LIST_STEP * index, PET_LIST_RECT.size.x - 8, PET_ROW_HEIGHT)
		var selected := index == _state.pet_index
		var pet: Dictionary = GameState.pets[index] if index < GameState.pets.size() else {}
		if handpainted:
			if selected:
				_paint_asset("shop_mode_selected", rect)
			if pet.is_empty():
				_paint_text("空位", rect.position + Vector2(7, 14), 10,
					HandpaintedUI.INK_SOFT, "body")
				continue
			var active := int(pet["pet_uid"]) == GameState.active_pet_uid
			_paint_text(String(pet["display_name"]),
				rect.position + Vector2(7, 4), 11,
				HandpaintedUI.GOLD_BRIGHT if selected else HandpaintedUI.INK,
				"title", selected)
			_paint_text("Lv.%d" % int(pet["level"]),
				rect.position + Vector2(7, 21), 9,
				HandpaintedUI.INK_SOFT, "number")
			_paint_text("出战" if active else "", rect.position + Vector2(92, 14), 8,
				HandpaintedUI.CINNABAR, "title")
		else:
			draw_rect(rect, Color("#4e6555", 0.3) if selected else Color("#705b42", 0.13))
			if pet.is_empty():
				_text("空位", rect.position.x + 7, rect.position.y + 12, 16, 12)
				continue
			_text(String(pet["display_name"]), rect.position.x + 7, rect.position.y + 5,
				2 if selected else 16, 11)
			_text("Lv.%d" % int(pet["level"]), rect.position.x + 7,
				rect.position.y + 23, 16, 10)
			if int(pet["pet_uid"]) == GameState.active_pet_uid:
				_text("出战", rect.position.x + 94, rect.position.y + 13, 2, 9)

func _draw_action_buttons(handpainted: bool) -> void:
	var active := int(GameState.pets[_state.pet_index].get("pet_uid", -1)) \
		== GameState.active_pet_uid if _state.pet_index < GameState.pets.size() else false
	var labels := ["出战" if not active else "当前", "升级", "放生", "治疗"]
	var rects := [ACTIVE_RECT, UPGRADE_RECT, RELEASE_RECT, HEAL_RECT]
	for index in rects.size():
		if handpainted:
			_paint_paper_button(rects[index], labels[index],
				_state.pet_action_focus == 0 and _state.pet_action_index == index, 10)
		else:
			var selected := _state.pet_action_focus == 0 and _state.pet_action_index == index
			draw_rect(rects[index], Color("#637869") if selected else Color("#c9b99b"))
			draw_rect(rects[index], Color("#655b4c"), false, 1.0)
			_text(labels[index], rects[index].position.x + 5,
				rects[index].position.y + 7, 16, 10)

func _draw_stats(pet: Dictionary, handpainted: bool) -> void:
	var stats := PetRoster.stats(pet)
	var title := "%s  Lv.%d" % [
		String(pet["display_name"]), int(pet["level"])]
	var hp_text := "生命 %d/%d" % [int(pet["hp"]), int(stats["max_hp"])]
	var mp_text := "内力 %d/%d" % [int(pet["mp"]), int(stats["max_mp"])]
	var stat_text := "攻 %d  防 %d  速 %d  移 %d" % [
		int(stats["atk"]), int(stats["def"]), int(stats["spd"]), int(stats["mov"])]
	if handpainted:
		_paint_text(title, Vector2(373, 145), 15, HandpaintedUI.INK, "title", true)
		_paint_text(GameData.character_name(int(pet["species_id"])),
			Vector2(373, 164), 9, HandpaintedUI.CINNABAR, "body")
		_paint_text(hp_text, Vector2(373, 190), 10, HandpaintedUI.INK_SOFT, "number")
		_paint_meter(Rect2(373, 204, 232, 5),
			float(int(pet["hp"])) / float(maxi(1, int(stats["max_hp"]))),
			HandpaintedUI.CINNABAR)
		_paint_text(mp_text, Vector2(373, 218), 10, HandpaintedUI.INK_SOFT, "number")
		_paint_meter(Rect2(373, 232, 232, 5),
			float(int(pet["mp"])) / float(maxi(1, int(stats["max_mp"]))),
			Color("#668C91"))
		_paint_text(stat_text, Vector2(373, 252), 9, HandpaintedUI.INK, "body")
	else:
		_text(title, 373, 143, 16, 14)
		_text(GameData.character_name(int(pet["species_id"])), 373, 163, 2, 10)
		_text(hp_text, 373, 185, 16, 11)
		_text(mp_text, 373, 205, 16, 11)
		_text(stat_text, 373, 237, 16, 11)

func _draw_skills(pet: Dictionary, handpainted: bool) -> void:
	var options := skill_options(pet)
	for index in options.size():
		var skill_id := options[index]
		var record := PetSkills.get_skill(skill_id)
		var learned: Array = pet.get("learned_skills", [])
		var cost := GameState.pet_skill_learn_cost(int(pet["pet_uid"]), skill_id)
		var detail := "已学" if learned.has(skill_id) else (
			"%d 兽元" % cost if cost >= 0 else "需先学两项通用技能")
		var y := SKILL_ROW_TOP + SKILL_ROW_STEP * index
		var selected := _state.pet_action_focus == 1 and _state.pet_skill_row == index
		if handpainted:
			if selected:
				_paint_asset("shop_mode_selected",
					Rect2(213, y - 3, 134, SKILL_ROW_STEP))
			_paint_text(String(record.get("name", "")), Vector2(218, y + 1), 8,
				HandpaintedUI.INK, "body")
			_paint_text(detail, Vector2(286, y + 1), 7,
				HandpaintedUI.JADE if learned.has(skill_id) else HandpaintedUI.CINNABAR,
				"number")
		else:
			if selected:
				draw_rect(Rect2(213, y - 2, 134, SKILL_ROW_STEP), Color("#b4a487"))
			_text(String(record.get("name", "")), 218, y, 16, 9)
			_text(detail, 287, y, 2, 8)

func _draw_equipment(pet: Dictionary, handpainted: bool) -> void:
	var labels := ["护腕", "护甲", "项圈"]
	var slots := PetEquipment.SLOTS
	var equipment: Dictionary = pet.get("equipment", {})
	for index in slots.size():
		var slot := String(slots[index])
		var item_id := int(equipment.get(slot, -1))
		var record := PetEquipment.item(item_id)
		var item_name := String(record.get("name", "未装备"))
		var row_y := EQUIPMENT_ROW_TOP + EQUIPMENT_ROW_STEP * index
		var action_label := _equipment_action_label(pet, slot)
		var selected := _state.pet_action_focus == 2 and _state.pet_equipment_slot == index
		if handpainted:
			if selected:
				_paint_asset("shop_mode_selected", Rect2(365, row_y - 2, 253, 28))
			_paint_text(labels[index], Vector2(370, row_y + 3), 9,
				HandpaintedUI.CINNABAR, "title")
			_paint_text(item_name, Vector2(410, row_y + 3), 9,
				HandpaintedUI.INK, "body")
			_paint_paper_button(Rect2(522, row_y, 74, 22), action_label, selected, 8)
			_paint_text("卸", Vector2(601, row_y + 3), 8,
				HandpaintedUI.INK_SOFT, "title")
		else:
			if selected:
				draw_rect(Rect2(365, row_y - 2, 253, 28), Color("#b4a487"))
			_text(labels[index], 370, row_y + 4, 2, 10)
			_text(item_name, 410, row_y + 4, 16, 9)
			_text(action_label, 526, row_y + 4, 16, 8)
			_text("卸", 603, row_y + 4, 2, 9)

func _equipment_action_label(pet: Dictionary, slot: String) -> String:
	var equipment: Dictionary = pet.get("equipment", {})
	var current_id := int(equipment.get(slot, -1))
	var current_tier := int(PetEquipment.item(current_id).get("tier", 0))
	for item_id in PetEquipment.item_ids():
		var item_record := PetEquipment.item(item_id)
		if String(item_record.get("slot", "")) == slot \
				and int(item_record.get("tier", 0)) > current_tier \
				and GameState.item_count(item_id) > 0:
			return "换上"
	if current_tier >= 2:
		return "已满"
	var next_tier := maxi(1, current_tier + 1)
	var next_id := PetEquipment.item_for_slot_tier(slot, next_tier)
	return "购入 %d" % int(PetEquipment.item(next_id).get("cost", 0))

func _selected_pet() -> Dictionary:
	if _state.pet_index < 0 or _state.pet_index >= GameState.pets.size():
		return {}
	return GameState.pets[_state.pet_index]
