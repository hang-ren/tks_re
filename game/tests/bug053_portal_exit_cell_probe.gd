extends Node
## BUG-053 回归：玩家落在门盒内、门未布防时，剧情驾驶器必须能挑到一格
## 「脚底合法 + A* 可达」的离门格，走出门盒后重新进入触发传送。
##
## 现场（2026-11-19，正式存档 p338 之后的第 8 轮）：
##   scene19（成都街道）、#679（→大地图）、角色 (738,530)，inside=true、armed=false。
## 旧实现只查「格子中心 L2 != 0」，选到 (680,530)：中心 L2=12，但按角色真实脚底
## 18x16 扫四条边得到 0x1110（顶/左/右三面顶墙），A* 也不可达。于是
## debug_walk_towards 每次都返回 -1，而 _poll_portal 下一帧又重试，形成
## 「每帧一次 no path」的空转；外层 spec 拿到 driver_busy，被误读成角色不能移动。
##
## 本探针用真实 Main + 真实 MapScene 复现该现场，断言：
##   ① #679 必须先处于 inside && !armed 的死锁前置条件；
##   ② 驾驶器选出的离门格脚底碰撞为 0、且确实可从落点走到（不再选中心点）；
##   ③ 门最终真的布防并触发传送（scene 19 -> 0），driver 无 failure；
##   ④ MapScene 的原版传送语义未被改动：仍在盒内且未布防时，
##      _update_triggers 不触发。

const MAIN := preload("res://app/main/Main.tscn")
const PORTAL_ID := 679
const LANDING := Vector2i(738, 530)
const KNOWN_BAD_CELL := Vector2i(680, 530)

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BUG053_PORTAL_EXIT FAIL ", description)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

