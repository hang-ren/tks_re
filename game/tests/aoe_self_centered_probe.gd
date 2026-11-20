extends Node
## 43D53C / 447DAC / 43D8B0: zero-range commands select and resolve at the caster.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _completed_turns := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("AOE_SELF_CENTERED FAIL ", description)

func _click(pilot: Node, point: Vector2) -> void:
	var receipt: Dictionary = await pilot._execute(
		{"op": "click", "x": point.x, "y": point.y})
	_check(bool(receipt.get("ok", false)), "GUI click is accepted")
	await get_tree().process_frame

func _wait_turn() -> void:
	var deadline := Time.get_ticks_msec() + 8000
	var before := _completed_turns
	while _completed_turns == before and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("aoe_self_centered_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_PARTY", "0,13")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var member: Dictionary = GameState.character(13)
	member.skills = [69, 77, 99]
	member.skill_states = {69: 21, 77: 30, 99: 20}
	member.skill_slots = [69, 99, -1, -1, -1, -1]
	member.mp = 190
	member.max_mp = 190
	var battle = main.battle_ui
	battle._debug_auto = false
	battle._debug_autoplay = false
	battle._debug_speed = 16.0
	_check(battle._setup_battle(53), "the real War53 data loads")
	battle.show()
	var caster: Dictionary = battle.allies[1]
	var first: Dictionary = battle.enemies[0]
	var second: Dictionary = battle.enemies[1]
	var outside: Dictionary = battle.enemies[2]
	for unit: Dictionary in battle.units:
		unit.alive = false
	for unit: Dictionary in [caster, first, second, outside]:
		unit.alive = true
		unit.hp = 10000
		unit.max_hp = 10000
		unit.def = 0
		unit.physical_resist = 0
	battle.active = caster
	battle._move_unit_to_cell(caster, Vector2i(22, 19))
	battle._move_unit_to_cell(first, Vector2i(27, 18))
	battle._move_unit_to_cell(second, Vector2i(22, 15))
	battle._move_unit_to_cell(outside, Vector2i(28, 18))
	battle._effect_terrain.fill(0)
	caster.hit = 999
	caster.atk = 999
	caster.mp = 190
	battle._focus_camera_on(caster)
	battle._open_action_menu(caster)
	battle._unit_turn_done.connect(func(): _completed_turns += 1)
	await get_tree().process_frame
	var pilot = main.diagnostics.get_node("StoryPilot")
	var commands: Array = pilot._battle_buttons(battle.cmd_root.get_node("Commands"))
	var command: Dictionary = {}
	for entry: Dictionary in commands:
		if String(entry.text) == GameData.skill_display_name(69):
			command = entry
	_check(not command.is_empty(), "shooting command appears before movement")
	if not command.is_empty():
		var point: Array = command.input_position
		await _click(pilot, Vector2(point[0], point[1]))
	var entries: Array = pilot._battle_buttons(
		battle.popup_panel._list, battle.popup_panel._scroll.get_global_rect())
	var scatter: Dictionary = {}
	for entry: Dictionary in entries:
		if int(entry.entry_id) == 77:
			scatter = entry
	_check(not scatter.is_empty(), "the real popup exposes learned scatter shot")
	if not scatter.is_empty():
		var point: Array = scatter.input_position
		await _click(pilot, Vector2(point[0], point[1]))
	_check(battle._state == "select_target", "scatter shot waits for a center click")
	_check(battle._targets == [caster], "only the caster is a selectable center")
	_check(battle.overlay.targets == [caster.cell], "only the caster grid is selectable")
	var shape := GameData.skill_kon_shape(13, 77)
	for pair in [[158, 6], [587, 1], [10, 3], [27, 3], [600, 2], [582, 2], [48, 3], [51, 2], [53, 1]]:
		var kon: Dictionary = GameData.tkkon_records[int(pair[0])]
		_check((int(kon.exec_mode) >> 8 & 0xff) == 0
			and (int(kon.target_param) >> 8 & 0xff) == int(pair[1])
			and (int(kon.target_param) & 0xff) == 0,
			"released zero-range record %d retains its effect radius" % int(pair[0]))
	var affected: Array = battle._compute_skill_effect_targets(caster, caster, shape, false, 77)
	_check(affected.has(first) and affected.has(second) and not affected.has(outside),
		"radius six includes distances six and four and excludes distance seven")
	first.status = 1 << 10
	_check(not battle._compute_skill_effect_targets(caster, caster, shape, false, 77).has(first),
		"protected enemy is excluded")
	first.status = 0
	battle._effect_terrain[15 * 32 + 22] = 1
	_check(not battle._compute_skill_effect_targets(caster, caster, shape, false, 77).has(second),
		"nonzero effect terrain is excluded")
	battle._effect_terrain[15 * 32 + 22] = 0
	var pending: Dictionary = battle._pending_skill.duplicate(true)
	var center: Vector2 = battle.stage.to_global(battle.cell_to_px(22, 19))
	battle._rng.reseed(1)
	await _click(pilot, center)
	await _wait_turn()
	_check(int(first.hp) < 10000 and int(second.hp) < 10000 and int(outside.hp) == 10000,
		"GUI cast damages the caster-centered targets")
	_check(int(caster.mp) == 165 and _completed_turns == 1,
		"GUI cast spends 25 MP and completes exactly one turn")
	for unit: Dictionary in [first, second, outside]:
		unit.hp = 10000
	battle.active = caster
	battle._pending_skill = pending
	battle._rng.reseed(1)
	await battle._execute_skill(first)
	_check(int(first.hp) < 10000 and int(second.hp) < 10000 and int(outside.hp) == 10000,
		"execution entry normalizes a supplied enemy center for AI callers")
	_check(int(caster.mp) == 140 and _completed_turns == 2,
		"second cast spends 25 MP and completes once")
	if DisplayServer.get_name() != "headless":
		var receipt: Dictionary = await pilot._execute({"op": "screenshot"})
		_check(bool(receipt.get("ok", false)), "rendered scatter shot is captured")
	print("AOE_SELF_CENTERED ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	battle._cleanup()
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
