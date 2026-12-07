class_name GameMenuPetPage
extends GameMenuPage

const PET_CARD_RECT := Rect2(150, 116, 208, 128)
const PET_LIST_RECT := Rect2(158, 146, 192, 90)
const PET_LIST_TOP := 146.0
const PET_LIST_STEP := 30.0
const PET_ROW_HEIGHT := 28.0
const ACTIVE_RECT := Rect2(150, 252, 100, 28)
const UPGRADE_RECT := Rect2(258, 252, 100, 28)
const RELEASE_RECT := Rect2(150, 288, 100, 28)
const HEAL_RECT := Rect2(258, 288, 100, 28)
const SKILL_CARD_RECT := Rect2(150, 320, 208, 128)
const SKILL_LIST_RECT := Rect2(158, 352, 192, 92)
const SKILL_ROW_TOP := 352.0
const SKILL_ROW_STEP := 18.0
const STATS_CARD_RECT := Rect2(370, 116, 248, 120)
const EQUIPMENT_CARD_RECT := Rect2(370, 246, 248, 202)
const EQUIPMENT_ROW_TOP := 280.0
const EQUIPMENT_ROW_STEP := 46.0
const EQUIPMENT_BUTTON_X := 520.0
const EQUIPMENT_BUTTON_WIDTH := 72.0
const EQUIPMENT_UNEQUIP_X := 596.0
const SECTION_INSET := Vector2(12, 20)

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
	var list_top := EQUIPMENT_ROW_TOP
	if pos.y < list_top or pos.y >= list_top + EQUIPMENT_ROW_STEP * 3:
		return -1
	return int((pos.y - list_top) / EQUIPMENT_ROW_STEP)

static func equipment_unequip_at(pos: Vector2) -> int:
	var slot := equipment_slot_at(pos)
	if slot < 0 or pos.x < EQUIPMENT_UNEQUIP_X:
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
	_draw_flat_card(PET_CARD_RECT)
	_draw_flat_card(SKILL_CARD_RECT)
	_draw_flat_card(STATS_CARD_RECT)
	_draw_flat_card(EQUIPMENT_CARD_RECT)
	_text("宠 物", 153, 88, 16, 18)
	_text("兽元 %d" % GameState.get_counter(GameState.COUNTER_BEASTS),
		153, 107, 16, 10)
	_draw_flat_section_label("宠物栏", PET_CARD_RECT)
	_draw_flat_section_label("宠物技能", SKILL_CARD_RECT)
	_draw_flat_section_label("装备", EQUIPMENT_CARD_RECT)
	_draw_pet_rows(false)
	_draw_action_buttons(false)
	if pet.is_empty():
		_draw_empty_state(false)
		return
	_draw_stats(pet, false)
	_draw_skills(pet, false)
	_draw_equipment(pet, false)

func _draw_handpainted() -> void:
	var pet := _selected_pet()
	_paint_page("宠 物", "兽元 · %d" % GameState.get_counter(GameState.COUNTER_BEASTS),
		"seal_party")
	_paint_card(PET_CARD_RECT)
	_paint_card_label("宠物栏", PET_CARD_RECT, 52)
	_draw_pet_rows(true)
	_draw_action_buttons(true)
	_paint_card(SKILL_CARD_RECT)
	_paint_card_label("宠物技能", SKILL_CARD_RECT, 74)
	_paint_card(STATS_CARD_RECT)
	_paint_card(EQUIPMENT_CARD_RECT)
	_paint_card_label("装备", EQUIPMENT_CARD_RECT, 52)
	if pet.is_empty():
		_draw_empty_state(true)
		return
	_draw_stats(pet, true)
	_draw_skills(pet, true)
	_draw_equipment(pet, true)

func _draw_flat_card(rect: Rect2) -> void:
	draw_rect(rect, Color("#e7dfcf", 0.86))
	draw_rect(rect, Color("#857c69"), false, 1.0)

func _draw_flat_section_label(label: String, card: Rect2) -> void:
	_text(label, card.position.x + SECTION_INSET.x,
		card.position.y + SECTION_INSET.y, 16, 13)

func _paint_card_label(label: String, card: Rect2, width: float) -> void:
	_paint_section_label(label,
		card.position + SECTION_INSET, width)

func _draw_empty_state(handpainted: bool) -> void:
	if handpainted:
		_paint_text("尚未收服宠物", Vector2(382, 152), 14,
			HandpaintedUI.INK_SOFT, "title")
		_paint_text("在战斗中施展《万兽亲和》", Vector2(382, 174), 9,
			HandpaintedUI.INK_SOFT, "body")
		_paint_text("即可收服宠物", Vector2(382, 188), 9,
			HandpaintedUI.INK_SOFT, "body")
		_paint_text("选择宠物后查看技能", Vector2(162, 374), 10,
			HandpaintedUI.INK_SOFT, "body")
		_paint_text("未选择宠物", Vector2(382, 300), 10,
			HandpaintedUI.INK_SOFT, "body")
	else:
		_text("尚未收服宠物", 382, 152, 16, 14)
		_text("在战斗中施展《万兽亲和》", 382, 174, 16, 9)
		_text("即可收服宠物", 382, 188, 16, 9)
		_text("选择宠物后查看技能", 162, 374, 16, 10)
		_text("未选择宠物", 382, 300, 16, 10)

