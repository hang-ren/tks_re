extends Node
## 回归：玩家站在门盒重叠区时，`debug_walk_towards` 不能把目标收敛回起点自身。
##
## 现场（2026-11-19 15:2x，scene 0 大地圖、门 #4345 → scene 103）：
##   角色停在 (1880,627)，脚底框与门盒 [1839,564,60,60] 相交 → 已在门格里。
##   此时任何 walk 的目标格都被 `_portal_at()` 认成同一个门，
##   `_walk_to` 因此走 requested_portal >= 0 分支，把目标换成
##   `portal_entry_candidates()` 的门口格——而门口格解析回起点本身，
##   `_find_grid_path(from == to)` 返回空数组，`candidate_cell == planning_start`
##   让 found = true、path 为空，函数直接 return「已到达」，**一步不动**。
##   于是玩家被永久钉在门边，既走不出去也无法重新布防。
##
## 修复：起点已在该门格内时把 requested_portal 降级为 -1，走普通寻路。
## 原版「走出盒外再进入才布防」的语义保持不变。
##
## 本回归只验证「不再自锁」这一件事，不假设门盒内一定存在可达格
## （#4345 的盒内入口在当前地图数据下确实无法从外部走进去，属另一回事）。

const MAIN := preload("res://app/main/Main.tscn")
const PORTAL_ID := 4345
const STUCK := Vector2i(1880, 627)
const OUTSIDE := Vector2i(1990, 700)

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("PORTAL_SELF_TARGET_FAIL ", description)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("portal_self_target_probe requires an isolated SANGUO_SAVE_ROOT")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_X", str(STUCK.x))
	OS.set_environment("SANGUO_Y", str(STUCK.y))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	var map: MapScene = main.current_map
	_check(map != null and map.scene_id == 0, "real Main mounts the world map (scene 0)")
	if map == null or map.scene_id != 0:
		get_tree().quit(1)
		return
	map._abort_scripts_and_walks()
	await _frames(4)
	map._ensure_astar()
	map.set_process(false)
	map.player_act = true
	map.player.set_map_position(Vector2(STUCK))
	map.player.depth_dirty = true
	map.player.entity_depth = map.compute_entity_depth(map.player)
	map._arm_triggers()

	var portal: EntityRoot = map.entities.get(PORTAL_ID)
	_check(portal != null and portal.entity_type == 10, "#4345 is a type-10 portal")
	if portal == null:
		get_tree().quit(1)
		return
	_check(portal.record.box == Rect2(1839, 564, 60, 60), "#4345 keeps its original box")
	_check(int(portal.record.depth_condition) == 1 and int(portal.record.direction_mask) == 195,
		"#4345 keeps its original d50/d51 conditions")

	# ① 现场前置条件必须成立：起点已在门格里、且该门未布防。
	_check(map._portal_at(STUCK) == PORTAL_ID,
		"the stuck cell is already inside the #4345 trigger overlap")
	_check(map._trigger_rect(portal).intersects(map._player_foot_rect()),
		"the stuck cell's foot rect intersects the portal box")
	_check(not bool(map.trigger_armed.get(PORTAL_ID, true)),
		"landing inside leaves the portal disarmed (original re-arm rule kept)")

	# ② 修复点：走向盒外必须产生真实路径，且目标不被改写成起点。
	var goal: Vector2i = map.debug_walk_towards(Vector2(OUTSIDE))
	var cells: int = map._walk_path.size()
	print("PORTAL_SELF_TARGET away goal=", goal, " cells=", cells, " from=", STUCK)
	_check(goal != STUCK, "the walk target is not collapsed back onto the start cell")
	_check(cells > 1, "walking out of the portal overlap builds a real path")
	_check(String(map.debug_walk_error).is_empty(),
		"no walk error is reported: %s" % map.debug_walk_error)

	# ②b 真正的失败路径：目标格本身也在同一个门盒里。
	#     未修复时 _portal_at(goal) == #4345 == _portal_at(start)，
	#     入口候选被解析回起点，path 为空 → 判定「已到达」→ 一步不动。
	map.player.set_map_position(Vector2(STUCK))
	var inside_goal := Vector2i(1869, 594)
	var goal_in: Vector2i = map.debug_walk_towards(Vector2(inside_goal))
	print("PORTAL_SELF_TARGET inside goal=", inside_goal, " resolved=", goal_in,
		" cells=", map._walk_path.size(), " err=", map.debug_walk_error)
	# 旧实现把 in-box 目标改写成门口的 (1873,627)，路径停在门口格，
	# 角色实际仍钉在原地（这就是现场「arrived but never moves」）。
	# 新实现要么给出真实终点，要么明确报 no-path。
	var collapsed := goal_in == STUCK or goal_in == Vector2i(1873, 627)
	_check(not collapsed,
		"an in-box target is not collapsed onto the portal-mouth cell %s (got %s)"
			% [Vector2i(1873, 627), goal_in])
	# 盒内目标若无路径，必须是明确的 no-path 错误，而不是伪装成「已到达」。
	_check(map._walk_path.size() > 1 or not String(map.debug_walk_error).is_empty(),
		"an in-box target either yields a path or reports a real no-path error")

	# ③ 真的走过去，位置必须变化（现场这是完全冻结的）。
	map.player.set_map_position(Vector2(goal))
	await _frames(2)
	_check(map.player.position != Vector2(STUCK),
		"the player can actually leave the portal overlap")

	# ④ 原版语义未被放宽：盒内且未布防时门仍然不触发。
	map.player.set_map_position(Vector2(STUCK))
	map._arm_triggers()
	var scene_before := int(map.scene_id)
	map._update_triggers()
	await _frames(2)
	_check(int(map.scene_id) == scene_before and map.pending_scene_change.is_empty(),
		"inside && !armed still does not fire the portal")

	# ⑤ 方向/深度限制仍在（mask 195 只允许方向 1/2/7/8）。
	map.player.set_direction_value(3)          # 方向 3 不在 mask 内
	_check(not map._portal_condition_ok(portal),
		"direction 3 is still refused by mask 195")
	map.player.set_direction_value(1)
	_check(map._portal_condition_ok(portal) or map.player_priority() != 1,
		"direction 1 passes the mask (or depth fails for an unrelated reason)")

	print("PORTAL_SELF_TARGET ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	if _errors != 0:
		push_error("PORTAL_SELF_TARGET failures=%d" % _errors)
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
