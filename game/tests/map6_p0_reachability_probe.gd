extends Node
## Checks the hero pavilion's original pickup and exit from the post-opening spawn.

const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const PLAY_SCRIPT := preload("res://app/diagnostics/PlayScript.gd")
const PLAYER_SPAWN := Vector2i(290, 576)
const PICKUP_ID := 921
const EXIT_ID := 2008

var _failures: Array[String] = []


func _ready() -> void:
	GameState.reset_new_game()
	var map := (load(MapScene.scene_path_for(6)) as PackedScene).instantiate() as MapScene
	add_child(map)
	map.enter(PLAYER_SPAWN, 0)
	map.set_process(false)
	for entity in map.entities.values():
		entity.set_process(false)
	map._ensure_astar()
	var pickup: EntityRoot = map.entities.get(PICKUP_ID)
	var exit_portal: EntityRoot = map.entities.get(EXIT_ID)
	if pickup == null or exit_portal == null:
		_failures.append("original pickup or exit portal missing")
	else:
		_check_pickup_approach(map, pickup)
		_check_exit_approach(map, exit_portal)
	print("MAP6_P0_REACHABILITY ", "PASS" if _failures.is_empty() else "FAIL",
		" failures=", _failures.size())
	for failure in _failures:
		push_error(failure)
	map.free()
	get_tree().quit(0 if _failures.is_empty() else 1)


func _check_pickup_approach(map: MapScene, pickup: EntityRoot) -> void:
	var start := PLAYER_SPAWN
	var limit := maxi(0, map.interact_distance(pickup) - 6)
	var candidates: Array[Vector2i] = []
	for y in range(maxi(0, int(pickup.position.y) - limit),
			mini(int(map.map_size.y), int(pickup.position.y) + limit + 1)):
		for x in range(maxi(0, int(pickup.position.x) - limit),
				mini(int(map.map_size.x), int(pickup.position.x) + limit + 1)):
			var cell := Vector2i(x, y)
			if absf(float(x) - pickup.position.x) + absf(float(y) - pickup.position.y) > float(limit):
				continue
			if not map.can_walk(Vector2(cell), map.player):
				continue
			candidates.append(cell)
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - start).length_squared() < Vector2(b - start).length_squared())
	var reachable: Array[Vector2i] = []
	for cell in candidates:
		if not map._find_grid_path(start, cell).is_empty() or cell == start:
			reachable.append(cell)
			break
	print("MAP6 pickup start=", start, " valid=", not map._astar.is_point_solid(start),
			" radius=", limit, " candidates=", candidates.size(),
			" nearest=", candidates[0] if not candidates.is_empty() else Vector2i(-1, -1),
			" reachable=", reachable[0] if not reachable.is_empty() else Vector2i(-1, -1))
	var driver := PLAY_SCRIPT.new() as PlayScript
	driver.set_current_map(map)
	var driver_cell := driver._approach_cell(map, pickup)
	print("MAP6 pickup driver_cell=", driver_cell)
	if not reachable.is_empty() and driver_cell != reachable[0]:
		_failures.append("PlayScript approach selection differs from nearest reachable cell")
	driver.free()
	if reachable.is_empty():
		_failures.append("post-opening player has no reachable cell within pickup #921 range")


func _check_exit_approach(map: MapScene, portal: EntityRoot) -> void:
	var entries: Array = map.portal_entry_candidates(EXIT_ID, portal.position)
	var selected := Vector2i(-1, -1)
	var start := PLAYER_SPAWN
	for row in entries:
		var cell: Vector2i = row[1]
		if cell == start or not map._find_grid_path(start, cell).is_empty():
			selected = cell
			break
	print("MAP6 exit start=", start, " candidates=", entries.size(), " reachable=", selected)
	if selected.x < 0:
		_failures.append("post-opening player has no reachable entry in exit portal #2008")
