extends Node

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors: Array[String] = []
var _main: Node
var _touch: TouchControls
var _left_presses := 0
var _right_presses := 0
var _right_releases := 0
var _right_position := Vector2.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_TOUCH", "1")
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	_main = MAIN.instantiate()
	add_child(_main)
	_touch = _main.touch_controls
	for frame in 5:
		await get_tree().process_frame
	_main.current_map._abort_scripts_and_walks()
	_main.current_map.set_process(false)
	_check(_touch.visible, "touch controls are enabled for the mobile fixture")
	_check(not _main.game_cursor.current_state().sprite_visible,
		"touch mode hides the desktop cursor")
	_check(not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch"),
		"native mouse emulation is disabled to prevent duplicate clicks")
	_check(ProjectSettings.get_setting("display/window/handheld/orientation")
		== DisplayServer.SCREEN_LANDSCAPE, "mobile orientation is locked to landscape")
	_test_assets()
	await _test_toolbar()
	await _test_talk_b()
	await _test_item_gestures()
	await _test_canceled_and_secondary_touches()
	await _test_battle_camera()
	await _test_background()
	_test_save()
	await _test_exit_audio_cleanup()
	for error in _errors:
		push_error(error)
	print("MOBILE_INPUT ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " errors=", _errors.size())
	await Audio.shutdown()
	get_tree().quit(0 if _errors.is_empty() else 1)

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_left_presses += 1
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		if event.pressed:
			_right_presses += 1
			_right_position = event.position
		else:
			_right_releases += 1

func _test_assets() -> void:
	_check(Assets.base_dir == "res://assets", "assets use the packaged resource path")
	_check(Assets.load_texture("gxp/00.png") != null, "raw packaged images load")
	_check(Assets.load_wav("audio/wav/SSF/000.wav") != null, "raw packaged audio loads")
	_check(_main.title_screen._load_art("res://art/title_bg.png") != null,
		"imported title art loads")
	_check(MenuFont.text_width("三国群侠传", 24) > 0, "bitmap atlas metrics load")
	var video: VideoStreamTheora = _main.ending_ui._load_video()
	_check(video != null and video.file == "res://assets/video/TKObj.ogv",
		"the ending video uses the packaged file")

func _test_toolbar() -> void:
	await get_tree().process_frame
	var position := _touch._back_button.get_global_rect().get_center()
	var presses := _left_presses
	await _tap(position)
	_check(_main.game_menu.visible, "tapping the toolbar opens the real game menu")
	_check(_left_presses == presses + 1, "one tap sends one left press")
	_check(get_tree().paused, "the menu pauses the game")
	_check(not _touch._back_button.is_visible_in_tree(),
		"the touch back button is hidden while the game menu is open")
	await _tap(position)
	_check(_main.game_menu.visible and _left_presses == presses + 2,
		"tapping the former toolbar area reaches the menu without closing it")
	for page in 6:
		_main.game_menu._page = page
		_main.game_menu._refresh_pages()
		await get_tree().process_frame
		_check(not _touch._back_button.is_visible_in_tree(),
			"menu page %d keeps the touch back button hidden" % page)
	await _screen_touch(Vector2(610, 455), true)
	await _screen_touch(Vector2(570, 455), true, 1)
	await _screen_touch(Vector2(570, 455), false, 1)
	await _screen_touch(Vector2(610, 455), false)
	_check(not _main.game_menu.visible, "a two-finger right click closes the game menu")
	_check(not get_tree().paused, "closing the menu resumes the game")
	_check(_touch._back_button.is_visible_in_tree(),
		"the map menu button returns after closing the game menu")

func _test_item_gestures() -> void:
	var picked := 0
	for item_id in GameData.item_records:
		if int(GameData.item(int(item_id)).get("tab_code", -1)) == 0:
			GameState.add_item(int(item_id), 1)
			picked += 1
			if picked >= 15:
				break
	var menu: GameMenu = _main.game_menu
	menu.open("items")
	menu._item_category = 0
	menu._item_scroll = 0
	menu._item_row = 0
	menu._refresh_pages()
	await get_tree().process_frame
	var presses := _left_presses
	var right_presses := _right_presses
	await _screen_touch(Vector2(310, 250), true)
	await get_tree().create_timer(0.5).timeout
	var hovered_item := menu._detail_item
	_check(not menu._equip_detail_held and hovered_item >= 0
		and _right_presses == right_presses,
		"one-finger hover shows item details without a right click")
	await _screen_touch(Vector2(380, 250), true, 1)
	_check(not menu._equip_detail_held and menu._detail_item == hovered_item,
		"two-finger right click keeps the hovered item description")
	_check(_right_position == Vector2(310, 250) and _right_presses == right_presses + 1,
		"two fingers send exactly one right press at the first finger")
	_check(_left_presses == presses, "a two-finger gesture never activates the item")
	var item := menu._detail_item
	await _screen_drag(Vector2(310, 285))
	_check(not menu._equip_detail_held and menu._detail_item >= 0
		and menu._detail_item != item,
		"moving the touch pointer previews another item")
	await _screen_touch(Vector2(380, 250), false, 1)
	_check(menu._detail_item >= 0,
		"lifting the second finger keeps the description under the primary touch")
	await _screen_drag(Vector2(310, 320))
	await _screen_touch(Vector2(310, 320), false)
	_check(_left_presses == presses and menu._item_scroll == 0,
		"the remaining finger cannot activate or scroll after a right click")
	await _screen_touch(Vector2(310, 250), true)
	await _screen_touch(Vector2(380, 250), true, 1)
	await _screen_touch(Vector2(310, 250), false)
	_check(not menu._equip_detail_held and _touch._held_button == MOUSE_BUTTON_NONE,
		"lifting the first finger also releases the right button")
	await _screen_touch(Vector2(380, 250), false, 1)
	await _screen_touch(Vector2(310, 300), true)
	await _screen_drag(Vector2(310, 245))
	await _screen_touch(Vector2(310, 245), false)
	_check(menu._item_scroll == 2, "an upward swipe scrolls the inventory")
	_check(_left_presses == presses, "scrolling never activates an item")
	await _screen_touch(Vector2(310, 245), true)
	await _screen_drag(Vector2(310, 300))
	await _screen_touch(Vector2(310, 300), false)
	_check(menu._item_scroll == 0, "a downward swipe scrolls back")
	menu.close()

func _test_talk_b() -> void:
	var bubbles: MapSpeechBubbles = _main.current_map.speech_bubbles
	bubbles._talk_b_waiting = true
	_touch._update_toolbar()
	_check(not _touch._toolbar.visible and not _touch._back_button.is_visible_in_tree(),
		"blocking speech bubbles hide the redundant toolbar continue action")
	await _tap(Vector2(300, 300))
	_check(not bubbles.is_waiting_for_talk_b(), "tapping the scene confirms a blocking speech bubble")
	bubbles._talk_b_waiting = false

func _test_canceled_and_secondary_touches() -> void:
	var presses := _left_presses
	var right_presses := _right_presses
	var right_releases := _right_releases
	await _screen_touch(Vector2(300, 300), true)
	await _screen_touch(Vector2(350, 300), true, 1)
	_check(_touch._finger == 0 and _touch._held_button == MOUSE_BUTTON_RIGHT,
		"a second finger holds the right button at the primary finger")
	_check(_main.game_menu.visible, "a two-finger right click opens the game menu")
	await _screen_touch(Vector2(400, 300), true, 2)
	_check(_right_presses == right_presses + 1, "a third finger cannot send another right press")
	await _screen_touch(Vector2(350, 300), false, 1)
	_check(_right_releases == right_releases + 1 and _touch._held_button == MOUSE_BUTTON_NONE,
		"lifting a finger releases the right button exactly once")
	await _screen_touch(Vector2(350, 300), true, 1)
	_check(_right_presses == right_presses + 1,
		"adding another finger waits for the whole previous gesture to end")
	await _screen_touch(Vector2(300, 300), false, 0, true)
	await _screen_touch(Vector2(350, 300), false, 1)
	await _screen_touch(Vector2(400, 300), false, 2)
	_check(_touch._finger < 0 and _touch._held_button == MOUSE_BUTTON_NONE,
		"canceling a touch clears its held state")
	_check(_left_presses == presses, "right-click and extra fingers never emit a left click")
	_main.game_menu.close()
	await _screen_touch(Vector2(300, 300), true)
	await _screen_touch(Vector2(300, 300), false)
	_check(_left_presses == presses + 1, "the next tap works after cancellation")
	await _screen_touch(Vector2(300, 300), true)
	await _screen_touch(Vector2(300, 300), false, 0, true)
	_check(_left_presses == presses + 1, "a canceled single-finger tap never clicks")
	await _screen_touch(Vector2(300, 300), true)
	await _screen_drag(Vector2(320, 300))
	_check(_touch._held_button == MOUSE_BUTTON_LEFT, "single-finger dragging holds the left button")
	await _screen_touch(Vector2(380, 300), true, 1)
	_check(_touch._held_button == MOUSE_BUTTON_RIGHT,
		"adding a second finger to a drag replaces the held left button")
	await _screen_touch(Vector2(380, 300), false, 1, true)
	await _screen_touch(Vector2(320, 300), false)
	_check(_touch._touches.is_empty() and _touch._held_button == MOUSE_BUTTON_NONE
		and _right_presses == _right_releases, "canceling a two-finger drag balances all button releases")
	_main.game_menu.close()

func _test_battle_camera() -> void:
	var battle: BattleScene = _main.battle_ui
	_check(battle._setup_battle(9), "the battle fixture loads")
	battle.show()
	battle.black_fade.hide()
	battle.set_process(false)
	_touch._update_toolbar()
	_check(not _touch._toolbar.visible and not _touch._back_button.is_visible_in_tree(),
		"the touch toolbar is hidden during battle")
	battle._state = "inspect"
	battle._camera_offset = Vector2(100, 100)
	battle.stage.position = -battle._camera_offset
	var presses := _left_presses
	await _screen_touch(Vector2(210, 200), true)
	await _screen_drag(Vector2(250, 230))
	await _screen_touch(Vector2(250, 230), false)
	_check(battle._camera_offset == Vector2(60, 70), "swiping the battlefield pans the camera")
	_check(_left_presses == presses, "panning the battlefield does not select a cell")
	var before := battle._camera_offset
	_check(not battle._advance_battle_camera(1.0, Vector2.ZERO)
		and battle._camera_offset == before, "touch mode disables lingering mouse-edge scrolling")
	battle._set_battle_ui_hidden(true)
	_touch._go_back()
	await get_tree().process_frame
	_check(not battle._ui_hidden, "the back action restores a hidden battle interface")
	battle._set_battle_ui_hidden(true)
	var right_presses := _right_presses
	await _screen_touch(Vector2(210, 200), true)
	await _screen_touch(Vector2(250, 200), true, 1)
	await _screen_touch(Vector2(250, 200), false, 1)
	await _screen_touch(Vector2(210, 200), false)
	_check(not battle._ui_hidden and _right_presses == right_presses + 1,
		"two-finger right click restores a hidden battle interface")
	battle.popup_panel.begin("武功")
	battle.popup_panel.add_entry(33, "测试", false, "双指返回")
	await get_tree().process_frame
	var popup_position := battle.popup_panel.global_position + Vector2(20, 14)
	presses = _left_presses
	await _screen_touch(popup_position, true)
	await _screen_touch(popup_position + Vector2(40, 0), true, 1)
	_check(not battle.popup_panel.visible, "two-finger right click closes the battle list")
	await _screen_touch(popup_position + Vector2(40, 0), false, 1)
	await _screen_touch(popup_position, false)
	_check(_left_presses == presses, "two-finger back never selects a battle list entry")
	battle.cancel()
	battle.hide()

func _test_background() -> void:
	var audio_probe := AudioStreamPlayer.new()
	audio_probe.stream = Assets.load_wav("audio/wav/SSF/000.wav")
	add_child(audio_probe)
	audio_probe.play()
	await get_tree().process_frame
	var master := AudioServer.get_bus_index("Master")
	var master_was_muted := AudioServer.is_bus_mute(master)
	Audio.notification(NOTIFICATION_APPLICATION_PAUSED)
	_check(audio_probe.stream_paused and AudioServer.is_bus_mute(master),
		"backgrounding pauses every audio player and mutes the master bus")
	Audio.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(not audio_probe.stream_paused \
			and AudioServer.is_bus_mute(master) == master_was_muted,
		"foregrounding resumes audio and restores the master mute state")
	audio_probe.stop()
	audio_probe.queue_free()

	await _screen_touch(Vector2(300, 300), true)
	await _screen_touch(Vector2(380, 300), true, 1)
	var was_paused := get_tree().paused
	_touch.notification(NOTIFICATION_APPLICATION_PAUSED)
	_check(get_tree().paused and _touch._finger < 0 and _touch._touches.is_empty()
		and _touch._held_button == MOUSE_BUTTON_NONE and _right_presses == _right_releases,
		"backgrounding pauses gameplay and releases a two-finger right click")
	_touch.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(get_tree().paused == was_paused, "foregrounding restores the previous pause state")
	_main.game_menu.close()
	_main.game_menu.open()
	_touch.notification(NOTIFICATION_APPLICATION_PAUSED)
	_touch.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(get_tree().paused and _main.game_menu.visible,
		"foregrounding preserves an open modal menu")
	_touch.notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await get_tree().process_frame
	_check(not _main.game_menu.visible and not get_tree().paused,
		"the Android back action closes the modal menu")

func _test_save() -> void:
	GameState.save_root = "user://mobile_input_probe"
	Weather.save_dir = GameState.save_root
	GameState.money = 12345
	_check(GameState.save_game(8), "saving to the mobile user directory succeeds")
	GameState.money = 9
	_check(GameState.load_game(8) and GameState.money == 12345,
		"loading from the mobile user directory restores game state")

func _test_exit_audio_cleanup() -> void:
	var audio_probe := AudioStreamPlayer.new()
	audio_probe.stream = Assets.load_wav("audio/wav/SSF/000.wav")
	add_child(audio_probe)
	audio_probe.play()
	await get_tree().process_frame
	Audio._stop_all_audio()
	var master := AudioServer.get_bus_index("Master")
	_check(not audio_probe.playing and audio_probe.stream == null,
		"exit cleanup stops external audio players")
	_check(AudioServer.is_bus_mute(master),
		"exit cleanup mutes the master bus before process termination")
	audio_probe.queue_free()

func _tap(position: Vector2) -> void:
	await _screen_touch(position, true)
	await _screen_touch(position, false)

func _screen_touch(position: Vector2, pressed: bool, index: int = 0,
		canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	get_viewport().push_input(event, true)
	await get_tree().process_frame

func _screen_drag(position: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = position
	event.index = 0
	event.relative = position - _touch._position
	get_viewport().push_input(event, true)
	await get_tree().process_frame

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors.append(description)
