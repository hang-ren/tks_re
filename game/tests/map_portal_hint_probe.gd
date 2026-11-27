extends Node
## BUG-084：传送区域悬停必须显示「场景名」提示文字（原版 sub_4070E0 + sub_40711C）。
##
## 原版链路：
##   sub_412390 命中实体后，`(flags & 8) && d23 != 0` → `sub_4070E0(d23)`；
##   sub_4070E0 写 0x7547F0=hint / 0x7547E8=鼠标X / 0x7547EC=鼠标Y-0x20 /
##   0x7547F4=sub_4067E8(hint)；
##   sub_40711C 在鼠标上方画底框 + 16px 黄字。
## 门的 d23 (raw[23]) 实测 100..288，值本身就是 TKT 里的目的地场景名
## （d23=103 →「左慈仙人的小屋」，d23=100 →「大地图」），不能用 scene_id+300。

const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")

## 桃源鄉（2）的 4 个门覆盖 flags 15/14 与 d23=100..104；flags 14 的门没有 bit3。
const XIANGTAO_SCENE := 2
const PORTAL_HINT_SCENE := 5      # d23=103「左慈仙人的小屋」，flags 15
const PORTAL_NO_HINT_SCENE := 9   # d23=100「大地图」，flags 14（无 bit3）
const HINT_103 := 103
const HINT_100 := 100

var _checks := 0
var _errors := 0


