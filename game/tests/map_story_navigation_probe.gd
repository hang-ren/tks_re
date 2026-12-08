extends Node
## Real Main world route used by the continuous story run.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_STORY_NAV FAIL ", description)

func _ready() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	if OS.get_environment("SANGUO_NAV_LOAD") == "1":
		main._on_title_load(4)
		for frame in 5:
			await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	map.player.set_map_position(Vector2(2257, 1809))
	for entity_id in [818, 822, 2429, 4336, 4345]:
		var expected := int(GameData.entity(entity_id).raw[69])
		_check(int(map.entities[entity_id].record.raw[69]) == expected,
			"legacy gate-line x restored for %d" % entity_id)
		var sample: Array = GameData.entity(entity_id).raw.duplicate()
		sample[69] = 1
		sample[71] = int(sample[71]) + 1
		GameState._restore_legacy_portal_line(entity_id, sample)
		_check(int(sample[69]) == 1, "different custom line is preserved for %d" % entity_id)
	GameState.capture_active_map_runtime(map)
	for entity_id in [818, 822, 2429, 4336, 4345]:
		_check(int(GameState.entity_overrides[entity_id].runtime_raw[69]) \
			== int(GameData.entity(entity_id).raw[69]),
			"capture preserves portal coordinate for %d" % entity_id)
	_check(GameState.save_game(2), "JSON save written")
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(GameState.save_path(2)))
	var saved_overrides: Dictionary = parsed.get("entity_overrides", {}) \
		if parsed is Dictionary else {}
	for entity_id in [818, 822, 2429, 4336, 4345]:
		var saved_raw: Array = saved_overrides.get(str(entity_id), {}).get("runtime_raw", [])
		_check(saved_raw.size() >= 70 \
			and int(saved_raw[69]) == int(GameData.entity(entity_id).raw[69]),
			"JSON save preserves portal coordinate for %d" % entity_id)
	var started := Time.get_ticks_msec()
	var candidates := map.portal_entry_candidates(413, Vector2(2210, 2891))
	print("MAP_STORY_NAV candidates=", candidates.size(), " ms=",
		Time.get_ticks_msec() - started, " start_walkable=",
		map.can_walk(map.player.position, map.player), " footprint=", map.player.get_box_size())
	started = Time.get_ticks_msec()
	map._ensure_astar()
	print("MAP_STORY_NAV build_ms=", Time.get_ticks_msec() - started)
	for index in mini(candidates.size(), 3):
		var goal: Vector2i = candidates[index][1]
		print("MAP_STORY_NAV begin index=", index, " goal=", goal)
		started = Time.get_ticks_msec()
		var path: Array = map._find_grid_path(Vector2i(2257, 1809), goal)
		print("MAP_STORY_NAV index=", index, " path=", path.size(),
			" ms=", Time.get_ticks_msec() - started)
		_check(not path.is_empty(), "actual story route is reachable for candidate %d" % index)
	_check(GameState.load_native(4), "legacy native checkpoint loads")
	for entity_id in [818, 822, 2429, 4336, 4345]:
		_check(int(GameState.entity_overrides[entity_id].runtime_raw[69]) \
			== int(GameData.entity(entity_id).raw[69]),
			"native legacy coordinate restored for %d" % entity_id)
	print("MAP_STORY_NAV ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
