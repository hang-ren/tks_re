extends Node
## 回归探针：场景 110「許家村村北破廟內」里
## 隐形钱物 #809 的高光「看得见却点不到」。
##
## 前置事实（下面全部用断言自行覆核，不靠注释约定）：
##   · #809：type 5（隐形脚本物件）、anim_set 0、flags 7、bbox (545,248,40,24)、
##     position (565,260)、DEFINE 53018880 = GetItem(10000,1000) + Disable(-2)；
##   · 高光 Glint 在 MapEntity.tscn 里 position=(0,-14)、21×21 贴图 →
##     世界中心 (565,246)、纵向 235.5..256.5，整块落在 bbox（y 248..272）上方；
##   · 原版 410B74 对无精灵实体只认 bbox，所以修复前
##     _cursor_hit_entity((565,246)) == null。
##
## 断言三条：
##   1. 高光中心现在判得到 #809，且**只**靠新增的高光矩形（bbox 仍判否）；
##   2. 走真实点击路径 handle_world_click → 钱 +1000、#809 被 Disable；
##   3. #1267 不受影响（点 bbox 中心仍拿走 8099×2），其它实体 bbox 外 1px 仍判不到。
##
## 运行：godot --headless --path game res://tests/tmp_glint_hit_110_probe.tscn
## 存档隔离：SANGUO_SAVE_ROOT，没给就落到 /tmp/sanguo_hidden_glint_saves/。

const SCENE_ID := 110
const MONEY_ENTITY_ID := 809
const PICKUP_ENTITY_ID := 1267
const DOOR_ENTITY_ID := 2066
const MONEY_DEFINE_ID := 53018880
const PICKUP_ITEM_ID := 8099
const GLINT_TEXTURE_SIZE := 21
const START_MONEY := 1234

var _checks := 0
var _errors := 0
var _watchdog_fired := false


func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
	print("MAP_HIDDEN_GLINT_HIT ", "ok   " if good else "FAIL ", description)


func _ready() -> void:
	# 存档隔离：优先用外部给的 SANGUO_SAVE_ROOT，没有就落到工程内临时目录，
	# 绝不碰 user:// 里的真实存档。GameState 的 _init 早于本探针，所以这里
	# 直接同步一次 save_root，行为和设置环境变量完全一致。
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_hidden_glint_probe")
		OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	GameState.save_root = save_root
	DirAccess.make_dir_recursive_absolute(save_root)
	print("[probe] save_root=", GameState.save_root)
	# 场景 110 有 type16 遇敌区；纯粹测拾取，关掉随机战斗。
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	call_deferred("_run")


