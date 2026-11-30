extends Node
## Isolated Main fixture; all item actions below use the real GUI input path.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _turns_done := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_ITEM_COMMAND_INPUT FAIL ", description)

func _frames(count: int = 4) -> void:
	for frame in count:
		await get_tree().process_frame

func _click_entry(pilot: Node, entries: Array, label: String) -> bool:
	for entry: Dictionary in entries:
		if String(entry.text).replace(" ", "").begins_with(label):
			var point: Array = entry.get("input_position", [])
			if point.size() != 2 or bool(entry.get("disabled", false)):
				return false
			await pilot._execute({"op": "click", "x": point[0], "y": point[1]})
			await _frames()
			return true
	return false

func _use_item(battle: Node, pilot: Node, item_id: int, target: Dictionary) -> bool:
	battle._open_action_menu(battle.active)
	await _frames()
	var commands: Array = pilot._battle_buttons(battle.cmd_root.get_node("Commands"))
	if not await _click_entry(pilot, commands, GameData.skill_name(99)):
		_check(false, "the equipped item command opens through its visible button")
		return false
	_check(battle.popup_panel.visible, "the normal item popup opens")
	var popup = battle.popup_panel
	var entries: Array = pilot._battle_buttons(popup._list, popup._scroll.get_global_rect())
	_check(entries.any(func(entry): return int(entry.get("entry_id", -1)) == item_id),
		"the actual recovery row exposes its bound item ID")
	if not await _click_entry(pilot, entries, GameData.item_name(item_id)):
		_check(false, "the carried recovery item has a visible usable row")
		return false
	_check(battle._state == "select_target" and battle._pending_item == item_id,
		"the recovery item enters normal target selection")
	var point: Vector2 = battle.stage.to_global(
		battle.cell_to_px(target.cell.x, target.cell.y))
	var before_turns := _turns_done
	await pilot._execute({"op": "click", "x": point.x, "y": point.y})
	var deadline := Time.get_ticks_msec() + 5000
	while _turns_done == before_turns and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if _turns_done != before_turns + 1:
		print("ITEM_INPUT target=", target.cell, " point=", point,
			" state=", battle._state, " turns=", _turns_done - before_turns)
	_check(_turns_done == before_turns + 1,
		"a real recovery action completes exactly one player turn")
	return _turns_done == before_turns + 1

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("battle_item_command_input_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	main.current_map.set_process(false)
	GameState.add_team_member(5)
	var member: Dictionary = GameState.character(0)
	member.skills = [11, 98, 99]
	member.skill_states = {10: 21, 11: 30, 98: 20, 99: 20}
	member.skill_slots = [10, 99, -1, -1, -1, -1]
	member.max_hp = 200
	member.hp = 50
	member.max_mp = 120
	member.mp = 10
	GameState.items = {102: 3, 105: 3}
	var battle = main.battle_ui
	_check(battle._setup_battle(9), "the real battle scene accepts the isolated arena")
	battle.show()
	battle.active = battle.allies[0]
	var visible_cell := Vector2i(10, 15)
	_check(battle._can_place(visible_cell),
		"the item target fixture has a walkable cell inside the clipped board")
	if battle._can_place(visible_cell):
		battle._place_unit(battle.active, visible_cell, 3)
	battle._state = "menu"
	battle._unit_turn_done.connect(func(): _turns_done += 1)
	var unit: Dictionary = battle.active
	var rows: Array = battle._battle_command_rows(unit)
	_check(rows.any(func(row): return row[0] == &"item"),
		"item command in slot one survives battle-unit skill filtering")
	_check(rows.any(func(row): return row[0] == &"skill:10"),
		"the adjacent learned spell group remains available")
	for slots in [[99, -1, -1, -1, -1, -1], [-1, 99, -1, -1, -1, -1]]:
		unit.character.skill_slots = slots
		rows = battle._battle_command_rows(unit)
		_check(rows.filter(func(row): return row[0] == &"item").size() == 1,
			"either command slot exposes exactly one item command")
	unit.character.skill_slots = [10, -1, -1, -1, -1, -1]
	unit.skills.append(99)
	rows = battle._battle_command_rows(unit)
	_check(not rows.any(func(row): return row[0] == &"item"),
		"a learned but unequipped item command stays unavailable")
	unit.skills.erase(99)
	unit.character.skill_slots = [10, 99, -1, -1, -1, -1]
	var pilot = main.diagnostics.get_node("StoryPilot")
	var hp_before := int(unit.hp)
	var mp_before := int(unit.mp)
	var time_before := int(unit.get("action_time", 0))
	if await _use_item(battle, pilot, 102, unit):
		_check(int(unit.hp) == mini(int(unit.max_hp), hp_before + 90),
			"the normal recovery item restores its actual fixed HP amount")
		_check(int(unit.mp) == mp_before and GameState.item_count(102) == 2,
			"HP recovery spends one carried item and no MP")
		_check(int(unit.last_skill) == 99 and int(unit.action_time) == time_before + 80,
			"item use records command 99 and normal action time")
	var ally: Dictionary = battle.allies[1]
	for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		var cell: Vector2i = unit.cell + offset
		if battle._can_place(cell):
			battle._place_unit(ally, cell, 3)
			break
	ally.max_mp = 100
	ally.mp = 5
	var own_mp := int(unit.mp)
	if await _use_item(battle, pilot, 105, ally):
		_check(int(ally.mp) == 45 and int(unit.mp) == own_mp,
			"normal target selection restores a living ally's MP")
		_check(GameState.item_count(105) == 2,
			"MP recovery spends exactly one carried item")
	unit.character.skill_slots = [98, 99, -1, -1, -1, -1]
	rows = battle._battle_command_rows(unit)
	_check(rows.any(func(row): return row[0] == &"escape"),
		"the other standalone command uses the equipped command slots")
	unit.character.skill_slots = [10, 99, -1, -1, -1, -1]
	battle._open_action_menu(unit)
	await _frames()
	var commands: Array = pilot._battle_buttons(battle.cmd_root.get_node("Commands"))
	if await _click_entry(pilot, commands, GameData.skill_name(99)):
		var popup = battle.popup_panel
		var before_count := GameState.item_count(102)
		var before_turns := _turns_done
		var popup_center: Vector2 = popup.get_global_rect().get_center()
		await pilot._execute({
			"op": "click",
			"x": popup_center.x,
			"y": popup_center.y,
			"button": MOUSE_BUTTON_RIGHT,
		})
		await _frames()
		if popup.visible or battle._state != "menu" \
				or GameState.item_count(102) != before_count or _turns_done != before_turns:
			print("ITEM_CANCEL visible=", popup.visible,
				" state=", battle._state,
				" item_count=", GameState.item_count(102), "/", before_count,
				" turns=", _turns_done - before_turns)
		_check(not battle.popup_panel.visible and battle._state == "menu" \
			and GameState.item_count(102) == before_count and _turns_done == before_turns,
			"right-clicking the original item list spends neither an item nor a turn")
	if not OS.get_environment("SANGUO_ITEM_SHOT").is_empty():
		var receipt: Dictionary = await pilot._execute({"op": "screenshot"})
		_check(bool(receipt.get("ok", false)), "the actual action menu screenshot is saved")
	print("BATTLE_ITEM_COMMAND_INPUT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
