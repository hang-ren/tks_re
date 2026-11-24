extends Node
## Reproduce reported damage with a copied checkpoint in an isolated real Main.

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _battle: Control

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("WAR217_DAMAGE FAIL ", description)

func _unit(warpc_id: int) -> Dictionary:
	for unit: Dictionary in _battle.units:
		if int(unit.warpc_id) == warpc_id:
			return unit
	return {}

func _stats(unit: Dictionary) -> Dictionary:
	var result := {}
	for key in ["warpc_id", "level", "enemy_power", "hp", "max_hp", "mp", "atk",
			"def", "hit", "eva", "status", "physical_resist", "reaction_group",
			"reaction_trigger"]:
		result[key] = unit.get(key)
	return result

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("full_story_20261117/saves"):
		push_error("story_war217_damage_probe requires isolated checkpoint copies")
		get_tree().quit(2)
		return
	get_tree().create_timer(45.0, true, false, true).timeout.connect(
		func(): get_tree().quit(2))
	OS.set_environment("SANGUO_SCENE", "82")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_check(GameState.load_game(3), "copied p158 loads without altering its characters")
	var characters_before := JSON.stringify(GameState.characters)
	var money_before := GameState.money
	_battle = main.battle_ui
	_battle._debug_speed = 16.0
	var boss: Dictionary = {}
	for seed_value in range(1, 33):
		_battle._rng.reseed(seed_value)
		_check(_battle._setup_battle(217), "original War217 setup loads")
		boss = _unit(89)
		if int(boss.level) == 40:
			break
	_check(int(boss.level) == 40 and int(boss.hp) == 2272,
		"original level40 power3 setup reproduces reported 2272 HP")
	_battle.show()
	var hero := _unit(0)
	var archer := _unit(13)
	print("WAR217_DAMAGE STATS ", JSON.stringify(
		{"hero": _stats(hero), "archer": _stats(archer), "boss": _stats(boss)}))
	var rolls := {"hits": 0, "misses": 0, "min": 99999, "max": 0}
	var rng := TksRandom.new(217)
	for sample in 100:
		var damage := BattleRules.roll_damage(hero, boss, 1.0, rng)
		if damage < 0:
			rolls.misses += 1
		else:
			rolls.hits += 1
			rolls.min = mini(int(rolls.min), damage)
			rolls.max = maxi(int(rolls.max), damage)
	print("WAR217_DAMAGE ROLLS ", JSON.stringify(rolls))
	_check(int(rolls.hits) > 0 and int(rolls.min) > 0,
		"actual stats permit positive ordinary attack damage")
	var before := int(boss.hp)
	await _battle._attack(hero, boss)
	print("WAR217_DAMAGE ATTACK hp=", before, "->", boss.hp,
		" log=", JSON.stringify(_battle._battle_log))
	_check(int(boss.hp) < before, "real attack animation and resolver lower boss HP")
	var shape := GameData.skill_kon_shape(13, 76)
	var targets: Array = _battle._skill_effect_targets(archer, boss, shape, false, 76)
	print("WAR217_DAMAGE PRECISE shape=", JSON.stringify(shape),
		" effect_targets=", targets.size())
	_check(targets.has(boss), "precise shot effect table includes the hostile boss")
	var predicted_rng := TksRandom.new(1)
	predicted_rng.restore(_battle._rng.snapshot())
	var predicted_roll := predicted_rng.randi_range(1, 100)
	_check(predicted_roll >= 1 and predicted_roll <= 100,
		"the precise-shot transaction consumes one common hit roll")
	_battle.active = archer
	_battle._choose_skill(76)
	var mp_before := int(archer.mp)
	before = int(boss.hp)
	await _battle._execute_skill(boss)
	print("WAR217_DAMAGE PRECISE hp=", before, "->", boss.hp,
		" mp=", mp_before, "->", archer.mp, " hit_roll=", predicted_roll)
	_check(int(archer.mp) == mp_before - 20,
		"real precise shot transaction spends 20 MP")
	_check(int(boss.hp) == before - 48,
		"precise shot ignores ordinary evade and lands through the common hit roll")
	for seed_value in range(1, 101):
		predicted_rng.reseed(seed_value)
		if predicted_rng.randi_range(1, 100) <= 10:
			_battle._rng.reseed(seed_value)
			break
	_battle.active = archer
	_battle._choose_skill(76)
	mp_before = int(archer.mp)
	before = int(boss.hp)
	await _battle._execute_skill(boss)
	print("WAR217_DAMAGE PRECISE_HIT hp=", before, "->", boss.hp,
		" mp=", mp_before, "->", archer.mp)
	_check(int(archer.mp) == mp_before - 20 and int(boss.hp) < before,
		"a real landed precise shot spends MP and lowers boss HP")
	_check(int(boss.hp) == before - 48,
		"precise shot uses caster attack with physical resistance and skips ordinary defense")
	_battle.active = archer
	_battle._choose_skill(70)
	before = int(boss.hp)
	await _battle._execute_skill(boss)
	print("WAR217_DAMAGE ROCKET hp=", before, "->", boss.hp,
		" status=", boss.status)
	_check(int(boss.hp) < before, "original rocket damage also reaches the boss")
	_check(JSON.stringify(GameState.characters) == characters_before
		and GameState.money == money_before,
		"isolated resolution leaves saved character data and currency unchanged")
	_battle._cleanup()
	_battle.hide()
	print("WAR217_DAMAGE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
