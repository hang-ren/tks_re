extends Node
## Real Main, map polling and battle result UI; only combat outcomes are fixtures.

const MAIN := preload("res://app/main/Main.tscn")
const SNAPSHOT := "res://docs/runs/full_story_20261117/checkpoints/p123_pre_war31/slot_2.json"
const DEFINE_ID := 2147000101
var _checks := 0
var _errors := 0
var _main: Node

class ResultFixture extends Node:
	var battle: BattleScene
	var opened: Array[int] = []
	var visible: bool:
		get:
			return battle.visible

	func open(id: int) -> int:
		opened.append(id)
		battle._setup_battle(id)
		battle._state = "result"
		battle.show()
		battle.black_fade.hide()
		await battle._show_result(1)
		# The real open() also leaves the result visible during its closing fade.
		await get_tree().process_frame
		await get_tree().process_frame
		battle.hide()
		battle._cleanup()
		return 1

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_BATTLE_SKIP FAIL ", description)

func _wait_result(fixture: ResultFixture, count: int) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if fixture.opened.size() == count and fixture.battle.result_root.waiting:
			return true
		await get_tree().process_frame
	return false

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _case(code: Key) -> void:
	_check(GameState.load_game(1), "reload isolated battle-ready snapshot")
	_main._mount_scene(82, Vector2i(563, 409), 1)
	var map: MapScene = _main.current_map
	map.set_process(false)
	var battle: BattleScene = _main.battle_ui
	var fixture := ResultFixture.new()
	fixture.battle = battle
	add_child(fixture)
	map.battle_ui = fixture
	GameState.set_flag(400, 0)
	GameState.set_flag(401, 0)
	GameData.defines[DEFINE_ID] = {"body":
		"War(31){SetFlag(400,1)War(96){SetFlag(401,1)}}PlayerAct(1)End(0)"}
	ScriptVM._ast_cache.erase(DEFINE_ID)
	map._start_script(DEFINE_ID, 2357, 1)
	var vm: ScriptVM = map.vm_scripts.get(2357)
	var ready := await _wait_result(fixture, 1)
	_check(ready, "first actual result UI waits for confirmation")
	if ready:
		_key(code, true)
		_check(battle.result_root.confirmed, "actual battle UI accepts confirmation key")
		map._handle_skip(0.0)
		_check(is_instance_valid(vm) and not vm.is_aborted(),
			"modal confirmation does not abort the waiting story interpreter")
		_key(code, false)
	ready = await _wait_result(fixture, 2)
	_check(ready and fixture.opened == [31, 96],
		"victory continues to War96 exactly once instead of replaying War31")
	if ready:
		_key(code, true)
		map._handle_skip(0.0)
		_key(code, false)
		var deadline := Time.get_ticks_msec() + 3000
		while not map.vm_scripts.is_empty() and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
	_check(GameState.get_flag(400) == 1 and GameState.get_flag(401) == 1,
		"both victory continuations execute")
	_check(map.vm_scripts.is_empty() and not map.input_locked,
		"story returns control after the second result")
	map.battle_ui = battle
	fixture.queue_free()
	await get_tree().process_frame

func _ordinary_skip() -> void:
	var map: MapScene = _main.current_map
	GameData.defines[DEFINE_ID] = {"body": "PlayerAct(0)Nop()SetFlag(400,2)End(0)"}
	ScriptVM._ast_cache.erase(DEFINE_ID)
	map._start_script(DEFINE_ID, 2357, 1)
	var vm: ScriptVM = map.vm_scripts.get(2357)
	_key(KEY_ESCAPE, true)
	map._handle_skip(0.0)
	_check(vm != null and vm.is_aborted(), "Escape still skips an ordinary map cutscene")
	_key(KEY_ESCAPE, false)
	for frame in 4:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("/full_story_20261117/"):
		push_error("story_battle_skip_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	OS.set_environment("SANGUO_BATTLE_HOLD_RESULT", "1")
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	_main.current_map.set_process(false)
	_check(DirAccess.copy_absolute(ProjectSettings.globalize_path(SNAPSHOT),
		root.path_join("slot_1.json")) == OK, "copy immutable snapshot into isolated saves")
	for code in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
		await _case(code)
	await _ordinary_skip()
	GameData.defines.erase(DEFINE_ID)
	ScriptVM._ast_cache.erase(DEFINE_ID)
	print("STORY_BATTLE_SKIP ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
