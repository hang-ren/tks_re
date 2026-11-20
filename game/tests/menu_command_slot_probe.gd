extends Node
## Exercise learned command groups through the real Main and skill menu.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_COMMAND_SLOT FAIL ", description)

func _click(pilot: Node, x: float, y: float) -> void:
	await pilot._execute({"op": "click", "x": x, "y": y})
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("menu_command_slot_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var member: Dictionary = GameState.character(0)
	# Isolated fixture only. Learning and slot changes below use normal GUI input.
	member.jp = 1000
	member.skill_states = {10: 1, 11: 10, 43: 20, 69: 1, 70: 10}
	member.skills = [43]
	member.skill_slots = [-1, -1, -1, -1, -1, -1]
	member.equipment[0] = 21
	GameState._apply_equipment_stats(member)
	var pilot = main.diagnostics.get_node("StoryPilot")
	main.game_menu.open("skills")
	await _click(pilot, 235, 114)
	var cost := GameState.learn_skill_cost(0, 11)
	member.jp = 0
	await _click(pilot, 310, 157)
	_check(main.game_menu._pending_skill_id == -1,
		"insufficient JP prevents opening the learn confirmation")
	member.jp = 1000
	await _click(pilot, 310, 157)
	_check(main.game_menu._pending_skill_id == 11 and int(member.jp) == 1000,
		"clicking a learnable skill opens confirmation without spending JP")
	await _click(pilot, 356, 260)
	_check(main.game_menu._pending_skill_id == -1 and int(member.skill_states[11]) == 10 \
		and int(member.jp) == 1000,
		"canceling skill confirmation preserves the pending state and JP")
	await _click(pilot, 310, 157)
	await _click(pilot, 252, 260)
	_check(int(member.jp) == 1000 - cost and int(member.skill_states[11]) == 30,
		"confirming learning spends JP and marks the treatment skill as a group member")
	_check(int(member.skill_states[10]) == 21 and not member.skills.has(10),
		"learning unlocks the group without adding it to the member skills array")
	_check(not main.game_menu._learnable_skills(0, 0).any(
		func(entry): return int(entry[0]) == 11),
		"a learned skill leaves the pending list")
	await _click(pilot, 530, 82)
	_check(main.game_menu._learnable_skills(0, 4).any(
		func(entry): return int(entry[0]) == 10),
		"the newly unlocked group appears in its compatible slot list")
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[0]) == 10,
		"a state-21 group enters the first command slot through normal input")
	var jp := int(member.jp)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[0]) == 10 and int(member.jp) == jp,
		"reselecting the same command is an unchanged operation")
	await _click(pilot, 530, 117)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[1]) == -1,
		"one command group cannot occupy both command slots")
	await _click(pilot, 310, 188)
	_check(int(member.skill_slots[1]) == -1,
		"the state-30 treatment member cannot be equipped as a command")
	await _click(pilot, 310, 219)
	_check(int(member.skill_slots[1]) == 43,
		"a different valid group enters the second command slot")
	cost = GameState.learn_skill_cost(0, 70)
	await _click(pilot, 235, 114)
	await _click(pilot, 310, 157)
	await _click(pilot, 252, 260)
	_check(int(member.jp) == jp - cost and int(member.skill_states[69]) == 21,
		"confirming learning also unlocks the shooting group")
	jp = int(member.jp)
	await _click(pilot, 530, 117)
	await _click(pilot, 310, 250)
	_check(int(member.skill_slots[1]) == 43,
		"the protagonist cannot equip shooting commands with a sword")
	member.equipment[0] = 8022
	GameState._apply_equipment_stats(member)
	await _click(pilot, 310, 250)
	_check(int(member.skill_slots[1]) == 69,
		"the protagonist can equip shooting commands with a bow")
	await _click(pilot, 530, 82)
	await _click(pilot, 310, 219)
	_check(int(member.skill_slots[0]) == 10,
		"the protagonist cannot equip martial commands with a bow")
	_check(int(member.jp) == jp, "equipping commands preserves JP")
	var unit := {"character": member.duplicate(true),
		"skills": main.battle_ui._unit_skills(member)}
	var categories := BattleRules.skill_categories(unit)
	_check(categories.size() == 2 and int(categories[0].id) == 10 \
		and categories[0].skills.has(11) and int(categories[1].id) == 69 \
		and categories[1].skills.has(70), "battle commands contain both equipped learned groups")
	var rows: Array = main.battle_ui._battle_command_rows(unit)
	_check(rows.any(func(row): return row[0] == &"skill:10") \
		and rows.any(func(row): return row[0] == &"skill:69"),
		"the real action menu exposes both command groups")
	main.game_menu.close()
	await get_tree().process_frame
	_check(pilot._safe_to_save() and GameState.save_game(1),
		"normal saving accepts the equipped command groups")
	_check(GameState.load_game(1), "the normal loader restores the command save")
	member = GameState.character(0)
	_check(int(member.skill_slots[0]) == 10 and int(member.skill_slots[1]) == 69 \
		and int(member.skill_states[10]) == 21 and int(member.jp) == jp,
		"JSON load preserves the command slots, group progress and JP")
	main.game_menu.open("skills")
	await _click(pilot, 235, 114)
	await _click(pilot, 530, 82)
	await _click(pilot, 310, 157)
	_check(int(member.skill_slots[0]) == 10,
		"the loaded state-21 group remains equipped after normal re-selection")
	main.game_menu.close()
	var other: Dictionary = GameState.character(13)
	other.skill_states[69] = 21
	other.skills.erase(69)
	other.skill_slots[0] = -1
	other.skill_slots[1] = -1
	other.equipment[0] = 21
	_check(GameState.assign_skill_slot(13, 0, 69) and int(other.skill_slots[0]) == 69,
		"the protagonist weapon restriction does not apply to other characters")
	_check(not GameState.assign_skill_slot(0, -1, 10) \
		and not GameState.assign_skill_slot(0, 6, 10),
		"invalid slots cannot be clamped into real command slots")
	print("MENU_COMMAND_SLOT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
