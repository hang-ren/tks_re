extends Node
## Isolated external-client fixture; the skill itself uses normal battle input.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_CAST_MAILBOX FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_cast_mailbox_fixture requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_main.current_map.set_process(false)
	var member: Dictionary = GameState.character(0)
	member.skills = [11, 99]
	member.skill_states = {10: 21, 11: 30, 99: 20}
	member.skill_slots = [10, 99, -1, -1, -1, -1]
	member.max_hp = 200
	member.hp = 50
	member.max_mp = 120
	member.mp = 100
	var battle = _main.battle_ui
	battle._debug_auto = false
	battle._debug_autoplay = false
	battle._debug_speed = 8.0
	battle.open(9, 0, true)
	var deadline := Time.get_ticks_msec() + 8000
	while battle._state != "select_move" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(battle.visible and battle._state == "select_move",
		"real battle reaches a normal player turn")
	var unit: Dictionary = battle.active
	_check(int(unit.get("id", -1)) == 0, "the expected player owns the initial turn")
	var turn: int = battle._turn_serial
	print("STORY_CAST_MAILBOX READY turn=", turn)
	deadline = Time.get_ticks_msec() + 30000
	while battle._turn_serial == turn and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(battle._turn_serial > turn, "normal skill completion advances the real turn loop")
	_check(int(unit.hp) > 50, "the real healing skill restores HP")
	_check(int(unit.mp) == 80, "the selected skill spends its real 20 MP")
	# The turn scheduler clears last_skill after consuming its action-time effect.
	# Keep the mailbox alive until the external client records the new turn.
	var acknowledgement := root.path_join("client_done.json")
	deadline = Time.get_ticks_msec() + 5000
	while not FileAccess.file_exists(acknowledgement) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(FileAccess.file_exists(acknowledgement),
		"the external GUI client observes and records completion before shutdown")
	if DisplayServer.get_name() != "headless":
		var shot: Dictionary = await _main.diagnostics.get_node("StoryPilot")._execute(
			{"op": "screenshot"})
		_check(bool(shot.get("ok", false)), "windowed input leaves a rendered screenshot")
	print("STORY_CAST_MAILBOX ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
