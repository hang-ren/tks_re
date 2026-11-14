extends Node
## DEFINE65601536's SetWalk/WaitWalk pair on the original scene 6 terrain.

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const VM_SCENE: PackedScene = preload("res://features/story/script_runtime/ScriptVM.tscn")

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "6")
	OS.set_environment("SANGUO_X", "290")
	OS.set_environment("SANGUO_Y", "576")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN_SCENE.instantiate()
	add_child(main)
	var map: MapScene
	for _frame in 120:
		map = main.get("current_map") as MapScene
		if map != null and map.player != null:
			break
		await get_tree().process_frame
	_check("original_scene_loaded", map != null and map.player != null)
	if map != null and map.player != null:
		map._abort_scripts_and_walks()
		map.set_process(false)
		for _frame in 3:
			await get_tree().process_frame
		await _run_original_pair(map)
	GameState.set_active_map(null)
	main.queue_free()
	for _frame in 3:
		await get_tree().process_frame
	print("MAIN_WAITWALK_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_original_pair(map: MapScene) -> void:
	var target: EntityRoot = map.entities.get(2004)
	_check("original_character_loaded", target != null and target.record != null)
	if target == null or target.record == null:
		return
	_check("original_bit28_character", (target.record.flags & 0x10000000) != 0)
	_check("original_walk_budget", target.record.walk_step_pixels == 5)
	_check("original_character_has_frames", target.sprite != null
		and target.sprite.sprite_frames != null)
	var vm: ScriptVM = VM_SCENE.instantiate()
	map.add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = 1001
	var ast := vm._get_ast(65601536, GameData.define_body(65601536))
	var fragment: Array = []
	var final_position: Dictionary = {}
	var wait_pc := -1
	for index in range(1, ast.size() - 1):
		if ast[index].name == "WaitWalk" and ast[index].args == [2004, 1] \
				and ast[index - 1].name == "SetWalk" \
				and ast[index - 1].args == [2004, 228, 638]:
			fragment = [ast[index - 1], ast[index]]
			final_position = ast[index + 1]
			wait_pc = int(ast[index].pc)
			break
	_check("original_pair_found", not fragment.is_empty())
	_check("original_following_SetPos", final_position.get("args", []) == [2004, 228, 638, 2])
	if fragment.is_empty():
		return
	# The preceding original SetWalk's destination is the later pair's start.
	target.set_map_position(Vector2(270, 602))
	target.set_entity_visible(true)
	target.set_entity_enabled(true)
	target.record.script_wait_ticks = 0
	map.player_act = false
	map.camera.position = target.position
	map.camera.reset_smoothing()
	var state := {"done": false}
	var task := func() -> void:
		await vm._exec_nodes(fragment)
		state.done = true
	task.call()
	_check("synchronous_mode_active", map._redraw_scripts.has(vm))
	_check("command_PC_held", vm.script_pc == wait_pc)
	var start_position := Vector2(270, 602)
	var seen_positions: Dictionary = {}
	var seen_frames: Dictionary = {}
	var held_pc := true
	var started_at := Time.get_ticks_msec()
	while not state.done and Time.get_ticks_msec() - started_at < 5000:
		held_pc = held_pc and vm.script_pc == wait_pc
		seen_positions[Vector2i(target.position)] = true
		seen_frames[target.record.frame_global] = true
		await get_tree().process_frame
	_check("original_pair_returns", state.done)
	_check("original_pair_releases_busy", not target.record.busy)
	_check("original_pair_moves_on_original_terrain", target.position != start_position)
	_check("original_pair_observes_multiple_steps", seen_positions.size() >= 3)
	_check("original_pair_animates", seen_frames.size() >= 2)
	_check("original_pair_holds_PC", held_pc)
	_check("original_pair_advances_PC", vm.script_pc == wait_pc + 3)
	_check("original_pair_releases_mode", map._redraw_scripts.is_empty())
	_check("Act0_suppresses_portals", map.pending_scene_change.is_empty())
	var position_before_setpos := target.position
	if state.done:
		await vm._exec_nodes([final_position])
		_check("original_SetPos_finishes_at_target", target.position == Vector2(228, 638))
		_check("original_SetPos_finishes_facing2", target.direction == 2)
		var shot := OS.get_environment("SANGUO_WAITWALK_SHOT")
		if not shot.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check("screenshot_saved",
				get_viewport().get_texture().get_image().save_png(shot) == OK)
	else:
		vm.abort()
		for _frame in 3:
			await get_tree().process_frame
	print("MAIN_WAITWALK define=65601536 entity=2004 pc=", wait_pc, "->", vm.script_pc,
		" steps=", seen_positions.size(), " frames=", seen_frames.size(),
		" stopped=", position_before_setpos, " final=", target.position,
		" elapsed_ms=", Time.get_ticks_msec() - started_at)

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		errors.append(label)
