extends Node
## Replay the original retreat in isolated Main, including unavailable rendering.

const MAIN := preload("res://app/main/Main.tscn")
const VM := preload("res://features/story/script_runtime/ScriptVM.tscn")
const DEFINE_ID := 290979840
var _main: Node
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("WAR8_RETREAT FAIL ", description)

func _war_body(nodes: Array) -> Array:
	for statement in nodes:
		if statement.name == "War" and statement.args == [8]:
			return statement.body
		if statement.body is Array:
			var found := _war_body(statement.body)
			if not found.is_empty():
				return found
	return []

func _case(draw: bool) -> void:
	_main._mount_scene(62, Vector2i(326, 476), 2)
	var map: MapScene = _main.current_map
	map.set_process(false)
	for entity in map.entities.values():
		entity.apply_runtime_raw(GameData.entity(entity.entity_id).raw.duplicate())
	_main.changing = false
	map.player_act = false
	map.entities[4440].set_entity_enabled(true)
	var parser: ScriptVM = VM.instantiate()
	var branch := _war_body(parser._get_ast(DEFINE_ID, GameData.define_body(DEFINE_ID)))
	parser.free()
	_check(not branch.is_empty(), "original War8 victory branch exists")
	if branch.is_empty():
		return
	# Start after War solely in the isolated fixture; never write a battle result.
	var owner: EntityRoot = map.entities[4440]
	map.set_script_pc(4440, int(branch[0].pc), -1)
	owner.record.script_define_id = DEFINE_ID
	map.player_act = false
	if not draw:
		RenderingServer.set_render_loop_enabled(false)
		for frame in 3:
			await get_tree().process_frame
	map._start_script(DEFINE_ID, 4440)
	map.set_process(true)
	var started := Time.get_ticks_msec()
	var saw_busy := false
	while Time.get_ticks_msec() - started < 14000:
		saw_busy = saw_busy or map.entities[1649].record.busy
		if map.speech_bubbles.is_waiting_for_talk_b():
			map.speech_bubbles.confirm_talk_b()
		if _main.dialogue.visible:
			_main.dialogue.advance_now()
		if not map.vm_scripts.has(4440) and map.player_act and not map.input_locked:
			break
		await get_tree().process_frame
	var label := "draw=%s " % draw
	print("WAR8_RETREAT ", label, "elapsed=", Time.get_ticks_msec() - started,
		" vms=", map.vm_scripts.keys(), " redraw=", map._redraw_scripts.size())
	for id in [1649, 4429]:
		var tiger: EntityRoot = map.entities[id]
		print("WAR8_RETREAT tiger=", id, " position=", tiger.position,
			" moving=", tiger.moving, " flags=", tiger.record.flags,
			" target=", tiger.record.walk_target, " wait=", tiger.record.script_wait_ticks)
		_check(not tiger.enabled_state and not tiger.record.busy,
			label + "tiger %d finishes moving and is disabled" % id)
	_check(saw_busy, label + "original SetWalk actually runs")
	_check(not map.vm_scripts.has(4440) and map._redraw_scripts.is_empty(),
		label + "victory interpreter and redraw ownership finish")
	_check(map.player_act and not map.input_locked,
		label + "original PlayerAct returns control")
	_check(_main.diagnostics.get_node("StoryPilot")._safe_to_save(),
		label + "normal save boundary is available")
	if not draw:
		RenderingServer.set_render_loop_enabled(true)
	if map.vm_scripts.has(4440):
		map.vm_scripts[4440].abort()
	for frame in 4:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	OS.set_environment("SANGUO_SCENE", "62")
	OS.set_environment("SANGUO_X", "326")
	OS.set_environment("SANGUO_Y", "476")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_main.diagnostics.get_node("StoryPilot").map_speed = 1.0
	_main.title_screen.hide()
	await _case(true)
	if DisplayServer.get_name() != "headless":
		await _case(false)
	print("WAR8_RETREAT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
