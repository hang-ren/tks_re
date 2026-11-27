extends Node
## 保存真实战斗场景的可达路径、插入顺序、距离场和 AI 选择，供原生求路迁移核对。
const BATTLE: PackedScene = preload("res://features/battle/BattleScene.tscn")
var _lines: PackedStringArray = []

func _ready() -> void:
	var battle := BATTLE.instantiate() as BattleScene
	add_child(battle)
	battle.set_process(false)
	var ids: Array = GameData.warway_records.keys()
	ids.sort()
	var cases := 0
	var worst_us := 0
	for id in ids:
		battle.grid = GameData.warway(int(id)).get("grid", [])
		battle._init_effect_terrain()
		battle._obstacle_cells.clear()
		battle._occupied.clear()
		var cells: Array[Vector2i] = []
		for y in range(2, 30):
			for x in range(2, 30):
				if battle._cell_walkable(Vector2i(x, y)):
					cells.append(Vector2i(x, y))
		if cells.is_empty():
			continue
		for variant in 4:
			var origin: Vector2i = cells[[0, cells.size() / 2, cells.size() - 1, cells.size() / 3][variant]]
			battle._obstacle_cells = [origin + Vector2i(1, 0)] if variant == 3 else []
			battle._occupied = {origin: true, origin + Vector2i(0, 1): true, origin + Vector2i(-1, 0): true}
			var started := Time.get_ticks_usec()
			var reachable := battle._compute_reachable({"cell": origin, "mov": [1, 3, 6, 10][variant]})
			var field := battle._distance_field(cells[cells.size() / 2])
			worst_us = maxi(worst_us, Time.get_ticks_usec() - started)
			var paths: Array = []
			var distances: Array = []
			for cell in reachable:
				paths.append([cell, reachable[cell]])
			for cell in field:
				distances.append([cell, field[cell]])
			_lines.append("map=%s case=%d paths=%s field=%s ai=%s" % [id, variant,
				_hash(paths), _hash(distances), _hash(BattleAI.movement_path(reachable, field, 3))])
			cases += 1
	# 起点在地形外/障碍上仍可离开；孤岛、动态阻挡与占格均纳入。
	battle.grid.clear()
	battle.grid.resize(1024)
	battle.grid.fill(255)
	for cell in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(9, 9)]:
		battle.grid[cell.y * 32 + cell.x] = 0
	battle._init_effect_terrain()
	battle._obstacle_cells.clear()
	battle._occupied = {Vector2i(3, 2): true}
	for origin in [Vector2i(1, 2), Vector2i(2, 2), Vector2i(9, 9), Vector2i(0, 0)]:
		var reachable := battle._compute_reachable({"cell": origin, "mov": 4})
		var field := battle._distance_field(origin)
		_lines.append("edge=%s paths=%s field=%s" % [origin, _hash(reachable), _hash(field)])
		cases += 1
	var signature := "\n".join(_lines) + "\n"
	var output := OS.get_environment("SANGUO_NAV_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(signature)
	var expected := OS.get_environment("SANGUO_NAV_EXPECT")
	var passed := expected.is_empty() or FileAccess.get_file_as_string(expected) == signature
	print("BATTLE_NAV ", "PASS" if passed else "FAIL", " maps=", ids.size(), " cases=", cases, " worst_query_us=", worst_us)
	battle.free()
	get_tree().quit(0 if passed else 1)

func _hash(value: Variant) -> String:
	return var_to_bytes(value).hex_encode().sha256_text()
