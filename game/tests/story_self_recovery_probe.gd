extends Node
## Only the external helper supplies input; setup is confined to isolated saves.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_SELF_RECOVERY FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_self_recovery_probe requires isolated saves")
		get_tree().quit(2)
		return
	get_tree().create_timer(50.0, true, false, true).timeout.connect(
		func(): get_tree().quit(2))
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	GameState.add_team_member(5)
	var member: Dictionary = GameState.character(0)
	member.skill_slots = [-1, 99, -1, -1, -1, -1]
	member.skill_states = {99: 20}
	member.max_hp = 300
	member.hp = 40
	member.max_mp = 200
	member.mp = 5
	GameState.items = {}
	for item_id in range(101, 240):
		if item_id not in [104, 106] and GameState.item_usable(item_id) \
				and GameState.can_use_item(0, item_id, true):
			GameState.items[item_id] = 2
	GameState.items[104] = 3
	GameState.items[106] = 3
	var battle = main.battle_ui
	_check(battle._setup_battle(9), "the fixture uses the real battle scene")
	battle.show()
	battle.active = battle.allies[0]
	var unit: Dictionary = battle.active
	var other: Dictionary = battle.allies[1]
	other.hp = 1
	for action in 2:
		battle._turn_serial += 1
		print("STORY_SELF_RECOVERY awaiting_gui_action=", action + 1)
		await battle._player_turn(unit)
	print("STORY_SELF_RECOVERY actual_hp=", unit.hp, " actual_mp=", unit.mp,
		" item104=", GameState.item_count(104), " item106=", GameState.item_count(106))
	_check(int(unit.hp) == 260 and int(unit.mp) == 95,
		"normal GUI restored exactly 220HP and 90MP to the acting character")
	_check(int(other.hp) == 1, "the more injured ally was not substituted as target")
	_check(GameState.item_count(104) == 2 and GameState.item_count(106) == 2,
		"each large medicine was consumed once")
	_check(battle.popup_panel._scroll.scroll_vertical > 0,
		"real wheel input revealed the clipped medicine rows")
	_check(int(unit.get("action_time", 0)) == 180,
		"two moves and two item uses retain their normal action time")
	if OS.get_environment("SANGUO_RECOVERY_SHOT") == "1":
		var shot: Dictionary = await main.diagnostics.get_node("StoryPilot")._execute(
			{"op": "screenshot"})
		print("STORY_SELF_RECOVERY screenshot=", shot)
	battle._state = "idle"
	battle.hide()
	print("STORY_SELF_RECOVERY ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await get_tree().create_timer(1.0, true, false, true).timeout
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
