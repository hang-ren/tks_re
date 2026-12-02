extends Node
## Isolated save fixtures; load every slot through observed real GUI buttons.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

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

func _click_at(pilot: Node, x: int, y: int) -> bool:
	var receipt: Dictionary = await pilot._execute({"op": "click", "x": x, "y": y})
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
	GameState.money = 1800
	_check(GameState.save_game(8), "the isolated slot-eight fixture saves")
	var title = main.title_screen
	title.open()
	await _frames()
	_check(not title._continue_button.disabled and title._latest_slot() == 8,
		"the title detects a save in any of the nine slots")
	for slot in range(1, 5):
		GameState.money = 1000 + slot * 100
		GameState.flags[2099] = slot
		_check(GameState.save_game(slot) and GameState.save_native(slot),
			"the isolated slot fixture saves in both formats")
	var pilot = main.diagnostics.get_node("StoryPilot")
	var game_menu = main.game_menu

	title.open()
	await _frames()
	var new_art: TextureRect = title._new_button.get_node("Art")
	_check(new_art.texture == title._new_button.get_meta("idle"),
		"the focused start button keeps its idle art until it is hovered")
	var title_state: Dictionary = pilot.snapshot(true).title_ui
	var continue_entry: Dictionary = {}
	for entry: Dictionary in title_state.get("menu", []):
		if entry.action == "continue":
			continue_entry = entry
	_check(await _click(pilot, continue_entry), "the observed continue button opens the load page")
	_check(not title.visible and game_menu.visible and game_menu._save_mode == 1,
		"continue opens the existing game-menu load page")
	_check(await _click_at(pilot, 550, 140), "the load-page cancel button accepts input")
	_check(title.visible and not game_menu.visible and not get_tree().paused,
		"cancelling the load page returns to the title")

	title.open()
	await _frames()
	title_state = pilot.snapshot(true).title_ui
	continue_entry = {}
	for entry: Dictionary in title_state.get("menu", []):
		if entry.action == "continue":
			continue_entry = entry
	_check(await _click(pilot, continue_entry), "continue reopens the shared load page")
	var escape_receipt: Dictionary = await pilot._execute({"op": "key", "key": "Escape"})
	await _frames()
	_check(bool(escape_receipt.get("ok", false)) and title.visible \
		and not game_menu.visible and not get_tree().paused,
		"Escape returns to the title from the load page")

	for slot in [2, 4, 1, 3]:
		title.open()
		await _frames()
		title_state = pilot.snapshot(true).title_ui
		continue_entry = {}
		for entry: Dictionary in title_state.get("menu", []):
			if entry.action == "continue":
				continue_entry = entry
		_check(await _click(pilot, continue_entry), "the observed continue button opens the slot panel")
		_check(not title.visible and game_menu.visible and game_menu._save_mode == 1,
			"continue presents the shared read-save scene")
		if slot == 4:
			_check(await _click_at(pilot, 620, 254), "the save page advances to slot four")
		if slot == 2 and not OS.get_environment("SANGUO_TITLE_SHOT").is_empty():
			var shot: Dictionary = await pilot._execute({"op": "screenshot"})
			_check(bool(shot.get("ok", false)), "the shared read-save scene is captured")
		var row: int = slot - 1 if slot < 4 else 0
		_check(await _click_at(pilot, 470, 140 + 150 * row),
			"the requested slot accepts normal read-page input")
		await _frames(8)
		_check(GameState.money == 1000 + slot * 100 \
			and int(GameState.flags.get(2099, -1)) == slot,
			"the actual read page restores the requested slot's unique state")
		_check(not title.visible and not game_menu.visible and main.current_map != null,
			"loading returns to a real map")
		main.current_map.set_process(false)
	_check(title.get_node_or_null("Content/SlotPanel") == null,
		"the title scene no longer contains a duplicate load panel")
	print("TITLE_LOAD_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
