extends Node
## Only isolated fixtures remove units; the formal story run is never loaded.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _battle: Control

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_STORY_OBJECTIVE FAIL ", description)

func _unit(warpc_id: int) -> Dictionary:
	for unit: Dictionary in _battle.units:
		if int(unit.warpc_id) == warpc_id:
			return unit
	return {}

func _setup() -> void:
	_check(_battle._setup_battle(216), "real War216 fixture loads")
	_battle.show()

func _result(expected: int, description: String) -> void:
	var finished: bool = _battle._battle_finished()
	_check(finished, description + " ends the battle")
	if finished:
		var result: int = await _battle._battle_loop()
		_check(result == expected, description + " returns the correct result")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		push_error("battle_story_objective_probe requires isolated saves")
		get_tree().quit(2)
		return
	get_tree().create_timer(45.0, true, false, true).timeout.connect(
		func(): get_tree().quit(2))
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_battle = main.battle_ui
	_setup()
	var king := _unit(53)
	var princess := _unit(63)
	var boss := _unit(88)
	_check(int(king.id) == 18 and int(boss.id) == 53 and int(princess.id) == 28,
		"raw NPC ids resolve through WarPC +35")
	_check(bool(king.ally) and bool(princess.ally), "faction20 NPCs share the player side")
	_check(bool(king.get("ai_controlled", false)) and bool(princess.get("ai_controlled", false)),
		"friendly NPCs keep AI control")
	_check(not bool(boss.ally), "faction0 boss stays hostile")
	var foe: Dictionary = BattleAI.nearest_foe(king, _battle.units)
	_check(not foe.is_empty() and int(foe.get("battle_faction", 100)) < 10,
		"friendly NPC AI chooses a hostile")
	foe = BattleAI.nearest_foe(boss, _battle.units)
	_check(not foe.is_empty() and bool(foe.ally),
		"hostile AI may attack the protected side")
	var targets: Array = _battle._foes_in_range(_battle.allies[0], 100)
	_check(not targets.has(king) and not targets.has(princess) and targets.has(boss),
		"normal attack targeting excludes friendly NPCs")
	var observation: Dictionary = main.diagnostics.get_node("StoryPilot").snapshot(true)
	var observed: Array = observation.battle.units
	var observed_king: Dictionary = observed.filter(
		func(unit: Dictionary) -> bool: return int(unit.warpc_id) == 53)[0]
	_check(int(observed_king.get("battle_faction", -1)) == 20
		and int(observed_king.get("battle_flags", -1)) == 1
		and bool(observed_king.get("ai_controlled", false)),
		"the pilot exposes faction, objectives and NPC control")
	if OS.get_environment("SANGUO_OBJECTIVE_SHOT") == "1":
		var shot: Dictionary = await main.diagnostics.get_node("StoryPilot")._execute(
			{"op": "screenshot"})
		print("BATTLE_STORY_OBJECTIVE screenshot=", shot)
	var characters_before := JSON.stringify(GameState.characters)
	var money_before := GameState.money
	_battle.active = king
	await _battle._ai_turn(king)
	_check(bool(_battle.allies[0].alive)
		and int(_battle.allies[0].hp) == int(_battle.allies[0].max_hp),
		"a real friendly NPC AI turn leaves the player unharmed")
	_check(JSON.stringify(GameState.characters) == characters_before
		and GameState.money == money_before,
		"NPC execution does not borrow party character state or currency")
	print("BATTLE_STORY_OBJECTIVE npc_turn cell=", king.cell, " mp=", king.mp)
	_battle._remove_unit(king)
	await _result(0, "protected king death")
	_check(_battle._kills == 0, "friendly NPC death does not count as an enemy kill")
	_setup()
	_battle._remove_unit(_unit(88))
	await _result(1, "boss death with hostile troops remaining")
	_check(not _battle._living_enemies().is_empty(), "boss victory does not require a full clear")
	_battle._remove_unit(_unit(53))
	await _result(0, "protected death overrides victory in the same resolution")
	_setup()
	_unit(53).battle_flags = 2
	_unit(63).battle_flags = 2
	_battle._remove_unit(_unit(53))
	_check(not _battle._battle_finished(), "one surviving group2 friend keeps the objective alive")
	_battle._remove_unit(_unit(63))
	await _result(0, "last group2 friend death")
	_setup()
	_unit(88).battle_flags = 2
	var soldier: Dictionary = _unit(118)
	soldier.battle_flags = 2
	_battle._remove_unit(_unit(88))
	_check(not _battle._battle_finished(), "one surviving group2 hostile prevents early victory")
	_battle._remove_unit(soldier)
	await _result(1, "last group2 hostile death")
	_setup()
	_battle._remove_unit(_battle.allies[0])
	await _result(0, "party wipe while friendly NPCs survive")
	_setup()
	_battle._remove_unit(_unit(88))
	_battle._remove_unit(_battle.allies[0])
	await _result(0, "party wipe overrides victory in the same resolution")
	_setup()
	_unit(88).battle_flags = 0
	for unit: Dictionary in _battle.units:
		if int(unit.battle_faction) < 10:
			_battle._remove_unit(unit)
	await _result(1, "all hostiles defeated while friendly NPCs survive")
	_check(bool(_unit(53).alive) and bool(_unit(63).alive),
		"friendly NPCs are not required victory targets")
	_check(_battle._rewards.granted_exp.is_empty() and _battle._rewards.granted_gold == 0,
		"isolated objective checks do not grant battle rewards")
	_battle._cleanup()
	_battle.hide()
	print("BATTLE_STORY_OBJECTIVE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
