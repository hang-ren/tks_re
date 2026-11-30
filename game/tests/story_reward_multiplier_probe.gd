extends Node

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_REWARDS FAIL ", description)

func _reward_fixture() -> Array:
	GameState.reset_new_game()
	var units: Array = []
	for id in [0, 1, 11]:
		GameState.add_team_member(id)
		var character := GameState.character(id)
		character.equipment = [-1, -1, -1, -1]
		character.special_flags = 0
		character.exp_bonus = 0
		character.jp_bonus = 0
		character.level = 59
		character.exp = 0
		character.jp = 0
		units.append({"id": id, "character": character, "name": str(id),
			"alive": true, "hp": character.hp, "mp": character.mp})
	return units

func _grant(units: Array, gold: int = 23) -> BattleRewards:
	var rewards := BattleRewards.new()
	rewards.exp_pool = 301
	rewards.jp_pool = 7
	rewards.gold_pool = gold
	rewards.personal_exp = {0: 10, 1: 20, 11: 30}
	rewards.grant_rewards(units, TksRandom.new(17))
	return rewards

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("story_reward_multiplier_probe requires an isolated save root")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var pilot = main.diagnostics.get_node("StoryPilot")
	_check(is_instance_valid(main.current_map), "real Main mounted")
	_check(pilot.snapshot().reward_multiplier == 1, "new sessions default to original rewards")
	var units := _reward_fixture()
	var rewards := _grant(units)
	_check(rewards.granted_exp == {0: 111, 1: 121, 11: 131} \
		and rewards.granted_jp == {0: 7, 1: 7, 11: 7} and GameState.money == 23,
		"default settlement retains original amounts")
	units = _reward_fixture()
	var response: Dictionary = await pilot._execute({"op": "configure", "reward_multiplier": 10})
	_check(response.ok and response.reward_multiplier == 10 and GameState.money == 0,
		"configuration does not grant currency")
	rewards = _grant(units)
	_check(rewards.granted_exp == {0: 1110, 1: 1210, 11: 1310},
		"shared and personal experience are each multiplied once")
	_check(rewards.granted_jp == {0: 70, 1: 70, 11: 70} \
		and units[0].character.jp == 70, "each survivor receives tenfold JP")
	_check(rewards.granted_gold == 230 and GameState.money == 230,
		"tenfold silver is actually awarded")
	_check(rewards.shared_exp == 1010, "displayed shared experience includes multiplier")
	units = _reward_fixture()
	rewards = _grant(units, 0)
	_check(rewards.granted_gold == 0 and GameState.money == 0,
		"zero-silver training still awards zero silver")
	OS.set_environment("SANGUO_STORY_RUN", "")
	rewards = _grant(_reward_fixture())
	_check(rewards.reward_multiplier == 1 and rewards.granted_gold == 23 \
		and rewards.granted_exp[0] == 111, "ordinary games ignore diagnostic multiplier")
	OS.set_environment("SANGUO_STORY_RUN", pilot.run_root)
	response = await pilot._execute({"op": "configure", "reward_multiplier": 99})
	_check(response.reward_multiplier == 10, "configuration is bounded to tenfold")
	response = await pilot._execute({"op": "configure", "reward_multiplier": 1})
	rewards = _grant(_reward_fixture())
	_check(response.reward_multiplier == 1 and rewards.granted_gold == 23,
		"multiplier can be restored to normal")
	main.queue_free()
	for frame in 4:
		await get_tree().process_frame
	print("STORY_REWARDS %s checks=%d errors=%d" % [
		"PASS" if _errors == 0 else "FAIL", _checks, _errors])
	await Audio.shutdown()
	get_tree().quit(1 if _errors else 0)
