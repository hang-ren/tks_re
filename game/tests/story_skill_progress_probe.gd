extends Node
## Reproduce learned-skill progression with an isolated copy of the story save.

const MAIN := preload("res://app/main/Main.tscn")
const SNAPSHOT := "res://docs/runs/full_story_20261117/checkpoints/p75_world_ready/slot_3.json"
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_SKILL_PROGRESS FAIL ", description)

func _click(pilot: Node, x: float, y: float) -> void:
	await pilot._execute({"op": "click", "x": x, "y": y})
	await get_tree().process_frame

func _skill(main: Node, pilot: Node, skill_id: int) -> void:
	var category := int(GameData.skill(skill_id).get("type", 0))
	await _click(pilot, 235 + 42 * category, 114)
	var rows: Array = main.game_menu._learnable_skills(category, category)
	for row in mini(rows.size(), 10):
		if int(rows[row][0]) == skill_id:
			await _click(pilot, 310, 157 + 31 * row)
			if main.game_menu._pending_skill_id == skill_id:
				await _click(pilot, 252, 260)
			return
	_check(false, "fixture skill %d has a visible menu row" % skill_id)

func _select_slot_skill(main: Node, pilot: Node, skill_id: int) -> void:
	var category := int(GameData.skill(skill_id).get("type", 0))
	var rows: Array = main.game_menu._learnable_skills(category, main.game_menu._skill_focus)
	for row in mini(rows.size(), 10):
		if int(rows[row][0]) == skill_id:
			await _click(pilot, 310, 157 + 31 * row)
			return
	_check(false, "learned skill %d appears in the selected slot list" % skill_id)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("/full_story_20261117/"):
		push_error("story_skill_progress_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_check(DirAccess.copy_absolute(ProjectSettings.globalize_path(SNAPSHOT),
		root.path_join("slot_1.json")) == OK, "copy the immutable snapshot into isolated saves")
	_check(GameState.load_game(1), "load the real checkpoint through the normal loader")
	var pilot = main.diagnostics.get_node("StoryPilot")
	main.game_menu.open("skills")
	var expected_jp: Dictionary = {}
	for index in GameState.party.size():
		await _click(pilot, 100, 40 + 79 * index)
		var member_id := int(GameState.party[index])
		var member: Dictionary = GameState.character(member_id)
		var jp := int(member.jp)
		if member_id == 5 or member_id == 16:
			var pending_rows: Array = main.game_menu._learnable_skills(0, 0)
			_check(int(member.skill_states[254]) == 1 and not pending_rows.any(
				func(entry): return int(entry[0]) == 254) and int(member.jp) == jp,
				"%d state-1 skill stays hidden from the learnable list before its prerequisite" % member_id)
		var cost := GameState.learn_skill_cost(member_id, 253)
		await _skill(main, pilot, 253)
		_check(int(member.skill_states[253]) == 20 and member.skills.has(253) \
			and int(member.jp) == jp - cost,
			"%d learns state-11 HP+40 through GUI and pays exactly its JP cost" % member_id)
		jp = int(member.jp)
		await _click(pilot, 530, 152)
		await _select_slot_skill(main, pilot, 253)
		_check(int(member.skill_slots[2]) == 253 and int(member.jp) == jp,
			"%d equips HP+40 without another learning charge" % member_id)
		if member_id == 5 or member_id == 16:
			_check(int(member.skill_states[254]) == 11,
				"%d receives downstream progress from learning HP+40" % member_id)
			cost = GameState.learn_skill_cost(member_id, 254)
			await _skill(main, pilot, 254)
			_check(int(member.skill_states[254]) == 20 and int(member.jp) == jp - cost,
				"%d can now learn the unlocked HP+60 through GUI" % member_id)
			jp = int(member.jp)
			await _click(pilot, 530, 152)
			await _select_slot_skill(main, pilot, 254)
			_check(int(member.skill_slots[2]) == 254 and int(member.jp) == jp,
				"%d equips HP+60 through the same slot" % member_id)
		else:
			_check(not member.skill_states.has(254),
				"%d does not acquire an absent skill tree entry" % member_id)
		if member_id == 13 or member_id == 16:
			cost = GameState.learn_skill_cost(member_id, 332)
			await _skill(main, pilot, 332)
			_check(int(member.skill_states[332]) == 20 and int(member.jp) == jp - cost,
				"%d learns the unlocked movement skill through GUI" % member_id)
			jp = int(member.jp)
			await _click(pilot, 530, 257)
			await _select_slot_skill(main, pilot, 332)
			_check(int(member.skill_slots[5]) == 332 and int(member.jp) == jp,
				"%d equips movement+2 without another charge" % member_id)
		expected_jp[member_id] = jp
	main.game_menu.close()
	await get_tree().process_frame
	_check(GameState.save_game(2) and GameState.load_game(2),
		"save and load the learned and equipped progression normally")
	for member_id in GameState.party:
		var member: Dictionary = GameState.character(int(member_id))
		var hp_skill := 254 if int(member_id) in [5, 16] else 253
		_check(int(member.jp) == int(expected_jp[member_id]) \
			and int(member.skill_slots[2]) == hp_skill \
			and member.skills.has(hp_skill),
			"%d preserves JP and HP skill across JSON loading" % int(member_id))
	if DisplayServer.get_name() != "headless":
		main.game_menu.open("skills")
		await _click(pilot, 277, 114)
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(root.path_join("learned.png"))
		main.game_menu.close()
	print("STORY_SKILL_PROGRESS ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
