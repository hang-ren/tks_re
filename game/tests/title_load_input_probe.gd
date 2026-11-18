extends Node
## Isolated save fixtures; load every slot through observed real GUI buttons.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _loaded_slot := -1

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("TITLE_LOAD_INPUT FAIL ", description)

func _frames(count: int = 5) -> void:
	for frame in count:
		await get_tree().process_frame

func _click(pilot: Node, entry: Dictionary) -> bool:
	var point: Array = entry.get("input_position", [])
	if point.size() != 2 or bool(entry.get("disabled", true)):
		return false
	var receipt: Dictionary = await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
	await _frames()
	return bool(receipt.get("ok", false))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("title_load_input_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	main.current_map.set_process(false)
	for slot in range(1, 5):
		GameState.money = 1000 + slot * 100
		GameState.flags[2099] = slot
		_check(GameState.save_game(slot) and GameState.save_native(slot),
			"the isolated slot fixture saves in both formats")
	var title = main.title_screen
	var pilot = main.diagnostics.get_node("StoryPilot")
	title.load_requested.connect(func(slot: int): _loaded_slot = slot)
	for slot in [2, 4, 1, 3]:
		title.open()
		await _frames()
		var title_state: Dictionary = pilot.snapshot(true).title_ui
		var continue_entry: Dictionary = {}
		for entry: Dictionary in title_state.get("menu", []):
			if entry.action == "continue":
				continue_entry = entry
		_check(await _click(pilot, continue_entry), "the observed continue button opens the slot panel")
		title_state = pilot.snapshot(true).title_ui
		_check(title_state.slots_visible and title_state.slots.size() == 4,
			"all four visible rows have explicit slot IDs")
		var selected: Dictionary = {}
		for entry: Dictionary in title_state.get("slots", []):
			if int(entry.slot) == slot:
				selected = entry
		_check(not selected.is_empty() and not String(selected.get("summary", "")).is_empty(),
			"the requested slot has a displayed summary")
		if slot == 2 and not OS.get_environment("SANGUO_TITLE_SHOT").is_empty():
			var shot: Dictionary = await pilot._execute({"op": "screenshot"})
			_check(bool(shot.get("ok", false)), "the real title load panel is captured")
		_check(await _click(pilot, selected), "the observed row button accepts normal input")
		await _frames(8)
		_check(_loaded_slot == slot and GameState.money == 1000 + slot * 100 \
			and int(GameState.flags.get(2099, -1)) == slot,
			"the actual title callback restores the requested slot's unique state")
		_check(not title.visible and main.current_map != null,
			"loading returns to a real map")
		main.current_map.set_process(false)
	_check(not pilot.snapshot(true).title_ui.has("slots"),
		"hidden title controls expose no actionable slot positions")
	print("TITLE_LOAD_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
