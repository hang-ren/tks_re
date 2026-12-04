extends Node
## 原版录像菜单确认与换装操作，通过真实 Main 的鼠标输入回归。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node
var _pilot: Node
var _menu: GameMenu

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_CONFIRMATION FAIL ", description)

func _click(position: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _pilot._execute({"op": "click", "x": position.x, "y": position.y, "button": button})
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("menu_confirmation_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_main.current_map.set_process(false)
	_menu = _main.game_menu
	_pilot = _main.diagnostics.get_node("StoryPilot")
	await _learning_cases()
	await _item_cases()
	await _equipment_cases()
	_menu.close()
	_check(not get_tree().paused, "closing the real menu restores the game")
	_main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("MENU_CONFIRMATION ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)

func _learning_cases() -> void:
	var member := GameState.character(0)
	member.skill_states = {303: 10}
	member.skills = []
	member.skill_slots = [-1, -1, -1, -1, -1, -1]
	member.jp = 1000
	_menu.open("skills")
	await _click(Vector2(319, 114))
	await _click(Vector2(310, 157))
	_check(_menu._confirmation_view.visible, "learning opens the original confirmation")
	_check(int(member.jp) == 1000 and int(member.skill_states[303]) == 10,
		"opening confirmation spends no JP and teaches no skill")
	await _click(Vector2(350, 205), MOUSE_BUTTON_RIGHT)
	_check(_menu.visible and not _menu._confirmation_view.visible and get_tree().paused,
		"right click cancels one modal layer and keeps the menu")
	_check(int(member.jp) == 1000 and int(member.skill_states[303]) == 10,
		"right cancellation preserves learning state")
	await _click(Vector2(310, 157))
	await _click(Vector2(385, 250))
	_check(not _menu._confirmation_view.visible and int(member.jp) == 1000,
		"the visible cancel button preserves JP")
	await _click(Vector2(310, 157))
	await _click(Vector2(100, 100))
	_check(_menu._party_index == 0 and not _menu._confirmation_view.visible,
		"clicking outside cancels without switching the selected character")
	await _click(Vector2(310, 157))
	await _click(Vector2(375, 20))
	_check(_menu._page == 1 and not _menu._confirmation_view.visible,
		"modal input cannot switch the underlying page")
	var cost := GameState.learn_skill_cost(0, 303)
	await _click(Vector2(310, 157))
	await _click(Vector2(350, 205))
	_check(int(member.jp) == 1000 - cost and int(member.skill_states[303]) == 20,
		"left confirmation learns once and spends the exact JP cost")
	_check(_menu._learnable_skills(2, 2).is_empty(),
		"the learned skill leaves the learning list")
	await _click(Vector2(530, 222))
	_check(_menu._learnable_skills(2, 8).any(func(row): return int(row[0]) == 303),
		"the learned skill appears in the compatible equipment slot")
	await _click(Vector2(310, 157))
	_check(int(member.skill_slots[4]) == 303 and not _menu._confirmation_view.visible,
		"equipping a learned skill uses the immediate slot operation")
	var shot := OS.get_environment("SANGUO_MENU_CONFIRM_SHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		member.skill_states[304] = 10
		_menu._skill_focus = 2
		_menu._skill_category = 2
		_menu._skill_row = 0
		_menu._skill_scroll = 0
		_menu._refresh_pages()
		await _click(Vector2(310, 157))
		await RenderingServer.frame_post_draw
		_check(get_viewport().get_texture().get_image().save_png(shot) == OK,
			"the original learning confirmation screenshot is captured")
		_menu.close()
	_menu.close()

func _item_cases() -> void:
	var member := GameState.character(0)
	member.hp = 1
	GameState.items = {102: 3, 8073: 1, 8044: 1}
	_menu.open("items")
	_menu._item_category = 0
	_menu._item_row = 0
	_menu._item_scroll = 0
	_menu._refresh_pages()
	await _click(Vector2(310, 146))
	_check(_menu._confirmation_view.visible and int(member.hp) == 1
		and GameState.item_count(102) == 3, "item selection waits for use confirmation")
	await _click(Vector2(350, 205), MOUSE_BUTTON_RIGHT)
	_check(_menu.visible and not _menu._confirmation_view.visible
		and GameState.item_count(102) == 3, "right cancellation keeps the item")
	await _click(Vector2(310, 146))
	await _click(Vector2(350, 205))
	_check(int(member.hp) > 1 and GameState.item_count(102) == 2,
		"confirmed medicine heals the selected character and consumes one item")
	_menu._item_category = 1
	_menu._item_row = 0
	_menu._item_scroll = 0
	_menu._refresh_pages()
	await _click(Vector2(310, 146))
	_check(_menu._confirmation_view.visible and not _menu._travel_view.visible,
		"travel items first show use confirmation")
	await _click(Vector2(350, 205))
	_check(not _menu._confirmation_view.visible and _menu._travel_view.visible,
		"confirmed travel items then show destination selection")
	await _click(Vector2(350, 205), MOUSE_BUTTON_RIGHT)
	_check(_menu.visible and not _menu._travel_view.visible
		and GameState.item_count(8073) == 1, "destination cancellation keeps the travel item")
	_menu._item_category = 2
	_menu._item_row = 0
	_menu._item_scroll = 0
	_menu._refresh_pages()
	var equipment: Array = member.equipment.duplicate()
	await _click(Vector2(310, 146))
	_check(not _menu._confirmation_view.visible and member.equipment == equipment
		and GameState.item_count(8044) == 1,
		"the inventory weapon category only inspects equipment")
	_menu.close()

func _equipment_cases() -> void:
	var member := GameState.character(0)
	member.equipment[0] = -1
	_menu.open("equip")
	_menu._equip_slot = 0
	_menu._equip_row = 0
	_menu._equip_scroll = 0
	_menu._refresh_pages()
	await _click(Vector2(300, 90))
	_check(int(member.equipment[0]) == 8044 and GameState.item_count(8044) == 0,
		"left click equips the selected weapon")
	await _click(Vector2(300, 90))
	_check(int(member.equipment[0]) == 8044 and GameState.item_count(8044) == 0,
		"reselecting the equipped weapon keeps it equipped")
	await _click(Vector2(500, 91), MOUSE_BUTTON_RIGHT)
	_check(int(member.equipment[0]) == 8044 and GameState.item_count(8044) == 0,
		"right click in the gap between equipment slots keeps the weapon")
	if not _menu.visible:
		_menu.open("equip")
		_menu._equip_slot = 0
		_menu._equip_row = 0
		_menu._equip_scroll = 0
		_menu._refresh_pages()
	await _click(Vector2(500, 70), MOUSE_BUTTON_RIGHT)
	_check(int(member.equipment[0]) == -1 and GameState.item_count(8044) == 1,
		"right click on the equipped slot removes the weapon")
