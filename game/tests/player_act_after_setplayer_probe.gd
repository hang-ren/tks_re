extends Node
## 原版 0040C7CC 只切换实体，行动开关由 PlayerAct 独立管理。
## 通过真实 Main 检查载具接管、非法目标、遇敌和存读档。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("PLAYER_ACT_SETPLAYER FAIL ", description)

func _ready() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("player_act_after_setplayer_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "0")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	_check(map.scene_id == 0 and map.player != null, "real Main world mounted")
	var actor: EntityRoot = map.player
	var actor_id := actor.entity_id
	var boat: EntityRoot = map.entities.get(1758)
	_check(boat != null and boat.entity_type == 200, "original ship is a type200 entity")
	if boat == null:
		get_tree().quit(1)
		return
	var vm := ScriptVM.new()
	add_child(vm)
	vm.setup(map, null, null)

	for enabled in [false, true]:
		await vm._exec_cmd("PlayerAct", [int(enabled)])
		_check(GameState.player_act == enabled and map.player_act == enabled,
			"PlayerAct synchronizes both switches")
		await vm._exec_cmd("Disable", [actor.entity_id])
		_check(GameState.player_act == enabled and map.player_act == enabled,
			"Disable preserves the action switch")
		await vm._exec_cmd("SetPlayer", [1758])
		_check(map.player == boat and GameState.controlled_entity == 1758,
			"SetPlayer selects the ship")
		_check(GameState.player_act == enabled and map.player_act == enabled,
			"ship handover preserves the action switch")
		for invalid_id in [-1, 6000, 1661]:
			await vm._exec_cmd("SetPlayer", [invalid_id])
			_check(map.player == boat and GameState.controlled_entity == 1758,
				"invalid SetPlayer target preserves the selected entity")
			_check(GameState.player_act == enabled and map.player_act == enabled,
				"invalid SetPlayer target preserves the action switch")
		await vm._exec_cmd("SetPlayer", [actor.entity_id])
		await vm._exec_cmd("Enable", [actor.entity_id])
		_check(map.player == actor and GameState.controlled_entity == actor.entity_id,
			"SetPlayer returns control to the original actor")
		_check(GameState.player_act == enabled and map.player_act == enabled,
			"returning to the actor preserves the action switch")

	# 同步开关只由 PlayerAct 改变，锁定时不能消费遇敌冷却。
	var zone: EntityRoot = map.entities[1661]
	for entity in map.entities.values():
		if entity.entity_type == 16:
			entity.set_entity_enabled(entity == zone)
	zone.record.raw[61] = 3
	for index in range(52, 58):
		zone.record.raw[index] = 0
	map.player.set_map_position(Vector2(1945, 1674))
	map.player.stop_walk()
	map._player_moved_this_tick = true
	await vm._exec_cmd("PlayerAct", [0])
	map._update_encounters(0.1)
	_check(zone.record.raw[61] == 3, "locked movement cannot consume encounter cooldown")
	await vm._exec_cmd("SetPlayer", [1758])
	map._update_encounters(0.1)
	_check(zone.record.raw[61] == 3 and not map.player_act,
		"ship handover cannot bypass the encounter action lock")
	_check(GameState.save_game(91) and GameState.save_native(91),
		"locked ship state saves in both formats")
	main._on_title_load(91)
	map = main.current_map
	map.set_process(false)
	_check(map.player.entity_id == 1758 and GameState.controlled_entity == 1758,
		"normal title load restores the ship")
	_check(not GameState.player_act and not map.player_act,
		"normal title load preserves the saved action lock")
	vm.setup(map, null, null)
	await vm._exec_cmd("SetPlayer", [actor_id])
	_check(not GameState.player_act and not map.player_act,
		"SetPlayer after load preserves the action lock")
	await vm._exec_cmd("PlayerAct", [1])
	_check(GameState.player_act and map.player_act, "PlayerAct explicitly restores action")
	map.player.set_map_position(Vector2(1945, 1674))
	map.player.stop_walk()
	map._player_moved_this_tick = true
	zone = map.entities[1661]
	zone.record.raw[61] = 3
	map._update_encounters(0.1)
	_check(zone.record.raw[61] == 2, "encounter cooldown resumes after PlayerAct")

	print("PLAYER_ACT_SETPLAYER ", "PASS" if _errors == 0 else "FAIL",
		" checks=%d errors=%d" % [_checks, _errors])
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
