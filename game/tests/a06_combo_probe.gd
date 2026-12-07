extends Node
## A06 连击攻击（技能 50 → TKKon#590）：命中次数与随机消耗。
##
## 台账保留的「仍待核」：原版随机序列、特殊行动标志、反应/死亡、动画时序。
##
## 现已从 corpus 确认的部分：
##
## `4458B0:132-145` 技能 50 (`0x32`) 分支设 `local_3e = 2`，随后
## `do { FUN_004434BC(...) } while (local_40 < local_3e)`（`:155-187`），
## 即**对一个目标连打 2 次**，每次进 `4434BC` 独立走伤害与命中。
##
## `local_3e` 的其它取值（同一 switch）：`0x51`(81)=3、`0x7E`(126)=4、其余=1。
##
## `TKKon#590` 实测 `hp_damage=2050`、`exec_flags=4`、`accuracy=50`，
## 2050 落在 `43E980` 的 **2001..3000** 分级 → `base = ATK + 2050 - 2000 = ATK + 50`，
## 复刻端注释「基础值先取攻击力+50」与此一致。
##
## 随机消耗：`452AC0` 的实参在汇编里可读（如 `PUSH 0x9` = `452AC0(9)`、
## `PUSH 0x6` = `452AC0(6)`），Hex-Rays 的 `FUN_00452ac0()` 是显示缺陷。

const MAIN := preload("res://app/main/Main.tscn")

var checks := 0
var errors: Array[String] = []
var _watch_attacker: Dictionary = {}
var _watch_target: Dictionary = {}
var _watch_attacker_hp := 0
var _watch_target_hp := 0
var _observed_damage_order: Array[String] = []

