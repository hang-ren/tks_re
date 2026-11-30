extends Node
## Real Main and GUI commands; fixtures only control encounter type and luck.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _turn_finished := false
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_BATTLE_FLEE FAIL ", description)

func _take_turn(unit: Dictionary) -> void:
	await _battle._player_turn(unit)
	_turn_finished = true

func _case(encounter: bool, luck: int, escaped: bool) -> void:
	_check(_battle._setup_battle(16), "real War16 fixture loads")
	_battle._random_encounter = encounter
	_battle.show()
	_battle.black_fade.hide()
	var unit: Dictionary = _battle.allies[0]
	# 98 is an equipped command in the original battle structure. The
	# isolated fixture starts from a clean character, so install it directly
	# on the copied battle character instead of changing the production save.
	var character: Dictionary = unit.get("character", {})
	var slots: Array = character.get("skill_slots", []).duplicate()
	while slots.size() < 6:
		slots.append(-1)
	slots[0] = 98
	character["skill_slots"] = slots
	unit["character"] = character
	var skills: Array = unit.get("skills", []).duplicate()
	if not skills.has(98):
		skills.append(98)
	unit["skills"] = skills
	unit.luk = luck
	_battle.active = unit
	var money_before := GameState.money
	var items_before := JSON.stringify(GameState.items)
	_turn_finished = false
	_take_turn(unit)
	await get_tree().process_frame
	var command: Button
	for child in _battle.cmd_root.get_node("Commands").get_children():
		if child is Button and child.text.replace(" ", "") == GameData.skill_name(98).replace(" ", ""):
			command = child
			break
	_check(command != null, "action menu exposes the equipped retreat command")
	if command != null:
		var point := command.get_global_rect().get_center()
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = pressed
			event.position = point
			get_viewport().push_input(event, true)
	var deadline := Time.get_ticks_msec() + 2000
	while not _turn_finished and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_turn_finished, "normal GUI command completes the current turn")
	_check(_battle._fleeing == escaped,
		"encounter=%s luck=%d escape=%s" % [encounter, luck, escaped])
	_check(GameState.money == money_before and JSON.stringify(GameState.items) == items_before
		and _battle._rewards.granted_exp.is_empty() and _battle._rewards.granted_gold == 0,
		"the command grants no battle reward or item")
	_battle._cleanup()
	_battle.hide()
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("/full_story_20261117/"):
		push_error("story_battle_flee_probe requires isolated saves")
		get_tree().quit(2)
		return
	get_tree().create_timer(30.0, true, false, true).timeout.connect(
		func(): get_tree().quit(2))
	OS.set_environment("SANGUO_SCENE", "82")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_battle = main.battle_ui
	await _case(false, 100, false)
	await _case(true, 100, true)
	await _case(true, 0, false)
	print("STORY_BATTLE_FLEE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
