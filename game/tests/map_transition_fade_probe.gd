extends Node
## Replacing a fade must settle its caller and preserve the newer overlay.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _completed: Dictionary = {}

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_TRANSITION_FADE FAIL ", description)

func _observe_fade(fader: ScreenFader, key: String, fade_in: bool,
		duration: float) -> void:
	if fade_in:
		await fader.fade_in(Color.BLACK, duration)
	else:
		await fader.fade_out(Color.WHITE, duration)
	_completed[key] = true

func _wait_wall(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("map_transition_fade_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_X", "563")
	OS.set_environment("SANGUO_Y", "409")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var fader: ScreenFader = main.fader
	var pilot = main.diagnostics.get_node("StoryPilot")
	await pilot._execute({"op": "configure", "map_speed": 1.0, "battle_speed": 1.0})
	main.current_map.set_process(false)
	_check(main.current_map.scene_id == 82, "real Main mounts pharmacy")

	_observe_fade(fader, "normal", false, 0.04)
	await _wait_wall(0.15)
	_check(_completed.has("normal") and is_equal_approx(fader._rect.color.a, 1.0),
		"normal fade completes with an opaque overlay")
	_observe_fade(fader, "replaced_in", true, 1.0)
	await _wait_wall(0.03)
	_observe_fade(fader, "latest_out", false, 0.12)
	await _wait_wall(0.3)
	_check(_completed.has("replaced_in"), "replaced fade resumes its waiting caller")
	_check(_completed.has("latest_out") and fader._rect.visible \
		and is_equal_approx(fader._rect.color.a, 1.0),
		"stale fade-in never hides the newer fade-out")
	_observe_fade(fader, "cleared", false, 1.0)
	await _wait_wall(0.03)
	fader.clear()
	await get_tree().process_frame
	_check(_completed.has("cleared"), "clear releases a waiting fade caller")
	_check(not fader._rect.visible and is_zero_approx(fader._rect.color.a),
		"clear leaves the overlay transparent and hidden")

	# Isolated interpreter fixture: the destination starts a story fade while
	# Main is still awaiting its map fade-in. Formal story flags are untouched.
	var source: MapScene = main.current_map
	main._on_scene_change_requested(81, 221, 502, 1)
	var deadline := Time.get_ticks_msec() + 3000
	while main.current_map == source and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(main.current_map.scene_id == 81 and main.changing,
		"destination mounts while Main awaits its fade-in")
	var map: MapScene = main.current_map
	map.set_process(false)
	var define_id := 655294465
	GameData.defines[define_id] = {"body": "FadeOut(255,255,255,80)\n" \
		+ "FadeIn(255,255,255,80)\nEnd(0)\n"}
	map._start_script(define_id, 2353, 1)
	await _wait_wall(0.6)
	_check(map.vm_scripts.is_empty() and not map.input_locked,
		"destination interpreter finishes its fades and releases input")
	_check(not main.changing, "Main transition completes after its fade is replaced")
	_check(pilot._safe_to_save(), "stable destination permits a normal checkpoint")

	# Use the actual pharmacy portal again after the interrupted transition.
	var driver = main.diagnostics.play_driver
	var response: Dictionary = await pilot._execute({"op": "play", "expected_scene": 81,
		"spec": "portal:2250", "timeout": 12.0})
	_check(response.ok, "normal follow-up portal navigation is accepted")
	map.set_process(true)
	deadline = Time.get_ticks_msec() + 14000
	while main.current_map == map and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	while main.changing and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(main.current_map.scene_id == 82 and driver.finished and driver.failures == 0,
		"follow-up portal mounts its destination instead of locking the source")
	_check(not main.changing and not main.current_map.input_locked \
		and pilot._safe_to_save(), "follow-up destination is controllable and saveable")
	GameData.defines.erase(define_id)
	print("MAP_TRANSITION_FADE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
