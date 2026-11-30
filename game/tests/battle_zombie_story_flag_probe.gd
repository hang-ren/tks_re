extends Node
## Isolated real Main: original zombie entry, reinforcements and world event 1946.

const MAIN := preload("res://app/main/Main.tscn")
const ZOMBIE_BATTLES := [60, 183, 184, 185, 186, 187, 188, 189, 190, 191]

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_ZOMBIE_STORY_FLAG FAIL ", description)

func _fixture(id: int, enemy_id: int) -> void:
	var original := GameData.battle(id)
	var fixture := original.duplicate(true)
	fixture["flags"] = 0
	fixture["enemy_ids"] = [enemy_id]
	fixture["enemy_lv"] = [0]
	fixture["enemy_power"] = [0]
	fixture["enemy_flags"] = [0]
	fixture["enemy_lv_range"] = [1, 1]
	fixture["enemy_delay"] = [0]
	GameData.battle_records[id] = fixture
	_check(_battle._setup_battle(id), "isolated entry %d/%d" % [id, enemy_id])
	GameData.battle_records[id] = original

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("battle_zombie_story_flag_probe requires isolated saves")
		get_tree().quit(2)
		return
	get_tree().create_timer(60.0, true, false, true).timeout.connect(
		func(): get_tree().quit(2))
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_BATTLE_COUNT", "18")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	for vm: ScriptVM in map.vm_scripts.values():
		vm.abort_execution()
	map.vm_scripts.clear()
	for entity: EntityRoot in map.entities.values():
		entity.set_entity_enabled(entity.entity_id == 1946)
	map.input_locked = false
	_battle = main.battle_ui
	GameState.set_flag(355, 0)
	GameState.set_flag(356, 0)
	for tick in 60:
		await map._run_auto_script_tick()
	_check(GameState.get_flag(356) == 0, "world prerequisite remains closed without zombies")

	for id: int in ZOMBIE_BATTLES:
		GameState.set_flag(355, 0)
		_check(_battle._setup_battle(id), "original zombie battle %d loads" % id)
		_check(GameState.get_flag(355) == 1,
			"original zombie battle %d records entry before combat" % id)
		_battle._cleanup()
		await get_tree().process_frame

	for enemy_id: int in [91, 92, 93, 94]:
		GameState.set_flag(355, 0)
		_fixture(183, enemy_id)
		_check(int(_battle.enemies[0].warpc_id) == enemy_id + 35,
			"raw enemy id %d is distinct from WarPC" % enemy_id)
		_check(GameState.get_flag(355) == (1 if enemy_id in [92, 93] else 0),
			"initial entry uses raw id %d" % enemy_id)
		GameState.set_flag(355, 0)
		_check(_battle._add_reinforcement(), "reinforcement %d succeeds" % enemy_id)
		_check(GameState.get_flag(355) == (1 if enemy_id in [92, 93] else 0),
			"reinforcement uses raw id %d" % enemy_id)
		_battle._cleanup()
		await get_tree().process_frame

	for enemy_id: int in [92, 93]:
		GameState.set_flag(355, 0)
		_fixture(68, enemy_id)
		_check(GameState.get_flag(355) == 0, "War68 bypasses initial zombie classification")
		_check(_battle._add_reinforcement(), "War68 reinforcement succeeds")
		_check(GameState.get_flag(355) == 0, "War68 bypasses reinforcement classification")
		_battle._cleanup()
		await get_tree().process_frame

	_fixture(183, 93)
	GameState.set_flag(355, 0)
	_battle._reinforcement_count = 6
	_check(not _battle._add_reinforcement() and GameState.get_flag(355) == 0,
		"rejected reinforcement does not record an encounter")
	_battle._cleanup()
	GameState.set_flag(355, 2)
	_check(_battle._setup_battle(189), "entry with existing flag loads")
	_check(GameState.get_flag(355) == 1, "original unconditional write replaces prior flag value")
	_battle._cleanup()
	for tick in 60:
		await map._run_auto_script_tick()
	_check(GameState.get_flag(356) == 1,
		"original world event1946 consumes zombie entry and opens the next prerequisite")
	_check(GameState.get_entity_stage(1946, 0, -1) == 0,
		"original End1 retires event1946 after success")
	_check(GameState.save_game(9), "isolated story flags save")
	GameState.set_flag(355, 0)
	GameState.set_flag(356, 0)
	_check(GameState.load_game(9), "isolated story flags load")
	_check(GameState.get_flag(355) == 1 and GameState.get_flag(356) == 1,
		"zombie encounter and downstream prerequisite survive save/load")
	print("BATTLE_ZOMBIE_STORY_FLAG ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
