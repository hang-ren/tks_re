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
	_check("pet_page_buys_and_equips_bracelet",
		int(pet["equipment"].get(PetEquipment.BRACELET, -1)), 9001)
	_check("pet_page_deducts_equipment_price", GameState.money, 3800)
	menu._on_pet_click(GameMenuPetPage.RELEASE_RECT.get_center())
	_check("release_opens_confirmation", menu._confirmation_view.visible)
	_check("release_confirmation_has_pet_action", menu._state.confirmation_kind, 5)
	menu._confirm_pending_action(true)
	_check("confirmed_release_removes_pet", GameState.pets.size(), 0)
	_check("confirmed_release_clears_active_pet", GameState.active_pet_uid, -1)
	_check("confirmed_release_returns_bracelet", GameState.item_count(9001), 1)
	menu.close()
	await get_tree().process_frame
	menu.queue_free()
	await get_tree().process_frame
	print("PET_MENU ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
