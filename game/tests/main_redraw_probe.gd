extends Node
## Original Enable/Redraw fragments on the real Main and original Ani assets.

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const VM_SCENE: PackedScene = preload("res://features/story/script_runtime/ScriptVM.tscn")

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for sample in [[4, 20316416, 310, 1657, 550, 70],
			[18, 284950784, 4348, 1513, 549, 71]]:
		await _run_original_fragment(sample)
	print("MAIN_REDRAW_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_original_fragment(sample: Array) -> void:
	var scene_id := int(sample[0])
	var define_id := int(sample[1])
	var owner_id := int(sample[2])
	var effect_id := int(sample[3])
	var block := int(sample[4])
	var frames := int(sample[5])
	var original: Dictionary = GameData.entity(effect_id)
	OS.set_environment("SANGUO_SCENE", str(scene_id))
	OS.set_environment("SANGUO_X", str(int(original.x)))
	OS.set_environment("SANGUO_Y", str(int(original.y)))
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var map: MapScene
	for _frame in 120:
		map = _main.get("current_map") as MapScene
		if map != null and map.player != null:
			break
		await get_tree().process_frame
	_check("scene_%d_loaded" % scene_id, map != null and map.player != null)
	if map == null or map.player == null:
		await _cleanup_main()
		return
	map._abort_scripts_and_walks()
	map.set_process(false)
	for _frame in 3:
		await get_tree().process_frame
	var effect: EntityRoot = map.entities.get(effect_id)
	_check("effect_%d_loaded" % effect_id, effect != null)
	if effect == null:
		await _cleanup_main()
		return
	_check("effect_%d_original_Ani" % effect_id,
		effect.record.ani_block == block and effect.record.tick_frames == 2
		and effect.record.ani_start == 0 and effect.record.ani_end == 34)
	_check("effect_%d_initially_disabled" % effect_id, not effect.enabled_state)
	_check("effect_%d_has_Ani_frames" % effect_id, effect.animator != null
		and effect.sprite.sprite_frames != null
		and effect.sprite.sprite_frames.get_frame_count("ani") == 35)
	var vm: ScriptVM = VM_SCENE.instantiate()
	map.add_child(vm)
	vm.setup(map, null, null)
	vm.owner_entity_id = owner_id
	var ast := vm._get_ast(define_id, GameData.define_body(define_id))
	var fragment: Array = []
	var redraw_pc := -1
	for index in range(1, ast.size()):
		if ast[index].name == "Redraw" and ast[index - 1].name == "Enable" \
				and ast[index - 1].args == [effect_id]:
			fragment = [ast[index - 1], ast[index]]
			redraw_pc = int(ast[index].pc)
			_check("effect_%d_original_Redraw_argument" % effect_id, ast[index].args == [frames])
			break
	_check("effect_%d_original_fragment_found" % effect_id, not fragment.is_empty())
	if fragment.is_empty():
		await _cleanup_main()
		return
	var state := {"done": false}
	var task := func() -> void:
		await vm._exec_nodes(fragment)
		state.done = true
	task.call()
	_check("effect_%d_enabled_by_script" % effect_id,
		effect.enabled_state and effect.visible_state)
	_check("effect_%d_PC_stays_on_Redraw" % effect_id, vm.script_pc == redraw_pc)
	var started_at := Time.get_ticks_msec()
	var seen_frames: Dictionary = {}
	var pc_held := true
	var shot_saved := false
	while not state.done and Time.get_ticks_msec() - started_at < 10000:
		pc_held = pc_held and vm.script_pc == redraw_pc
		seen_frames[effect.sprite.frame] = true
		if not shot_saved and effect.sprite.frame in range(10, 25):
			shot_saved = await _capture_effect(effect_id)
		await get_tree().process_frame
	_check("effect_%d_Redraw_completes" % effect_id, state.done)
	_check("effect_%d_PC_held_until_return" % effect_id, pc_held)
	_check("effect_%d_PC_advances_two_WORD" % effect_id, vm.script_pc == redraw_pc + 2)
	_check("effect_%d_animation_advances" % effect_id, seen_frames.size() >= 10)
	_check("effect_%d_animation_reaches_end" % effect_id, effect.sprite.frame == 34)
	_check("effect_%d_wait_counter_consumed" % effect_id, effect.record.script_wait_ticks == 0)
	_check("effect_%d_tick_counter_once_per_pass" % effect_id,
		effect.record.script_tick_count == frames % 2)
	_check("effect_%d_dispatch_mode_released" % effect_id, map._redraw_scripts.is_empty())
	print("MAIN_REDRAW effect=", effect_id, " passes=", frames,
		" frames_seen=", seen_frames.size(), " final_frame=", effect.sprite.frame,
		" elapsed_ms=", Time.get_ticks_msec() - started_at,
		" owner_pc=", vm.script_pc, " tick=", effect.record.script_tick_count)
	if not state.done:
		vm.abort()
		for _frame in 3:
			await get_tree().process_frame
	await _cleanup_main()

func _capture_effect(effect_id: int) -> bool:
	var prefix := OS.get_environment("SANGUO_REDRAW_SHOT")
	if prefix.is_empty() or DisplayServer.get_name() == "headless":
		return true
	await RenderingServer.frame_post_draw
	var error := get_viewport().get_texture().get_image().save_png(
		"%s_%d.png" % [prefix, effect_id])
	_check("effect_%d_screenshot_saved" % effect_id, error == OK)
	return true

func _cleanup_main() -> void:
	GameState.set_active_map(null)
	if is_instance_valid(_main):
		_main.queue_free()
		for _frame in 3:
			await get_tree().process_frame
	_main = null

func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		errors.append(label)
