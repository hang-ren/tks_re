extends Node
## Real Main fixture for the 4084E0 cooldown and diagnostic path budget.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_MOTION_ENCOUNTER FAIL ", description)

func _ready() -> void:
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("map_motion_encounter_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	_check(map.scene_id == 0 and map.player != null, "real Main world mounted")
	var zone: EntityRoot = map.entities[1661]
	for entity in map.entities.values():
		if entity.entity_type == 16:
			entity.set_entity_enabled(entity == zone)
	map.player.set_map_position(Vector2(1945, 1674))
	map.player.stop_walk()
	map.move_target_active = false
	map._walk_path.clear()
	map._player_moved_this_tick = false
	for index in range(52, 58):
		zone.record.raw[index] = 0
	zone.record.raw[61] = 2
	map._arm_triggers()
	_check(map.encounter_cooldowns[1661] == 2, "raw61 initializes as logical ticks")
	for tick in 30:
		map._update_encounters(0.06)
	_check(zone.record.raw[61] == 2, "standing inside never consumes cooldown")
	map.player.set_map_position(Vector2(1700, 1400))
	map._player_moved_this_tick = true
	for tick in 30:
		map._update_encounters(0.06)
	_check(zone.record.raw[61] == 2, "moving outside never consumes cooldown")
	map.player.set_map_position(Vector2(1945, 1674))
	map._update_encounters(0.06)
	_check(zone.record.raw[61] == 1, "moving inside consumes exactly one tick")
	map._update_encounters(0.06)
	_check(zone.record.raw[61] == 0, "decrement to zero does not roll or reset")
	map._update_encounters(0.06)
	_check(zone.record.raw[61] == zone.record.encounter_interval,
		"following tick rolls and resets even when no group is selected")
	var character := GameState.character(int(GameState.party[0]))
	var equipment: Array = character.equipment.duplicate()
	zone.record.raw[60] = 21
	for row in [[-1, 21], [540, 27], [541, 31]]:
		character.equipment = [row[0], -1, -1, -1]
		zone.record.raw[61] = 0
		map._update_encounters(0.06)
		_check(zone.record.raw[61] == row[1],
			"original integer cooldown for equipment %d" % row[0])
	character.equipment = [542, -1, -1, -1]
	zone.record.raw[61] = 5
	map._update_encounters(0.06)
	_check(zone.record.raw[61] == 5, "no-encounter equipment preserves cooldown")
	character.equipment = equipment
	map._player_moved_this_tick = false
	map.player.set_map_position(Vector2(1945, 1674))
	var path: Array = map._find_grid_path(Vector2i(1945, 1674), Vector2i(2202, 1758))
	_check(path.size() > 20, "actual route to village entrance has a collision-valid path")
	map._walk_path = path
	map._walk_path_index = 0
	map._advance_debug_walk(0.06)
	var pixel_budget := map.player.record.walk_step_pixels
	_check(map._walk_path_index >= pixel_budget and map._walk_path_index <= pixel_budget + 2,
		"one tick consumes the full ordinary click-walk budget")
	var before: Vector2 = map.player.position
	map.lock_input(self)
	map._advance_debug_walk(0.06)
	_check(map.player.position == before, "battle or story input lock stops path movement")
	map.unlock_input(self)
	for tick in 100:
		map._advance_debug_walk(0.06)
	_check(not map.walk_in_progress() and Vector2i(map.player.position) == Vector2i(2202, 1758),
		"real village path completes within its normal movement budget")
	var origin := Vector2i(map.player.position)
	map._walk_path = [origin + Vector2i(1, 0), origin + Vector2i(2, 0)]
	map._walk_path_index = 0
	var bounds := map._footprint_bounds(Vector2(origin), map.player.get_box_size())
	var wall_x: int = bounds.right + 1
	for y in range(int(bounds.top) - 10, int(bounds.bottom) + 11):
		map._l2_write(wall_x, y, 0)
	map._advance_debug_walk(0.06)
	print("MAP_MOTION_ENCOUNTER wall origin=", origin, " box=", map.player.get_box_size(),
		" wall_x=", wall_x, " before_edges=",
		map._walk_edge_flags_at(Vector2(origin + Vector2i(1, 0)), map.player.get_box_size()),
		" after=", map.player.position, " l2_size=", Vector2i(map.l2_width, map.l2_height))
	_check(Vector2i(map.player.position).x <= origin.x \
		and map._walk_edge_flags_at(map.player.position, map.player.get_box_size()) == 0,
		"diagnostic movement cannot enter a blocked integer footprint")
	map._walk_path.clear()
	map.player.stop_walk()
	map._player_moved_this_tick = false
	zone.record.raw[61] = 7
	_check(GameState.save_game(1) and GameState.save_native(1), "normal save writes both formats")
	main._on_title_load(1)
	_check(main.current_map.entities[1661].record.raw[61] == 7,
		"normal load restores remaining encounter ticks")
	print("MAP_MOTION_ENCOUNTER ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
