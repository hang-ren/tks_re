extends Node
## A real Main portal must not wait for unrelated ambient End(0) loops.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_PORTAL_BACKGROUND FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("map_portal_background_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "81")
	OS.set_environment("SANGUO_X", "221")
	OS.set_environment("SANGUO_Y", "502")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var pilot = main.diagnostics.get_node("StoryPilot")
	await pilot._execute({"op": "configure", "map_speed": 1.0, "battle_speed": 1.0})
	var map: MapScene = main.current_map
	_check(map.scene_id == 81 and map.player != null, "real Main mounts Xiangyang")
	_check(map.vm_scripts.has(1306) and map.vm_scripts.has(1307) \
		and map.vm_scripts.has(2356), "original ambient scripts are running")
	var driver = main.diagnostics.play_driver
	var response: Dictionary = await pilot._execute({"op": "play", "expected_scene": 81,
		"spec": "portal:2250", "timeout": 12.0})
	_check(response.ok, "normal portal navigation accepted")
	var deadline := Time.get_ticks_msec() + 14000
	while not driver.finished and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while main.changing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(driver.finished and driver.failures == 0,
		"portal navigation finishes at normal speed without ambient starvation")
	_check(main.current_map.scene_id == 82, "pharmacy is reached through the real portal")
	_check(not main.changing and main.current_map.pending_scene_change.is_empty(),
		"scene transition leaves no pending request")

	# A synthetic interpreter fixture checks commands after ChangeScene still run.
	# It is confined to this isolated Main; the formal story never executes it.
	main._mount_scene(81, Vector2i(221, 502), 1)
	map = main.current_map
	for frame in 8:
		await get_tree().process_frame
	var define_id := 655294464
	GameData.defines[define_id] = {"body": "ChangeScene(82,563,409,8)\n" \
		+ "SetFlag(8999,1)\nSetWait(-2,55,55)\nSetFlag(8999,2)\nEnd(0)\n"}
	map._start_script(define_id, 2353, 1)
	await get_tree().create_timer(0.25, true, false, true).timeout
	_check(main.current_map == map and GameState.get_flag(8999) == 1 \
		and int(map.pending_scene_change.get("owner", -1)) == 2353,
		"request stays with its actual interpreter while it yields")
	deadline = Time.get_ticks_msec() + 7000
	while main.current_map == map and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while main.changing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(main.current_map.scene_id == 82 and GameState.get_flag(8999) == 2,
		"owner finishes commands after ChangeScene despite unrelated ambient loops")
	_check(not main.changing and main.current_map.pending_scene_change.is_empty(),
		"owner transition completes without a leftover request")
	GameData.defines.erase(define_id)
	print("MAP_PORTAL_BACKGROUND ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
