extends Node
## The external battle helper must complete both recovery actions by GUI input.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_BATTLE_RECOVERY FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_battle_recovery_probe requires isolated saves")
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
	member.skill_slots = [-1, 99, -1, -1, -1, -1]
	member.skill_states = {99: 20}
	member.max_hp = 200
	member.hp = 40
	member.max_mp = 120
	member.mp = 5
	GameState.items = {102: 3, 105: 3}
	var battle = main.battle_ui
	_check(battle._setup_battle(9), "the isolated battle uses the actual scene")
	battle.show()
	battle.active = battle.allies[0]
	var unit: Dictionary = battle.active
	for action in 2:
		battle._turn_serial += 1
		print("STORY_BATTLE_RECOVERY awaiting_gui_action=", action + 1)
		await battle._player_turn(unit)
	_check(int(unit.hp) == 130 and int(unit.mp) == 45,
		"external normal clicks restored exactly 90HP then 40MP")
	_check(GameState.item_count(102) == 2 and GameState.item_count(105) == 2,
		"one HP item and one MP item were consumed")
	_check(int(unit.get("last_skill", -1)) == 99 and int(unit.get("action_time", 0)) == 180,
		"two normal moves cost 20 time and the two recovery actions cost 160")
	battle._state = "idle"
	battle.hide()
	print("STORY_BATTLE_RECOVERY ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await get_tree().create_timer(2.0, true, false, true).timeout
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
