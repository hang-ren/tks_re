extends Node
## Phase 4：HP 恢复统一乘一次天气；MP 恢复不缩放；0 不变 1；上限 clamp；
## 邻接分享继续使用缩放后的**理论量**（不是 clamp 后实际增量）。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const BALANCE := preload("res://features/world/weather/WeatherBalance.gd")

var _errors: Array[String] = []
var _checks := 0
var _battle: Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	if Weather != null:
		Weather.save_dir = "user://weather_heal_probe"
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	await get_tree().process_frame
	_battle.active = _unit(1, 500, 1000)
	_battle.units = [_battle.active]

	# 1) 技能 heal：真实 TKKon shape；理论量 × 天气 heal，再 clamp。
	for weather in [0, 4, 5]:
		Weather.set_fixed_weather(weather)
		var target := _unit(2, 100, 1000)
		target["warpc_id"] = 10
		_battle.units = [_battle.active, target]
		var shape := GameData.skill_kon_shape(10, 11)
		_expect("治疗术有真实 shape", not shape.is_empty())
		var base := BattleRules.kon_resource_amount(int(shape.get("hp_restore", 0)), int(target["max_hp"]))
		if shape.is_empty():
			base = 30 + int(_battle.active["level"]) * 4 + int(_battle.active["atk"]) / 2
		var expected := base if weather == 0 else int(round(float(base) * BALANCE.heal_scale(weather)))
		_battle._resolve_skill_effects(_battle.active, target, {
			"id": 11, "name": "治疗术", "heal": true, "shape": shape, "atk_type": 1,
		}, {}, [])
		_expect("技能 heal 天气 %d：理论 %d → 实得 %d" % [weather, expected, int(target["hp"]) - 100],
			int(target["hp"]) - 100 == expected)
		_battle.active["ally"] = false
		_battle.active["battle_faction"] = 0
		target["ally"] = false
		target["battle_faction"] = 0
		target["hp"] = 100
		_battle._resolve_skill_effects(_battle.active, target, {
			"id": 11, "name": "治疗术", "heal": true, "shape": shape, "atk_type": 1,
		}, {}, [])
		_expect("敌方治疗同样受天气 %d 影响" % weather, int(target["hp"]) - 100 == expected)
		_battle.active["ally"] = true
		_battle.active["battle_faction"] = 100

	# 2) 普通 HP 药品：不走技能 heal 分支，仍只缩放一次。
	Weather.set_fixed_weather(4)
	GameState.reset_new_game()
	var item_id := 8171   # hp_heal 100
	GameState.add_item(item_id, 1)
	var patient := _unit(3, 100, 1000)
	_battle.units = [_battle.active, patient]
	_battle.active = _battle.active
	_battle._state = "menu"
	await _battle._use_battle_item_on(item_id, patient)
	_expect("普通药品 100 在天陰 −10% → 90", int(patient["hp"]) - 100 == 90)

	# 3) 移动自愈：passive 338 = 每格 2% 最大 HP；天气只缩放一次。
	for weather in [0, 5]:
		Weather.set_fixed_weather(weather)
		var mover := _unit(4, 500, 1000)
		mover["character"] = {"passives": [338], "skill_slots": [-1, -1, -1, -1, 338, -1]}
		mover["ally"] = true
		_battle.units = [mover]
		var base := int(1000 * 2 * 2 / 100.0)  # 2% × 2 格
		var expected := base if weather == 0 else int(round(float(base) * BALANCE.heal_scale(weather)))
		_battle._apply_move_regen(mover, 2)
		_expect("移动自愈 天气 %d：期望 %d" % [weather, expected], int(mover["hp"]) - 500 == expected)

	# 4) 针灸：失去生命的 50%，天气缩放一次。
	for weather in [0, 4]:
		Weather.set_fixed_weather(weather)
		var unit := _unit(5, 500, 1000)
		unit["status"] = 1 << 30
		unit["status_turns"] = {30: 3}
		_battle.units = [unit]
		var base := 250
		var expected := base if weather == 0 else int(round(float(base) * BALANCE.heal_scale(weather)))
		_battle._begin_turn_effects(unit)
		_expect("针灸 天气 %d：期望 %d，实得 %d" % [weather, expected, int(unit["hp"]) - 500],
			int(unit["hp"]) - 500 == expected)

	# 5) 0 恢复仍 0；上限 clamp；MP 不缩放。
	Weather.set_fixed_weather(5)
	_expect("0 恢复仍为 0", _battle._weather_heal_amount(0) == 0)
	var full := _unit(6, 1000, 1000)
	_battle.units = [full]
	_battle._resolve_skill_effects(_battle.active, full, {
		"id": 11, "name": "治疗术", "heal": true,
		"shape": GameData.skill_kon_shape(10, 11), "atk_type": 1,
	}, {}, [])
	_expect("满血不溢出", int(full["hp"]) == 1000)
	var mp_before := int(full["mp"])
	GameState.add_item(8039, 1)   # mp_heal 80
	_battle.units = [_battle.active, full]
	_battle.active = _battle.active
	_battle._state = "menu"
	await _battle._use_battle_item_on(8039, full)
	_expect("MP 恢复不受 heal 天气影响（+80）", int(full["mp"]) - mp_before == 80)

	# 6) 邻接分享用缩放后的理论量：group 9 单位满血时仍按理论量分享给邻居。
	Weather.set_fixed_weather(5)
	var source := _unit(7, 500, 1000)
	source["character"] = {"passives": [329], "skill_slots": [-1, -1, -1, -1, 329, -1]}
	source["battle_faction"] = 100
	source["cell"] = Vector2i(10, 10)
	var neighbor := _unit(8, 500, 1000)
	neighbor["battle_faction"] = 100
	neighbor["cell"] = Vector2i(11, 10)
	_battle.units = [_battle.active, source, neighbor]
	_battle.active = _battle.active
	# 329 分享比例 = 329*15-4885 = 50 → 理论 100 分享 50。
	_battle._share_resource_restore(source, "hp", 100)
	_expect("邻接分享按理论量（100 的 50% = 50）", int(neighbor["hp"]) - 500 == 50)

	Weather.set_fixed_weather(0)
	for error in _errors:
		push_error(error)
	print("WEATHER_HEAL ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _unit(id: int, hp: int, max_hp: int) -> Dictionary:
	var node := Node2D.new()
	_battle.add_child(node)
	return {
		"id": id, "name": "u%d" % id, "alive": true,
		"hp": hp, "max_hp": max_hp, "mp": 100, "max_mp": 1000,
		"atk": 100, "def": 10, "hit": 50, "eva": 50, "spd": 10, "level": 10,
		"status": 0, "status_turns": {}, "status_slots": [],
		"cell": Vector2i(10, 10), "ally": true, "battle_faction": 100,
		"character": {}, "battle_record": {}, "node": node,
		"portrait": 0, "anim_kind": "idle", "anim_frame": 0,
		"anim_timer": 0.0, "anim_hold": 0.0, "hud": {}, "sprite": null,
	}

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
