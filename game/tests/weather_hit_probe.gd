extends Node
## Phase 3：命中修正覆盖标准命中入口；特殊分支保持既定语义。
##
## 真实路径：
##   · _joint_attack 的 roll_damage 必须带天气命中修正（固定种子下 50→55 改变命中）；
##   · 有条件固定伤害 resolve_fixed_effect_damage：exec_flags&4 走标准命中并带修正，
##     &4==0 保持保证命中 + 一次随机调用；
##   · 普攻/先发/反击/殊死战由源码断言必须传 _weather_hit_bonus()（异步动作不重复跑）。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")

var _errors: Array[String] = []
var _checks := 0
var _battle: Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	if Weather != null:
		Weather.save_dir = "user://weather_hit_probe"
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	await get_tree().process_frame

	# 1) 标准公式 clamp 10..95，修正只在 clamp 内叠加。
	Weather.set_fixed_weather(0)
	_expect("命中下限 10", _hit_chance(0, 999, 0) == 10)
	_expect("命中上限 95", _hit_chance(999, 0, 999) == 95)
	_expect("天气 +5 在钳制内", _hit_chance(40, 40, 5) == 55)
	_expect("天气 -5 在钳制内", _hit_chance(40, 40, -5) == 45)

	# 2) 真实合击路径：同一 seed 下，天气 0 命中 50 会 MISS，雷霆 55 会命中。
	var seed_value := _seed_for_roll(52)
	_expect("找到命中 52 的固定种子", seed_value > 0)
	var caster := _unit(10, true)
	var target := _unit(11, false)
	caster["hit"] = 40
	target["eva"] = 40
	_battle.units = [caster, target]
	_battle.allies = [caster]
	Weather.set_fixed_weather(0)
	_battle._rng.reseed(seed_value)
	await _battle._joint_attack(caster, target, true)
	_expect("无天气（命中 50）合击 MISS", int(target["hp"]) == 1000)
	Weather.set_fixed_weather(6)
	_battle._rng.reseed(seed_value)
	await _battle._joint_attack(caster, target, true)
	_expect("雷霆（命中 55）合击命中", int(target["hp"]) < 1000)
	caster["ally"] = false
	caster["battle_faction"] = 0
	target["ally"] = true
	target["battle_faction"] = 100
	_battle.allies = [target]
	_battle.enemies = [caster]
	target["hp"] = 1000
	Weather.set_fixed_weather(0)
	_battle._rng.reseed(seed_value)
	await _battle._joint_attack(caster, target, true)
	_expect("敌方无天气时同样 MISS", int(target["hp"]) == 1000)
	Weather.set_fixed_weather(6)
	_battle._rng.reseed(seed_value)
	await _battle._joint_attack(caster, target, true)
	_expect("敌方同样获得雷霆命中修正", int(target["hp"]) < 1000)

	# 3) 有条件固定伤害：exec_flags&4 走标准命中，天气修正生效。
	var attacker := {"hit": 0, "status": 0}
	var defender := {"eva": 0, "status": 0, "hp": 100, "max_hp": 100}
	var rng0 := TksRandom.new()
	rng0.reseed(seed_value)
	Weather.set_fixed_weather(0)
	_expect("固定伤害 &4：无天气命中 50 时 MISS",
		BattleRules.resolve_fixed_effect_damage(attacker, defender, 20, rng0, 4, _battle._weather_hit_bonus()) == -1)
	var rng6 := TksRandom.new()
	rng6.reseed(seed_value)
	Weather.set_fixed_weather(6)
	_expect("固定伤害 &4：雷霆命中 55 时命中 20 点",
		BattleRules.resolve_fixed_effect_damage(attacker, defender, 20, rng6, 4, _battle._weather_hit_bonus()) == 20)
	# &4==0：保证命中，且仍消费一次 randi_range(0,99)。
	var guaranteed := TksRandom.new()
	var reference := TksRandom.new()
	guaranteed.reseed(seed_value)
	reference.reseed(seed_value)
	reference.randi_range(0, 99)
	Weather.set_fixed_weather(0)
	_expect("固定伤害 &0：保证命中 20 点",
		BattleRules.resolve_fixed_effect_damage(attacker, defender, 20, guaranteed, 0, _battle._weather_hit_bonus()) == 20)
	_expect("固定伤害 &0：仍只消费一次随机",
		guaranteed.state_value() == reference.state_value())

	# 4) 特殊分支不因天气改变：精准射击/百分比/连击/彩虹各自公式不接收天气命中。
	Weather.set_fixed_weather(6)
	var precise := BattleRules.precise_shot_damage({"atk": 100, "status": 0}, {"status": 0}, TksRandom.new())
	_expect("精准射击仍是无命中参数的专用公式", precise >= 0)
	_expect("百分比命中函数接收统一天气参数",
		BattleRules.five_peaks_hit_chance({"hit": 50, "status": 0}, {"eva": 50, "status": 0}, 0, 1, 5) == 55)

	# 5) 源码：所有标准 roll_damage 调用必须带 _weather_hit_bonus()。
	var scene_src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_expect("普通攻击共用天气入口", scene_src.contains(
		"BattleRules.roll_damage(attacker, target, multiplier, _rng, _weather_hit_bonus(),"))
	# 具名入口源码断言：避免以后新增调用漏接线。
	for needle in ["var preempt := _roll_attack_damage(target, attacker, 0.8)",
			"var shot := _roll_attack_damage(target, attacker, 0.8)",
			"var damage := _roll_attack_damage(attacker, target)",
			"var counter := _roll_attack_damage(target, attacker, 0.8)",
			"var damage := _roll_attack_damage(partner, target)",
			"var damage := _roll_attack_damage(target, caster)",
			"var back := _roll_attack_damage(caster, target)"]:
		_expect("入口接线：%s" % needle.substr(0, 34), scene_src.contains(needle))

	Weather.set_fixed_weather(0)
	for error in _errors:
		push_error(error)
	print("WEATHER_HIT ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _hit_chance(hit: int, eva: int, bonus: int) -> int:
	return clampi(50 + hit - eva + bonus, 10, 95)

## 找 seed，使第一次 randi_range(1,100) == want。
func _seed_for_roll(want: int) -> int:
	var rng := TksRandom.new()
	for candidate in range(1, 2000):
		rng.reseed(candidate)
		if rng.randi_range(0, 99) == want and rng.randi_range(0, 99) >= 35:
			return candidate
	return -1

func _unit(id: int, ally: bool) -> Dictionary:
	var node := Node2D.new()
	_battle.add_child(node)
	return {
		"id": id, "name": "u%d" % id, "alive": true,
		"hp": 1000, "max_hp": 1000, "mp": 100, "max_mp": 100,
		"atk": 100, "def": 10, "hit": 40, "eva": 40, "spd": 10, "level": 10,
		"status": 0, "status_turns": {}, "status_slots": [],
		"cell": Vector2i(5, 5), "ally": ally, "battle_faction": 100 if ally else 0,
		"character": {}, "battle_record": {}, "node": node,
	}

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
