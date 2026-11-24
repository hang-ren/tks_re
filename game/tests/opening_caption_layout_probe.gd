extends Node
## BUG-001：三幕开场字幕必须完整落在 640x480 逻辑视口内。

const OPENING := preload("res://features/ui/OpeningCutscene.tscn")

var _checks := 0
var _errors := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var opening := OPENING.instantiate() as OpeningCutscene
	add_child(opening)
	await get_tree().process_frame
	var caption: Label = opening.get_node("%Caption")
	var root := opening.get_node("%Root") as Control
	_check(root.size == Vector2(640, 480),
		"opening root uses the 640x480 logical viewport")
	_check(caption.anchor_bottom == 0.0,
		"caption vertical layout is anchored to the logical top edge")
	_check(caption.position.y >= 0.0 and caption.position.y + caption.size.y <= root.size.y,
		"caption rect stays inside the logical viewport: %s" % caption.get_rect())

	var texts := [
		"东汉末年，天下将乱。\n南华、左慈、于吉三位散仙，以「九龙逆天大法」妄改天命，\n却令时空崩裂——中原大地，人物错乱。",
		"睢阳·李府密室。\n三仙终于议定：召唤一名来自未来、熟知三国因果的凡人，\n托付他寻回九鼎、令天命归位。",
		"翌日清晨·桃源乡。\n屋外空地上，挪空换体之阵已然布成。",
	]
	for text in texts:
		caption.text = text
		caption.visible = true
		await get_tree().process_frame
		_check(caption.get_rect().position.y >= 0.0
			and caption.get_rect().end.y <= root.size.y,
			"caption fits for %d-line text: %s" % [text.count("\n") + 1, caption.get_rect()])

	print("OPENING_CAPTION_LAYOUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("OPENING_CAPTION_LAYOUT FAIL ", description)
