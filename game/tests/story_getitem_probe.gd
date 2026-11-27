extends Node
## 原版 0040CE30 扣物品与 0040E4E4 队伍持有量，含真实兑换奖励 AST。

const MAIN := preload("res://app/main/Main.tscn")
const VM := preload("res://features/story/script_runtime/ScriptVM.tscn")

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("STORY_GETITEM FAIL ", description)

func _fixture() -> void:
	GameState.reset_new_game()
	GameState.items.clear()
	# Create an out-of-party owner first to distinguish party order from dictionary order.
	for character_id in [5, 11, 1]:
		GameState.character(character_id)
	GameState.add_team_member(11)
	GameState.add_team_member(1)
	for character_id in GameState.characters:
		var member := GameState.character(character_id)
		member.equipment = [-1, -1, -1, -1]
		GameState._apply_equipment_stats(member)

func _exchange_case(vm: ScriptVM, score: int, materials: Array, rewards: Array) -> void:
	_fixture()
	for item_id in materials:
		GameState.add_item(item_id, 1)
	GameState.results[23] = score
	var ast := vm._get_ast(95224064, GameData.define_body(95224064))
	var reward_branch: Dictionary = {}
	for statement in ast:
		if statement.name != "MiniGame":
			continue
		for branch in statement.body:
			if branch.name == "CheckResult" and branch.args == [23, score]:
				reward_branch = branch.duplicate(true)
	_check(not reward_branch.is_empty(), "original 1453 reward branch exists score=%d" % score)
	if reward_branch.is_empty():
		return
	# Execute the original item conditions and GetItem calls. Dialogue and the actual
	# puzzle are covered by the saved-game replay, independently of this fixture.
	reward_branch.body = reward_branch.body.filter(
		func(statement: Dictionary) -> bool: return statement.name == "CheckItem")
	await vm._exec_nodes([reward_branch])
	for item_id in materials:
		_check(GameState.item_count(item_id) == 0, "exchange consumes material %d" % item_id)
	for item_id in rewards:
		_check(GameState.item_count(item_id) == 1, "exchange awards item %d" % item_id)
	if materials.is_empty():
		_check(GameState.items.is_empty(), "missing materials grant no exchange rewards")

func _item_nodes(statements: Array) -> Array:
	var selected: Array = []
	for statement: Dictionary in statements:
		if statement.name not in ["CheckItem", "CheckResult", "GetItem"]:
			continue
		var node := statement.duplicate(true)
		if node.get("body") is Array:
			node.body = _item_nodes(node.body)
		selected.append(node)
	return selected

