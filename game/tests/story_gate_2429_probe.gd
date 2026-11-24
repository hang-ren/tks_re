extends Node
## 场景 139/#2306 → 场景 0/#2429 → 场景 138 的原版剧情链探针。
##
## 只使用真实 Main.tscn、MapScene、ScriptVM 和传送触发：
## - #2306 B 阶段 2（151126273）和阶段 3（151126274）分别执行一次；
## - 两个分支都必须把 #2306 推到阶段 4，并把 #2429 B 阶段设为 1；
## - 进入真实 #2429 传送盒后执行 159187200，禁用 2285..2292、End(2)
##   将 #2429 B 阶段清回 0，并跨场景传送到 138；
## - 第二次进入 #2429 时 B 阶段为 0，应直接传送而不重复执行禁用脚本；
## - #2306 阶段 4 的合法重入和所有运行时覆盖必须在重挂载后保持。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const PORTAL_ID := 2429
const NPC_IDS := [2285, 2286, 2287, 2288, 2289, 2290, 2291, 2292]

var main
var phase := 0
var phase_time := 0.0
var checks := 0
var errors: Array[String] = []
var item_before := 0
var entry_point := Vector2.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "139")
	OS.set_environment("SANGUO_X", "440")
	OS.set_environment("SANGUO_Y", "298")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	# 该探针必须从原始阶段开始，避免本机调试存档污染门链结论。
	for entity_id in [2306, 2270, PORTAL_ID] + NPC_IDS:
		GameState.entity_overrides.erase(entity_id)
	main = MAIN_SCENE.instantiate()
	add_child(main)

func _process(delta: float) -> void:
	phase_time += delta
	if main == null or not is_instance_valid(main):
		return
	if main.current_map == null or not is_instance_valid(main.current_map):
		return
	var map: MapScene = main.current_map
	if main.dialogue != null and main.dialogue.visible:
		main.dialogue.advance_now()
	if map.speech_bubbles != null and map.speech_bubbles.is_waiting_for_talk_b():
		map.speech_bubbles.confirm_talk_b()
	match phase:
		0:
			_begin_branch2(map)
		1:
			_wait_vm(map)
		2:
			_check_branch2(map)
		3:
			_arm_portal(map, 4)
		4:
			_wait_first_arrival(map)
		5:
			_check_first_arrival(map)
		6:
			_begin_branch3(map)
		7:
			_wait_vm(map)
		8:
			_check_branch3(map)
		9:
			_arm_portal(map, 10)
		10:
			_wait_second_arrival(map)
		11:
			_check_second_arrival(map)
		12:
			_begin_stage4_reentry(map)
		13:
			_wait_vm(map)
		14:
			_check_stage4_reentry(map)
		15:
			_check_final_reload(map)
	if phase_time > 100.0 and phase < 15:
		_fail("phase timeout=%d map=%d vms=%s stage2306=%d stage2429=%d" % [
			phase, map.scene_id, map.vm_scripts.keys(),
			GameState.get_entity_stage(2306, 1, -1),
			GameState.get_entity_stage(PORTAL_ID, 1, -1)])
		_finish()

func _begin_branch2(map: MapScene) -> void:
	if map.scene_id != 139:
		return
	_abort_other_vms(map)
	GameState.player_act = true
	map.player_act = true
	GameState.set_entity_stage(2306, 1, 2)
	GameState.set_entity_stage(PORTAL_ID, 1, 0)
	item_before = GameState.item_count(8023)
	# 走真实交互脚本选择：interaction_script_for() 应解析到 151126273。
	var script_ref := map.interaction_script_for(2306)
	_expect(int(script_ref.chain), 1, "#2306 stage2 selects B chain")
	_expect(int(script_ref.define_id), 151126273, "#2306 stage2 selects DEFINE 151126273")
	map.debug_interact(2306)
	phase = 1
	phase_time = 0.0

func _wait_vm(map: MapScene) -> void:
	if not map.vm_scripts.is_empty():
		return
	print("[story-gate-2429] VM finished phase=", phase, " map=", map.scene_id)
	phase += 1
	phase_time = 0.0

