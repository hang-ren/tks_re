extends Node

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node
var _clicks := 0
var _escape_result := 999

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_PILOT FAIL ", description)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_pilot_probe requires an isolated SANGUO_SAVE_ROOT")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	OS.set_environment("SANGUO_SCENE", "12")
	_main = MAIN.instantiate()
	add_child(_main)
	await _frames(8)
	var diagnostics = _main.diagnostics
	var pilot = diagnostics.get_node("StoryPilot")
	var driver = diagnostics.play_driver
	_check(_main.current_map != null, "real Main mounted")
	_check(FileAccess.file_exists(pilot.run_root.path_join("state.json")), "state published")
	_check(pilot.snapshot().viewport == [640.0, 480.0], "logical viewport coordinates")

	var response: Dictionary = await pilot._execute({"op": "configure",
		"map_speed": 4.0, "battle_speed": 8.0})
	_check(response.ok, "configure acknowledged")
	response = await pilot._execute({"op": "configure", "reward_multiplier": 10})
	_check(response.ok and response.reward_multiplier == 10 \
		and pilot.snapshot().reward_multiplier == 10, "explicit reward multiplier is observable")
	var map = _main.current_map
	var stamp: int = map._logic_frame_stamp_msec
	map._logic_frame_stamp_msec = 1000
	_check(map.claim_logic_frame(1020), "explicit story mode accelerates shared clock")
	OS.set_environment("SANGUO_STORY_RUN", "")
	map._logic_frame_stamp_msec = 1000
	_check(not map.claim_logic_frame(1059), "ordinary clock still waits 60ms")
	_check(map.claim_logic_frame(1060), "ordinary clock submits at 60ms")
	OS.set_environment("SANGUO_STORY_RUN", pilot.run_root)
	map._logic_frame_stamp_msec = stamp

	_main.dialogue.show_choice("probe branch", ["first", "second"])
	await get_tree().create_timer(0.3, true, false, true).timeout
	var choice: Dictionary = pilot.snapshot().choice
	_check(choice.active, "auto narration never accepts choice")
	_check(Engine.time_scale == 1.0, "choice runs at normal speed")
	response = await pilot._execute({"op": "choice", "index": 0, "token": "stale"})
	_check(not response.ok and _main.dialogue._choice_active, "stale choice refused")
	response = await pilot._execute({"op": "click", "x": 320, "y": 240})
	_check(not response.ok and _main.dialogue._choice_active, "blind click cannot choose")
	response = await pilot._execute({"op": "save", "slot": 1})
	_check(not response.ok, "save during choice refused")
	response = await pilot._execute({"op": "choice", "index": 1, "token": choice.token})
	_check(response.ok and response.index == 1, "explicit current choice accepted")
	await _frames(3)

	response = await pilot._execute({"op": "play", "spec": "menu:skills;wait:0.05;menuclose;dump"})
	_check(response.ok, "menu sequence accepted")
	var deadline := Time.get_ticks_msec() + 3000
	var saw_pause := false
	while not driver.finished and Time.get_ticks_msec() < deadline:
		saw_pause = saw_pause or get_tree().paused
		await get_tree().process_frame
	_check(saw_pause, "real menu paused SceneTree")
	_check(driver.finished and driver.failures == 0 and not get_tree().paused,
		"driver finishes through pause and closes menu")

	response = await pilot._execute({"op": "play", "spec": "assert:bad;wait:20"})
	await _frames(3)
	_check(driver.finished and driver.failures == 1 and driver.index == 0,
		"first failure halts before next operation")
	response = await pilot._execute({"op": "play", "spec": "dump"})
	await _frames(3)
	_check(driver.finished and driver.failures == 0, "next plan resets all driver state")

	response = await pilot._execute({"op": "save", "slot": 1})
	_check(response.ok, "legal stable save writes both formats")
	var before: Dictionary = pilot.snapshot(true)
	if response.ok:
		_main._on_title_load(1)
		await _frames(5)
		var after: Dictionary = pilot.snapshot(true)
		_check(before.scene == after.scene and before.position == after.position,
			"normal load callback restores scene and position")
		var restored: bool = JSON.parse_string(JSON.stringify(before.party)) \
			== JSON.parse_string(JSON.stringify(after.party)) \
			and JSON.parse_string(JSON.stringify(before.items)) \
			== JSON.parse_string(JSON.stringify(after.items))
		if not restored:
			print("STORY_PILOT before=", JSON.stringify(before.party),
				" after=", JSON.stringify(after.party),
				" items_before=", before.items, " items_after=", after.items)
		_check(restored, "load restores party, skills, equipment and inventory")

	Engine.time_scale = 4.0
	_main.battle_ui._debug_speed = 8.0
	_main.battle_ui._start_speed_scale()
	_check(Engine.time_scale == 8.0, "battle uses configured speed")
	_main.battle_ui._end_speed_scale()
	_check(Engine.time_scale == 4.0, "battle restores previous map speed")

	# The isolated opening save has no learned commands. Equip skill 98 on the
	# in-memory character so both the scripted and random-encounter escape
	# paths exercise the same original command-slot rule.
	var hero_fixture: Dictionary = GameState.character(0)
	var hero_slots: Array = hero_fixture.get("skill_slots", []).duplicate()
	while hero_slots.size() < 6:
		hero_slots.append(-1)
	hero_slots[0] = 98
	hero_fixture["skill_slots"] = hero_slots
	var hero_skills: Array = hero_fixture.get("skills", []).duplicate()
	if not hero_skills.has(98):
		hero_skills.append(98)
	hero_fixture["skills"] = hero_skills
	GameState.characters[0] = hero_fixture

	var battle = _main.battle_ui
	battle._debug_auto = false
	battle._debug_autoplay = false
	battle.open(101, 0, true)
	deadline = Time.get_ticks_msec() + 8000
	while battle._state != "menu" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(battle.visible and battle._state == "menu", "real battle reaches normal player input")
	if battle.visible and battle._state == "menu":
		var context: Dictionary = pilot.snapshot(true).battle
		_check(context.id == 101 and not context.active.is_empty() \
			and context.has("generation") and context.has("hint"),
			"battle inspection identifies the actual battle and active unit")
		_check(context.input_token.length() == 64 and context.active.warpc_id == 0,
			"battle observation identifies the actor and current input context")
		response = await pilot._execute({"op": "click", "x": 320, "y": 220,
			"battle_token": "stale"})
		_check(not response.ok and response.error == "stale_battle_context" \
			and battle._state == "menu",
			"stale battle click is refused before normal input dispatch")
		var has_wait_command := false
		for command in context.commands:
			if String(command.text).replace(" ", "") == "休息":
				has_wait_command = true
				break
		_check(context.commands.size() == 5 and has_wait_command,
			"battle inspection reports actual visible command buttons")
		for command: Dictionary in context.commands:
			if String(command.text).replace(" ", "").replace("動", "动") == "移动":
				await pilot._execute({"op": "click", "x": command.input_position[0],
					"y": command.input_position[1], "battle_token": context.input_token})
				break
		context = pilot.snapshot(true).battle
		var target: Dictionary = {}
		for entry in context.reachable:
			var cell := Vector2i(int(entry.cell[0]), int(entry.cell[1]))
			var point := Vector2(entry.input_position[0], entry.input_position[1])
			if cell != battle.active["cell"] and get_viewport().get_visible_rect().has_point(point):
				target = entry
				break
		var old_cell: Vector2i = battle.active["cell"]
		var target_point := Vector2.ZERO if target.is_empty() else \
			Vector2(target.input_position[0], target.input_position[1])
		_check(not target.is_empty() and battle.cell_from_screen(target_point) \
			== Vector2i(int(target.cell[0]), int(target.cell[1])),
			"legal grid input position round trips through the real board projection")
		driver.load_spec("walk:0,0")
		driver.started = true
		driver.step_timer = 0.9
		driver.timeout_seconds = 1.0
		driver.tick(0.2)
		_check(driver.step_timer == 0.9 and driver.failures == 0,
			"navigation timeout pauses while a real battle owns input")
		driver.finished = true
		if not target.is_empty():
			response = await pilot._execute({"op": "click",
				"x": target_point.x, "y": target_point.y, "battle_token": context.input_token})
			deadline = Time.get_ticks_msec() + 4000
			while battle._state != "menu" and Time.get_ticks_msec() < deadline:
				await get_tree().process_frame
			_check(response.ok and battle.active["cell"] != old_cell and battle._state == "menu",
				"virtual click moves normally to a legal battle cell")
			response = await pilot._execute({"op": "click", "x": 320, "y": 220,
				"battle_token": context.input_token})
			_check(not response.ok and response.error == "stale_battle_context" \
				and battle._state == "menu", "movement invalidates the previous battle input context")
		var wait_button: Dictionary = {}
		for button in pilot.snapshot(true).battle.commands:
			if String(button.text).replace(" ", "") == "休息":
				wait_button = button
				break
		_check(not wait_button.is_empty(), "normal wait command exposes its current input position")
		await pilot._execute({"op": "battle_auto", "enabled": true})
		if not wait_button.is_empty():
			var serial: int = battle._turn_serial
			response = await pilot._execute({"op": "click",
				"x": wait_button.input_position[0], "y": wait_button.input_position[1]})
			await _frames(3)
			_check(response.ok and (battle._state == "busy" or battle._turn_serial > serial),
				"virtual wait click releases the already waiting player turn")
		deadline = Time.get_ticks_msec() + 15000
		while battle.visible and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		_check(not battle.visible, "normal AI battle reaches its result and returns")
		_check(not pilot.battle_auto and not battle._debug_auto and not battle._debug_autoplay,
			"automatic battle input ends with this battle instead of leaking into the next one")
		var rewards: Dictionary = pilot.snapshot(true).battle.rewards
		_check(rewards.multiplier == 10 and not rewards.granted_exp.is_empty() \
			and int(rewards.granted_jp.get(0, 0)) > 0 \
			and int(rewards.granted_jp.get(0, 0)) == rewards.base_jp_pool * 10,
			"normal victory applies tenfold rewards through the real result path")

	await pilot._execute({"op": "battle_auto", "enabled": false})
	map = _main.current_map
	map._start_encounter(101)
	deadline = Time.get_ticks_msec() + 8000
	while battle._state != "menu" and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(battle.visible and map.battle_requested, "random battle owns real map input")
	var flee_button: Dictionary = {}
	for button in pilot.snapshot(true).battle.get("commands", []):
		if String(button.text).replace(" ", "").replace("脫", "脱").begins_with("脱"):
			flee_button = button
			break
	var escape_seed := 0
	# A fixed fixture seed exercises the normal random check, button and return
	# path without substituting a battle result or modifying a party member.
	for candidate_seed in range(1, 257):
		var random := TksRandom.new(candidate_seed)
		if random.range_int(0, 99) < int(battle.active.get("luk", 0)):
			escape_seed = candidate_seed
			break
	_check(not flee_button.is_empty() and escape_seed > 0, "escape button and valid deterministic seed")
	battle.finished.connect(func(result: int) -> void: _escape_result = result, CONNECT_ONE_SHOT)
	if not flee_button.is_empty() and escape_seed > 0:
		battle._rng.reseed(escape_seed)
		response = await pilot._execute({"op": "click",
			"x": flee_button.input_position[0], "y": flee_button.input_position[1]})
	deadline = Time.get_ticks_msec() + 8000
	while battle.visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await _frames(3)
	_check(response.ok and _escape_result == -1, "real virtual escape returns the battle escape code")
	_check(is_instance_valid(map) and _main.current_map == map \
		and not _main.changing and not map.input_locked and not _main.title_screen.visible,
		"normal random escape resumes the same map instead of game over")

	response = await pilot._execute({"op": "click", "x": -1, "y": 0})
	_check(not response.ok, "out of viewport click refused")
	response = await pilot._execute({"op": "save", "slot": 99})
	_check(not response.ok, "invalid save slot refused")
	response = await pilot._execute({"op": "play", "spec": "teleport:12"})
	_check(not response.ok, "bypass operation refused")
	response = await pilot._execute({"op": "play", "spec": "walk:619,394",
		"expected_scene": 2})
	_check(not response.ok and response.error == "scene_changed" and driver.finished,
		"stale world plan is refused before changing the completed driver")

	var input_layer := CanvasLayer.new()
	input_layer.layer = 100
	_main.add_child(input_layer)
	var input_button := Button.new()
	input_button.position = Vector2(270, 200)
	input_button.size = Vector2(100, 40)
	input_button.pressed.connect(func() -> void: _clicks += 1)
	input_layer.add_child(input_button)
	get_tree().root.size = Vector2i(1280, 960)
	await _frames(3)
	response = await pilot._execute({"op": "click", "x": 320, "y": 220})
	await _frames(3)
	_check(response.ok and _clicks == 1, "logical click reaches a GUI button in a scaled window")
	input_layer.queue_free()
	await _frames(3)
	_main._return_to_title()
	response = await pilot._execute({"op": "click", "x": 320, "y": 314})
	await _frames(3)
	_check(response.ok and _main.opening_cutscene.visible and not _main.title_screen.visible,
		"logical click starts a real new game from the title")
	var captions: Array[String] = []
	for index in 3:
		deadline = Time.get_ticks_msec() + 5000
		var opening = _main.opening_cutscene
		while opening.visible and not (opening._prompt.visible and opening._waiting) \
				and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		var caption := String(opening._caption.text)
		_check(opening.visible and opening._prompt.visible and not captions.has(caption),
			"opening caption %d becomes ready" % index)
		captions.append(caption)
		response = await pilot._execute({"op": "key", "key": "Enter"})
		await _frames(3)
		print("STORY_PILOT caption ", index, " after key ", pilot.snapshot().get("opening_caption", {}))
	deadline = Time.get_ticks_msec() + 5000
	while _main.opening_cutscene.visible and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(not _main.opening_cutscene.visible and is_instance_valid(_main.current_map),
		"ordinary Enter inputs finish all opening captions and mount the real map")
	print("STORY_PILOT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