func _run() -> void:
	_start_watchdog(60.0)
	GameState.reset_new_game()
	GameState.money = START_MONEY

	# —— 数据侧先确认目标实体与脚本就是任务书里说的那一份 ——
	var money_record: Dictionary = GameData.entity(MONEY_ENTITY_ID)
	_check(int(money_record.get("type", 0)) == 5 and int(money_record.get("anim_set", 0)) == 0,
		"#809 is a type 5 invisible script object (anim_set 0)")
	_check(GameData.is_hidden_item_pickup(MONEY_ENTITY_ID),
		"#809 is classified as an invisible script item (so it shows a glint)")
	_check(int(money_record.get("box", [])[0]) == 545 and int(money_record.get("box", [])[1]) == 248
			and int(money_record.get("box", [])[2]) == 40 and int(money_record.get("box", [])[3]) == 24,
		"#809 TKMat bbox is (545,248,40,24)")
	var money_body := GameData.define_body(MONEY_DEFINE_ID)
	_check(money_body.contains("GetItem(10000,1000)") and money_body.contains("Disable(-2)"),
		"DEFINE %d is GetItem(10000,1000) + Disable(-2)" % MONEY_DEFINE_ID)

	# —— 挂载真地图（与 Main 走同一套 MapScene.enter） ——
	var packed = load(MapScene.scene_path_for(SCENE_ID))
	_check(packed != null, "scene %d has a MapScene resource" % SCENE_ID)
	var map := (packed as PackedScene).instantiate() as MapScene
	add_child(map)
	map.enter(Vector2i(-1, -1), 0)
	# 清掉进图脚本 / 残留走位，只留「点击 → 实体脚本」这一条链路。
	map._abort_scripts_and_walks()
	map.vm_scripts.clear()
	map.input_locks.clear()
	map.input_locked = false
	for _frame in 3:
		await get_tree().process_frame

	var money_entity: EntityRoot = map.entities.get(MONEY_ENTITY_ID)
	var pickup_entity: EntityRoot = map.entities.get(PICKUP_ENTITY_ID)
	var door_entity: EntityRoot = map.entities.get(DOOR_ENTITY_ID)
	_check(money_entity != null, "scene %d spawns entity #%d" % [SCENE_ID, MONEY_ENTITY_ID])
	_check(pickup_entity != null, "scene %d spawns entity #%d" % [SCENE_ID, PICKUP_ENTITY_ID])
	_check(door_entity != null, "scene %d spawns entity #%d" % [SCENE_ID, DOOR_ENTITY_ID])
	if money_entity == null or pickup_entity == null or door_entity == null:
		_finish(map)
		return

	# —— 几何：高光中心在 bbox 上方那条缝里 ——
	var money_glint_center: Vector2 = money_entity.glint.global_position
	_check(money_glint_center.is_equal_approx(Vector2(565, 246)),
		"#809 glint world centre is (565,246) (got %s)" % str(money_glint_center))
	_check(money_entity.glint.texture != null
			and money_entity.glint.texture.get_size() == Vector2(GLINT_TEXTURE_SIZE, GLINT_TEXTURE_SIZE),
		"#809 glint texture is %d x %d" % [GLINT_TEXTURE_SIZE, GLINT_TEXTURE_SIZE])
	var probe_point := Vector2(565, 246)
	_check(not map._point_in_entity_box(money_entity, probe_point),
		"glint centre (565,246) is OUTSIDE the original TKMat bbox (this was the bug)")

	# —— 1. 高光中心必须判得到 #809，且只靠高光补偿分支 ——
	var glint_rect: Rect2 = map._glint_world_rect(money_entity)
	_check(glint_rect.has_point(probe_point),
		"glint world rect %s covers its centre" % str(glint_rect))
	_check(map._cursor_hits(money_entity, probe_point), "#809 is cursor-hittable at its glint centre")
	_check(map._cursor_hit_entity(probe_point) == money_entity,
		"_cursor_hit_entity((565,246)) returns #809 (got %s)"
			% _entity_label(map._cursor_hit_entity(probe_point)))

	# —— 2. 真实点击路径：钱 +1000、实体被 Disable ——
	map.player.set_map_position(Vector2(565, 285))
	_check(map.within_interact_range(money_entity), "player at (565,285) is within #809 interact range")
	var money_before: int = GameState.money
	map.handle_world_click(probe_point)
	var paid := await _wait_until(
		func() -> bool: return GameState.money == money_before + 1000, 6.0)
	_check(paid, "clicking the glint centre paid +1000 money (%d -> %d)"
		% [money_before, GameState.money])
	_check(not money_entity.enabled_state,
		"#809 got Disable(-2): enabled_state=%s" % str(money_entity.enabled_state))
	_check(not map._cursor_hits(money_entity, probe_point),
		"after Disable(-2) the glint hit area is gone (no invisible clickable patch)")
	_check(map._glint_world_rect(money_entity) == Rect2(),
		"after Disable(-2) _glint_world_rect is empty")

	# —— 3. #1267 行为不变：bbox 中心仍命中，点击拿走 8099×2 ——
	var pickup_point := Vector2(677, 248)
	_check(map._point_in_entity_box(pickup_entity, pickup_point),
		"#1267 bbox centre (677,248) is still inside the original TKMat bbox")
	_check(map._cursor_hit_entity(pickup_point) == pickup_entity,
		"_cursor_hit_entity((677,248)) still returns #1267 (got %s)"
			% _entity_label(map._cursor_hit_entity(pickup_point)))
	var bag_before: int = GameState.item_count(PICKUP_ITEM_ID)
	_check(map.within_interact_range(pickup_entity), "player is within #1267 interact range")
	map.handle_world_click(pickup_point)
	var picked := await _wait_until(
		func() -> bool: return GameState.item_count(PICKUP_ITEM_ID) == bag_before + 2, 6.0)
	_check(picked, "clicking #1267 still grants item %d x2 (%d -> %d)"
		% [PICKUP_ITEM_ID, bag_before, GameState.item_count(PICKUP_ITEM_ID)])

	# —— 4. 没有放宽其它实体：bbox 外 1px 仍判不到 ——
	var door_box: Rect2 = map._entity_box_rect(door_entity)
	var door_outside := [door_box.position + Vector2(-1, 0), door_box.position + Vector2(0, -1)]
	for point in door_outside:
		_check(not map._cursor_hits(door_entity, point),
			"door #%d is NOT hittable 1px outside its bbox at %s"
				% [DOOR_ENTITY_ID, str(point)])
	var above_glint: Vector2 = money_glint_center + Vector2(0, -(GLINT_TEXTURE_SIZE * 0.5 + 10.0))
	_check(not map._cursor_hits(pickup_entity, above_glint)
			or map._point_in_entity_box(pickup_entity, above_glint),
		"#1267 is NOT hittable 10px above its glint (no blanket bbox growth)")
	# 修复只影响「有高光」的实体：场景 110 里只有 #809 / #1267 满足。
	var glint_entities: Array = []
	for entity in map.entities.values():
		if entity != null and entity._shows_pickup_glint():
			glint_entities.append(entity.entity_id)
	glint_entities.sort()
	_check(glint_entities == [MONEY_ENTITY_ID, PICKUP_ENTITY_ID],
		"only #809/#1267 carry a glint in scene %d (got %s)"
			% [SCENE_ID, str(glint_entities)])

	_finish(map)


func _entity_label(entity: EntityRoot) -> String:
	return "null" if entity == null else "#%d" % entity.entity_id


func _wait_until(condition: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func _finish(map: MapScene) -> void:
	if _watchdog_fired:
		return
	if map != null and is_instance_valid(map):
		if map.is_inside_tree():
			remove_child(map)
		map.free()
	print("MAP_HIDDEN_GLINT_HIT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors,
		" money=", GameState.money, " item8099=", GameState.item_count(PICKUP_ITEM_ID))
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)


func _start_watchdog(seconds: float) -> void:
	var timer := Timer.new()
	timer.wait_time = seconds
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(func() -> void:
		_watchdog_fired = true
		print("MAP_HIDDEN_GLINT_HIT FAIL watchdog after ", seconds, "s checks=", _checks,
			" errors=", _errors)
		get_tree().quit(1))
