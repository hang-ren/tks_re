extends Node
## 用真实 Main 核对原版录像中的行动头像、状态条、菜单和行动顺序。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("VIDEO_BATTLE_UI FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("video_battle_ui_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	var main := MAIN.instantiate()
	_main = main
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main loads battle 9")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.active = battle.allies[0]
	battle._state = "menu"
	var actor: Dictionary = battle.active
	var enemy: Dictionary = battle.enemies[0]
	var hud: BattleHud = battle.battle_hud
	hud.intelligence_flags = 0
	hud.refresh_active(enemy)
	_check(hud.get_node("%Sheet").texture == battle._wm_texture(3, 0)
		and hud.get_node("%Bars").texture == battle._wm_texture(4, 0),
		"unknown enemy uses compact original status sheet")
	_check(hud.level_value.text == "??" and hud.hp_text.text.is_empty()
		and hud.mp_text.text.is_empty(), "unknown enemy hides numeric intelligence")
	_check(hud.hp_bar_fill.position == Vector2(144, 46)
		and hud.mp_bar_fill.position == Vector2(144, 77)
		and hud.hp_bar_fill.size.y == 20, "resource bars use original 20-pixel tiles")
	hud.set_selection("攻 擊", actor)
	await get_tree().process_frame
	_check(not hud.info_panel_root.visible and hud.action_frame.visible
		and hud.get_node("ActionPortrait").position == Vector2(6, 6)
		and hud.action_frame.position == Vector2(82, 6),
		"selection shows top actor portrait and original action title")
	var action_face: TextureRect = hud.get_node("ActionPortrait/Face")
	_check(action_face.size == Vector2(70, 70)
		and action_face.expand_mode == TextureRect.EXPAND_IGNORE_SIZE
		and action_face.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"4x battle portrait is fitted into the original 70x70 action square")
	await _capture("selection_actor")
	hud.set_selection("攻 擊", actor, enemy)
	_check(hud.info_panel_root.visible and hud.name_label.text == String(enemy.name)
		and hud.get_node("ActionPortrait/Face").texture
			== battle._portrait_texture(int(actor.portrait)),
		"target intelligence and actor action portrait remain independent")
	_check(hud.get_node("ActionPortrait").position == Vector2(6, 392)
		and hud.action_frame.position == Vector2(82, 427),
		"hovering a target moves actor action display to original bottom coordinates")
	await _capture("selection_enemy")
	hud.show_action_name("")
	_check(hud.info_panel_root.visible and not hud.action_frame.visible
		and not hud.get_node("ActionPortrait").visible
		and hud.name_label.text == String(actor.name),
		"compatible action-name clearing restores actor status")
	var slow := actor.duplicate()
	slow.id = 1001
	slow.next_time = 20.0
	var fast := actor.duplicate()
	fast.id = 1002
	fast.next_time = 0.0
	fast.spd = 99
	var tied := enemy.duplicate()
	tied.id = 1003
	tied.next_time = 0.0
	tied.spd = 1
	var dead := enemy.duplicate()
	dead.id = 1004
	dead.alive = false
	dead.next_time = -1.0
	hud.refresh_party(slow, [slow, dead, tied, fast])
	_check(hud.party_strip.get_child_count() == 3
		and int(hud.party_strip.get_child(0).get_meta("unit_id")) == 1002
		and int(hud.party_strip.get_child(1).get_meta("unit_id")) == 1003
		and int(hud.party_strip.get_child(2).get_meta("unit_id")) == 1001,
		"queue excludes dead units and follows the battle scheduler tie rules")
	var selected: TextureRect = hud.party_strip.get_child(2)
	var selected_face: TextureRect = selected.get_node("Face")
	_check(selected.position.y == 74 and selected.get_node("Marker").text == "3"
		and selected.texture == battle._wm_texture(9, 2)
		and selected_face.texture == GameData.portrait_texture(
			int(slow.get("portrait", -1)), GameData.PORTRAIT_FA_SMALL)
		and selected_face.texture.get_width() >= 35
		and selected_face.size == Vector2(35, 35),
		"queue uses 37-pixel rows, faction frame, actual rank and HD small portrait")
	var equal := fast.duplicate()
	equal.id = 1005
	hud.refresh_party(fast, [equal, fast])
	_check(int(hud.party_strip.get_child(0).get_meta("unit_id")) == 1005
		and int(hud.party_strip.get_child(1).get_meta("unit_id")) == 1002,
		"completely tied queue entries preserve the scheduler unit order")
	hud.refresh_party(slow, [slow, dead, tied, fast])
	battle._open_action_menu(actor)
	_check(battle.cmd_root.get_node("Panel/Backdrop").rows
		== battle.cmd_root.get_node("Commands").get_child_count(),
		"command art follows the actual command rows")
	await _capture("command_menu")
	battle.cmd_root.show_commands([[&"skill:10", "仙术"]])
	battle.cmd_root.get_node("Commands").get_child(0).mouse_entered.emit()
	_check(battle.cmd_root.get_node("Description").text == GameData.skill_description(10)
		and not battle.cmd_root.get_node("Description").text.is_empty(),
		"command-category hover immediately shows the original description")
	battle.cmd_root.clear()
	var popup: BattleChoicePopup = battle.popup_panel
	popup.begin("使用物品")
	var item_id := 101
	var icon := GameData.item_icon_texture(int(GameData.item(item_id).get("icon", -1)))
	popup.add_entry(item_id, GameData.item_name(item_id), false,
		GameData.item_description(item_id), icon, 6)
	var button: Button = popup._list.get_child(0)
	for frame in 2:
		await get_tree().process_frame
	var pilot = main.diagnostics.get_node("StoryPilot")
	var center := button.get_global_rect().get_center()
	await pilot._execute({"op": "mousemove", "x": center.x, "y": center.y})
	await get_tree().process_frame
	_check(popup.get_node("Title").text == "使用物品"
		and popup.get_node("Title").position == Vector2(8, -43)
		and popup.get_node("Description").position == BattleChoicePopup.ITEM_DESC_POS
		and popup.get_node("ItemCount").text == "6"
		and popup.get_node("ItemIcon").texture == icon,
		"item hover immediately shows original title, description, icon and stock")
	await _capture("item_popup")
	popup.begin("仙术")
	popup.add_entry(11, "治疗术", false, "恢复生命。")
	for frame in 2:
		await get_tree().process_frame
	center = popup._list.get_child(0).get_global_rect().get_center()
	await pilot._execute({"op": "mousemove", "x": center.x, "y": center.y})
	await get_tree().process_frame
	_check(popup.get_node("Description").position == BattleChoicePopup.SKILL_DESC_POS
		and popup.get_node("ItemCount").text.is_empty()
		and popup.get_node("ItemIcon").texture == null,
		"skill descriptions use the original upper-left position")
	await _capture("skill_popup")
	print("VIDEO_BATTLE_UI ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _capture(name: String) -> void:
	var directory := OS.get_environment("SANGUO_VIDEO_UI_SHOTS")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	var cursor: CanvasLayer = _main.get("game_cursor") if _main != null else null
	if cursor != null:
		cursor.visible = false
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := directory.path_join(name + ".png")
	_check(get_viewport().get_texture().get_image().save_png(path) == OK,
		"window screenshot " + name)
	if cursor != null:
		cursor.visible = true
