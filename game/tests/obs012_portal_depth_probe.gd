extends Node
## OBS-012: verify the real scene-44 portal depth path after player placement.

const MAIN := preload("res://app/main/Main.tscn")
const SOURCE_SCENE := 44
const PLAYER_START := Vector2i(507, 359)
const PORTAL_ID := 4169

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("OBS012 FAIL ", description)

func _frames(count: int) -> void:
	for _i in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("obs012_portal_depth_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SCENE", str(SOURCE_SCENE))
	OS.set_environment("SANGUO_X", str(PLAYER_START.x))
	OS.set_environment("SANGUO_Y", str(PLAYER_START.y))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	var map: MapScene = main.current_map
	_check(map != null and map.scene_id == SOURCE_SCENE and map.player != null,
		"real Main mounts scene 44")
	if map == null or map.player == null:
		get_tree().quit(1)
		return
	map.set_process(false)
	map._abort_scripts_and_walks()
	map.vm_scripts.clear()
	map.input_locks.clear()
	map.input_locked = false
	map.player_act = true
	map.player.set_map_position(Vector2(PLAYER_START))
	map._arm_triggers()
	var portal: EntityRoot = map.entities.get(PORTAL_ID)
	_check(portal != null and portal.entity_type == 10, "Nanyang portal exists")
	if portal == null:
		get_tree().quit(1)
		return
	var foot_depth := map._depth_in_box(map._player_foot_rect(), 1)
	var record_depth := map.compute_entity_depth(map.player)
	_check(map.player.record.box.position == Vector2(498, 351),
		"player record box follows runtime position")
	_check(foot_depth == 4, "portal foot rectangle reads L2 depth 4")
	_check(record_depth == foot_depth, "compute_entity_depth matches foot rectangle")
	_check(int(portal.record.depth_condition) == 4, "portal condition is original depth 4")
	_check(map._portal_condition_ok(portal) == (
		map.player.direction >= 1 and map.player.direction <= 8
		and (int(portal.record.direction_mask) & (1 << (map.player.direction - 1))) != 0),
		"portal condition uses live depth and direction")
	print("OBS012 ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors,
		" record_box=", map.player.record.box,
		" foot=", map._player_foot_rect(),
		" depth=", record_depth,
		" direction=", map.player.direction,
		" mask=", portal.record.direction_mask)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
