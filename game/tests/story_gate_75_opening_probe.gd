extends Node
## 场景 75 正常开场探针。
##
## 真实挂载 Main.tscn，从 #484 的原版 A 链开始；TalkA 必须只创建非阻塞气泡，
## 不能把 DialogueBox 留在确认循环里，否则 #483 永远无法被 Enable 后接管。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var main: Node
var phase: int = 0
var phase_time: float = 0.0
var checks: int = 0
var errors: Array[String] = []
var first_pc: int = -1
var saw_speech_bubble: bool = false
var saw_blocking_dialogue: bool = false
var first_bubble: MapSpeechBubbles.Bubble
var saw_bubble_aging := false
var shot_pending := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "75")
	OS.set_environment("SANGUO_X", "42")
	OS.set_environment("SANGUO_Y", "160")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	main = MAIN_SCENE.instantiate()
	add_child(main)

func _process(delta: float) -> void:
	phase_time += delta
	if main == null or not is_instance_valid(main):
		return
	var map: MapScene = main.current_map
	if map == null or not is_instance_valid(map):
		return
	_observe_first_bubble(map)
	var owner: EntityRoot = map.entities.get(484)
	if map.speech_bubbles != null and map.speech_bubbles.active_count() > 0:
		saw_speech_bubble = true
	if phase == 0:
		if not map.vm_scripts.has(484):
			if phase_time > 3.0:
				_fail("#484 did not start in scene 75")
				_finish()
			return
		phase = 1
		phase_time = 0.0
		first_pc = owner.record.script_pc if owner != null and owner.record != null else -1
		_expect(main.dialogue == null or not main.dialogue.visible,
			"TalkA leaves DialogueBox hidden while #484 is running")
		return
	if phase == 1:
		if main.dialogue != null and main.dialogue.visible:
			saw_blocking_dialogue = true
		if map.vm_scripts.has(483):
			_expect(first_pc < 0 or owner == null or owner.record == null
				or owner.record.script_pc != first_pc or not map.vm_scripts.has(484),
				"#484 PC advances beyond its first TalkA")
			phase = 2
			phase_time = 0.0
			return
		if phase_time > 10.0:
			_fail("#483 never started; #484 may still be blocked at TalkA pc=%d vms=%s input_locked=%s" % [
				owner.record.script_pc if owner != null and owner.record != null else -1,
				map.vm_scripts.keys(), map.input_locked])
			_finish()
		return
	if phase == 2:
		if shot_pending:
			return
		_expect(main.dialogue == null or not main.dialogue.visible,
			"scene 75 opening remains free of blocking TalkA dialogue")
		_expect(not saw_blocking_dialogue,
			"TalkA never enters the blocking dialogue path")
		_expect(map.vm_scripts.has(483), "#483 remains observable after handoff")
		_expect(saw_speech_bubble, "TalkA visibly enqueues bubbles through MapScene")
		_expect(first_bubble != null, "observed the original #481 opening bubble")
		_expect(saw_bubble_aging, "opening bubble ages on the real map logic clock")
		_expect(first_bubble != null and first_bubble.ticks <= 0,
			"first 17-tick bubble has expired before #483 handoff")
		_expect(first_bubble != null and not map.speech_bubbles._bubbles.has(first_bubble),
			"expired opening bubble leaves pool0")
		_finish()

func _observe_first_bubble(map: MapScene) -> void:
	if first_bubble != null:
		if first_bubble.ticks > 0 and first_bubble.ticks < 17:
			saw_bubble_aging = true
		return
	if map.speech_bubbles == null or map.speech_bubbles._bubbles.is_empty():
		return
	first_bubble = map.speech_bubbles._bubbles[0]
	# DEFINE 31719424: TalkA(481,25289,1,-1,17)。尺寸依据 40A220：
	# 11 个全角字 * 16 + 20 = 196；单行高 16 + 20 = 36。
	_expect(first_bubble.speaker.entity_id == 481, "original first speaker is #481")
	_expect(GameData.segments_plain_text(first_bubble.segments) == "救命啊！谁来救救我啊！",
		"opening uses the original TKT 25289 text")
	_expect(first_bubble.style == 1, "opening uses original bordered style 1")
	_expect(first_bubble.pool == 0, "TalkA uses pool0")
	_expect(first_bubble.ticks == 17, "opening starts with the original 17-tick life")
	_expect(first_bubble.size == Vector2i(196, 36), "40A220 fullwidth text geometry")
	_expect(first_bubble.text_offset == Vector2i(10, 10), "40A220 text inset")
	_expect(first_bubble.frame_base == 106, "Cur.JVG block20 global frame base")
	_expect(first_bubble.rect.size == first_bubble.size, "bubble rectangle uses measured size")
	_expect(first_bubble.side in [1, 2], "direction resolves the original automatic tail side")
	# 409F4C 使用 Cur block20/frame5 的 32px 尾宽，绝非角色精灵宽。
	var expected_tail := 46 if first_bubble.side == 1 else 117
	_expect(first_bubble.tail_x == expected_tail, "409F4C uses the original 32px tail width")
	_expect(not map.speech_bubbles.is_waiting_for_talk_b(), "TalkA never enters pool1 confirmation")
	print("[opening75] first bubble size=", first_bubble.size,
		" rect=", first_bubble.rect, " tail=", first_bubble.tail_x,
		" side=", first_bubble.side, " ticks=", first_bubble.ticks)
	var shot_path := OS.get_environment("SANGUO_OPENING_SHOT")
	if not shot_path.is_empty() and DisplayServer.get_name() != "headless":
		shot_pending = true
		_capture_opening(shot_path)

func _capture_opening(path: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(path)
	_expect(error == OK, "opening screenshot saved")
	print("[opening75] screenshot=", path, " error=", error)
	shot_pending = false

func _expect(actual: bool, label: String) -> void:
	checks += 1
	if not actual:
		_fail(label)

func _fail(message: String) -> void:
	if not errors.has(message):
		errors.append(message)

func _finish() -> void:
	set_process(false)
	print("STORY_GATE_75_OPENING ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)
