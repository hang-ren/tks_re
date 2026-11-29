extends Node

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_OCCLUSION FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	OS.set_environment("SANGUO_SCENE", "35")
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var pilot: Node = main.diagnostics.get_node("StoryPilot")
	var battle: Node = main.battle_ui
	battle._debug_auto = false
	battle._debug_autoplay = false
	battle.open(5, 0, true)
	var deadline := Time.get_ticks_msec() + 10000
	while battle._state != "menu" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(battle.visible and battle._state == "menu", "real War5 reaches its action menu")
	var actor: Dictionary = battle.active
	var foe: Dictionary = {}
	for unit in battle.units:
		if not unit.ally and unit.warpc_id == 92:
			foe = unit
			break
	_check(not actor.is_empty() and not foe.is_empty(), "real actor and Li Yong exist")
	if actor.is_empty() or foe.is_empty():
		get_tree().quit(1)
		return
	# Isolated fixture reproduces the official overlapped cell and adjacent actor.
	actor.cell = Vector2i(10, 12)
	actor.node.position = battle.cell_to_px(10, 12)
	foe.cell = Vector2i(12, 12)
	foe.node.position = battle.cell_to_px(12, 12)
	battle._update_occupied()
	battle.stage.scale = Vector2(0.8377, 0.8377)
	battle.stage.position = Vector2(531.38, 157.85) \
		- battle.cell_to_px(11, 12) * battle.stage.scale
	battle._open_action_menu(actor)
	battle._on_move_pressed()
	await get_tree().process_frame
	var detail: Dictionary = pilot.snapshot(true).battle
	var center: Vector2 = battle.stage.to_global(battle.cell_to_px(11, 12))
	var point: Vector2 = center + battle.stage.global_transform.basis_xform(Vector2(44.8, 0))
	_check(battle.cell_from_screen(point) == Vector2i(11, 12),
		"offset point maps to exactly the same cell")
	var center_blocked := false
	var offset_blocked := false
	for command in detail.commands:
		var rect := Rect2(Vector2(command.rect[0][0], command.rect[0][1]),
			Vector2(command.rect[1][0], command.rect[1][1]))
		center_blocked = center_blocked or rect.has_point(center)
		offset_blocked = offset_blocked or rect.has_point(point)
	_check(not center_blocked and not offset_blocked,
		"movement selection hides commands and exposes both cell hit points")
	_check(battle._reachable.has(Vector2i(11, 12)), "covered fixture cell is legally reachable")
	var response: Dictionary = await pilot._execute({"op": "click",
		"x": point.x, "y": point.y, "battle_token": detail.input_token})
	deadline = Time.get_ticks_msec() + 5000
	while battle._state != "menu" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(response.ok and actor.cell == Vector2i(11, 12),
		"normal guarded GUI offset moves to exactly the requested cell")
	actor.cell = Vector2i(10, 12)
	actor.node.position = battle.cell_to_px(10, 12)
	foe.cell = Vector2i(11, 12)
	foe.node.position = battle.cell_to_px(11, 12)
	battle._update_occupied()
	battle._open_action_menu(actor)
	battle._on_attack_pressed()
	await get_tree().process_frame
	detail = pilot.snapshot(true).battle
	if DisplayServer.get_name() != "headless":
		var shot: Dictionary = await pilot._execute({"op": "screenshot"})
		print("BATTLE_OCCLUSION screenshot=", shot.get("path", ""))
	var hp_before: int = foe.hp
	var serial_before: int = battle._turn_serial
	response = await pilot._execute({"op": "click",
		"x": point.x, "y": point.y, "battle_token": detail.input_token})
	deadline = Time.get_ticks_msec() + 5000
	while battle._turn_serial == serial_before and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(response.ok and (battle._turn_serial > serial_before or foe.hp < hp_before),
		"normal guarded GUI offset dispatches the attack")
	print("BATTLE_OCCLUSION ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors,
		" center=", center, " point=", point)
	get_tree().quit(0 if _errors == 0 else 1)
