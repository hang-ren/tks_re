extends Node
## Phase 6：场景天气范围显式元数据穷举核对。
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const SCOPE_PATH := "res://assets/data/scene_weather_scope.json"

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	_run()

func _run() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCOPE_PATH))
	_expect("范围元数据可读", raw is Dictionary)
	if not raw is Dictionary:
		_finish()
		return
	var world := _ints(raw.get("world_maps", []))
	var outdoor := _ints(raw.get("outdoor", []))
	var indoor := _ints(raw.get("indoor", []))
	var weatherless := _ints(raw.get("weatherless", []))
	_expect("0/201 是世界地图", world.has(0) and world.has(201))
	_expect("Black=1 无天气", weatherless.has(1))
	_expect("fallback 户外", String(raw.get("unknown_fallback", "")) == "outdoor")

	var seen := {}
	var duplicates := 0
	for list in [world, outdoor, indoor, weatherless]:
		for value in list:
			var id := int(value)
			if seen.has(id) and not (id in world and id in outdoor):
				duplicates += 1
			seen[id] = true
	_expect("分类无意外重复（世界地图可同时在户外）", duplicates == 0)

	# 穷举 GameData 全部场景：每个 id 必须被显式分类覆盖。
	var uncovered: Array = []
	for id in GameData.scenes.keys():
		if not seen.has(int(id)):
			uncovered.append(int(id))
	_expect("全部 %d 个场景有显式分类（漏 %s）" % [GameData.scenes.size(), str(uncovered)], uncovered.is_empty())

	# 抽样：室内/户外边界。
	for id in [3, 7, 9, 18, 39, 52, 110, 122, 180]:
		_expect("室内场景 %d 在 indoor" % id, indoor.has(id))
	for id in [2, 6, 8, 41, 61, 101, 187, 208, 211]:
		_expect("户外场景 %d 在 outdoor" % id, outdoor.has(id))

	# 运行时入口：MapScene._is_outdoor 读元数据；未知场景 fallback 户外并告警一次。
	var map := MAP_SCENE.instantiate()
	add_child(map)
	map.scene_id = 3
	_expect("MapScene 室内判定", not map._is_outdoor())
	map.scene_id = 2
	_expect("MapScene 户外判定", map._is_outdoor())
	map.scene_id = 0
	_expect("世界地图 0 户外", map._is_outdoor())
	map.scene_id = 201
	_expect("世界地图 201 户外", map._is_outdoor())
	map.scene_id = 99999
	map.scene_info = {"name": "未登记的新场景"}
	_expect("未知场景 fallback 户外", map._is_outdoor())
	_expect("未知场景告警已记录", bool(map._weather_scope_warned))
	map.queue_free()

	_finish()

func _ints(values: Variant) -> Array[int]:
	var out: Array[int] = []
	if values is Array:
		for value in values:
			out.append(int(value))
	return out

func _finish() -> void:
	for error in _errors:
		push_error(error)
	print("WEATHER_SCOPE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
