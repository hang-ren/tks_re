extends Node
## Phase 2：陷阱延迟结算的端到端回归（真实 _check_trap 路径）。
##
## 契约：
##   · 布设保存 skill_id + kind（kind = skill_id-3，1..6，skill 9=kind 6）；
##   · 触发时用**当前**天气 × 该技能元素乘一次；基础伤害 maxi(1,30*kind)；
##   · 4/6/7/9 有元素，5/8 无元素不缩放；
##   · 旧式记录没有 skill_id 时用 kind+3 还原；
##   · 固定/技能布置陷阱沿用 HP 伤害路径；随机状态陷阱另走状态队列。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")

var _errors: Array[String] = []
var _checks := 0
var _battle: Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	if Weather != null:
		Weather.save_dir = "user://weather_trap_probe"
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	await get_tree().process_frame

	# 布设技能 4/6/7/9 → kind 1/3/4/6；5/8 无元素。
	var cases := [
		{"skill": 4, "kind": 1, "weather": 2, "expected": 27, "why": "土 暴雨-10%"},
		{"skill": 6, "kind": 3, "weather": 2, "expected": 108, "why": "水 暴雨+20%"},
		{"skill": 7, "kind": 4, "weather": 1, "expected": 144, "why": "火 烈陽+20%"},
		{"skill": 9, "kind": 6, "weather": 4, "expected": 216, "why": "毒 天陰+20%"},
		{"skill": 5, "kind": 2, "weather": 2, "expected": 60, "why": "无元素不缩放"},
		{"skill": 8, "kind": 5, "weather": 4, "expected": 150, "why": "无元素不缩放"},
		{"skill": 7, "kind": 4, "weather": 5, "expected": 108, "why": "火 皓月-10%"},
		{"skill": 4, "kind": 1, "weather": 4, "expected": 30, "why": "土 天陰无修正"},
	]
	for case: Dictionary in cases:
		var unit := _unit()
		_battle.units = [unit]
		Weather.set_fixed_weather(int(case["weather"]))
		_battle._trap_cells = [{
			"cell": unit["cell"], "kind": int(case["kind"]),
			"skill_id": int(case["skill"]), "ally": true,
		}]
		await _battle._check_trap(unit, unit["cell"], false)
		var dealt := 1000 - int(unit["hp"])
		_expect("skill %d/%s：实得 %d，期望 %d" % [int(case["skill"]), case["why"], dealt, int(case["expected"])],
			dealt == int(case["expected"]))
		_expect("skill %d 触发后陷阱移除" % int(case["skill"]), _battle._trap_cells.is_empty())

	# 布设时天气 A、触发时天气 B：按触发时算。
	var unit := _unit()
	_battle.units = [unit]
	Weather.set_fixed_weather(1)   # 布置时烈陽
	_battle._trap_cells = [{"cell": unit["cell"], "kind": 4, "skill_id": 7, "ally": true}]
	Weather.set_fixed_weather(2)   # 触发时暴雨（火 -20%）
	await _battle._check_trap(unit, unit["cell"], false)
	_expect("天气按触发时生效（火/暴雨 120→96）", 1000 - int(unit["hp"]) == 96)

	# 旧式记录没有 skill_id：kind+3 还原。
	var legacy := _unit()
	_battle.units = [legacy]
	Weather.set_fixed_weather(1)
	_battle._trap_cells = [{"cell": legacy["cell"], "kind": 4, "ally": true}]
	await _battle._check_trap(legacy, legacy["cell"], false)
	_expect("旧式陷阱按 kind 还原 skill_id（火/烈陽 144）", 1000 - int(legacy["hp"]) == 144)

	# 同一次触发只结算一次；同格第二个陷阱不会被本次连带触发。
	var twice := _unit()
	_battle.units = [twice]
	Weather.set_fixed_weather(0)
	_battle._trap_cells = [
		{"cell": twice["cell"], "kind": 1, "skill_id": 4, "ally": true},
		{"cell": twice["cell"], "kind": 1, "skill_id": 4, "ally": true},
	]
	await _battle._check_trap(twice, twice["cell"], false)
	_expect("一次触发只结算一个陷阱（30 而非 60）", 1000 - int(twice["hp"]) == 30)
	_expect("另一个陷阱仍留在格上", _battle._trap_cells.size() == 1)

	# 无元素伤害入口不得被元素乘区污染：物理普攻在暴雨下仍按旧公式。
	Weather.set_fixed_weather(2)
	_expect("无元素技能不进入元素乘区", is_equal_approx(_battle._weather_damage_scale(99), 1.0))

	# 原版陷阱动作 552–557：type4 Af 层必须进入渲染结果，节拍为 60ms/帧。
	for kind in range(1, 7):
		var action: Dictionary = _battle._trap_action({"kind": kind})
		_expect("kind %d 使用 TKAct %d" % [kind, 551 + kind],
			int(action.get("tkact", -1)) == 551 + kind)
		var visuals: Array = _battle._action_visuals(action, 0, 0)
		_expect("kind %d 有可见 Af 特效层" % kind, not visuals.is_empty())
		var frame_times: Array[float] = _battle._action_frame_times(action)
		_expect("kind %d 按 %d 帧 × 60ms 播放" % [kind, int(action.get("total_frames", 0))],
			is_equal_approx(float(frame_times[-1]),
				float(int(action.get("total_frames", 0))) * 60.0))

	Weather.set_fixed_weather(0)
	for error in _errors:
		push_error(error)
	print("WEATHER_TRAP ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _unit() -> Dictionary:
	var node := Node2D.new()
	_battle.add_child(node)
	return {
		"id": 1, "name": "trap_target", "alive": true,
		"hp": 1000, "max_hp": 1000, "mp": 100, "max_mp": 100,
		"status": 0, "status_turns": {}, "status_slots": [],
		"cell": Vector2i(5, 5), "ally": false, "battle_faction": 0,
		"character": {}, "battle_record": {},
		"node": node,
	}

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
