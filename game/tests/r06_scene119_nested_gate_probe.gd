extends Node
## Checks the suspected Redraw/MenuTalk pairing against the original scene data.

const MAP_SCENE: PackedScene = preload("res://features/world/map/MapScene.tscn")
const VM_SCENE: PackedScene = preload("res://features/story/script_runtime/ScriptVM.tscn")
const OWNER_DEFINE := 262734084
const FOLLOWER_DEFINE := 263651584

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for action in ["move_left", "move_right", "move_up", "move_down", "skip_cutscene"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	await _run_probe()
	print("R06_SCENE119_GATE_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run_probe() -> void:
	var owner_data: Dictionary = GameData.entity(4009)
	var follower_data: Dictionary = GameData.entity(4023)
	var owner_body := GameData.define_body(OWNER_DEFINE)
	var follower_body := GameData.define_body(FOLLOWER_DEFINE)
	var owner_menu_pos := owner_body.find("MenuTalk(27445,3)")
	var owner_redraw_pos := owner_body.find("Redraw(70)")
	_check("owner_define_belongs_to_4009", int(GameData.defines[OWNER_DEFINE].entity), 4009)
	_check("follower_define_belongs_to_4023",
		int(GameData.defines[FOLLOWER_DEFINE].entity), 4023)
	_check("owner_define_has_redraw", owner_body.contains("Redraw(70)"), true)
	_check("owner_menu_talk_precedes_redraw_branch",
		owner_menu_pos >= 0 and owner_redraw_pos > owner_menu_pos, true)
	_check("follower_define_has_original_menu_talk",
		follower_body.contains("MenuTalk(27172,12)"), true)
	_check("owner_original_scene", int(owner_data.scene), 119)
	_check("follower_original_scene", int(follower_data.scene), 119)
	_check("owner_original_flags", int(owner_data.raw[2]), 0x7)
	_check("follower_original_flags", int(follower_data.raw[2]), 0x1)
	_check("owner_lacks_40944c_script_gate",
		int(owner_data.raw[2]) & 0x10000000, 0)
	_check("follower_lacks_40944c_script_gate",
		int(follower_data.raw[2]) & 0x10000000, 0)

	var map: MapScene = MAP_SCENE.instantiate()
	map.scene_id = 119
	map.set_process(false)
	add_child(map)
	map.enter()
	await get_tree().process_frame
	var owner := map.entities.get(4009) as EntityRoot
	var follower := map.entities.get(4023) as EntityRoot
	_check("original_scene_map_loaded", owner != null and follower != null, true)
	if owner == null or follower == null:
		map.queue_free()
		return

	_check("loaded_owner_flags_match_original", owner.record.raw[2], 0x7)
	_check("loaded_follower_flags_match_original", follower.record.raw[2], 0x1)
	owner.record.tick_frames = 1
	owner.record.script_tick_count = 0
	owner.record.script_wait_ticks = 0
	owner.record.script_pc = 0
	owner.record.script_define_id = OWNER_DEFINE
	follower.record.tick_frames = 1
	follower.record.script_tick_count = 0
	follower.record.script_wait_ticks = 0
	follower.record.script_pc = 0
	follower.record.script_define_id = FOLLOWER_DEFINE

	var owner_vm: ScriptVM = VM_SCENE.instantiate()
	map.add_child(owner_vm)
	owner_vm.setup(map, null, null)
	owner_vm.owner_entity_id = 4009
	map.vm_scripts[4009] = owner_vm
	map.begin_script_redraw(owner_vm)

	var follower_vm: ScriptVM = VM_SCENE.instantiate()
	map.add_child(follower_vm)
	follower_vm.setup(map, null, null)
	follower_vm.owner_entity_id = 4023
	follower_vm._waiting_for_menu_talk_refresh = true
	map.vm_scripts[4023] = follower_vm

	await map._dispatch_entity_tick(true, true)
	_check("redraw_refresh_does_not_reenter_owner",
		map.script_dispatch_revision(4009), 0)
	_check("redraw_refresh_cannot_dispatch_scene119_menu_talk",
		map.script_dispatch_revision(4023), 0)
	_check("menu_talk_owner_stays_waiting",
		follower_vm.is_waiting_for_menu_talk_refresh(), true)

	map.end_script_redraw(owner_vm)
	owner_vm.queue_free()
	follower_vm.queue_free()
	map.queue_free()
	await get_tree().process_frame

func _check(label: String, actual: Variant, expected: Variant) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s: expected %s, got %s" % [label, expected, actual])
