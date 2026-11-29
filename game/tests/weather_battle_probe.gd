extends Node
## 战斗天气接线的核对：全局天气唯一来源 + 辅助函数（伤害/命中/治疗/移动）。
##
## 2026-11-27 整改后，战斗不再有第二套「入场天气」副本：所有读数都来自
## WeatherClock.current_weather()。本探针把时钟钉死到每种天候，直接断言
## BattleScene 的真实入口；旧的 WEATHER_BOOST ×2 只作历史证据，不参与运行时。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const LegacyEvidence := preload("res://features/world/weather/LegacyWeatherEvidence.gd")

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	# 隔离侧车，避免探针 force_weather 写进玩家 user://saves。
	if Weather != null:
		Weather.save_dir = "user://weather_battle_probe"
	var battle: Node = BATTLE_SCENE.instantiate()
	add_child(battle)
	await get_tree().process_frame

	# 无环境天气：任何技能都不加成，移动力就是原版 mov
	Weather.set_fixed_weather(0)
	_expect("单一来源：无天气时 _current_weather()==0", battle._current_weather() == 0)
	_expect("无天气时火系乘区为 1.0", is_equal_approx(battle._weather_damage_scale(70), 1.0))
	_expect("无天气时技能悬停说明无属性修正",
		battle._skill_weather_hint(70).contains("当前无天气属性修正"))
	_expect("无天气时移动预算=mov", battle._weather_move_budget({"mov": 4}) == 4)

	# 烈陽(1)：火箭(70 火)+20%，冰雪術(37 冰)−15%，海嘯術(42 水)−20%
	Weather.set_fixed_weather(1)
	_expect("烈陽 火箭 +20%", is_equal_approx(battle._weather_damage_scale(70), 1.2))
	_expect("烈陽 冰雪術 −15%", is_equal_approx(battle._weather_damage_scale(37), 0.85))
	_expect("烈陽 海嘯術 −20%", is_equal_approx(battle._weather_damage_scale(42), 0.8))
	var fire_hint: String = battle._skill_weather_hint(70)
	_expect("火系技能悬停说明列出当前天气属性",
		fire_hint.contains("当前天候：烈陽")
		and fire_hint.contains("火系傷害 +20%")
		and fire_hint.contains("本技能火系伤害：+20%"))

	# 暴雨(2)：水系 +20%、火系 −20%
	Weather.set_fixed_weather(2)
	_expect("暴雨 海嘯術 +20%", is_equal_approx(battle._weather_damage_scale(42), 1.2))
	_expect("暴雨 火箭 −20%", is_equal_approx(battle._weather_damage_scale(70), 0.8))

	# 未归类技能（无属性）在狂风暴雨里也不该被改
	_expect("无属性技能不受天气影响", is_equal_approx(battle._weather_damage_scale(99), 1.0))

	# 移动力：風雲(3)+2、雷霆(6)−1，且下限 1
	Weather.set_fixed_weather(3)
	_expect("風雲 移动 +2", battle._weather_move_budget({"mov": 4}) == 6)
	Weather.set_fixed_weather(6)
	_expect("雷霆 移动 −1", battle._weather_move_budget({"mov": 4}) == 3)
	_expect("雷霆 移动下限 1", battle._weather_move_budget({"mov": 1}) == 1)
	_expect("雷霆移动减益对敌我单位一致",
		battle._weather_move_budget({"mov": 4, "ally": true})
		== battle._weather_move_budget({"mov": 4, "ally": false}))

	# 命中/治疗：風雲 −5 命中、雷霆 +5、天陰 治疗 −10%、皓月 +10%
	Weather.set_fixed_weather(3)
	_expect("風雲 命中 −5", battle._weather_hit_bonus() == -5)
	var ally_hit := BattleRules.normal_hit_chance(
		{"hit": 80, "status": 0, "ally": true, "battle_faction": 100},
		{"eva": 20, "status": 0, "ally": false, "battle_faction": 0},
		0, 1, battle._weather_hit_bonus())
	var enemy_hit := BattleRules.normal_hit_chance(
		{"hit": 80, "status": 0, "ally": false, "battle_faction": 0},
		{"eva": 20, "status": 0, "ally": true, "battle_faction": 100},
		0, 1, battle._weather_hit_bonus())
	_expect("風雲命中减益对敌我攻击者一致", ally_hit == enemy_hit)
	_expect("風雲 不改治疗", battle._weather_heal_amount(100) == 100)
	Weather.set_fixed_weather(6)
	_expect("雷霆 命中 +5", battle._weather_hit_bonus() == 5)
	Weather.set_fixed_weather(4)
	_expect("天陰 治疗 −10%（100→90）", battle._weather_heal_amount(100) == 90)
	Weather.set_fixed_weather(5)
	_expect("皓月 治疗 +10%（100→110）", battle._weather_heal_amount(100) == 110)
	Weather.set_fixed_weather(0)
	_expect("无天气时命中修正 0", battle._weather_hit_bonus() == 0)
	_expect("无天气时治疗不变", battle._weather_heal_amount(100) == 100)

	# 天变类技能（152-157）必须真的改到世界时钟：当前 + 下个时辰同时改写。
	if Weather != null:
		Weather.set_fixed_weather(-1)          # 解除钉死，让 force_weather 生效
		Weather.force_weather(4)               # 先制造一个不同的起点
		var before: Array = Weather.forecast()
		battle._apply_weather_skill(153)       # 153 = 暴雨變 -> 天候 2
		var after: Array = Weather.forecast()
		_expect("天变技能改写当前时辰", after[0] == 2)
		_expect("天变技能同时改写下个时辰", after[1] == 2)
		_expect("天变技能不影响更远的预告", after[2] == before[2])
		_expect("天变后战斗读数立即切到新天气", battle._current_weather() == 2)
		_expect("天变后火系立即按暴雨 −20%", is_equal_approx(battle._weather_damage_scale(70), 0.8))
		# 151 天變 不带天候编号，不该改天气
		Weather.force_weather(4)
		battle._apply_weather_skill(151)
		_expect("151 天變 不改天气时钟", Weather.forecast()[0] == 4)
		Weather.set_fixed_weather(0)

	# 旧 WEATHER_BOOST 只作证据：源码不得引用，运行时新版倍率只算一次。
	var rules_src := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_expect("旧倍率不在 BattleRules 运行时", not rules_src.contains("LegacyEvidence."))
	_expect("旧倍率证据仍是 ×2.0", is_equal_approx(LegacyEvidence.legacy_multiplier(70, 1), 2.0))
	_expect("火箭旧烈陽翻倍已下线",
		BattleRules.rocket_damage({"status": 0}, {"hp": 100, "physical_resist": 0, "status": 0}, 20,
			TksRandom.new()) == 20)

	for error in _errors:
		push_error(error)
	print("WEATHER_BATTLE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