func _draw_pet_rows(handpainted: bool) -> void:
	for index in PetRoster.MAX_PETS:
		var row_y := PET_LIST_TOP + PET_LIST_STEP * index
		var row_center_y := row_y + PET_ROW_HEIGHT * 0.5
		var rect := Rect2(PET_LIST_RECT.position.x, row_y,
			PET_LIST_RECT.size.x, PET_ROW_HEIGHT)
		var pet: Dictionary = GameState.pets[index] if index < GameState.pets.size() else {}
		var selected := index == _state.pet_index and not pet.is_empty()
		if handpainted:
			if selected:
				_paint_asset("brush_selected_row",
					Rect2(156, row_y - 1, 196, 30), Color(1, 1, 1, 0.82))
			if pet.is_empty():
				_paint_row_text("空位", 166, row_center_y, 10,
					HandpaintedUI.INK_SOFT, "body")
				continue
			var active := int(pet["pet_uid"]) == GameState.active_pet_uid
			_paint_row_text(String(pet["display_name"]), 166, row_center_y,
				12, HandpaintedUI.INK, "title", selected)
			_paint_row_text("Lv.%d" % int(pet["level"]), 250, row_center_y,
				10, HandpaintedUI.INK_SOFT, "number", selected)
			if active:
				_paint_row_text("出战", 326, row_center_y, 9,
					HandpaintedUI.CINNABAR, "title", selected)
		else:
			draw_rect(rect, Color("#4e6555", 0.3) if selected else Color("#705b42", 0.13))
			if pet.is_empty():
				_text("空位", rect.position.x + 8, rect.position.y + 8, 16, 11)
				continue
			_text(String(pet["display_name"]), rect.position.x + 8,
				rect.position.y + 8, 2 if selected else 16, 12)
			_text("Lv.%d" % int(pet["level"]), rect.position.x + 92,
				rect.position.y + 8, 2 if selected else 16, 10)
			if int(pet["pet_uid"]) == GameState.active_pet_uid:
				_text("出战", rect.position.x + 164,
					rect.position.y + 8, 2, 9)

func _draw_action_buttons(handpainted: bool) -> void:
	var has_pet := _state.pet_index >= 0 and _state.pet_index < GameState.pets.size()
	var active := has_pet \
		and int(GameState.pets[_state.pet_index].get("pet_uid", -1)) \
			== GameState.active_pet_uid
	var labels := ["出战" if not active else "当前", "升级", "放生", "治疗"]
	var rects := [ACTIVE_RECT, UPGRADE_RECT, RELEASE_RECT, HEAL_RECT]
	for index in rects.size():
		var selected := _state.pet_action_focus == 0 and _state.pet_action_index == index
		if handpainted:
			if has_pet:
				_paint_paper_button(rects[index], labels[index], selected, 10)
			else:
				_paint_asset("shop_mode_idle", rects[index],
					Color(1, 1, 1, 0.45))
				_paint_centered_text(labels[index],
					rects[index].position + rects[index].size * 0.5, 10,
					Color("#A58C70"), "title")
		else:
			draw_rect(rects[index],
				Color("#637869") if selected and has_pet else Color("#c9b99b"))
			draw_rect(rects[index], Color("#655b4c"), false, 1.0)
			var label_width := MenuFont.text_width(labels[index], 10)
			_text(labels[index],
				rects[index].position.x + (rects[index].size.x - label_width) * 0.5,
				rects[index].position.y + 7,
				16 if has_pet else 1, 10)

