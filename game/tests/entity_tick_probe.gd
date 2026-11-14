extends Node
## 409618/40944C share d3/d4/d5 before Ani, busy movement and scripts.

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
const ENTITY_SCENE: PackedScene = preload("res://features/world/map/entity/MapEntity.tscn")

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	for action in ["move_left", "move_right", "move_up", "move_down", "skip_cutscene"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	_test_shared_frame_clock()
	_test_main_shared_frame()
	for redraw in [false, true]:
		_test_shared_ani_gate(redraw)
		_test_cycle_wait(redraw)
		_test_busy_walk(redraw)
		_test_player_script_walk(redraw)
		_test_walk_turn(redraw)
		_test_walk_boundaries(redraw)
	print("ENTITY_TICK_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if errors.is_empty() else 1)

func _test_shared_frame_clock() -> void:
	var previous := MapScene._logic_frame_stamp_msec
	var first := _map()
	var second := _map()
	MapScene._logic_frame_stamp_msec = 1000
	_check("shared_clock_waits_59ms", first.claim_logic_frame(1059), false)
	_check("shared_clock_other_map_claims_60ms", second.claim_logic_frame(1060), true)
	_check("shared_clock_prevents_second_claim", first.claim_logic_frame(1060), false)
	_check("shared_clock_lag_only_claims_once", first.claim_logic_frame(1200), true)
	_check("shared_clock_stores_now_without_backlog", MapScene._logic_frame_stamp_msec, 1200)
	_check("shared_clock_does_not_catch_up", second.claim_logic_frame(1201), false)
	MapScene._logic_frame_stamp_msec = 0xfffffff0
	_check("shared_clock_dword_wrap_not_due", first.claim_logic_frame(0x10), false)
	_check("shared_clock_dword_wrap_due", second.claim_logic_frame(0x2c), true)
	_check("shared_clock_dword_wrap_stamp", MapScene._logic_frame_stamp_msec, 0x2c)
	MapScene._logic_frame_stamp_msec = previous
	first.queue_free()
	second.queue_free()

func _map() -> MapScene:
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	map.set_process(false)
	map.map_size = Vector2(640, 480)
	return map

func _test_main_shared_frame() -> void:
	var previous := MapScene._logic_frame_stamp_msec
	var map := _map()
	var hero := _entity(map, false, false)
	map.player = hero
	hero.record.script_wait_ticks = 2
	MapScene._logic_frame_stamp_msec = Time.get_ticks_msec()
	Input.action_press("move_right")
	map._process(1.2)
	_check("main_clock_blocks_manual_move_before_due", hero.position, Vector2(100, 100))
	_check("main_clock_blocks_entity_tick_before_due", hero.record.script_wait_ticks, 2)
	MapScene._logic_frame_stamp_msec = Time.get_ticks_msec() - 60
	map._process(1.2)
	var after := hero.position
	_check("main_clock_moves_once_after_lag", after.x > 100 and after.x < 110, true)
	_check("main_clock_same_frame_consumes_one_wait", hero.record.script_wait_ticks, 1)
	map._process(1.2)
	_check("main_clock_no_manual_catchup", hero.position, after)
	_check("main_clock_no_entity_catchup", hero.record.script_wait_ticks, 1)
	Input.action_release("move_right")
	MapScene._logic_frame_stamp_msec = previous
	map.queue_free()

func _entity(map: MapScene, ani: bool, redraw: bool) -> EntityRoot:
	var raw: Array = []
	raw.resize(96)
	raw.fill(0)
	raw[0] = 20 if ani else 200
	raw[2] = 3 | (0x10000000 if redraw else 0)
	raw[4] = 2
	raw[5] = 1
	raw[9] = 4 if ani else 1
	raw[10] = 100
	raw[11] = 100
	raw[13] = 3
	raw[42] = 0
	raw[50] = 8
	raw[51] = 147
	raw[53] = 8
	raw[64] = 60
	raw[67] = 2
	raw[68] = 4
	raw[17] = 3 if ani else 0
	var entity: EntityRoot = ENTITY_SCENE.instantiate()
	map.entity_layer.add_child(entity)
	entity.setup(EntityRecord.from_dict({"index": 999920, "raw": raw}),
		map, map.frame_sequence)
	map.entities[entity.entity_id] = entity
	return entity

func _tick(map: MapScene, redraw: bool) -> void:
	map._run_auto_script_tick(true, redraw)

func _test_shared_ani_gate(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, true, redraw)
	map.set_script_wait(entity.entity_id, 2)
	entity._process(0.6)
	_check(label + "_Ani_has_no_render_clock", entity.sprite.frame, 3)
	for wait_after in [1, 0]:
		_tick(map, redraw)
		_check(label + "_wait_%d_shared_state" % wait_after,
			[entity.sprite.frame, entity.record.script_wait_ticks,
			entity.record.script_tick_count, entity.record.raw[3], entity.record.raw[5]],
			[3, wait_after, 1, wait_after, 1])
	var observed := []
	map.script_dispatch_ready.connect(func(_id: int, _revision: int) -> void:
		observed.append(entity.sprite.frame))
	_tick(map, redraw)
	_check(label + "_Ani_runs_before_script", observed, [4])
	_check(label + "_single_tick_counter",
		[entity.record.script_tick_count, entity.record.raw[5]], [0, 0])
	entity.set_entity_enabled(false)
	entity.record.script_wait_ticks = 2
	_tick(map, redraw)
	_check(label + "_disabled_preserves_Ani_wait", entity.record.script_wait_ticks, 2)
	entity.set_entity_enabled(true)
	entity.record.script_wait_ticks = -1
	entity.record.script_tick_count = 1
	var restored := EntityRecord.from_dict({"index": entity.entity_id,
		"raw": entity.record.raw})
	_check(label + "_negative_wait_survives_snapshot", restored.script_wait_ticks, -1)
	_tick(map, redraw)
	_check(label + "_negative_wait_freezes_both_paths",
		[entity.sprite.frame, entity.record.script_wait_ticks,
		entity.record.script_tick_count, map.script_dispatch_revision(entity.entity_id)],
		[4, -1, 1, 1])
	entity.record.script_wait_ticks = 0
	entity.record.flags |= 0x20
	_tick(map, redraw)
	_check(label + "_0x20_after_shared_gate",
		[entity.sprite.frame, entity.record.script_tick_count],
		[4, 0])
	_check(label + "_0x20_script_gate",
		map.script_dispatch_revision(entity.entity_id), 1 if redraw else 2)
	map.queue_free()

func _test_cycle_wait(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, true, redraw)
	entity.record.cycle_wait = -1
	entity.set_ani(-1, 2, 4, 4, 0, 0)
	_tick(map, redraw)
	_check(label + "_cycle_writes_shared_negative_wait",
		[entity.sprite.frame, entity.record.script_wait_ticks, entity.record.raw[3]],
		[2, -1, -1])
	_check(label + "_cycle_still_dispatches_current_tick",
		map.script_dispatch_revision(entity.entity_id), 1)
	for _pass in 4:
		_tick(map, redraw)
	_check(label + "_cycle_freezes_next_tick",
		[entity.sprite.frame, entity.record.script_tick_count,
		map.script_dispatch_revision(entity.entity_id)], [2, 0, 1])
	entity.record.script_wait_ticks = 0
	entity.record.script_tick_count = 1
	entity.record.cycle_wait = 3
	entity.set_ani(-1, 2, 4, 4, 0, 1)
	_tick(map, redraw)
	var wait_ticks := entity.record.script_wait_ticks
	_check(label + "_random_wait_written_to_record",
		[wait_ticks in range(3), entity.record.raw[3] == wait_ticks], [true, true])
	for _pass in wait_ticks:
		_tick(map, redraw)
	_check(label + "_random_wait_freezes_frame_and_tick",
		[entity.sprite.frame, entity.record.script_wait_ticks,
		entity.record.script_tick_count], [2, 0, 0])
	_tick(map, redraw)
	_check(label + "_random_wait_then_tick_threshold",
		[entity.sprite.frame, entity.record.script_tick_count], [2, 1])
	_tick(map, redraw)
	_check(label + "_random_wait_releases_animation", entity.sprite.frame, 3)
	map.queue_free()

func _test_busy_walk(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, false, redraw)
	var completions := []
	entity.walk_finished.connect(func() -> void: completions.append(entity.position))
	entity.walk_to(116, 100)
	map.set_script_wait(entity.entity_id, 2)
	entity._process(0.6)
	_check(label + "_walk_has_no_render_clock", entity.position, Vector2(100, 100))
	_tick(map, redraw)
	_tick(map, redraw)
	_check(label + "_walk_wait_consumed_without_motion",
		[entity.position, entity.record.script_tick_count], [Vector2(100, 100), 1])
	_tick(map, redraw)
	_check(label + "_walk_uses_original_d50_budget",
		[entity.position, entity.sprite.frame, entity.record.busy],
		[Vector2(108, 100), 1, true])
	_check(label + "_busy_skips_script", map.script_dispatch_revision(entity.entity_id), 0)
	var raw := entity.record.raw.duplicate()
	entity.apply_runtime_raw(raw)
	_tick(map, redraw)
	_check(label + "_restored_tick_does_not_move_early", entity.position, Vector2(108, 100))
	_tick(map, redraw)
	_check(label + "_restored_walk_completes_on_shared_tick",
		[entity.position, entity.record.busy, entity.sprite.frame, completions.size()],
		[Vector2(116, 100), false, 0, 1])
	_check(label + "_completion_tick_still_skips_script",
		map.script_dispatch_revision(entity.entity_id), 0)
	_tick(map, redraw)
	_tick(map, redraw)
	_check(label + "_script_resumes_on_next_effective_tick",
		map.script_dispatch_revision(entity.entity_id), 1)
	entity.walk_to(116, 100)
	_check(label + "_SetWalk_current_position_keeps_idle", entity.record.busy, false)
	map.queue_free()

func _test_player_script_walk(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, false, redraw)
	map.player = entity
	entity.record.tick_frames = 1
	entity.walk_to(132, 100)
	_tick(map, redraw)
	map.input_locked = true
	map._handle_player_movement(0.06)
	_check(label + "_input_lock_preserves_script_walk_frame", entity.sprite.frame, 1)
	map.input_locked = false
	map._handle_player_movement(0.06)
	_check(label + "_no_manual_input_preserves_script_walk_frame", entity.sprite.frame, 1)
	_tick(map, redraw)
	_check(label + "_player_script_walk_advances_without_rest",
		[entity.position, entity.sprite.frame], [Vector2(116, 100), 2])
	map.queue_free()

func _test_walk_turn(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, false, redraw)
	entity.record.tick_frames = 1
	entity.walk_to(164, 100)
	for _pass in 3:
		_tick(map, redraw)
	entity.walk_to(124, 150)
	_check(label + "_SetWalk_turn_preserves_d17",
		[entity.sprite.animation, entity.sprite.frame, entity.record.raw[17]],
		[&"walk5", 3, 3])
	_tick(map, redraw)
	_check(label + "_turned_walk_continues_phase",
		[entity.position, entity.sprite.frame, entity.record.raw[17]],
		[Vector2(124, 108), 4, 4])
	var destination := entity.move_target
	entity.walk_to(entity.position.x, entity.position.y)
	_check(label + "_SetWalk_current_position_keeps_existing_target",
		[entity.record.busy, entity.move_target], [true, destination])
	map.queue_free()

func _test_walk_boundaries(redraw: bool) -> void:
	var label := "redraw" if redraw else "normal"
	var map := _map()
	var entity := _entity(map, false, redraw)
	entity.record.tick_frames = 1
	entity.record.raw[59] = 7
	entity.record.raw[50] = 0
	entity.walk_to(116, 100)
	_tick(map, redraw)
	_check(label + "_zero_budget_stops_and_clears_d59",
		[entity.position, entity.record.busy, entity.record.raw[59]],
		[Vector2(100, 100), false, 0])
	entity.record.raw[50] = 8
	entity.animator = null
	entity.walk_to(116, 100)
	_tick(map, redraw)
	_tick(map, redraw)
	_check(label + "_SetWalk_does_not_require_sprite",
		[entity.position, entity.record.busy], [Vector2(116, 100), false])
	entity.set_entity_enabled(false)
	entity.walk_to(132, 100)
	_tick(map, redraw)
	_check(label + "_disabled_busy_entity_keeps_position_and_target",
		[entity.position, entity.record.busy], [Vector2(116, 100), true])
	map.queue_free()

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