func _check_item_cases(vm: ScriptVM) -> void:
	_fixture()
	var hero := GameState.character(0)
	hero.equipment = [301, 301, -1, 301]
	GameState.character(11).equipment = [-1, 301, -1, -1]
	GameState.character(5).equipment = [301, 301, 301, 301]
	GameState.add_item(301, 2)
	_check(vm._eval_condition("CheckItem", [301, 6, 0]),
		"CheckItem sums bag and every matching equipped slot in the party")
	_check(GameState.item_count(301) == 2, "bag count remains independent of equipped copies")
	for comparison in [-2, -1, 0, 1, 2, 3]:
		for threshold in [5, 6, 7]:
			_check(vm._eval_condition("CheckItem", [301, threshold, comparison]) \
					== GameState.compare(6, threshold, comparison),
				"owned quantity comparison %d threshold %d" % [comparison, threshold])
	_check(vm._eval_condition("CheckItem", [548, 0, 0]), "missing item compares as zero")
	GameState.money = 123
	hero.equipment[0] = 10000
	_check(vm._eval_condition("CheckItem", [10000, 123, 0]),
		"currency check uses money independently of equipment")
	_check(not vm._eval_condition("CheckItem", [10000, 124, 0]),
		"currency check excludes equipment slots")

	_fixture()
	GameState.party = [0, 11, -1, 1, 13, 16, 5]
	for character_id in [0, 11, 1, 13, 16, 5]:
		GameState.character(character_id).equipment = [-1, -1, -1, -1]
	GameState.character(16).equipment = [-1, -1, -1, 301, 301]
	GameState.character(5).equipment = [301, 301, 301, 301]
	_check(vm._eval_condition("CheckItem", [301, 1, 0]),
		"only the first six party entries and four equipment slots count")
	_check(not GameState.characters.has(-1), "empty party slot does not create a character")

	_fixture()
	for item_id in range(543, 548):
		GameState.add_item(item_id, 1)
	var owner := GameState.character(11)
	owner.equipment[3] = 548
	GameState._apply_equipment_stats(owner)
	var worn_eva := int(owner.eva)
	GameState.flags = {329: 2, 146: 6}
	GameState.variables = {7: 14}
	GameState.switches = {2: 1}
	GameState.notes = {38: 1}
	GameState.counters = {10: 60, 11: 8, 12: 133, 13: 300, 15: 643, 16: 17, 17: 9}
	GameState.results = {3: 4}
	GameState.money = 803523
	_check(GameState.save_game(1), "save before consuming the equipped ring")
	GameState.results[10] = 0
	var ast := vm._get_ast(287834368, GameData.define_body(287834368))
	await vm._exec_nodes(_item_nodes(ast))
	_check(GameState.item_count(549) == 1, "original six-ring exchange accepts an equipped ring")
	for item_id in range(543, 549):
		_check(vm._eval_condition("CheckItem", [item_id, 0, 0]),
			"original exchange consumes owned ring %d" % item_id)
	_check(owner.equipment[3] == -1, "exchange clears the equipped ring slot")
	_check(int(owner.eva) == worn_eva - 50, "exchange removes the ring's dodge bonus")
	_check(GameState.save_game(1), "overwrite the same native slot after the exchange")
	GameState.reset_new_game()
	_check(GameState.load_native(1), "load the exchange from the native save alone")
	_check(GameState.get_flag(329) == 2 and GameState.get_flag(146) == 6,
		"native save preserves integer-keyed story flags")
	_check(GameState.get_var(7) == 14, "native save preserves integer-keyed variables")
	_check(GameState.get_switch(2) == 1, "native save preserves integer-keyed switches")
	_check(int(GameState.notes.get(38, 0)) == 1, "native save preserves integer-keyed notes")
	_check(int(GameState.results.get(3, 0)) == 4, "native save restores script results")
	_check(GameState.counters == {10: 60, 11: 8, 12: 133, 13: 300, 15: 643, 16: 17, 17: 9},
		"native save preserves every integer-keyed counter")
	_check(GameState.money == 65535, "native currency follows the original unsigned word limit")
	_check(GameState.item_count(549) == 1, "native save retains the exchange reward")
	_check(GameState.character(11).equipment[3] == -1,
		"native overwrite clears the consumed ring instead of reviving old equipment")
	_check(int(GameState.character(11).eva) == worn_eva - 50,
		"native reload retains the recalculated dodge value")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("story_getitem_probe requires an isolated save root")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "12")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	_check(is_instance_valid(main.current_map), "real Main mounted")
	main.current_map.set_process(false)
	var vm: ScriptVM = VM.instantiate()
	add_child(vm)

	_fixture()
	var hero := GameState.character(0)
	hero.equipment[0] = 301
	GameState._apply_equipment_stats(hero)
	var equipped_atk := int(hero.atk)
	GameState.add_item(301, 1)
	await vm._exec_cmd("GetItem", [301, -1])
	_check(GameState.item_count(301) == 0 and not GameState.items.has(301),
		"last bag copy is consumed and erased")
	_check(hero.equipment[0] == 301 and int(hero.atk) == equipped_atk,
		"bag copy takes priority over matching worn equipment")
	await vm._exec_cmd("GetItem", [301, -1])
	_check(hero.equipment[0] == -1 and GameState.item_count(301) == 0,
		"next removal falls back to worn equipment without returning it to the bag")
	_check(int(hero.atk) < equipped_atk, "fallback recalculates equipment bonuses")

	_fixture()
	GameState.add_item(8066, 2)
	await vm._exec_cmd("GetItem", [8066, -1])
	_check(GameState.item_count(8066) == 1, "historical 8066 delivery decrements bag stack")
	await vm._exec_cmd("GetItem", [8066, -1])
	_check(not GameState.items.has(8066), "second 8066 delivery erases exhausted stack")

	_fixture()
	for character_id in [5, 11, 1]:
		GameState.character(character_id).equipment = [301, -1, -1, -1]
	GameState.character(11).equipment[1] = 301
	await vm._exec_cmd("GetItem", [301, -1])
	_check(GameState.character(11).equipment == [-1, 301, -1, -1],
		"fallback removes only the first matching slot of the first party owner")
	_check(GameState.character(1).equipment[0] == 301, "later party owner retains equipment")
	_check(GameState.character(5).equipment[0] == 301, "out-of-party owner retains equipment")

	_fixture()
	GameState.character(5).equipment[0] = 301
	await vm._exec_cmd("GetItem", [301, -1])
	_check(GameState.character(5).equipment[0] == 301 and GameState.items.is_empty(),
		"missing bag and party copies leave out-of-party equipment intact")

	_fixture()
	hero = GameState.character(0)
	hero.equipment[0] = 301
	await vm._exec_cmd("GetItem", [301, -2])
	_check(hero.equipment[0] == 301 and GameState.items.is_empty(),
		"missing bag with quantity below minus one preserves equipment")
	GameState.add_item(301, 2)
	await vm._exec_cmd("GetItem", [301, -3])
	_check(hero.equipment[0] == 301 and not GameState.items.has(301),
		"bulk removal exhausts the bag without cascading into equipment")
	GameState.add_item(102, 2)
	await vm._exec_cmd("GetItem", [102, -1])
	_check(GameState.item_count(102) == 1, "consumable removal decrements bag")
	GameState.money = 100
	await vm._exec_cmd("GetItem", [10000, -1])
	_check(GameState.money == 99, "money removal uses currency branch")
	await vm._exec_cmd("GetItem", [301, 120])
	_check(GameState.item_count(301) == 99, "positive equipment grant keeps stack cap")

	await _exchange_case(vm, 1, [403, 354], [413, 8049])
	await _exchange_case(vm, 2, [404, 339], [415, 340])
	await _exchange_case(vm, 1, [], [])
	await _check_item_cases(vm)

	vm.queue_free()
	main.queue_free()
	for frame in 4:
		await get_tree().process_frame
	print("STORY_GETITEM %s checks=%d errors=%d" % [
		"PASS" if _errors == 0 else "FAIL", _checks, _errors])
	await Audio.shutdown()
	get_tree().quit(1 if _errors else 0)
