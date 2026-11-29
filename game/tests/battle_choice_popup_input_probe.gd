extends Node
## Verify clipped skill rows and a real healing action through GUI input.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var title_screen := Control.new()
var opening_cutscene := Control.new()

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_CHOICE_POPUP_INPUT FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(title_screen)
	add_child(opening_cutscene)
	title_screen.hide()
	opening_cutscene.hide()
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("battle_choice_popup_input_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var member: Dictionary = GameState.character(0)
	member.skills = [11, 14, 16]
	member.skill_states = {10: 21, 11: 30, 14: 30, 16: 30}
	member.skill_slots = [10, -1, -1, -1, -1, -1]
	member.max_mp = 100
	member.mp = 100
	member.hp = maxi(1, int(member.max_hp) - 20)
	var battle = main.battle_ui
	_check(battle._setup_battle(9), "the real battle scene accepts a valid arena")
	battle.show()
	battle.active = battle.allies[0]
	var visible_cell := Vector2i(10, 15)
	_check(battle._can_place(visible_cell),
		"the healing target fixture has a walkable cell inside the clipped board")
	if battle._can_place(visible_cell):
		battle._place_unit(battle.active, visible_cell, 3)
	battle._state = "menu"
	battle._open_action_menu(battle.active)
	var pilot = main.diagnostics.get_node("StoryPilot")
	var buttons: Array = pilot._battle_buttons(battle.cmd_root.get_node("Commands"))
	var group: Dictionary = {}
	for entry: Dictionary in buttons:
		if String(entry.text).replace(" ", "") == "仙术":
			group = entry
	_check(not group.is_empty(), "the equipped group has a real action-menu button")
	if not group.is_empty():
		var point: Array = group.input_position
		await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
	for frame in 4:
		await get_tree().process_frame
	var popup = battle.popup_panel
	var clip: Rect2 = popup._scroll.get_global_rect()
	_check(popup.visible and popup.position == Vector2(434, 169)
		and popup.size == Vector2(136, 84),
		"the three-row spell list uses the original right-side geometry")
	var entries: Array = pilot._battle_buttons(popup._list, clip)
	_check(entries.size() == 3, "all three learned spells reach the actual popup")
	_check(entries.all(func(entry): return entry.input_position.size() == 2),
		"all short-list spells have visible clickable geometry")
	_check(popup.get_node("Title").visible
		and popup.get_node("Title").text.replace(" ", "") == "仙术"
		and popup.find_child("Back", false, false) == null,
		"the original skill list has its category title and uses right-click return")
	var first_button: Button = popup._list.get_child(0)
	first_button.mouse_entered.emit()
	_check(not popup.get_node("Description").text.is_empty()
		and first_button.get_node("RowBackground").texture
			== Assets.load_texture("jvg/wm/b008/f0006.png"),
		"hovering a real spell immediately displays its description and original highlight")
	var observed: Dictionary = pilot.snapshot(true)
	_check(observed.battle.popup.entries.size() == 3
		and int(observed.battle.popup.back_button) == MOUSE_BUTTON_RIGHT,
		"the real story snapshot observes current rows and right-click return")
	var treatment: Dictionary = {}
	for entry: Dictionary in entries:
		if String(entry.text).replace(" ", "").begins_with("治疗术"):
			treatment = entry
	var before_mp := int(battle.active.mp)
	var before_hp := int(battle.active.hp)
	if treatment.get("input_position", []).size() == 2:
		var point: Array = treatment.input_position
		await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
		await get_tree().process_frame
		_check(not popup.visible and int(battle._pending_skill.get("id", -1)) == 11,
			"clicking the visible treatment row enters its normal target selection")
		var target: Vector2 = battle.stage.to_global(
			battle.cell_to_px(battle.active.cell.x, battle.active.cell.y))
		await pilot._execute({"op": "click", "x": target.x, "y": target.y})
		var deadline := Time.get_ticks_msec() + 6000
		while int(battle.active.mp) == before_mp and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		var healed := int(battle.active.mp) == before_mp - 20 \
			and int(battle.active.hp) > before_hp
		if not healed:
			print("BATTLE_CHOICE_ACTION state=", battle._state,
				" pending=", battle._pending_skill,
				" hp=", battle.active.hp, "/", before_hp,
				" mp=", battle.active.mp, "/", before_mp,
				" target_cell=", battle.active.cell)
		_check(healed,
			"the real GUI healing action spends MP and restores HP")
	else:
		_check(false, "clicking the visible treatment row enters its normal target selection")
		_check(false, "the real GUI healing action spends MP and restores HP")
	popup.begin()
	for index in 20:
		popup.add_entry(index, "条目 %d" % index)
	for frame in 4:
		await get_tree().process_frame
	_check(popup.size == Vector2(136, 280)
		and popup._scroll.get_v_scroll_bar().max_value > popup._scroll.size.y,
		"a long list keeps the ten-row original viewport and remains scrollable")
	popup._scroll.scroll_vertical = 10000
	for frame in 4:
		await get_tree().process_frame
	entries = pilot._battle_buttons(popup._list, popup._scroll.get_global_rect())
	_check(not entries.is_empty() and entries[-1].input_position.size() == 2,
		"scrolling exposes the final row inside the original list viewport")
	if OS.get_environment("SANGUO_POPUP_SHOT") != "":
		var receipt: Dictionary = await pilot._execute({"op": "screenshot"})
		_check(bool(receipt.get("ok", false)), "the actual popup screenshot is saved")
	observed = pilot.snapshot(true)
	var back: Array = observed.battle.popup.back
	await pilot._execute({"op": "click", "x": back[0], "y": back[1],
		"button": int(observed.battle.popup.back_button)})
	_check(not popup.visible, "the observed right-click return closes the real popup")
	print("BATTLE_CHOICE_POPUP_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