func _ready() -> void:
	_run()
	await _test_runtime_attack_sequence()
	await Audio.shutdown()
	print("A06_COMBO ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _process(_delta: float) -> void:
	if _watch_attacker.is_empty() or _watch_target.is_empty():
		return
	var attacker_hp := int(_watch_attacker.get("hp", 0))
	var target_hp := int(_watch_target.get("hp", 0))
	if target_hp < _watch_target_hp:
		_observed_damage_order.append("target")
		_watch_target_hp = target_hp
	if attacker_hp < _watch_attacker_hp:
		_observed_damage_order.append("attacker")
		_watch_attacker_hp = attacker_hp

func _run() -> void:
	# ---- 1. TKKon#590 的字段 ----
	var kon := _kon(590)
	_check("kon590_present", not kon.is_empty())
	_check("kon590_hp_damage_2050", int(kon.get("hp_damage", -1)), 2050)
	_check("kon590_exec_flags_4", int(kon.get("exec_flags", -1)), 4)
	_check("kon590_accuracy_50", int(kon.get("accuracy", -1)), 50)

	# ---- 2. 2050 落 2001..3000 → base = ATK + 50 ----
	var tier: Array = BattleRules.ai_score_base_tier(2050, 100)
	_check("tier_base_is_atk_plus_50", int(tier[0]), 150)
	_check("tier_no_extra", int(tier[1]), 0)
	# 复刻端 combo_damage 的 base 也应为 atk + 50
	var src := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("combo_base_is_atk_plus_50",
		src.contains("static func combo_damage") and src.contains("var base := int(caster.get(\"atk\", 0)) + 50"))

	# ---- 3. 连击是 2 次命中（local_3e = 2）----
	# 直接读源码确认复刻端也走两次判定
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("combo_dispatched_by_skill_50",
		scene.contains("skill_id == 50 and int(shape.get(\"hp_damage\", 0)) == 2050"))
	_check("combo_requires_flags_4",
		scene.contains("int(shape.get(\"exec_flags\", 0)) == 4"))
	var attack_start := scene.find("func _attack(attacker: Dictionary, target: Dictionary)")
	var counter_start := scene.find("\nfunc _play_reaction_attack", attack_start)
	var attack_block := scene.substr(attack_start, counter_start - attack_start) \
		if attack_start >= 0 and counter_start > attack_start else ""
	_check("basic_attack_uses_resolved_attack_count",
		attack_block.contains("BattleRules.attack_count(attacker)"))
	_check("basic_attack_plays_one_animation_per_hit",
		attack_block.contains("for hit_index in hits")
			and attack_block.contains("await _play_attack_anim(attacker, target"))
	_check("basic_attack_waits_for_melee_counter",
		attack_block.contains(
			"await _play_reaction_attack(target, attacker, counter, generation)"))
	_check("skill_damage_uses_single_count_context",
		scene.contains("skill_attack_context[\"attack_count_override\"] = 1"))
	_check("attack_count_bonus_adds_to_basic_attack",
		BattleRules.attack_count({
			"character": {"passive_atk_count": 2},
		}), 3)
	_check("skill_count_override_ignores_combo_bonus",
		BattleRules.attack_count({
			"attack_count_override": 1,
			"atk_count": 4,
			"character": {"passive_atk_count": 3},
		}), 1)

	# ---- 4. 多段命中：SKILL_EXTRA_HITS 必须与 4458B0 的 local_3e 一致 ----
	# 原版 local_3e：0x32(50)=2、0x51(81)=3、0x7E(126)=4、其余=1
	_check("extra_hits_50_is_2", int(BattleRules.SKILL_EXTRA_HITS.get(50, 1)), 2)
	_check("extra_hits_81_is_3", int(BattleRules.SKILL_EXTRA_HITS.get(81, 1)), 3)
	_check("extra_hits_126_is_4", int(BattleRules.SKILL_EXTRA_HITS.get(126, 1)), 4)
	_check("other_skills_single_hit", int(BattleRules.SKILL_EXTRA_HITS.get(113, 1)), 1)
	_check("table_size_is_3", BattleRules.SKILL_EXTRA_HITS.size(), 3)

	# ---- 5. 每次命中独立掷骰：同一 rng 连续两次结果应不同步 ----
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var caster := {"atk": 500, "status": 0, "status_source_slot": 0}
	var target := {"hp": 3000, "max_hp": 3000, "def": 20, "status": 0,
		"physical_resist": 0, "reaction_trigger": 0}
	var before := rng.state_value()
	var _d1 := BattleRules.combo_damage(caster, target, 50, 1, rng)
	var mid := rng.state_value()
	_check("combo_consumes_rng", mid != before)
	var _d2 := BattleRules.combo_damage(caster, target, 50, 1, rng)
	var after := rng.state_value()
	_check("combo_consumes_rng_twice", after != mid)

	# ---- 5. 三种连击技的 TKKon 不混淆 ----
	_check("kon51_is_1200", int(_kon(51).get("hp_damage", -1)), 1200)
	_check("kon50_is_2130", int(_kon(50).get("hp_damage", -1)), 2130)
	_check("kon590_is_2050", int(_kon(590).get("hp_damage", -1)), 2050)

func _test_runtime_attack_sequence() -> void:
	const SAVE_ROOT := "/tmp/sanguo-codex-validation-20261207/a06-combo"
	OS.set_environment("SANGUO_SAVE_ROOT", SAVE_ROOT)
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	DirAccess.make_dir_recursive_absolute(SAVE_ROOT)
	GameState.save_root = SAVE_ROOT
	Weather.save_dir = SAVE_ROOT
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	GameState.add_item(8044, 1)
	GameState.equip_item(0, 8044, 0)

	var main := MAIN.instantiate()
	add_child(main)
	for _frame in 8:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	if map != null:
		map.set_process(false)
	var battle: BattleScene = main.battle_ui
	var battle_ready := battle != null and battle._setup_battle(101)
	_check("runtime_battle_fixture_starts", battle_ready)
	if not battle_ready:
		main.queue_free()
		return
	battle.show()
	battle.black_fade.hide()
	battle.set_process(true)

	var attacker: Dictionary = {}
	for unit: Dictionary in battle.allies:
		if int(unit.get("id", -1)) == 0:
			attacker = unit
			break
	var target: Dictionary = battle.enemies[0] if not battle.enemies.is_empty() else {}
	_check("runtime_player_and_enemy_exist", not attacker.is_empty() and not target.is_empty())
	if attacker.is_empty() or target.is_empty():
		battle._cleanup()
		main.queue_free()
		return

	var normal_action := battle._prepare_attack_action(attacker)
	var combo_kon := GameData.skill_kon(int(attacker.get("warpc_id", 0)), 50)
	var combo_action := battle._prepare_attack_action(attacker, 50)
	var expected_combo_action := normal_action
	if int(combo_kon.get("tkact_id", -1)) >= 0:
		expected_combo_action = GameData.skill_anim(int(attacker.get("warpc_id", 0)), 50)
	var expected_tkact := int(expected_combo_action.get("tkact", -1))
	_check("equipped_weapon_action_is_available", not normal_action.is_empty())
	_check("combo_skill_uses_its_expected_action",
		int(combo_action.get("tkact", -2)) == expected_tkact)
	attacker["cell"] = Vector2i(10, 10)
	target["cell"] = Vector2i(11, 10)
	battle._update_occupied()
	battle._play_attack_anim(attacker, target, 50)
	var observed_skill_actions: Array[int] = []
	for _frame in 900:
		await get_tree().process_frame
		if bool(attacker.get("action_active", false)):
			var action: Dictionary = attacker.get("action_record", {})
			if not action.is_empty():
				observed_skill_actions.append(int(action.get("tkact", -1)))
		elif not observed_skill_actions.is_empty():
			break
	var skill_action_consistent := not observed_skill_actions.is_empty()
	for tkact_id in observed_skill_actions:
		skill_action_consistent = skill_action_consistent and tkact_id == expected_tkact
	_check("combo_skill_animation_keeps_one_action_throughout",
		skill_action_consistent)

	attacker["atk"] = 1000
	attacker["hit"] = 100000
	attacker["def"] = 0
	attacker["hp"] = 1000000
	attacker["max_hp"] = 1000000
	attacker["atk_count"] = 2
	target["atk"] = 1000
	target["hit"] = 100000
	target["def"] = 0
	target["eva"] = 0
	target["hp"] = 1000000
	target["max_hp"] = 1000000
	target["character"] = {
		"skill_slots": [-1, -1, 303, -1, -1, -1],
		"passives": [],
	}
	var counter_skill := GameData.skill(303)
	var original_counter_chance := int(counter_skill.get("trigger_prob", 0))
	counter_skill["trigger_prob"] = 100
	_check("runtime_counter_chance_is_forced",
		BattleRules.passive_chance(target, "melee_counter") == 100)

	_watch_attacker = attacker
	_watch_target = target
	_watch_attacker_hp = int(attacker["hp"])
	_watch_target_hp = int(target["hp"])
	_observed_damage_order.clear()
	battle._rng.reseed(20261207)
	await battle._attack(attacker, target)
	_watch_attacker = {}
	_watch_target = {}
	counter_skill["trigger_prob"] = original_counter_chance
	_check("runtime_two_hits_each_receive_a_counter",
		_observed_damage_order == ["target", "attacker", "target", "attacker"])
	_check("runtime_attack_and_counters_all_deal_damage",
		int(attacker["hp"]) < 1000000 and int(target["hp"]) < 1000000)

	battle._cleanup()
	main.queue_free()
	for _frame in 4:
		await get_tree().process_frame

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
