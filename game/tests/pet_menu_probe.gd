extends Node

const MENU_SCENE := preload("res://features/ui/GameMenu.tscn")

var checks := 0
var errors: Array[String] = []
var menu: GameMenu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("pet_menu_probe requires isolated saves")
		get_tree().quit(2)
		return
	GameState.reset_new_game()
	GameState.counters[GameState.COUNTER_BEASTS] = 500
	GameState.money = 5000
	var pet := GameState.add_pet(140, 167, 6, "青岚")
	menu = MENU_SCENE.instantiate()
	add_child(menu)
	for frame in 5:
		await get_tree().process_frame
	menu.open("pets")
	await get_tree().process_frame
	_check("pet_page_key_is_registered", GameMenu.PAGE_KEYS[5], "pets")
	_check("system_page_moved_to_index_six", GameMenu.PAGE_KEYS[6], "system")
	_check("pet_tab_hit_region", menu._tab_at(Vector2(543, 20)), 5)
	_check("system_tab_hit_region", menu._tab_at(Vector2(607, 20)), 6)
	_check("open_pet_page_selects_index_five", menu._page, 5)
	_check("pet_page_scene_is_visible", menu._pages.get_child(5).visible)
	_check("pet_page_displays_current_pet", menu._pages.get_child(5) is GameMenuPetPage)
	pet["hp"] = 1
	GameState.add_item(101, 1)
	menu._on_pet_click(GameMenuPetPage.HEAL_RECT.get_center())
	_check("pet_heal_opens_item_page", menu._page, 2)
	_check("pet_heal_sets_target", menu._state.pet_item_target_uid, int(pet["pet_uid"]))
	menu._on_item_click(Vector2(285, 105))
	_check("pet_heal_opens_confirmation", menu._confirmation_view.visible)
	_check("pet_heal_confirmation_kind", menu._state.confirmation_kind, 6)
	menu._confirm_pending_action(true)
	_check("pet_heal_returns_to_pet_page", menu._page, 5)
	_check("pet_heal_consumes_item", GameState.item_count(101), 0)
	_check("pet_heal_restores_hp", int(pet["hp"]) > 1)
	menu._on_pet_click(GameMenuPetPage.ACTIVE_RECT.get_center())
	_check("pet_page_sets_active_pet", GameState.active_pet_uid, int(pet["pet_uid"]))
	menu._on_pet_click(Vector2(240, GameMenuPetPage.SKILL_ROW_TOP + 2))
	_check("pet_page_learns_selected_skill", pet.get("learned_skills", []).size(), 1)
	_check("pet_page_spends_skill_currency",
		GameState.get_counter(GameState.COUNTER_BEASTS), 440)
	menu._on_pet_click(Vector2(550, GameMenuPetPage.EQUIPMENT_ROW_TOP + 2))
	_check("pet_page_does_not_buy_without_owned_item",
		int(pet["equipment"].get(PetEquipment.BRACELET, -1)), -1)
	_check("pet_page_keeps_money_without_purchase", GameState.money, 5000)
	GameState.add_item(9001, 1)
	menu._on_pet_click(Vector2(550, GameMenuPetPage.EQUIPMENT_ROW_TOP + 2))
	_check("pet_page_equips_owned_bracelet",
		int(pet["equipment"].get(PetEquipment.BRACELET, -1)), 9001)
	_check("pet_page_consumes_owned_bracelet", GameState.item_count(9001), 0)
	_check("pet_page_equipment_keeps_money", GameState.money, 5000)
	_check("pet_equipment_is_accessory_shop_item",
		int(GameData.item(9001).get("tab_code", -1)), 4)
	_check("pet_equipment_rejects_character_equip",
		GameState.can_equip_item(0, 9001), false)
	menu._page = 3
	_check("character_equip_menu_excludes_pet_equipment",
		menu._equip_candidates(4).has(9001), false)
	menu._page = 5
	menu._on_pet_click(GameMenuPetPage.RELEASE_RECT.get_center())
	_check("release_opens_confirmation", menu._confirmation_view.visible)
	_check("release_confirmation_has_pet_action", menu._state.confirmation_kind, 5)
	menu._confirm_pending_action(true)
	_check("confirmed_release_removes_pet", GameState.pets.size(), 0)
	_check("confirmed_release_clears_active_pet", GameState.active_pet_uid, -1)
	_check("confirmed_release_returns_bracelet", GameState.item_count(9001), 1)
	menu.close()
	await get_tree().process_frame
	await _check_pet_selection_after_load()
	menu.queue_free()
	await get_tree().process_frame
	print("PET_MENU ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _check_pet_selection_after_load() -> void:
	GameState.reset_new_game()
	var saved_pet := GameState.add_pet(140, 198, 8, "归档青岚")
	GameState.notes[0] = 1
	GameState.notes[7] = 2
	GameState.notes["pet_rare_drop_seen"] = true
	_check("single_pet_selection_fixture_saves", GameState.save_game(1))
	GameState.reset_new_game()
	_check("empty_pet_selection_fixture_saves", GameState.save_game(2))
	for slot in [1, 2]:
		GameState.reset_new_game()
		for species_id in [140, 129, 135]:
			GameState.add_pet(species_id, 198, 6)
		menu.open("pets")
		menu._on_pet_click(Vector2(240,
			GameMenuPetPage.PET_LIST_TOP + GameMenuPetPage.PET_LIST_STEP * 2 + 2))
		_check("slot_%d_fixture_selects_third_pet" % slot, menu._state.pet_index, 2)
		menu.close()
		menu.open("load")
		menu._on_save_click(GameMenuSavePage.action_rect(slot - 1).get_center())
		_check("slot_%d_load_closes_menu" % slot, menu.visible, false)
		menu.open("pets")
		await get_tree().process_frame
		var pet_page := menu._pages.get_child(5) as GameMenuPetPage
		_check("slot_%d_pet_page_is_visible_after_load" % slot,
			pet_page.visible)
		_check("slot_%d_pet_selection_is_restored_in_range" % slot,
			menu._state.pet_index, 0)
		if slot == 1:
			var selected := menu._selected_pet()
			_check("single_pet_load_displays_saved_pet",
				String(selected.get("display_name", "")), "归档青岚")
			_check("single_pet_page_resolves_loaded_selection",
				pet_page._selected_pet(), selected)
			menu._on_pet_click(GameMenuPetPage.ACTIVE_RECT.get_center())
			_check("single_pet_load_keeps_actions_usable",
				GameState.active_pet_uid, int(saved_pet["pet_uid"]))
			_check("named_pet_marker_is_restored",
				bool(GameState.notes.get("pet_rare_drop_seen", false)))
			_check("named_pet_marker_preserves_regular_note_zero",
				menu._data.journal_entries(1), [{"id": 0, "text_id": 11201}])
			_check("named_pet_marker_preserves_achievement_entries",
				menu._data.journal_entries(2), [{"id": 7, "text_id": 11408}])
			GameState.notes.erase(0)
			_check("named_pet_marker_alone_adds_no_journal_entry",
				menu._data.journal_entries(1).is_empty())
		else:
			_check("empty_pet_load_has_empty_roster", GameState.pets.size(), 0)
			_check("empty_pet_load_has_no_selected_pet", menu._selected_pet().is_empty())
			_check("empty_pet_page_has_no_selected_pet",
				pet_page._selected_pet().is_empty())
			menu._on_pet_click(GameMenuPetPage.ACTIVE_RECT.get_center())
			_check("empty_pet_load_keeps_no_active_pet", GameState.active_pet_uid, -1)
		menu.close()

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
