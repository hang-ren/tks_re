extends Node
## 地图行为签名探针：把「拆分前后必须完全一致」的行为算成可 diff 的哈希。
##
## 为什么不用截图：拆 MapScene 是纯结构重构，验收要看的是**判定结果**不变，
## 而不是像素不变。这里直接调用真实 MapScene 的碰撞/寻路/传送/深度 API，
## 对一批场景采样，把结果拼成字符串再取 sha256。重构前后两跑输出必须逐行相同。
##
## 用法：godot --headless --path game tests/map_behavior_probe.tscn

const MapSceneScript := preload("res://features/world/map/MapScene.gd")

## 覆盖：开场 Black、桃源乡、南华住所、英雄亭、九鼎、王殿、大地图、密道、结局场景。
const SCENES := [1, 2, 3, 6, 7, 18, 25, 31, 106, 107, 145, 209]

var _lines: Array = []

func _ready() -> void:
	_run()
	for line in _lines:
		print(line)
	# 同时落一份到 tests/baseline/，便于 `diff` 两次运行的签名。
	# 拆分前后各跑一次（改 tests/baseline/tag.txt 决定文件名），逐行必须相同。
	var tag := "current"
	var tag_file := ProjectSettings.globalize_path("res://tests/baseline/tag.txt")
	if FileAccess.file_exists(tag_file):
		tag = FileAccess.get_file_as_string(tag_file).strip_edges()
		if tag.is_empty():
			tag = "current"
	var out_path := OS.get_environment("SANGUO_MAP_OUTPUT")
	if out_path.is_empty():
		out_path = ProjectSettings.globalize_path("res://tests/baseline/map_signature_%s.txt" % tag)
	DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file != null:
		file.store_string(String("\n").join(PackedStringArray(_lines)) + "\n")
		file.close()
		print("PROBE wrote ", out_path)
	var expected := OS.get_environment("SANGUO_MAP_EXPECT")
	if not expected.is_empty():
		var signature := String("\n").join(PackedStringArray(_lines)) + "\n"
		if not FileAccess.file_exists(expected) or FileAccess.get_file_as_string(expected) != signature:
			push_error("MAP_PROBE signature differs from " + expected)
			get_tree().quit(1)
			return
		print("MAP_PROBE PASS")
	get_tree().quit()

func _run() -> void:
	GameState.reset_new_game()
	# 每张地图是独立场景：探针同样是「挂载 → 采样 → 卸载」，与 Main 的运行路径一致。
	for id in SCENES:
		if not GameData.scenes.has(id):
			_lines.append("SIG scene=%d MISSING" % id)
			continue
		var map = _mount(id)
		if map == null:
			_lines.append("SIG scene=%d NO_SCENE" % id)
			continue
		_emit_scene_signature(map, id)
		_unmount(map)

	# 二次挂载同一场景：验证场景实例可重入（旧实现崩在 _clear_scene 上）。
	var again = _mount(6)
	if again != null:
		_emit_scene_signature(again, 6, "reload")
		_unmount(again)

func _mount(id: int):
	var path: String = MapSceneScript.scene_path_for(id)
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	var map = packed.instantiate()
	add_child(map)
	# 探针只做静态读，不让 _process 推进触发器/位移，保证可重复。
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	return map

func _unmount(map) -> void:
	remove_child(map)
	map.queue_free()

