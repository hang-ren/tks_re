extends Node
## Complete scene 75's original introduction through its normal dialogue path.

const MAIN := preload("res://app/main/Main.tscn")
var _main: Node
var _checks := 0
var _errors := 0
var _elapsed := 0.0
var _stable_since := -1.0
var _observed_gate := false
var _done := false

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_GATE_DEFAULT_BLOCK FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "75")
	OS.set_environment("SANGUO_X", "55")
	OS.set_environment("SANGUO_Y", "525")
	OS.set_environment("SANGUO_SHOW_HERO", "1")
	_main = MAIN.instantiate()
	add_child(_main)

func _process(delta: float) -> void:
	if _done:
		return
	_elapsed += delta
	var map = _main.current_map
	if map == null:
		return
	if map.scene_id != 75:
		_check(false, "the full introduction stays in scene 75")
		_finish()
		return
	if not _observed_gate:
		_observed_gate = true
		var gate = map.entities.get(888)
		_check(gate != null and gate.record.gate_block_mode == 1,
			"original gate 888 has d62=1")
		_check(map.is_entity_blocked(888), "the initial d62 lock is active")
		_check(not map.is_entity_blocked(475), "the ordinary exit starts unlocked")
	if _main.dialogue.visible:
		_main.dialogue.advance_now()
	if map.speech_bubbles.is_waiting_for_talk_b():
		map.speech_bubbles.confirm_talk_b()
	if GameState.get_flag(140) == 1 and map.player_act and not map.input_locked:
		if _stable_since < 0:
			_stable_since = _elapsed
		if _elapsed - _stable_since > 0.5:
			_check(map.player.position == Vector2(81, 487),
				"the original introduction leaves the hero at its scripted position")
			_check(map.pending_scene_change.is_empty(),
				"overlapping the locked gate does not request a scene change")
			_check(not _main.changing, "the introduction returns normal control")
			_check(map.is_entity_blocked(888), "the puzzle gate remains locked")
			_finish()
	elif _elapsed > 90:
		print("MAP_GATE_DEFAULT_BLOCK timeout position=", map.player.position,
			" vms=", map.vm_scripts.keys(), " act=", map.player_act,
			" locked=", map.input_locked, " flag140=", GameState.get_flag(140))
		_check(false, "the original introduction completes before the timeout")
		_finish()

func _finish() -> void:
	_done = true
	print("MAP_GATE_DEFAULT_BLOCK ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
