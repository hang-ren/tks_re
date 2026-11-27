extends Node
## 战斗天气接线的核对：只验证"辅助函数"与"移动预算"这两个可测入口。
##
## 伤害乘区在 BattleScene 的巨大伤害流水线里，靠一份随机 roll 很难稳定复现，
## 所以把它拆成 _weather_damage_scale(skill_id)：探针直接断言这个乘区，
## 流水线里那一行只是"乘上去"，逻辑一致性由这里保证。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var battle: Node = BATTLE_SCENE.instantiate()
	add_child(battle)
	await get_tree().process_frame

	# 无环境天气：任何技能都不加成，移动力就是原版 mov
	battle._env_weather = 0
	_expect("无天气时火系乘区为 1.0", is_equal_approx(battle._weather_damage_scale(70), 1.0))
	_expect("无天气时移动预算=mov", battle._weather_move_budget({"mov": 4}) == 4)

	# 烈陽(1)：火箭(70 火)+20%，冰雪術(37 冰)−15%，海嘯術(42 水)−20%
	battle._env_weather = 1
	_expect("烈陽 火箭 +20%", is_equal_approx(battle._weather_damage_scale(70), 1.2))
	_expect("烈陽 冰雪術 −15%", is_equal_approx(battle._weather_damage_scale(37), 0.85))
	_expect("烈陽 海嘯術 −20%", is_equal_approx(battle._weather_damage_scale(42), 0.8))

	# 暴雨(2)：水系 +20%、火系 −20%
	battle._env_weather = 2
	_expect("暴雨 海嘯術 +20%", is_equal_approx(battle._weather_damage_scale(42), 1.2))
	_expect("暴雨 火箭 −20%", is_equal_approx(battle._weather_damage_scale(70), 0.8))

	# 未归类技能（无属性）在狂风暴雨里也不该被改
	_expect("无属性技能不受天气影响", is_equal_approx(battle._weather_damage_scale(99), 1.0))

	# 移动力：風雲(3)+2、雷霆(6)−1，且下限 1
	battle._env_weather = 3
	_expect("風雲 移动 +2", battle._weather_move_budget({"mov": 4}) == 6)
	battle._env_weather = 6
	_expect("雷霆 移动 −1", battle._weather_move_budget({"mov": 4}) == 3)
	_expect("雷霆 移动下限 1", battle._weather_move_budget({"mov": 1}) == 1)

	# 命中/治疗：風雲 −5 命中、雷霆 +5、天陰 治疗 −10%、皓月 +10%
	battle._env_weather = 3
	_expect("風雲 命中 −5", battle._weather_hit_bonus() == -5)
	_expect("風雲 不改治疗", battle._weather_heal_amount(100) == 100)
	battle._env_weather = 6
	_expect("雷霆 命中 +5", battle._weather_hit_bonus() == 5)
	battle._env_weather = 4
	_expect("天陰 治疗 −10%（100→90）", battle._weather_heal_amount(100) == 90)
	battle._env_weather = 5
	_expect("皓月 治疗 +10%（100→110）", battle._weather_heal_amount(100) == 110)
	battle._env_weather = 0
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
		# 151 天變 不带天候编号，不该改天气
		Weather.force_weather(4)
		battle._apply_weather_skill(151)
		_expect("151 天變 不改天气时钟", Weather.forecast()[0] == 4)
		Weather.set_fixed_weather(0)

	# 原版天候那一路没被碰：WEATHER_BOOST 仍是 ×2.0，只对 8 个技能
	battle._weather_state = 1
	_expect("原版烈陽对火箭仍是 ×2.0", is_equal_approx(BattleRules.weather_skill_multiplier(70, 1), 2.0))

	for error in _errors:
		push_error(error)
	print("WEATHER_BATTLE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
