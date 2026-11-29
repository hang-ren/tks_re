extends Node
## Replay an offline puzzle plan through the real Main GUI in isolated saves.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_PUZZLE_CLICK FAIL ", description)

func _cells(board: Control) -> Array:
	var result: Array = []
	for piece in board._t1_pieces:
		var cell: Vector2i = piece.cell
		result.append(cell.y * 4 + cell.x)
	return result

func _same_cells(actual: Array, expected: Array) -> bool:
	if actual.size() != expected.size():
		return false
	for index in actual.size():
		if int(actual[index]) != int(expected[index]):
			return false
	return true

func _click(pilot: Node, coordinates: Array) -> void:
	var receipt: Dictionary = await pilot._execute({
		"op": "click", "x": float(coordinates[0]), "y": float(coordinates[1])
	})
	_check(bool(receipt.get("ok", false)), "normal GUI accepted click")
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	var plan_path := OS.get_environment("SANGUO_PUZZLE_PLAN")
	if save_root.is_empty() or plan_path.is_empty():
		push_error("story_puzzle_click_probe requires isolated saves and a plan")
		get_tree().quit(2)
		return
	var plan = JSON.parse_string(FileAccess.get_file_as_string(plan_path))
	if not plan is Dictionary or not plan.has("steps") or plan.puzzle != "Type1":
		push_error("invalid offline Type1 plan")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", save_root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var pilot = main.diagnostics.get_node("StoryPilot")
	var ui = main.minigame_ui
	ui.open.call_deferred(1)
	for frame in 3:
		await get_tree().process_frame
	var board = ui.get_active_board()
	_check(ui.visible, "real Type1 board is visible")
	_check(_same_cells(_cells(board), plan.initial), "actual initial board matches the plan")
	for index in plan.steps.size():
		var step: Dictionary = plan.steps[index]
		_check(_same_cells(_cells(board), step.before), "board matches before move %d" % index)
		if _errors > 0:
			break
		await _click(pilot, step.clicks[0])
		_check(int(board._t1_selected) == int(step.piece), "GUI selected planned piece")
		await _click(pilot, step.clicks[1])
		_check(_same_cells(_cells(board), step.after), "GUI performed one legal cell move")
		if index == 57 and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			_check(image.save_png(save_root.path_join("midpoint.png")) == OK,
				"windowed midpoint screenshot saved")
	_check(int(board._t1_pieces[0].cell.x) == 1 and int(board._t1_pieces[0].cell.y) == 3,
		"large block reached the exit through GUI clicks")
	await get_tree().create_timer(1.0).timeout
	_check(not ui.visible, "normal success signal closed the puzzle")
	_check(not main.battle_ui.visible and not main.ending_ui.visible,
		"isolated diagnostic did not enter a battle or an ending")
	print("STORY_PUZZLE_CLICK ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