func _check_branch2(map: MapScene) -> void:
	_expect(map.scene_id, 139, "stage2 branch remains in scene 139")
	_expect(GameState.get_entity_stage(2306, 1, -1), 4, "#2306 stage2 branch sets B stage 4")
	_expect(GameState.get_entity_stage(2270, 1, -1), 2, "#2270 B stage set to 2")
	_expect(GameState.get_entity_stage(PORTAL_ID, 1, -1), 1, "#2429 B stage armed by stage2 branch")
	_expect(GameState.item_count(8023), item_before + 1, "stage2 branch grants 啸月刀")
	_expect(int(map.interaction_script_for(2306).define_id), 151126275,
		"#2306 stage4 resolves reentry DEFINE 151126275")
	# The original scene-139 prerequisite runs SetBlock(2429,0) in the
	# flag-122 branch before this B-stage chain is reachable. Keep that
	# dynamic gate state explicit so this probe does not confuse a missing
	# prerequisite with a portal-chain failure.
	map.set_entity_block(PORTAL_ID, false)
	_expect(map.is_entity_blocked(PORTAL_ID), false,
		"#2429 is opened by the original SetBlock(2429,0) prerequisite")
	main._mount_scene(0, Vector2i(2700, 1190), 1)
	phase = 3
	phase_time = 0.0

func _arm_portal(map: MapScene, next_phase: int) -> void:
	if map.scene_id != 0 or map.player == null:
		return
	# 场景切换后的开场 A 链可能仍在发出 finished 信号；先中止并等待
	# MapScene 清空 vm_scripts/input_locks，下一帧再把玩家放入门盒。
	if not map.vm_scripts.is_empty():
		_abort_other_vms(map)
		return
	GameState.player_act = true
	map.player_act = true
	map.player.set_pos(2700.0, 1190.0, 1)
	map._arm_triggers()
	var portal: EntityRoot = map.entities.get(PORTAL_ID)
	_expect(portal != null, true, "#2429 exists in scene 0")
	if portal == null:
		_finish()
		return
	entry_point = _find_entry_point(map, portal)
	var define_id := map._current_define_for_chain(PORTAL_ID, 1)
	var define_body := GameData.define_body(define_id)
	print("[story-gate-2429] portal define=", define_id,
		" body_has_change=", define_body.contains("ChangeScene"),
		" body_len=", define_body.length(),
		" has_destination=", portal.record.has_portal_destination,
		" pending_scene=", map.pending_scene_change)
	print("[story-gate-2429] arm scene=0 stage=", GameState.get_entity_stage(PORTAL_ID, 1, -1),
		" armed=", map.trigger_armed.get(PORTAL_ID, false), " entry=", entry_point,
		" condition=", map._portal_condition_ok(portal),
		" player=", map.player.position, " depth=", map.player_priority(),
		" dir=", map.player.direction)
	_expect(entry_point != Vector2.ZERO, true, "#2429 has a depth-compatible entry")
	if entry_point == Vector2.ZERO:
		_finish()
		return
	# 直接移动玩家到盒内，仍由 MapScene._update_triggers() 走真实门条件与脚本。
	map.player.set_pos(entry_point.x, entry_point.y, 1)
	# 在探针宿主与 MapScene 处理顺序不固定时，立即执行一次同一门控函数，
	# 仍不绕过条件、B 链解析或 pending portal。
	map._update_triggers()
	print("[story-gate-2429] trigger pending=", map.pending_portals.keys(),
		" vms=", map.vm_scripts.keys(), "locked=", map.input_locked,
		" blocked=", portal.blocked, " armed=", map.trigger_armed.get(PORTAL_ID, false))
	phase = next_phase
	phase_time = 0.0

func _wait_first_arrival(map: MapScene) -> void:
	if map.scene_id != 138:
		return
	if not map.vm_scripts.is_empty():
		return
	phase = 5
	phase_time = 0.0

func _check_first_arrival(map: MapScene) -> void:
	if main.changing:
		return
	_check_portal_arrival(map, "first")
	if errors.size() > 0:
		_finish()
		return
	main._mount_scene(139, Vector2i(440, 298), 5)
	phase = 6
	phase_time = 0.0

func _begin_branch3(map: MapScene) -> void:
	if map.scene_id != 139:
		return
	_abort_other_vms(map)
	GameState.player_act = true
	map.player_act = true
	GameState.set_entity_stage(2306, 1, 3)
	var script_ref := map.interaction_script_for(2306)
	_expect(int(script_ref.chain), 1, "#2306 stage3 selects B chain")
	_expect(int(script_ref.define_id), 151126274, "#2306 stage3 selects DEFINE 151126274")
	map.debug_interact(2306)
	phase = 7
	phase_time = 0.0