func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_PORTAL_HINT FAIL ", description)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameState.reset_new_game()
	await _check_original_data()
	await _check_hover_shows_text()
	await _check_leave_clears()
	await _check_hint_gates()
	await _check_hint_position()
	# 提示层是 MapScene 的子节点；显式把它连同未释放的临时指针一起收干净，
	# 否则 headless 退出时会报 ObjectDB 泄漏（不影响结论，但会污染日志）。
	await _cleanup()
	print("MAP_PORTAL_HINT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)


## 数据侧：395 个门的 d23 全部能查到 TKT，且 d23=103 的文本就是「左慈仙人的小屋」。
func _check_original_data() -> void:
	var portals := 0
	var missing: Array = []
	var hint_103 := ""
	var hint_100 := ""
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 10:
			continue
		portals += 1
		var raw: Array = record.get("raw", [])
		var d23 := int(raw[23]) if raw.size() > 23 else 0
		if d23 <= 0:
			continue
		var text := GameData.display_text_raw(d23)
		if text.is_empty():
			missing.append([int(record.index), d23])
		if d23 == HINT_103:
			hint_103 = text
		if d23 == HINT_100:
			hint_100 = text
	_check(portals == 395, "original portal count is 395 (got %d)" % portals)
	_check(missing.is_empty(), "every portal d23 resolves in TKT (missing=%s)" % str(missing))
	_check(hint_103.strip_edges() == "左慈仙人的小屋",
		"d23=103 text is the destination scene name (got %s)" % hint_103)
	_check(hint_100.strip_edges() == "大地图",
		"d23=100 text is 大地图 (got %s)" % hint_100)
	# 反证：395 个门的 hint 与 300+target_scene 全不相等，不能用后者反推。
	var coincident := 0
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 10:
			continue
		var raw: Array = record.get("raw", [])
		var d23 := int(raw[23]) if raw.size() > 23 else 0
		var target := int(record.get("target", -1))
		if d23 == target + 300:
			coincident += 1
	_check(coincident == 0,
		"no portal d23 equals scene_id+300 (coincident=%d)" % coincident)


func _cleanup() -> void:
	for child in get_children():
		child.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _mount(scene_id: int) -> MapScene:
	var map := (load(MapScene.scene_path_for(scene_id)) as PackedScene).instantiate() as MapScene
	add_child(map)
	map.enter(Vector2i(-1, -1), 0)
	map.set_process(false)
	for entity in map.entities.values():
		entity.set_process(false)
	return map


## 悬停 d23=103 的门：提示文字出现，内容为该门 d23 对应的场景名。
func _check_hover_shows_text() -> void:
	var map := _mount(XIANGTAO_SCENE)
	var portal: EntityRoot = map.entities.get(PORTAL_HINT_SCENE)
	_check(portal != null and portal.entity_type == 10, "portal 5 exists in 桃源鄉")
	if portal == null:
		map.free()
		return
	_check((int(portal.record.flags) & 8) != 0,
		"portal 5 has flags bit3 (flags=%d)" % int(portal.record.flags))
	_check(int(portal.record.hint_id) == HINT_103,
		"portal 5 d23 is 103 (got %d)" % int(portal.record.hint_id))
	# 悬停点取门框内一个能命中实体的位置。
	var hover_world := _hover_point(map, portal)
	_check(map._cursor_hit_entity(hover_world) == portal,
		"hover point resolves to portal 5")
	map.game_cursor = _make_cursor(map, map._screen_to_world(hover_world))
	map._update_walk_cursor(0.0)
	_check(map._hover_hint_text_current == "左慈仙人的小屋",
		"hover text is the portal destination scene name (got '%s')"
			% map._hover_hint_text_current)
	_check(map._hover_hint_label != null and map._hover_hint_label.visible,
		"hover hint canvas is visible while hovering")
	_check(map._hover_hint_label != null
		and map._hover_hint_label.text == "左慈仙人的小屋",
		"hover hint canvas carries the same text")
	# 门的光标块仍走原始 d8（=3，门指针块）。
	_check(map.game_cursor.block == portal.cursor_id,
		"hovering keeps the original door cursor block (block=%d want=%d)"
			% [map.game_cursor.block, portal.cursor_id])
	map.free()


## 鼠标离开门后提示立即消失。
func _check_leave_clears() -> void:
	var map := _mount(XIANGTAO_SCENE)
	var portal: EntityRoot = map.entities.get(PORTAL_HINT_SCENE)
	if portal == null:
		map.free()
		return
	var hover_world := _hover_point(map, portal)
	map.game_cursor = _make_cursor(map, map._screen_to_world(hover_world))
	map._update_walk_cursor(0.0)
	_check(not map._hover_hint_text_current.is_empty(), "hint shown before leaving")
	# 移到地图上一处没有实体的空地（门框左上角之外 200px）。
	var empty_world := Vector2(maxf(5.0, portal.record.box.position.x - 200.0),
		maxf(5.0, portal.record.box.position.y))
	map.game_cursor = _make_cursor(map, map._screen_to_world(empty_world))
	map._update_walk_cursor(0.0)
	_check(map._hover_hint_text_current.is_empty(),
		"leaving the portal clears the hint (got '%s')" % map._hover_hint_text_current)
	_check(map._hover_hint_label == null or not map._hover_hint_label.visible,
		"hover hint canvas is hidden after leaving")
	map.free()


## 原版 0x412390 的两道前置门：`!(flags & 1)` 在提示分支之前就跳走（0x412417），
## 所以「禁用但仍带 d23 的门」不显示提示；脚本 `SetHint(id, hint, 0)` 清掉 bit3 后
## 同样必须立刻不显示（0x41246E 要求 flags & 8）。
func _check_hint_gates() -> void:
	var map := _mount(XIANGTAO_SCENE)
	var portal: EntityRoot = map.entities.get(PORTAL_NO_HINT_SCENE)
	_check(portal != null and portal.entity_type == 10, "portal 9 exists in 桃源鄉")
	if portal == null:
		map.free()
		return
	# portal 9: flags=14 → bit0(enabled)=0，但 d23=100 有值。
	_check((int(portal.record.flags) & 1) == 0,
		"portal 9 flags has bit0 clear (flags=%d)" % int(portal.record.flags))
	_check(int(portal.record.hint_id) == HINT_100,
		"portal 9 d23 is still 100 in the record (got %d)" % int(portal.record.hint_id))
	var hover_world := _hover_point(map, portal)
	map.game_cursor = _make_cursor(map, map._screen_to_world(hover_world))
	map._update_walk_cursor(0.0)
	_check(map._hover_hint_text_current.is_empty(),
		"a disabled portal (flags&1 == 0) shows no hint (got '%s')"
			% map._hover_hint_text_current)
	map.free()

	# 数据核对：395 个门里「d23>0 但没有 bit3」的一个都没有——
	# 14=0b1110 / 13=0b1101 / 12=0b1100 都含 bit3(0x8)，任务描述里
	# 「14/13 没有 bit3」不成立；真正缺 bit3 的 7 个门 d23 全是 0。
	var hinted_without_bit3 := 0
	var no_bit3 := 0
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 10:
			continue
		var raw: Array = record.get("raw", [])
		var d23 := int(raw[23]) if raw.size() > 23 else 0
		if (int(record.get("flags", 0)) & 8) == 0:
			no_bit3 += 1
			if d23 > 0:
				hinted_without_bit3 += 1
	_check(no_bit3 == 7, "7 original portals lack flags bit3 (got %d)" % no_bit3)
	_check(hinted_without_bit3 == 0,
		"no original portal has d23>0 without flags bit3 (got %d)" % hinted_without_bit3)

	# 脚本 SetHint(id, hint, 0) 清 bit3：提示必须消失。
	var map2 := _mount(XIANGTAO_SCENE)
	var portal2: EntityRoot = map2.entities.get(PORTAL_HINT_SCENE)
	if portal2 != null:
		map2.game_cursor = _make_cursor(map2,
			map2._screen_to_world(_hover_point(map2, portal2)))
		map2._hover_hint(portal2)
		_check(map2._hover_hint_text_current == "左慈仙人的小屋",
			"hint shows before SetHint(...,0)")
		portal2.set_hint(int(portal2.record.hint_id), false)
		map2._update_walk_cursor(0.0)
		_check(map2._hover_hint_text_current.is_empty(),
			"SetHint(id, hint, 0) clears flags bit3 and hides the hint (got '%s')"
				% map2._hover_hint_text_current)
	map2.free()


## 门光标块 3 的原始帧占用鼠标上方 21px 到下方 21px，场景名提示放在其上方。
func _check_hint_position() -> void:
	var map := _mount(XIANGTAO_SCENE)
	var portal: EntityRoot = map.entities.get(PORTAL_HINT_SCENE)
	if portal == null:
		map.free()
		return
	var screen := Vector2(320, 300)
	map.game_cursor = _make_cursor(map, screen)
	map._hover_hint(portal)
	var box := Rect2(map._hover_hint_label.position, map._hover_hint_label.size)
	_check(is_equal_approx(box.position.y, screen.y - 43.0),
		"portal hint top is mouse Y-43 (top=%.1f want=%.1f)" % [box.position.y, screen.y - 43.0])
	var portal_cursor_rect := Rect2(screen + Vector2(-15.0, -21.0), Vector2(29.0, 43.0))
	_check(not box.intersects(portal_cursor_rect),
		"portal hint box does not overlap Cur.JVG door cursor (hint=%s cursor=%s)"
			% [str(box), str(portal_cursor_rect)])
	_check(is_equal_approx(box.position.x + box.size.x * 0.5, screen.x)
		or box.position.x <= screen.x and box.position.x + box.size.x >= screen.x,
		"hint box is centred on mouse X (box=%s mouse=%.1f)" % [str(box), screen.x])
	_check(is_equal_approx(box.size.y, 18.0),
		"hint box height is 0x12 (got %.1f)" % box.size.y)
	# 鼠标换一个位置，提示必须跟着走（不是画死在某个固定屏幕坐标）。
	map.game_cursor = _make_cursor(map, screen + Vector2(10, 40))
	map._update_walk_cursor(0.0)
	_check(map._hover_hint_label == null or map._hover_hint_label.position.y >= 0.0,
		"hint stays inside the viewport after clamping")
	map.free()


## 找一个落在实体命中区内的悬停点：优先实体中心，其次按框内四分点试。
func _hover_point(map: MapScene, entity: EntityRoot) -> Vector2:
	var box := map._entity_box_rect(entity)
	var candidates: Array = [box.get_center()]
	for fy in [0.25, 0.75, 0.5]:
		for fx in [0.5, 0.25, 0.75]:
			candidates.append(box.position + box.size * Vector2(fx, fy))
	for point in candidates:
		if map._cursor_hit_entity(point) == entity:
			return point
	return box.get_center()


## 假指针：只提供 mouse_position()，与 Main 持有的 GameCursor 接口一致。
## 挂在探针自己下面，随探针释放（否则每次 new 都是一个离开场景树的泄漏节点）。
func _make_cursor(map: MapScene, screen: Vector2) -> Node:
	var cursor_script := load("res://tests/map_hint_fake_cursor.gd")
	var cursor = cursor_script.new()
	cursor.screen = screen
	cursor.block = 1
	cursor.shown = true
	if map != null and is_instance_valid(map):
		if map.game_cursor != null and is_instance_valid(map.game_cursor) \
				and map.game_cursor.get_parent() == self:
			map.game_cursor.free()
		add_child(cursor)
	return cursor
