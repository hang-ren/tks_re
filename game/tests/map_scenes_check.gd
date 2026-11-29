extends Node
## 地图场景完整性检查（无头可跑，纯数据 + 资源存在性，不需渲染）。
##
## 为什么需要：地图现在是 206 个独立场景，靠 `tools/gen_map_scenes.py` 从原版数据
## 烘焙生成。一旦有人改了数据却没重新生成，或场景文件被误删/误改，就会表现为
## 「走到某个门之后游戏卡住/报错」，而且只有走到那扇门才暴露。这里把这类漂移
## 在 CI 阶段就抓出来：
##   1. manifest 里的每个 scene_id 都有对应 .tscn，且能真的 instantiate
##   2. 场景里的 `scene_id` / `map_size` 与 manifest 一致
##   3. 烘焙的实体节点集合 == tkmat.json 里属于该图的实体集合（含全局实体）
##   4. 每个实体节点的 `entity_id` 与其在 tkmat 里的坐标一致
##   5. 脚本里所有 `ChangeScene(...)` 目标、所有传送门的 `target` 都能加载
##
## 用法：godot --headless --path game tests/map_scenes_check.tscn

const MapSceneScript := preload("res://features/world/map/MapScene.gd")
const SCENES_DIR := "res://features/world/map/scenes"

var _errors: Array = []
var _warnings: Array = []

func _ready() -> void:
	# 防「假通过」：曾出现 MapScene 依赖的脚本编译失败、本检查器却仍打印 OK
	# 并返回 0 的情况（Godot 对 compile error 不改变进程退出码）。
	# 所以先确认关键脚本真的能编译加载，否则直接失败。
	if not _check_scripts_load():
		_report()
		get_tree().quit(1)
		return
	_check_manifest_coverage()
	_check_scene_contents()
	_check_script_targets()
	_report()
	get_tree().quit(0 if _errors.is_empty() else 1)

## 逐个 load 关键脚本；返回 false 表示有脚本编译失败。
func _check_scripts_load() -> bool:
	var paths := [
		"res://features/world/map/MapScene.gd",
		"res://features/world/map/WeatherOverlay.gd",
		"res://features/world/map/entity/EntityRoot.gd",
		"res://features/world/map/entity/EntityAnimator.gd",
		"res://features/world/map/entity/EntityRecord.gd",
		"res://features/world/map/FrameSequence.gd",
		"res://core/audio/Audio.gd",
		"res://core/data/GameData.gd",
		"res://core/state/GameState.gd",
		"res://core/data/GameTextParser.gd",
		"res://core/data/GameSkillCatalog.gd",
		"res://core/state/CharacterSkills.gd",
		"res://core/state/CharacterStats.gd",
		"res://features/battle/BattleScene.gd",
		"res://features/battle/BattleUnit.gd",
		"res://features/battle/BattleRules.gd",
		"res://features/battle/BattleRewards.gd",
		"res://features/battle/BattleAI.gd",
		"res://features/battle/BattleBoardOverlay.gd",
		"res://features/battle/BattleCommandMenu.gd",
		"res://features/battle/BattleResultPanel.gd",
		"res://features/battle/BattleHud.gd",
		"res://features/story/script_runtime/ScriptVM.gd",
		"res://features/ui/FloatText.gd",
		"res://app/main/Main.gd",
		"res://app/diagnostics/PlayScript.gd",
	]
	var bad: Array = []
	for path in paths:
		var script = load(path)
		if script == null or not (script is GDScript):
			bad.append(path)
			continue
		# can_instantiate() 为 false 通常意味着编译失败。
		if not (script as GDScript).can_instantiate():
			bad.append(path)
	if not bad.is_empty():
		_fail("scripts failed to compile: %s" % str(bad))
		return false
	print("[maps] scripts load OK (%d checked)" % paths.size())
	return true

func _fail(message: String) -> void:
	_errors.append(message)

func _warn(message: String) -> void:
	_warnings.append(message)

