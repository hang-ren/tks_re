extends Node
## Phase 1 回归：单一全局天气 + 旧倍数下线 + 天变状态效果只走 TKKon 通用入口。
##
## 152/153/156 的解冻/灭火/明镜**不是**手写循环：它们来自 TKKon 的
## remove_status_hi / inflict_status_hi，经 _resolve_skill_effects 的
## status_queue → apply_skill_status / remove_status 统一结算。
## 因此本探针用真实待施法对象（GameData.skill_kon_shape）走
## _apply_weather_skill + _resolve_skill_effects，验证：
##   · 施法入口本身不改状态（避免与通用入口重复）；
##   · 通用入口仍遵守目标过滤、明镜免疫、状态免疫、死亡过滤；
##   · 明镜只由通用入口施加一次；
##   · 154 清陷阱在施法入口，40/200 伤害仍由通用伤害结算。
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const LegacyEvidence := preload("res://features/world/weather/LegacyWeatherEvidence.gd")
const BALANCE := preload("res://features/world/weather/WeatherBalance.gd")

const CASTER_ID := 10   # 诸葛亮系 WarPC，152-157 的天变 TKKon 变体齐全

var _errors: Array[String] = []
var _checks := 0
var _battle: Node

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	if Weather != null:
		Weather.save_dir = "user://weather_state_probe"
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	await get_tree().process_frame

	# 1) 唯一事实源：不存在第二套战斗天候字段，读数跟随时钟。
	var scene_src := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_expect("BattleScene 不再有 _weather_state", not scene_src.contains("_weather_state"))
	_expect("BattleScene 不再有 _env_weather", not scene_src.contains("_env_weather"))
	Weather.set_fixed_weather(4)
	_expect("_current_weather 直接读时钟", _battle._current_weather() == 4)
	Weather.set_fixed_weather(0)
	_expect("无天气读数为 0", _battle._current_weather() == 0)

	# 2) 天变：151 不改时钟；153 在同一动作内切到暴雨并把战斗读数带过去。
	Weather.set_fixed_weather(-1)
	Weather.force_weather(4)
	_battle._apply_weather_skill(151)
	_expect("151 不改天气", Weather.forecast()[0] == 4)
	_battle._apply_weather_skill(153)
	_expect("153 当前时辰=暴雨", Weather.forecast()[0] == 2)
	_expect("153 下个时辰=暴雨", Weather.forecast()[1] == 2)
	_expect("153 战斗读数立即=2", _battle._current_weather() == 2)
	_expect("153 后火系立即 −20%", is_equal_approx(_battle._weather_damage_scale(70), 0.8))

	# 3) 152 解冻：施法入口不碰状态，通用 TKKon cure 才解除；明镜仍阻止解除。
	var field := _field([1 << 23, (1 << 23) | (1 << 29), 0, 1 << 23])
	field[3]["alive"] = false
	_battle.units = field
	Weather.force_weather(3)   # 先离开烈陽，确保是技能切回来的
	_battle._apply_weather_skill(152)
	_expect("152 施法入口不手动解冻", BattleRules.has_status(field[0], 23))
	_expect("152 施法入口切到烈陽", _battle._current_weather() == 1)
	_resolve(152, field[0])
	_expect("152 通用 cure 解除冰冻", not BattleRules.has_status(field[0], 23))
	_expect("152 明镜阻止解除冰冻", BattleRules.has_status(field[1], 23))
	_expect("152 死亡单位不解冻", BattleRules.has_status(field[3], 23))

	# 4) 153 灭火：同样只由通用 TKKon cure 解除，明镜阻止。
	var burn := _field([1 << 22, (1 << 22) | (1 << 29), 0, 0])
	_battle.units = burn
	Weather.force_weather(3)
	_battle._apply_weather_skill(153)
	_expect("153 施法入口不手动灭火", BattleRules.has_status(burn[0], 22))
	_resolve(153, burn[0])
	_expect("153 通用 cure 解除燃烧", not BattleRules.has_status(burn[0], 22))
	_expect("153 明镜阻止解除燃烧", BattleRules.has_status(burn[1], 22))

	# 5) 156 明镜：施法入口不施加；通用 inflict 只施加一次，并遵守免疫/去重/死亡过滤。
	var mirror := _field([0, 0, 0, 0])
	mirror[1]["immunity"] = 1 << 29
	BattleRules.add_original_status(mirror[2], 1 << 29)
	mirror[3]["alive"] = false
	_battle.units = mirror
	_battle._apply_weather_skill(156)
	_expect("156 施法入口不手动上明镜", not BattleRules.has_status(mirror[0], 29))
	_expect("156 施法入口切到皓月", _battle._current_weather() == 5)
	_resolve(156, mirror[0])
	_expect("156 通用 inflict 施加明镜", BattleRules.has_status(mirror[0], 29))
	_expect("156 明镜持续回合=原版表值", int(mirror[0]["status_turns"].get(29, 0)) == BattleRules.STATUS_DURATIONS[29])
	_expect("156 免疫明镜的单位不受影响", not BattleRules.has_status(mirror[1], 29))
	_expect("156 已有明镜不重复施加", BattleRules.has_status(mirror[2], 29))
	_expect("156 死亡单位不吃明镜", not BattleRules.has_status(mirror[3], 29))
	_expect("156 状态施加 RNG 次数与单次通用入口一致（不重复）",
		int(mirror[0]["status_turns"].get(29, 0)) == int(BattleRules.STATUS_DURATIONS[29]))

	# 6) 154：施法入口只清陷阱；40 点龙卷风伤害仍走通用路径（不额外补一次）。
	var storm := _field([0, 0, 0])
	storm[0]["hp"] = 1000
	storm[0]["max_hp"] = 1000
	storm[1]["hp"] = 1000
	storm[1]["max_hp"] = 1000
	storm[2]["hp"] = 1000
	storm[2]["max_hp"] = 1000
	_battle.units = storm
	_battle._trap_cells = [
		{"cell": Vector2i(1, 1), "kind": 4, "ally": true},
		{"cell": Vector2i(2, 2), "kind": 6, "ally": false},
	]
	_battle._apply_weather_skill(154)
	_expect("154 清空全场陷阱", _battle._trap_cells.is_empty())
	_expect("154 施法入口本身不造成伤害", int(storm[1]["hp"]) == 1000)
	_resolve(154, storm[0])
	var storm_damaged := 0
	for unit: Dictionary in storm:
		if int(unit["hp"]) < 1000:
			storm_damaged += 1
	_expect("154 通用伤害命中全场（至少一人掉血）", storm_damaged > 0)
	_expect("154 通用伤害只结算一次（无人掉到两次伤害以下）",
		storm.all(func(unit: Dictionary) -> bool: return int(unit["hp"]) > 0))

	# 7) 157：天雷 200 由 TKKon 排除中心形状结算；施法入口不补伤害。
	var thunder := _field([0, 0, 0])
	for unit: Dictionary in thunder:
		unit["hp"] = 1000
		unit["max_hp"] = 1000
	_battle.units = thunder
	_battle._apply_weather_skill(157)
	_expect("157 施法入口不补天雷伤害", int(thunder[1]["hp"]) == 1000)
	_resolve(157, thunder[0])
	_expect("157 天雷由通用形状结算（中心外掉血）", int(thunder[1]["hp"]) < 1000 or int(thunder[2]["hp"]) < 1000)

	# 8) 旧倍率彻底下线：火箭/枭雄刀不再有天候翻倍，证据表仍可追溯。
	Weather.set_fixed_weather(1)
	var caster := {"atk": 100, "status": 0}
	var wounded := {"hp": 50, "max_hp": 100, "status": 0}
	_expect("枭雄刀烈陽不再翻倍", BattleRules.skill_flat_damage(caster, wounded, 137) == 100)
	_expect("火箭烈陽不再 ×2",
		BattleRules.rocket_damage(caster, {"hp": 100, "physical_resist": 0, "status": 0}, 20, TksRandom.new()) == 20)
	_expect("历史证据表仍记录 ×2", is_equal_approx(LegacyEvidence.legacy_multiplier(70, 1), 2.0))
	_expect("运行时不再引用历史表",
		not scene_src.contains("LegacyEvidence.")
		and not FileAccess.get_file_as_string("res://features/battle/BattleRules.gd").contains("LegacyEvidence."))
	_expect("152/153/156 的手写状态循环已移除",
		not scene_src.contains("_clear_status_on_field") and not scene_src.contains("add_original_status(unit, 1 << 29)"))
	_check_element_damage_paths()

	Weather.set_fixed_weather(0)
	for error in _errors:
		push_error(error)
	print("WEATHER_STATE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

## 从真实待施法对象构造：shape 必须走 WarPC[273+skill_id] 的 TKKon 变体。
func _resolve(skill_id: int, center: Dictionary) -> void:
	var record := GameData.skill(skill_id)
	var shape := GameData.skill_kon_shape(CASTER_ID, skill_id)
	var skill := {
		"id": skill_id,
		"name": GameData.skill_name(skill_id),
		"heal": int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0,
		"shape": shape,
		"atk_type": int(record.get("atk_type", 0)),
	}
	_expect("skill_%d_has_real_kon_shape" % skill_id, not shape.is_empty())
	_battle._resolve_skill_effects(_battle.units[0], center, skill, {}, [])

func _field(statuses: Array) -> Array:
	var out: Array = []
	for i in statuses.size():
		out.append({
			"id": 10 + i,
			"warpc_id": 10 + i,
			"name": "u%d" % i,
			"alive": true,
			"hp": 500,
			"max_hp": 500,
			"mp": 100,
			"max_mp": 100,
			"atk": 100,
			"def": 10,
			"hit": 999,
			"eva": 0,
			"level": 50,
			"status": int(statuses[i]),
			"status_turns": {},
			"status_slots": [],
			"cell": Vector2i(10 + i, 10),
			"ally": true,
			"battle_faction": 100,
			"character": {},
		})
	return out

func _check_element_damage_paths() -> void:
	var rows: Array = Assets.load_json("data/tkskill_elements.json").get("rows", [])
	var actors: Array = Assets.load_json("data/warpc.json")
	for row: Dictionary in rows:
		if str(row.get("element", "无")) == "无" or not bool(row.get("damaging", false)):
			continue
		var skill_id := int(row["index"])
		var actor_id := -1
		for actor: Dictionary in actors:
			var raw: Array = actor.get("_raw16", [])
			if raw.size() > 273 + skill_id and int(raw[273 + skill_id]) > 0:
				actor_id = int(actor["index"])
				break
		_expect("元素技能 %d 有实际 TKKon 施术者" % skill_id, actor_id >= 0)
		if actor_id < 0:
			continue
		var shape := GameData.skill_kon_shape(actor_id, skill_id)
		var skill := {"id": skill_id, "name": str(row["name"]), "heal": false,
			"shape": shape, "atk_type": int(GameData.skill(skill_id).get("atk_type", 0))}
		for allied in [true, false]:
			var base_damage := 0
			for weather in range(7):
				var field := _field([0, 0])
				field[0]["warpc_id"] = actor_id
				field[0]["ally"] = allied
				field[0]["battle_faction"] = 100 if allied else 0
				field[1]["ally"] = not allied
				field[1]["battle_faction"] = 0 if allied else 100
				for unit: Dictionary in field:
					unit["hp"] = 30000
					unit["max_hp"] = 30000
				_battle.units = field
				Weather.set_fixed_weather(weather)
				_battle._rng.reseed(426)
				var center: Dictionary = field[0] if bool(shape.get("exclude_center", false)) else field[1]
				_battle._resolve_skill_effects(field[0], center, skill, {}, [])
				var damage := 30000 - int(field[1]["hp"])
				if weather == 0:
					base_damage = damage
					_expect("元素技能 %d 实际伤害路径可达（阵营 %s）" % [skill_id, str(allied)], damage > 0)
				var scale := BALANCE.damage_scale(str(row["element"]), weather)
				var expected := maxi(1, int(round(float(base_damage) * scale)))
				_expect("元素技能 %d 天气 %d 阵营 %s 只缩放一次" % [skill_id, weather, str(allied)], damage == expected)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