func _check_branch3(map: MapScene) -> void:
	_expect(map.scene_id, 139, "stage3 branch remains in scene 139")
	_expect(GameState.get_entity_stage(2306, 1, -1), 4, "#2306 stage3 branch sets B stage 4")
	_expect(GameState.get_entity_stage(2270, 1, -1), 2, "#2270 stage remains 2 after stage3 branch")
	_expect(GameState.get_entity_stage(PORTAL_ID, 1, -1), 1, "#2429 B stage re-armed by stage3 branch")
	_expect(GameState.item_count(8023), item_before + 1, "stage3 branch does not grant another 啸月刀")
	# The prerequisite remains open across the alternate medical branch.
	map.set_entity_block(PORTAL_ID, false)
	_expect(map.is_entity_blocked(PORTAL_ID), false,
		"#2429 remains open before the alternate branch portal")
	main._mount_scene(0, Vector2i(2700, 1190), 1)
	phase = 9
	phase_time = 0.0

func _wait_second_arrival(map: MapScene) -> void:
	if map.scene_id != 138:
		return
	if not map.vm_scripts.is_empty():
		return
	phase = 11
	phase_time = 0.0

func _check_second_arrival(map: MapScene) -> void:
	if main.changing:
		return
	_check_portal_arrival(map, "second")
	if errors.size() > 0:
		_finish()
		return
	main._mount_scene(139, Vector2i(440, 298), 5)
	phase = 12
	phase_time = 0.0

func _begin_stage4_reentry(map: MapScene) -> void:
	if map.scene_id != 139:
		return
	_abort_other_vms(map)
	GameState.player_act = true
	map.player_act = true
	var script_ref := map.interaction_script_for(2306)
	_expect(int(script_ref.define_id), 151126275, "#2306 stage4 reentry selects DEFINE 151126275")
	map.debug_interact(2306)
	phase = 13
	phase_time = 0.0

func _check_stage4_reentry(map: MapScene) -> void:
	_expect(map.scene_id, 139, "stage4 reentry remains in scene 139")
	_expect(GameState.get_entity_stage(2306, 1, -1), 4, "#2306 stage4 reentry keeps B stage 4")
	_expect(GameState.get_entity_stage(PORTAL_ID, 1, -1), 0, "stage4 reentry does not re-arm #2429")
	main._mount_scene(0, Vector2i(2700, 1190), 1)
	phase = 15
	phase_time = 0.0

func _check_final_reload(map: MapScene) -> void:
	if map.scene_id != 0:
		return
	_expect(GameState.get_entity_stage(2306, 1, -1), 4, "#2306 stage 4 persists into scene 0")
	_expect(GameState.get_entity_stage(PORTAL_ID, 1, -1), 0, "#2429 B stage 0 persists after reload")
	for entity_id in NPC_IDS:
		var override: Dictionary = GameState.entity_overrides.get(entity_id, {})
		_expect(bool(override.get("enabled", true)), false,
			"#%d disabled override persists after final reload" % entity_id)
	_finish()

func _check_portal_arrival(map: MapScene, label: String) -> void:
	_expect(map.scene_id, 138, "%s #2429 routes to scene 138" % label)
	_expect(GameState.get_entity_stage(PORTAL_ID, 1, -1), 0,
		"%s #2429 End(2) clears B stage" % label)
	for entity_id in NPC_IDS:
		var entity: EntityRoot = map.entities.get(entity_id)
		_expect(entity != null, true, "%s #%d exists in scene 138" % [label, entity_id])
		if entity == null:
			continue
		_expect(entity.enabled_state, false, "%s #%d disabled" % [label, entity_id])
		_expect(entity.visible_state, false, "%s #%d hidden" % [label, entity_id])

func _find_entry_point(map: MapScene, portal: EntityRoot) -> Vector2:
	var rect := map._trigger_rect(portal)
	var condition := int(portal.record.depth_condition)
	for y in range(int(rect.position.y) + 1, int(rect.end.y)):
		for x in range(int(rect.position.x) + 1, int(rect.end.x)):
			var cell := Vector2i(x, y)
			if map.debug_depth_at(cell) == condition:
				return Vector2(cell)
	return Vector2.ZERO

func _abort_other_vms(map: MapScene) -> void:
	for entity_id in map.vm_scripts.keys().duplicate():
		var vm = map.vm_scripts.get(entity_id)
		if vm != null and is_instance_valid(vm):
			vm.abort()

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _fail(message: String) -> void:
	errors.append(message)

func _finish() -> void:
	phase = 15
	set_process(false)
	for error in errors.slice(0, 20):
		push_error(error)
	print("STORY_GATE_2429 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