func _draw_stats(pet: Dictionary, handpainted: bool) -> void:
	var stats := PetRoster.stats(pet)
	var title := "%s  Lv.%d" % [
		String(pet["display_name"]), int(pet["level"])]
	var hp_text := "生命 %d/%d" % [int(pet["hp"]), int(stats["max_hp"])]
	var mp_text := "内力 %d/%d" % [int(pet["mp"]), int(stats["max_mp"])]
	var stat_text := "攻 %d  防 %d  速 %d  移 %d" % [
		int(stats["atk"]), int(stats["def"]), int(stats["spd"]), int(stats["mov"])]
	if handpainted:
		_paint_text(title, Vector2(382, 138), 16, HandpaintedUI.INK,
			"title", true)
		_paint_text(GameData.character_name(int(pet["species_id"])),
			Vector2(382, 154), 9, HandpaintedUI.CINNABAR, "body")
		_paint_text(hp_text, Vector2(382, 174), 10,
			HandpaintedUI.INK_SOFT, "number")
		_paint_meter(Rect2(382, 182, 228, 6),
			float(int(pet["hp"])) / float(maxi(1, int(stats["max_hp"]))),
			HandpaintedUI.CINNABAR)
		_paint_text(mp_text, Vector2(382, 200), 10,
			HandpaintedUI.INK_SOFT, "number")
		_paint_meter(Rect2(382, 208, 228, 6),
			float(int(pet["mp"])) / float(maxi(1, int(stats["max_mp"]))),
			Color("#668C91"))
		_paint_text(stat_text, Vector2(382, 226), 10,
			HandpaintedUI.INK, "body")
	else:
		_text(title, 382, 124, 16, 14)
		_text(GameData.character_name(int(pet["species_id"])), 382, 142, 2, 9)
		_text(hp_text, 382, 166, 16, 10)
		draw_rect(Rect2(382, 174, 228, 4), Color("#b9aa8d"))
		_text(mp_text, 382, 184, 16, 10)
		draw_rect(Rect2(382, 200, 228, 4), Color("#b9aa8d"))
		_text(stat_text, 382, 216, 16, 10)

func _draw_skills(pet: Dictionary, handpainted: bool) -> void:
	var options := skill_options(pet)
	for index in options.size():
		var skill_id := options[index]
		var record := PetSkills.get_skill(skill_id)
		var learned: Array = pet.get("learned_skills", [])
		var cost := GameState.pet_skill_learn_cost(int(pet["pet_uid"]), skill_id)
		var detail := "已学" if learned.has(skill_id) else (
			"%d 兽元" % cost if cost >= 0 else "需先学两项通用技能")
		var row_y := SKILL_ROW_TOP + SKILL_ROW_STEP * index
		var row_center_y := row_y + 5.5
		var selected := _state.pet_action_focus == 1 and _state.pet_skill_row == index
		if handpainted:
			if selected:
				_paint_asset("brush_selected_row",
					Rect2(156, row_y - 2, 196, 15), Color(1, 1, 1, 0.82))
			_paint_row_text(String(record.get("name", "")), 162,
				row_center_y, 10, HandpaintedUI.INK, "body", selected)
			_paint_row_text(detail, 258, row_center_y, 9,
				HandpaintedUI.JADE if learned.has(skill_id) else HandpaintedUI.CINNABAR,
				"number", selected)
		else:
			if selected:
				draw_rect(Rect2(156, row_y - 2, 196, 15), Color("#b4a487"))
			_text(String(record.get("name", "")), 162, row_y + 1,
				2 if selected else 16, 10)
			_text(detail, 258, row_y + 1,
				2 if selected else 16, 9)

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
		var row_center_y := row_y + 20.0
		var action_label := _equipment_action_label(pet, slot)
		var selected := _state.pet_action_focus == 2 and _state.pet_equipment_slot == index
		if handpainted:
			if selected:
				_paint_asset("brush_selected_row",
					Rect2(376, row_y + 1, 236, 38), Color(1, 1, 1, 0.7))
			_paint_row_text(labels[index], 382, row_center_y, 10,
				HandpaintedUI.CINNABAR, "title", selected)
			_paint_row_text(item_name, 412, row_center_y, 10,
				HandpaintedUI.INK_SOFT if item_id < 0 else HandpaintedUI.INK,
				"body", selected)
			_paint_paper_button(
				Rect2(EQUIPMENT_BUTTON_X, row_y + 8,
					EQUIPMENT_BUTTON_WIDTH, 24),
				action_label, selected, 9)
			_paint_row_text("卸", 600, row_center_y, 9,
				HandpaintedUI.INK_SOFT, "title", selected)
		else:
			if selected:
				draw_rect(Rect2(376, row_y + 1, 236, 38), Color("#b4a487"))
			_text(labels[index], 382, row_y + 14, 2, 10)
			_text(item_name, 412, row_y + 14, 16, 10)
			_text(action_label, 522, row_y + 14, 16, 9)
			_text("卸", 600, row_y + 14, 2, 9)
	if handpainted:
		_paint_text("右键可卸下装备", Vector2(382, 426), 9,
			HandpaintedUI.INK_SOFT, "body")
		_paint_text("宠物装备可在饰品铺购买", Vector2(382, 440), 9,
			HandpaintedUI.INK_SOFT, "body")
	else:
		_text("右键可卸下装备", 382, 418, 16, 9)
		_text("宠物装备可在饰品铺购买", 382, 432, 16, 9)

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
	if current_tier >= 3:
		return "已满"
	return "无可用"

func _selected_pet() -> Dictionary:
	if _state.pet_index < 0 or _state.pet_index >= GameState.pets.size():
		return {}
	return GameState.pets[_state.pet_index]
