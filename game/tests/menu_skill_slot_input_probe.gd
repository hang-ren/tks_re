extends Node
## Verify skill slot selection through the real Main's normal GUI input.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_SKILL_SLOT_INPUT FAIL ", description)

func _click(pilot: Node, x: float, y: float) -> void:
	await pilot._execute({"op": "click", "x": x, "y": y})
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("menu_skill_slot_input_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	# Only this isolated fixture provides learned skills. Every tested operation
	# below enters the same GUI input path used by the formal story session.
	var member: Dictionary = GameState.character(0)
	member.skill_states = {99: 20, 277: 20, 303: 20}
	member.skills = [99, 277, 303]
	member.skill_slots = [99, -1, -1, -1, 303, -1]
	GameState._sync_passives(member)
	var jp := int(member.jp)
	var pilot = main.diagnostics.get_node("StoryPilot")
	main.game_menu.open("skills")
	await get_tree().process_frame
	_check(main.game_menu.visible and get_tree().paused,
		"real skill menu is visible and pauses the map")
	await _click(pilot, 319, 114)
	await _click(pilot, 530, 222)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[4]) == -1,
		"selecting the equipped passive then its list entry removes it")
	_check(int(member.passives[0]) == -1,
		"removing a passive updates the battle passive source")
	_check(int(member.skill_states[303]) == 20 and member.skills.has(303) \
		and int(member.jp) == jp, "removal preserves learned state and JP")
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[4]) == 303 and int(member.passives[0]) == 303,
		"the learned passive can be equipped again by GUI input")
	await _click(pilot, 277, 114)
	await _click(pilot, 530, 187)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[3]) == 277 and int(member.skill_slots[2]) == -1,
		"active skill enters the selected second active slot")
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[3]) == -1 and int(member.skill_slots[2]) == -1,
		"reselecting that active skill removes it from the selected slot")
	# With both active slots occupied, the selected slot remains authoritative
	# and a different learned active skill replaces only that slot.
	member.skill_states[278] = 20
	member.skills.append(278)
	member.skill_slots[2] = 278
	member.skill_slots[3] = 277
	member.skill_states[279] = 20
	member.skills.append(279)
	main.game_menu._refresh_pages()
	await _click(pilot, 277, 114)
	await _click(pilot, 530, 187)
	var active_rows: Array = main.game_menu._learnable_skills(1, 7)
	var replacement_index := -1
	for index in active_rows.size():
		if int(active_rows[index][0]) == 279:
			replacement_index = index
			break
	_check(replacement_index >= 0 and replacement_index < 10,
		"the replacement active skill is visible in the selected slot list")
	await _click(pilot, 310, 157 + 31 * replacement_index)
	_check(int(member.skill_slots[3]) == 279 and int(member.skill_slots[2]) == 278,
		"full active slots replace only the selected active slot")
	await _click(pilot, 310, 157 + 31 * replacement_index)
	_check(int(member.skill_slots[3]) == -1 and int(member.skill_slots[2]) == 278,
		"reselecting the replacement removes it from the selected active slot")
	await _click(pilot, 235, 114)
	await _click(pilot, 530, 82)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[0]) == 99, "reselecting an equipped command keeps its slot")
	main.game_menu.close()
	await get_tree().process_frame
	_check(not get_tree().paused and pilot._safe_to_save(),
		"closing the menu restores normal control and saving")
	_check(GameState.save_game(1), "learned skills are saved in the isolated slot")
	_check(GameState.load_game(1), "the JSON save loads through the normal loader")
	member = GameState.character(0)
	_check(member.skills.has(303), "loaded learned skill IDs support integer membership")
	_check(int(member.skill_slots[4]) == 303 and int(member.passives[0]) == 303,
		"loading preserves the equipped passive")
	main.game_menu.open("skills")
	await _click(pilot, 319, 114)
	await _click(pilot, 530, 222)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[4]) == -1,
		"the loaded passive can be removed without losing its learned state")
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[4]) == 303 and int(member.passives[0]) == 303,
		"the learned passive can be equipped after a JSON load")
	await _click(pilot, 277, 114)
	await _click(pilot, 530, 187)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[3]) == 277,
		"the learned active skill can be equipped after a JSON load")
	_check(int(member.jp) == jp, "loading and equipping preserve JP")
	main.game_menu.close()
	print("MENU_SKILL_SLOT_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