func _check_manifest_coverage() -> void:
	var ids: Array = []
	for record in GameData.scene_manifest:
		if String(record.get("type", "")) == "image":
			ids.append(int(record.scene_id))
	ids.sort()
	if ids.is_empty():
		_fail("manifest has no scene images")
		return
	var missing: Array = []
	for id in ids:
		if not MapSceneScript.has_scene(id):
			missing.append(id)
	if not missing.is_empty():
		_fail("missing map scenes for ids %s (run tools/gen_map_scenes.py)" % str(missing))
	# 反向：目录里不该有 manifest 之外的场景（生成器应清掉孤儿）。
	var dir := DirAccess.open(SCENES_DIR)
	if dir == null:
		_fail("cannot open %s" % SCENES_DIR)
		return
	for name in dir.get_files():
		if not name.begins_with("map_") or not name.ends_with(".tscn"):
			continue
		var raw := name.get_basename().trim_prefix("map_")
		if not raw.is_valid_int():
			continue
		if not ids.has(int(raw)):
			_fail("orphan map scene %s has no manifest entry" % name)
	print("[maps] manifest ids=%d" % ids.size())

func _check_scene_contents() -> void:
	var checked := 0
	var entity_total := 0
	for record in GameData.scene_manifest:
		if String(record.get("type", "")) != "image":
			continue
		var id := int(record.scene_id)
		if not MapSceneScript.has_scene(id):
			continue
		var packed: PackedScene = load(MapSceneScript.scene_path_for(id))
		if packed == null:
			_fail("scene %d failed to load" % id)
			continue
		var map = packed.instantiate()
		if map == null:
			_fail("scene %d failed to instantiate" % id)
			continue
		if int(map.scene_id) != id:
			_fail("scene %d: exported scene_id=%d" % [id, int(map.scene_id)])
		var declared: Vector2 = map.map_size
		var expected := Vector2(int(record.get("width", 0)), int(record.get("height", 0)))
		if declared != expected:
			_fail("scene %d: map_size %s != manifest %s" % [id, str(declared), str(expected)])
		# 实体集合必须与数据一致。
		var layer := map.get_node_or_null("World/Entities")
		if layer == null:
			_fail("scene %d: missing World/Entities" % id)
			map.free()
			continue
		var baked: Array = []
		for child in layer.get_children():
			var entity_id := int(child.get("entity_id"))
			if entity_id < 0:
				_fail("scene %d: node %s has no entity_id" % [id, child.name])
				continue
			baked.append(entity_id)
			var row: Dictionary = GameData.entity(entity_id)
			if row.is_empty():
				_fail("scene %d: entity %d not in tkmat.json" % [id, entity_id])
				continue
			var want := Vector2(float(row.get("x", 0)), float(row.get("y", 0)))
			var got: Vector2 = child.position
			if got != want:
				_fail("scene %d: entity %d at %s, data says %s" % [id, entity_id, str(got), str(want)])
		var want_ids: Array = []
		for row in GameData.scene_entities(id):
			want_ids.append(int(row.index))
		want_ids.sort()
		baked.sort()
		if baked != want_ids:
			var missing := want_ids.filter(func(x): return not baked.has(x))
			var extra := baked.filter(func(x): return not want_ids.has(x))
			_fail("scene %d: baked entities != data (missing=%s extra=%s)" % [id, str(missing), str(extra)])
		entity_total += baked.size()
		checked += 1
		map.free()
	print("[maps] scene contents checked=%d entity_nodes=%d" % [checked, entity_total])

func _check_script_targets() -> void:
	var refs: Array = []
	for define in GameData.defines.values():
		var body := String(define.get("body", ""))
		var index := body.find("ChangeScene(")
		while index >= 0:
			var rest := body.substr(index + "ChangeScene(".length())
			var head := rest.split(",", true, 1)
			if head.size() > 0 and String(head[0]).strip_edges().is_valid_int():
				refs.append(int(String(head[0]).strip_edges()))
			index = body.find("ChangeScene(", index + 1)
	refs = refs.filter(func(x): return int(x) >= 0)
	var bad: Array = []
	for target in refs:
		if not MapSceneScript.has_scene(int(target)):
			bad.append(target)
	if not bad.is_empty():
		_fail("ChangeScene targets without a map scene: %s" % str(bad))

	var bad_portals: Array = []
	for row in GameData.entities.values():
		if int(row.get("type", 0)) != 10:
			continue
		var target := int(row.get("target", -1))
		if target < 0:
			continue
		if not MapSceneScript.has_scene(target):
			bad_portals.append(int(row.index))
	if not bad_portals.is_empty():
		_fail("portals pointing at missing scenes: %s" % str(bad_portals))
	print("[maps] script ChangeScene targets=%d portals ok" % refs.size())

func _report() -> void:
	for message in _warnings:
		print("[maps][warn] ", message)
	for message in _errors:
		print("[maps][FAIL] ", message)
	if _errors.is_empty():
		print("[maps] OK: all map scenes consistent with original data")
	else:
		print("[maps] FAILED with %d error(s)" % _errors.size())