func _emit_scene_signature(map, id: int, tag: String = "") -> void:
	var parts: Array = []
	parts.append("map=%dx%d" % [int(map.map_size.x), int(map.map_size.y)])
	parts.append("l2=%dx%d:%d" % [map.l2_width, map.l2_height, map.l2_bytes.size()])
	parts.append("l2hash=%s" % _sha_bytes(map.l2_bytes))
	parts.append("player=%d" % (-1 if map.player == null else map.player.entity_id))
	parts.append("cam=%d,%d,%d,%d" % [
		map.camera.limit_left, map.camera.limit_top,
		map.camera.limit_right, map.camera.limit_bottom])

	# 实体表：顺序必须稳定（按 entity_id 排序），字段取拆分后仍必须一致的那些。
	var ids: Array = map.entities.keys()
	ids.sort()
	var rows: Array = []
	for entity_id in ids:
		var e = map.entities[entity_id]
		rows.append(str(entity_id) + ":t" + str(int(e.entity_type))
			+ ":" + str(roundi(e.position.x)) + "," + str(roundi(e.position.y))
			+ ":dir" + str(int(e.direction))
			+ ":en" + ("1" if e.enabled_state else "0")
			+ ":vis" + ("1" if e.visible_state else "0")
			+ ":dirty" + ("1" if e.depth_dirty else "0")
			+ ":depth" + str(int(map.compute_entity_depth(e))))
	parts.append("entities=%d:%s" % [rows.size(), _sha_rows(rows)])

	# 可行走判定：全图每 11 像素采一格（既有墙也有空地）。
	var walk: Array = []
	var x := 0
	while x < int(map.map_size.x):
		var y := 0
		while y < int(map.map_size.y):
			walk.append("1" if map.can_walk(Vector2(x, y), null) else "0")
			y += 11
		x += 11
	parts.append("walk=%d:%s" % [walk.size(), _sha_rows(walk)])

	# 深度（L2 优先级）：每 37 像素采一格，覆盖 d22 求值路径。
	var depth: Array = []
	var dx := 3
	while dx < int(map.map_size.x):
		var dy := 3
		while dy < int(map.map_size.y):
			depth.append(str(map.debug_depth_at(Vector2i(dx, dy))))
			dy += 37
		dx += 37
	parts.append("depth=%d:%s" % [depth.size(), _sha_rows(depth)])

	# 传送/事件区：触发盒、通过条件、方向掩码、目标场景。
	var trig: Array = []
	var portal_ids: Array = []
	for entity_id in ids:
		var e = map.entities[entity_id]
		if int(e.entity_type) != 10 and int(e.entity_type) != 15 and int(e.entity_type) != 16:
			continue
		var raw: Array = e.record.raw
		trig.append("%d:t%d:box=%s:cond=%d:mask=%d:dest=%d,%d,%d&%d" % [
			entity_id, int(e.entity_type), str(map._trigger_rect(e)),
			int(raw[50]) if raw.size() > 50 else -1,
			int(raw[51]) if raw.size() > 51 else -1,
			int(raw[52]) if raw.size() > 52 else -1,
			int(raw[53]) if raw.size() > 53 else -1,
			int(raw[54]) if raw.size() > 54 else -1,
			int(raw[56]) if raw.size() > 56 else -1])
		if int(e.entity_type) == 10:
			portal_ids.append(entity_id)
	parts.append("triggers=%d:%s" % [trig.size(), _sha_rows(trig)])

	# 传送点的「脚下是哪扇门」判定：在实体中心采点。
	var portal_hits: Array = []
	for entity_id in portal_ids:
		var e = map.entities[entity_id]
		var rect: Rect2 = map._trigger_rect(e)
		var cx := int(rect.position.x + rect.size.x * 0.5)
		var cy := int(rect.position.y + rect.size.y * 0.5)
		portal_hits.append("%d:%s" % [entity_id, str(map._portal_at(Vector2i(cx, cy)))])
	parts.append("portal_at=%d:%s" % [portal_hits.size(), _sha_rows(portal_hits)])

	parts.append("armed=%s" % _sha_rows(_sorted_pairs(map.trigger_armed)))

	# 寻路：从玩家落点到本场景若干可行走实体位置，路径必须逐格一致。
	var paths: Array = []
	if map.player != null and not map.l2_bytes.is_empty():
		var from := Vector2i(int(map.player.position.x), int(map.player.position.y))
		var targets: Array = []
		for entity_id in ids:
			if targets.size() >= 6:
				break
			var e = map.entities[entity_id]
			var cell := Vector2i(int(e.position.x), int(e.position.y))
			if map.l2_at(cell.x, cell.y) == 0:
				continue
			targets.append(cell)
		var corners := [
			Vector2i(2, 2),
			Vector2i(int(map.map_size.x) - 3, int(map.map_size.y) - 3),
		]
		for cell in corners + targets:
			var path: Array = map._find_grid_path(from, cell)
			var cells: Array = []
			for point in path:
				cells.append(str(point))
			paths.append("%s>%s:%s" % [str(from), str(cell), _sha_rows(cells)])
	parts.append("paths=%d:%s" % [paths.size(), _sha_rows(paths)])

	var label := "SIG"
	if tag != "":
		label = "SIG(%s)" % tag
	_lines.append("%s scene=%d %s" % [label, id, String(" ").join(PackedStringArray(parts))])

func _sorted_pairs(dict: Dictionary) -> Array:
	var keys: Array = dict.keys()
	keys.sort()
	var out: Array = []
	for key in keys:
		out.append("%s=%s" % [str(key), str(dict[key])])
	return out

func _sha_rows(rows: Array) -> String:
	var text := String("\n").join(PackedStringArray(rows))
	return text.sha256_text().substr(0, 16)

func _sha_bytes(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode().substr(0, 16)
