extends Node
## Reusing a slot must not import entities from the slot's previous branch.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("SAVE_BRANCH_ISOLATION FAIL ", description)

func _frames(count: int = 5) -> void:
	for frame in count:
		await get_tree().process_frame

func _click(pilot: Node, entry: Dictionary) -> void:
	var point: Array = entry.get("input_position", [])
	_check(point.size() == 2, "the visible control exposes its input position")
	if point.size() == 2:
		var receipt: Dictionary = await pilot._execute(
			{"op": "click", "x": point[0], "y": point[1]})
		_check(bool(receipt.get("ok", false)), "normal control input has a receipt")
		await _frames()

func _click_at(pilot: Node, x: int, y: int) -> void:
	var receipt: Dictionary = await pilot._execute({"op": "click", "x": x, "y": y})
	_check(bool(receipt.get("ok", false)), "normal read-page input has a receipt")
	await _frames()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("save_branch_isolation_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	main.current_map.set_process(false)
	GameState.set_entity_stage(2312, 0, 0)
	GameState.set_entity_state(2312, "enabled", true)
	GameState.set_entity_stage(2306, 1, 2)
	GameState.set_flag(1014, 3)
	GameState.money = 1234
	_check(GameState.save_game(1) and GameState.save_game(2),
		"the old branch is saved to both isolated slots")
	_check(FileAccess.file_exists(GameState.save_path(1)) \
		and not FileAccess.file_exists(GameState.native_save_path(1)),
		"the old branch writes only JSON")
	var first_json := GameSaveRepository.read_json(root, 1)
	_check(first_json.get("entity_overrides", {}).has("2312"),
		"the old JSON branch contains its departure override")

	# An earlier branch has not visited these remote entities.
	GameState.entity_overrides.erase(2312)
	GameState.entity_overrides.erase(2306)
	GameState.set_flag(1014, 0)
	GameState.money = 5678
	_check(GameState.save_game(1) and GameState.save_game(2),
		"the earlier branch overwrites the same slots")
	var clean_json := GameSaveRepository.read_json(root, 1)
	_check(not clean_json.entity_overrides.has("2312"),
		"the new JSON has no departure override")
	_check(not FileAccess.file_exists(GameState.native_save_path(1)),
		"reusing the slot does not recreate a native save")
	var title = main.title_screen
	var pilot = main.diagnostics.get_node("StoryPilot")
	title.open()
	await _frames()
	for entry: Dictionary in pilot.snapshot(true).title_ui.menu:
		if entry.action == "continue":
			await _click(pilot, entry)
			break
	_check(main.game_menu.visible and main.game_menu._save_mode == 1,
		"continue opens the shared read-save scene")
	await _click_at(pilot, 470, 140)
	await _frames(8)
	main.current_map.set_process(false)
	_check(not title.visible and GameState.money == 5678,
		"the actual title GUI loads the intended JSON branch")
	_check(GameState.get_flag(1014) == 0,
		"the earlier branch keeps its departure flag")
	_check(GameState.get_entity_stage(2312, 0, 1) == 1 \
		and GameState.get_entity_stage(2306, 1, 1) == 1 \
		and not GameState.entity_overrides.has(2312),
		"v2 JSON does not import remote entities from another branch")
	_check(GameState.load_game(2), "second JSON slot reloads")
	_check(GameState.get_flag(1014) == 0 \
		and GameState.get_entity_stage(2312, 0, 1) == 1 \
		and GameState.get_entity_stage(2306, 1, 1) == 1,
		"second JSON slot keeps the newly saved branch")
	print("SAVE_BRANCH_ISOLATION ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	GameState.set_active_map(null)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
