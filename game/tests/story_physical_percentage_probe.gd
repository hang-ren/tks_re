extends Node
## Isolated Main fixture for the original War95 skill transaction through GUI input.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _completed_turns := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_PHYSICAL_PERCENTAGE FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_physical_percentage_probe requires isolated saves")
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
	member.skills = [115, 99]
	member.skill_states = {115: 20, 99: 20}
	member.skill_slots = [115, 99, -1, -1, -1, -1]
	member.max_mp = 379
	member.mp = 374
	member.mp_reduce = 0
	var battle = main.battle_ui
	battle._debug_auto = false
	battle._debug_autoplay = false
	battle._debug_speed = 8.0
	_check(battle._setup_battle(95), "the real War95 data loads")
	battle.show()
	var caster: Dictionary = battle.allies[0]
	var target: Dictionary = battle.enemies[0]
	_check(int(target.max_hp) == 11632, "the original giant Kun starts with 11632 HP")
	battle.active = caster
	battle._move_unit_to_cell(caster, Vector2i(10, 15))
	battle._move_unit_to_cell(target, Vector2i(11, 15))
	battle._effect_terrain[15 * 32 + 10] = 0
	battle._effect_terrain[15 * 32 + 11] = 0
	caster.hit = 999
	caster.mp = 374
	target.def = 9999
	target.magic_def = 100
	target.hp = 11632
	target.physical_resist = 50
	battle._focus_camera_on(caster)
	battle._open_action_menu(caster)
	battle._unit_turn_done.connect(func(): _completed_turns += 1)
	await get_tree().process_frame
	var pilot = main.diagnostics.get_node("StoryPilot")
	var commands: Array = pilot._battle_buttons(battle.cmd_root.get_node("Commands"))
	var command: Dictionary = {}
	for entry: Dictionary in commands:
		if String(entry.text) == GameData.skill_display_name(115):
			command = entry
	_check(not command.is_empty(), "equipped skill 115 appears before any movement")
	if not command.is_empty():
		var point: Array = command.input_position
		await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
	for frame in 4:
		await get_tree().process_frame
	var popup = battle.popup_panel
	_check(popup.visible, "the real command opens its skill list")
	var entries: Array = pilot._battle_buttons(popup._list, popup._scroll.get_global_rect())
	_check(entries.size() == 1, "the independent command lists exactly skill 115")
	if entries.size() == 1:
		var point: Array = entries[0].input_position
		await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
	await get_tree().process_frame
	_check(battle._state == "select_target" and battle._targets.has(target),
		"the normal skill selection exposes the adjacent original enemy")
	var position: Vector2 = battle.stage.to_global(battle.cell_to_px(11, 15))
	await pilot._execute({"op": "click", "x": position.x, "y": position.y})
	var deadline := Time.get_ticks_msec() + 8000
	while _completed_turns == 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(int(target.hp) == 8724, "GUI cast deals 2908 damage despite high defense")
	_check(int(caster.mp) == 339, "GUI cast spends exactly 35 MP")
	_check(_completed_turns == 1, "GUI cast completes its turn exactly once")
	if DisplayServer.get_name() != "headless":
		var receipt: Dictionary = await pilot._execute({"op": "screenshot"})
		_check(bool(receipt.get("ok", false)), "the rendered War95 result is captured")
	print("STORY_PHYSICAL_PERCENTAGE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	battle._cleanup()
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
