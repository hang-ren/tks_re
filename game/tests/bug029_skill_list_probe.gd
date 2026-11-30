extends Node
## Verify the real menu data path separates learnable and equippable states.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BUG029_SKILL_LIST FAIL ", description)

func _contains(rows: Array, skill_id: int) -> bool:
	for row in rows:
		if int(row[0]) == skill_id:
			return true
	return false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("bug029_skill_list_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	main.game_menu.open("skills")
	await get_tree().process_frame

	var member: Dictionary = GameState.character(0)
	var states: Dictionary = member.get("skill_states", {})
	states[76] = 1
	member.skill_states = states
	var learn_rows: Array = main.game_menu._learnable_skills(0, 0)
	var slot_rows: Array = main.game_menu._learnable_skills(0, 4)
	_check(not _contains(learn_rows, 76), "state 1 prerequisite is hidden from the learn list")
	_check(not _contains(slot_rows, 76), "state 1 prerequisite is hidden from the slot list")

	states[76] = 10
	member.skill_states = states
	learn_rows = main.game_menu._learnable_skills(0, 0)
	slot_rows = main.game_menu._learnable_skills(0, 4)
	_check(_contains(learn_rows, 76), "state 10 appears in the learn list")
	_check(not _contains(slot_rows, 76), "state 10 stays out of the slot list")

	states[76] = 20
	member.skill_states = states
	learn_rows = main.game_menu._learnable_skills(0, 0)
	slot_rows = main.game_menu._learnable_skills(0, 4)
	_check(not _contains(learn_rows, 76), "state 20 leaves the learn list")
	_check(_contains(slot_rows, 76), "state 20 appears in the slot list")

	states[76] = 30
	member.skill_states = states
	slot_rows = main.game_menu._learnable_skills(0, 4)
	_check(_contains(slot_rows, 76), "state 30 remains visible as an equipped-state row")

	states[76] = 40
	member.skill_states = states
	learn_rows = main.game_menu._learnable_skills(0, 0)
	slot_rows = main.game_menu._learnable_skills(0, 4)
	_check(not _contains(learn_rows, 76) and not _contains(slot_rows, 76),
		"state 40 is hidden from both lists")

	main.game_menu.close()
	print("BUG029_SKILL_LIST ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
