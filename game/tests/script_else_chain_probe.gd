extends Node
## Exercise original branch-marker semantics in Main with isolated story saves.

const MAIN := preload("res://app/main/Main.tscn")
const SNAPSHOT := "res://docs/runs/full_story_20261117/checkpoints/p96_huatuo_called/slot_3.json"
const DEFINE_ID := 2147000100
const HUATUO := [71172352, 71237888, 71303424, 71368960, 137888000]
const OWNERS := [1086, 1087, 1088, 1089, 2104]
const DISPATCH_BASES := [1095, 1100, 1103, 1107, 1090]
var _checks := 0
var _errors := 0
var _main: Node

class FastScriptVM extends ScriptVM:
	var choice := 0
	var menus: Array[int] = []

	func _queue_talk_b(_args: Array) -> void:
		pass

	func _do_talk_b() -> void:
		pass

	func _menu_talk(args: Array) -> void:
		menus.append(int(args[0]))
		GameState.results[int(args[1])] = choice

	func _black_talk(_args: Array) -> void:
		pass

	func _fade(_args: Array, _out: bool) -> void:
		pass

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("SCRIPT_ELSE_CHAIN FAIL ", description)

func _vm() -> FastScriptVM:
	var vm := FastScriptVM.new()
	add_child(vm)
	vm.setup(_main.current_map, null, null)
	return vm

func _enabled(entity_id: int) -> bool:
	return bool(GameState.entity_overrides.get(entity_id, {}).get("enabled", false))

func _huatuo_case(location: int, mask: int, choice: int = 0) -> void:
	_check(GameState.load_game(1), "reload isolated p96 before a branch case")
	GameState.set_flag(302, 3)
	GameState.set_flag(301, 0)
	GameState.set_flag(1021, 1 if mask & 1 else 0)
	GameState.set_flag(1013, 1 if mask & 2 else 5)
	GameState.set_flag(1018, 4 if mask & 4 else 0)
	var dispatch_base: int = DISPATCH_BASES[location]
	var watched := [1084, dispatch_base, dispatch_base + 1, dispatch_base + 2, 1122]
	for entity_id in watched:
		_main.current_map.disable_entity(entity_id)
	var before_letter := GameState.item_count(8166)
	var vm := _vm()
	vm.choice = choice
	await vm.run(HUATUO[location], OWNERS[location])
	var label := "owner=%d mask=%d choice=%d " % [OWNERS[location], mask, choice]
	var expected_menu := {3: 27533, 5: 27534, 6: 27535, 7: 27532}
	var expected_target := -1
	if mask == 1:
		expected_target = 1084
	elif mask == 4:
		expected_target = 1122
	elif mask in [3, 5, 6, 7]:
		var targets: Array = {3: [dispatch_base, dispatch_base + 1],
			5: [dispatch_base, dispatch_base + 2],
			6: [dispatch_base + 1, dispatch_base + 2],
			7: [dispatch_base, dispatch_base + 1, dispatch_base + 2]}[mask]
		expected_target = int(targets[choice])
	for entity_id in watched:
		_check(_enabled(entity_id) == (entity_id == expected_target),
			label + "dispatches only the selected treatment event %d" % entity_id)
	_check(vm.menus == ([expected_menu[mask]] if expected_menu.has(mask) else []),
		label + "opens the original choice only for multiple requests")
	_check(GameState.get_flag(1013) == (2 if mask == 2 else (1 if mask & 2 else 5))
		and GameState.item_count(8166) == before_letter + int(mask == 2 and location != 3),
		label + "issues Ma Liang's letter only in the single-request branch")
	_check(vm._finished_emitted and not vm.invalid_end and not vm.preserve_dispatch_context,
		label + "finishes without interpreter rejection")
	vm.queue_free()
	await get_tree().process_frame

func _synthetic_case(source: String, flags: Array, expected: int,
		resume_pc: int = -1) -> void:
	for index in flags.size():
		GameState.set_flag(index + 1, int(flags[index]))
	GameState.set_flag(400, 0)
	GameState.set_flag(401, 0)
	GameData.defines[DEFINE_ID] = {"body": source}
	ScriptVM._ast_cache.erase(DEFINE_ID)
	var vm := _vm()
	vm.map = null
	await vm.run(DEFINE_ID, 1088, resume_pc)
	_check(GameState.get_flag(400) == expected,
		"marker case flags=%s resume=%d expected=%d actual=%d" %
		[flags, resume_pc, expected, GameState.get_flag(400)])
	_check(GameState.get_flag(401) == 1 and vm._finished_emitted,
		"marker case reaches its continuation and End")
	vm.queue_free()
	await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("/full_story_20261117/"):
		push_error("script_else_chain_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "26")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_main.current_map.set_process(false)
	_check(DirAccess.copy_absolute(ProjectSettings.globalize_path(SNAPSHOT),
		root.path_join("slot_1.json")) == OK, "copy immutable p96 into isolated saves")
	for location in HUATUO.size():
		for mask in 8:
			await _huatuo_case(location, mask)
		for mask in [3, 5, 6, 7]:
			await _huatuo_case(location, mask, 1)
		await _huatuo_case(location, 7, 2)
	var source := "CheckFlag(1,1,0){SetFlag(400,1)}Else{" \
		+ "CheckFlag(2,1,0){SetFlag(400,2)}}Else{SetFlag(400,3)}" \
		+ "SetFlag(401,1)End(0)"
	var vm := _vm()
	var ast := vm._get_ast(DEFINE_ID, source)
	_check(ast.size() == 4 and String(ast[1].name) == "Else",
		"parser retains the consecutive standalone Else as an opcode")
	if ast.size() == 4:
		_check(int(ast[1].pc) == 18 and int(ast[1].body[0].pc) == 20
			and int(ast[2].pc) == 23 and int(ast[3].next_pc) == 28,
			"standalone Else includes its original two-WORD header")
	vm.queue_free()
	await _synthetic_case(source, [0, 0], 3)
	await _synthetic_case(source, [0, 1], 2)
	await _synthetic_case(source, [1, 0], 1)
	await _synthetic_case(source, [0, 0], 0, 18)
	await _synthetic_case(source, [1, 1], 3, 20)
	await _synthetic_case(source, [0, 0], 0, 8)
	await _synthetic_case(source, [1, 0], 3, 10)
	var outer := "CheckFlag(1,1,0){CheckFlag(2,1,0){SetFlag(400,1)}}" \
		+ "Else{SetFlag(400,2)}SetFlag(401,1)End(0)"
	await _synthetic_case(outer, [1, 0], 2)
	await _synthetic_case(outer, [1, 1], 1)
	var decay := "CheckFlag(1,1,0){}SetFlag(401,1)Else{SetFlag(400,9)}End(0)"
	await _synthetic_case(decay, [0], 0)
	var yield_source := "CheckFlag(1,1,0){}Else{Nop}Else{SetFlag(400,9)}" \
		+ "SetFlag(401,1)End(0)"
	await _synthetic_case(yield_source, [0], 0)
	GameData.defines.erase(DEFINE_ID)
	ScriptVM._ast_cache.erase(DEFINE_ID)
	print("SCRIPT_ELSE_CHAIN ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
