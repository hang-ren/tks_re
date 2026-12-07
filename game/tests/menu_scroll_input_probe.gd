extends Node

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors: Array[String] = []
var _menu: GameMenu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	main.current_map._abort_scripts_and_walks()
	main.current_map.set_process(false)
	_menu = main.game_menu
	await _test_skills()
	await _test_items()
	await _test_equipment()
	await _test_journals()
	await _test_close()
	for error in _errors:
		push_error(error)
	print("MENU_SCROLL_INPUT ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " errors=", _errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if _errors.is_empty() else 1)

func _test_skills() -> void:
	var member := GameState.character(0)
	for skill_id in range(0, 344):
		if int(GameData.skill(skill_id).get("type", -1)) == 1:
			member["skill_states"][skill_id] = 10
	_menu.open("skills")
	_menu._skill_category = 1
	_menu._skill_focus = 1
	_menu._skill_row = 0
	_menu._skill_scroll = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	_check(_menu._learnable_skills(1, 1).size() > 10, "the skill fixture exceeds one visible page")
	await _button(Vector2(310, 250), MOUSE_BUTTON_WHEEL_DOWN)
	_check(_menu._skill_scroll == 1, "one real wheel event scrolls the skill list exactly once")
	await _button(Vector2(310, 250), MOUSE_BUTTON_WHEEL_UP)
	_check(_menu._skill_scroll == 0, "the skill wheel scrolls back to its first row")
	member["skill_slots"][0] = 99
	member["skill_slots"][3] = 277
	member["skill_slots"][4] = 303
	GameState._sync_passives(member)
	var jp := int(member.get("jp", 0))
	await _button(Vector2(530, 187), MOUSE_BUTTON_RIGHT)
	_check(int(member["skill_slots"][3]) == -1 and _menu.visible,
		"right-clicking an active skill slot unequips it and keeps the menu open")
	await _button(Vector2(530, 222), MOUSE_BUTTON_RIGHT)
	_check(int(member["skill_slots"][4]) == -1 and int(member["passives"][0]) == -1,
		"right-clicking a passive slot also updates its battle effect")
	await _button(Vector2(530, 82), MOUSE_BUTTON_RIGHT)
	_check(int(member["skill_slots"][0]) == -1, "right-clicking a command slot unequips it")
	_check(int(member.get("jp", 0)) == jp, "right-click unequipping preserves JP")
	await _button(Vector2(530, 60), MOUSE_BUTTON_RIGHT)
	_check(not _menu.visible and not get_tree().paused,
		"the area above skill slots closes the menu")

func _test_items() -> void:
	var picked := 0
	for item_id in GameData.item_records:
		if int(GameData.item(int(item_id)).get("tab_code", -1)) == 0:
			GameState.add_item(int(item_id), 1)
			picked += 1
			if picked >= 15:
				break
	_menu.open("items")
	_menu._item_category = 0
	_menu._item_row = 0
	_menu._item_scroll = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	_check(_menu._inventory_rows(0).size() > 10, "the inventory fixture exceeds one page")
	await _button(Vector2(310, 250), MOUSE_BUTTON_WHEEL_DOWN)
	_check(_menu._item_scroll == 1, "one real wheel event scrolls inventory exactly once")
	await _motion(Vector2(310, 250))
	_check(_menu._detail_item >= 0, "hovering an item shows its details")
	await _button(Vector2(310, 250), MOUSE_BUTTON_RIGHT, true)
	_check(_menu.visible and _menu._detail_item >= 0,
		"right-clicking an item leaves the hover details visible")
	await _button(Vector2(310, 250), MOUSE_BUTTON_RIGHT, false)
	_check(_menu._detail_item >= 0,
		"releasing right-click keeps details while the pointer remains on the item")
	await _button(Vector2(610, 455), MOUSE_BUTTON_RIGHT)
	_check(not _menu.visible, "right-clicking inventory's blank area closes the menu")

func _test_equipment() -> void:
	var picked := 0
	for item_id in GameData.item_records:
		var id := int(item_id)
		if int(GameData.item(id).get("tab_code", -1)) != 2:
			continue
		if not GameState.can_equip_item(0, id):
			continue
		GameState.add_item(id, 1)
		picked += 1
		if picked >= 15:
			break
	_menu.open("equip")
	_menu._equip_slot = 0
	_menu._equip_row = 0
	_menu._equip_scroll = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	_check(_menu._equip_candidates(2).size() > 12,
		"the weapon fixture exceeds one visible equipment page")
	await _button(Vector2(300, 250), MOUSE_BUTTON_WHEEL_DOWN)
	_check(_menu._equip_scroll == 1,
		"one real wheel event scrolls equipment exactly once")
	await _button(Vector2(300, 250), MOUSE_BUTTON_WHEEL_UP)
	_check(_menu._equip_scroll == 0, "the equipment wheel scrolls back to its first row")
	_menu.close()
	await get_tree().process_frame

func _test_journals() -> void:
	GameState.notes.clear()
	for index in 7:
		GameState.notes[index] = 1
		GameState.notes[20 + index] = 2
	_menu.open("party")
	for tab in [1, 2]:
		_menu._team_tab = tab
		_menu._journal_page = 0
		_menu._refresh_pages()
		await get_tree().process_frame
		await _button(Vector2(360, 250), MOUSE_BUTTON_WHEEL_DOWN)
		_check(_menu._journal_page == 1, "team journal tab %d responds to real wheel input" % tab)
		await _button(Vector2(360, 250), MOUSE_BUTTON_WHEEL_UP)
		_check(_menu._journal_page == 0, "team journal tab %d scrolls back" % tab)
	var raw: Array = GameData.warpc(0).get("_raw16", [])
	var history_id := int(raw[262]) if raw.size() > 262 else 0
	if history_id == 0:
		history_id = 9050
	var key := str(history_id)
	var history: String = GameData.texts.get(key, "")
	GameData.texts[key] = history + "\n" + "历史滚动验证\n".repeat(30)
	_menu._team_tab = 3
	_menu._state.journal_scroll = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	await _button(Vector2(360, 250), MOUSE_BUTTON_WHEEL_DOWN)
	_check(_menu._state.journal_scroll == 1, "history responds to real wheel input")
	await _button(Vector2(360, 250), MOUSE_BUTTON_WHEEL_UP)
	_check(_menu._state.journal_scroll == 0, "history scrolls back to its first line")
	GameData.texts[key] = history
	_menu.close()
	await get_tree().process_frame

func _test_close() -> void:
	for page in ["status", "skills", "items", "equip", "party", "system"]:
		_menu.open(page)
		await get_tree().process_frame
		await _button(Vector2(610, 455), MOUSE_BUTTON_RIGHT)
		_check(not _menu.visible and not get_tree().paused, "blank-area right-click closes the %s page" % page)
	_menu.open("save")
	await get_tree().process_frame
	await _button(Vector2(530, 187), MOUSE_BUTTON_RIGHT)
	_check(_menu._save_mode == 0 and _menu.visible, "save-page right-click returns to its parent")
	await _button(Vector2(610, 455), MOUSE_BUTTON_RIGHT)
	_check(not _menu.visible, "a subsequent right-click closes the parent page")

func _button(position: Vector2, button: MouseButton, pressed_only: Variant = null) -> void:
	var states := [true, false] if pressed_only == null else [bool(pressed_only)]
	for pressed: bool in states:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = button
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await get_tree().process_frame

func _motion(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	get_viewport().push_input(event, true)
	await get_tree().process_frame

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors.append(description)
