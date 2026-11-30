extends Node
## Initial zero stages stay dormant until an original SetNowDef arms the chain.

const MAIN := preload("res://app/main/Main.tscn")
const VM := preload("res://features/story/script_runtime/ScriptVM.tscn")

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_INITIAL_STAGE FAIL ", description)

func _activation_commands(nodes: Array, target: int) -> Array:
	var result: Array = []
	for statement: Dictionary in nodes:
		if statement.name == "SetNowDef" and statement.args == [target, 2, 1]:
			result.append(statement)
		for key in ["body", "else_body"]:
			var children = statement.get(key)
			if children is Array:
				result.append_array(_activation_commands(children, target))
	return result

func _wait_for_transition(main: Node, scene_id: int) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline:
		if main.current_map != null and main.current_map.scene_id == scene_id:
			# Inspect arrival before unrelated automatic scripts can start.
			main.current_map.set_process(false)
			if not main.changing:
				return true
		await get_tree().process_frame
	return false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("story_initial_stage_probe requires isolated saves")
		get_tree().quit(2)
		return
	GameState.reset_new_game()
	OS.set_environment("SANGUO_SCENE", "171")
	OS.set_environment("SANGUO_X", "200")
	OS.set_environment("SANGUO_Y", "400")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	var vm: ScriptVM = VM.instantiate()
	add_child(vm)
	_check(map.scene_id == 171, "real Main mounts Luoyang exterior")

	var dormant := 0
	var mismatches := 0
	for entity_id in GameData.entities:
		for chain in 3:
			var base := GameData.entity_raw_value(entity_id, 33 + chain)
			if base == 0 and GameData.entity_max_stage(entity_id, chain) > 0 \
					and GameData.entity_chain_head(entity_id, chain) > 0:
				dormant += 1
				if map._current_stage(entity_id, chain) != 0 \
						or map._current_define_for_chain(entity_id, chain) != -1:
					mismatches += 1
	_check(dormant > 0 and mismatches == 0,
		"all dormant original chains stay zero, total=%d mismatches=%d" % [
			dormant, mismatches])
	print("STORY_INITIAL_STAGE AUDIT dormant=%d mismatches=%d" % [dormant, mismatches])
	for entity_id in [751, 2075]:
		_check(map._current_stage(entity_id, 1) == 0,
			"portal %d starts at B stage zero" % entity_id)
		_check(map._current_define_for_chain(entity_id, 1) == -1,
			"portal %d has no active B DEFINE" % entity_id)
	_check(map._current_define_for_chain(780, 1) == 51118336,
		"nonzero original child interaction remains active")

	var diaochan_ast := vm._get_ast(87752960, GameData.define_body(87752960))
	var diaochan_arms := _activation_commands(diaochan_ast, 2075)
	_check(diaochan_arms.size() == 2, "both original Diaochan choices arm portal 2075")
	for statement in diaochan_arms:
		GameState.entity_overrides.erase(2075)
		_check(map._current_define_for_chain(2075, 1) == -1,
			"Diaochan portal is dormant before its original activation")
		await vm._exec_nodes([statement])
		_check(map._current_stage(2075, 1) == 1 \
				and map._current_define_for_chain(2075, 1) == 135987456,
			"original SetNowDef arms the Diaochan portal")
	GameState.set_entity_stage(2075, 1, 0)
	_check(map._current_define_for_chain(2075, 1) == -1,
		"explicit zero override keeps a chain dormant")
	await vm._exec_cmd("SetNowDef", [2075, 2, 1])

	_check(GameState.save_game(7), "JSON and native checkpoint saved")
	for native_only in [false, true]:
		GameState.set_entity_stage(751, 1, 1)
		GameState.set_entity_stage(2075, 1, 0)
		var loaded := GameState.load_native(7) if native_only else GameState.load_game(7)
		_check(loaded, "checkpoint reload succeeds native=%s" % native_only)
		_check(map._current_stage(751, 1) == 0 \
				and map._current_define_for_chain(751, 1) == -1,
			"unarmed Luoyang portal survives reload native=%s" % native_only)
		_check(map._current_stage(2075, 1) == 1 \
				and map._current_define_for_chain(2075, 1) == 135987456,
			"armed Diaochan portal survives reload native=%s" % native_only)

	# The old fallback would enter the ending battle here. Keep its failing
	# run bounded while still exercising the real portal after the correction.
	if map._current_stage(751, 1) == 0:
		map._trigger_portal(map.entities[751])
		_check(await _wait_for_transition(main, 172), "ordinary portal reaches Luoyang market")
		map = main.current_map
		_check(map.entities[780].enabled_state, "ordinary entry preserves child NPC 780")
		_check(not map.entities[1494].enabled_state and not map.vm_scripts.has(1494),
			"ordinary entry keeps the final-battle script dormant")
		_check(not main.battle_ui.visible and not map.input_locked,
			"ordinary entry returns control without battle 51")
	else:
		_check(false, "ordinary entry requires the original zero stage")

	var finale_ast := vm._get_ast(97386496, GameData.define_body(97386496))
	var finale_arms := _activation_commands(finale_ast, 751)
	_check(finale_arms.size() == 2, "both original final-battle victories arm portal 751")
	for statement in finale_arms:
		await vm._exec_nodes([statement])
		_check(map._current_define_for_chain(751, 1) == 49217792,
			"original finale activation selects the final-battle DEFINE")
		map._advance_script_stage(null, 751, 2)
		_check(map._current_stage(751, 1) == 0,
			"End(2) consumes the final-battle portal stage")

	main._mount_scene(73, Vector2i(400, 360), 1)
	map = main.current_map
	map.set_process(false)
	GameState.set_flag(150, 0)
	GameState.set_flag(1003, 1)
	GameState.set_flag(329, 1)
	_check(map._current_define_for_chain(2075, 1) == 135987456,
		"activated Diaochan portal remains armed after mounting its original map")
	map._trigger_portal(map.entities[2075])
	_check(await _wait_for_transition(main, 74), "activated portal reaches the original inn room")
	map = main.current_map
	_check(map.entities[1405].enabled_state,
		"original armed portal script enables Diaochan when its conditions are satisfied")
	_check(map._current_stage(2075, 1) == 0 \
			and map._current_define_for_chain(2075, 1) == -1,
		"activated portal is consumed after its original End(2)")

	vm.queue_free()
	main.queue_free()
	for frame in 4:
		await get_tree().process_frame
	print("STORY_INITIAL_STAGE %s checks=%d errors=%d" % [
		"PASS" if _errors == 0 else "FAIL", _checks, _errors])
	await Audio.shutdown()
	get_tree().quit(1 if _errors else 0)