## 与 PlayScript._foot_rect 同一份脚底矩形（20x16），用于断言离门格外置。
func _foot_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("bug053_portal_exit_cell_probe requires an isolated SANGUO_SAVE_ROOT")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SCENE", "19")
	OS.set_environment("SANGUO_X", str(LANDING.x))
	OS.set_environment("SANGUO_Y", str(LANDING.y))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	var map: MapScene = main.current_map
	_check(map != null and map.scene_id == 19, "real Main mounts Chengdu street (scene 19)")
	if map == null or map.scene_id != 19:
		get_tree().quit(1)
		return
	map._abort_scripts_and_walks()
	map.set_process(false)
	map.player_act = true
	# 按现场重放落点：传送落点直接把角色放在门盒内，不是自己走进去的。
	map.player.set_map_position(Vector2(LANDING))
	map.player.set_direction_value(5)
	map.player.depth_dirty = true
	map.player.entity_depth = map.compute_entity_depth(map.player)
	map._arm_triggers()

	var portal: EntityRoot = map.entities.get(PORTAL_ID)
	_check(portal != null and portal.entity_type == 10, "#679 is a type-10 portal")
	if portal == null:
		get_tree().quit(1)
		return
	_check(portal.record.box == Rect2(690, 433, 150, 150), "#679 keeps its original box")
	_check(portal.record.depth_condition == 14 and portal.record.direction_mask == 62,
		"#679 keeps its original d50/d51 conditions")

	# ① 死锁前置条件必须真实成立，否则本回归没有覆盖到 BUG-053。
	var foot := map._player_foot_rect()
	_check(map._trigger_rect(portal).intersects(foot), "the landing is inside #679")
	_check(not bool(map.trigger_armed.get(PORTAL_ID, true)),
		"a portal landed into stays disarmed (original re-arm rule)")
	_check(map._portal_condition_ok(portal), "the landing already satisfies d50/d51")

	# ④ 原版语义：盒内未布防不触发。跑一帧触发检查证明没有被改成「自动布防」。
	map._update_triggers()
	_check(int(map.scene_id) == 19 and map.pending_scene_change.is_empty(),
		"inside && !armed still does not fire the portal (original semantics kept)")

	# ② 驾驶器选出的离门格必须是脚底合法且可达的那一格。
	var chosen: Vector2i = main.play_driver._exit_cell_for(map, PORTAL_ID, LANDING)
	print("BUG053_PORTAL_EXIT chosen=", chosen, " landing=", LANDING)
	var foot_size: Vector2 = map.player.get_box_size()
	_check(chosen.x >= 0, "the driver finds a cell outside the portal box")
	_check(chosen != KNOWN_BAD_CELL,
		"the driver no longer picks the walled (680,530) centre-only cell")
	_check(not _foot_rect(chosen).intersects(portal.record.box),
		"the chosen cell puts the foot fully outside #679")
	_check(map._walk_edge_flags_at(Vector2(chosen), foot_size) == 0,
		"the chosen cell passes the original four-edge collision test")
	_check(map._walk_edge_flags_at(Vector2(KNOWN_BAD_CELL), foot_size) != 0,
		"the rejected cell really is blocked (guards the regression itself)")
	_check(map.can_walk(Vector2(chosen), map.player), "the chosen cell is walkable")
	_check(not map._find_grid_path(LANDING, chosen, false).is_empty(),
		"the chosen cell is reachable by the shared AStar grid")

	# 大盒子门：成都內城 #682 是 200x150，固定 60px 半径够不到盒外。
	# #682 属于 scene 23，不在本图的 entities 里，必须真实挂载 scene 23 再测。
	var wide_map: MapScene = null
	var wide_packed := load(MapScene.scene_path_for(23)) as PackedScene
	if wide_packed != null:
		wide_map = wide_packed.instantiate() as MapScene
		add_child(wide_map)
		wide_map.set_process(false)
		wide_map.set_process_unhandled_input(false)
		wide_map.enter(Vector2i(320, 290), 4)
	var wide: EntityRoot = null if wide_map == null else wide_map.entities.get(682)
	_check(wide != null and wide.record.box.size == Vector2(200, 150),
		"#682 keeps its original 200x150 box")
	if wide != null:
		main.play_driver.set_current_map(wide_map)
		var wide_centre := Vector2i(wide.record.box.position + wide.record.box.size * 0.5)
		var wide_exit: Vector2i = main.play_driver._exit_cell_for(wide_map, 682, wide_centre)
		print("BUG053_PORTAL_EXIT wide682_from=", wide_centre, " chosen=", wide_exit)
		_check(wide_exit.x >= 0, "a 200x150 portal still yields an exit cell")
		_check(not _foot_rect(wide_exit).intersects(wide.record.box),
			"the wide-portal exit cell is outside its 200x150 box")
		main.play_driver.set_current_map(map)
	if wide_map != null:
		wide_map.queue_free()

	# 过渡窗口：门已触发、Main 正在淡出切场景时，地图还是旧场景且门已解除布防。
	# 这段窗口绝不能记成失败（回归保护 ac275bbf1 之后的这次修复）。
	map.set_process(false)
	map.trigger_armed[PORTAL_ID] = false
	map.pending_scene_change = {"scene": 0, "x": 595, "y": 2022, "dir": 6,
		"final_x": -1, "final_y": -1, "owner": -1}
	main.play_driver.load_spec("portal:%d" % PORTAL_ID)
	main.play_driver.halt_on_failure = true
	main.play_driver.timeout_seconds = 180.0
	main.play_driver.set_current_map(map)
	main.play_driver.tick(0.0)
	main.play_driver.tick(0.0)
	print("BUG053_PORTAL_EXIT transition failures=", main.play_driver.failures,
		" finished=", main.play_driver.finished_all())
	_check(main.play_driver.failures == 0,
		"the fade-out window before a scene change is not a driver failure")
	_check(not main.play_driver.finished_all(),
		"the portal step keeps waiting through the transition")
	map.pending_scene_change.clear()

	# ③ 走完整条链：走出去 -> 布防 -> 走回来 -> 触发传送。
	# 前面为读稳定状态关掉了 _process；真实行走由 _process 推进，这里必须恢复。
	map.set_process(true)
	main.play_driver.load_spec("portal:%d" % PORTAL_ID)
	main.play_driver.halt_on_failure = true
	main.play_driver.timeout_seconds = 180.0
	main.play_driver.set_current_map(map)
	main.play_driver.steps[0]["since_plan"] = 6.0
	var deadline := Time.get_ticks_msec() + 180000
	var last := Time.get_ticks_msec()
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		main.play_driver.tick(float(now - last) / 1000.0)
		last = now
		if main.play_driver.finished_all():
			break
		if not main.changing and map != null and is_instance_valid(map) \
				and map.scene_id != 19:
			break
	var settle := Time.get_ticks_msec() + 5000
	while main.changing and Time.get_ticks_msec() < settle:
		await get_tree().process_frame
	main.play_driver.tick(0.0)
	print("BUG053_PORTAL_EXIT scene_after=", main.current_map.scene_id if main.current_map else -1,
		" failures=", main.play_driver.failures)
	_check(main.play_driver.failures == 0, "the portal driver finishes without failure")
	_check(main.play_driver.finished_all(), "the portal driver consumes the step")
	_check(main.current_map != null and main.current_map.scene_id == 0,
		"the portal actually fires: scene 19 -> world map 0")
	print("BUG053_PORTAL_EXIT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	if _errors != 0:
		push_error("BUG053_PORTAL_EXIT failures=%d" % _errors)
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
