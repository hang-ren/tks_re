extends Node
## Exercise the real Main transition at the triggers/encounters tick boundary.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_PORTAL_ENCOUNTER_RACE FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("map_portal_encounter_race_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_X", "2180")
	OS.set_environment("SANGUO_Y", "1800")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	_check(map.scene_id == 0 and map.player != null, "real Main world is mounted")
	for entity in map.entities.values():
		if entity.entity_type == 16:
			entity.set_entity_enabled(false)
	var zone: EntityRoot = map.entities[1661]
	zone.set_entity_enabled(true)
	zone.record.box = map.entities[2426].record.box
	zone.record.raw[50] = 0
	zone.record.raw[51] = 0
	zone.record.raw[52] = 109
	zone.record.raw[53] = 100
	zone.record.raw[61] = 0
	map.trigger_armed[2426] = true
	map.player.set_map_position(Vector2(2202, 1758))
	map.player.set_direction_value(1)
	map.player.entity_depth = 1
	map.player.record.terrain_depth = 1
	var generation: int = main.battle_ui._battle_generation
	map._update_triggers()
	_check(main.changing, "original village portal requests the real deferred transition")
	map._update_encounters(0.06)
	_check(not main.battle_ui.visible and main.battle_ui._battle_generation == generation,
		"same tick cannot open a battle after accepting a portal")
	var deadline := Time.get_ticks_msec() + 3000
	while main.changing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(main.current_map.scene_id == 106 and not main.battle_ui.visible,
		"village mounts without a battle owned by the freed world")
	_check(not main.changing and not main.current_map.input_locked,
		"destination has normal input after the transition")
	if main.battle_ui.visible:
		# The failing fixture has already established the orphan. End this run.
		print("MAP_PORTAL_ENCOUNTER_RACE FAIL checks=", _checks, " errors=", _errors)
		await Audio.shutdown()
		get_tree().quit(1)
		return
	main.battle_ui.show()
	var pilot = main.diagnostics.get_node("StoryPilot")
	_check(not main.diagnostics._debug_controllable(),
		"visible Main battle is modal even without a map input lock")
	_check(not pilot._safe_to_save(), "visible Main battle never permits a checkpoint")
	main.battle_ui.hide()
	print("MAP_PORTAL_ENCOUNTER_RACE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
