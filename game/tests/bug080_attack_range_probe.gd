extends Node

## BUG-080：普通攻击射程应来自 WarPC[525] → TKKon.exec_mode，而不是固定 1。
## 用真实 Main.tscn + 真实 BattleScene 校验：
##   大漠金刀(equip_type=1 → TKKon#1, range 1) → 4 格正交、单体
##   弓(equip_type=16 → TKKon#3, range 6)      → 菱形 24 格、可跨距选目标
## 并在弓的情况下放一个 3 格外的敌人，确认它进入可选目标（旧实现会漏掉）。

const MAIN := preload("res://app/main/Main.tscn")
const DEFAULT_SAVE_ROOT := "/tmp/bug080_attack_range_saves"

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = DEFAULT_SAVE_ROOT
	if save_root.contains("/full_story_20261117/"):
		push_error("bug080 probe refuses the story run saves")
		get_tree().quit(2)
		return
	GameState.save_root = save_root
	DirAccess.make_dir_recursive_absolute(save_root)
	_run()

func _run() -> void:
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map := main.get("current_map") as MapScene
	_battle = main.get("battle_ui") as BattleScene
	_check(_battle != null, "real Main mounts BattleScene")
	if _battle == null:
		_finish()
		return
	if map != null:
		map.set_process(false)
	var ok := _battle._setup_battle(101)
	_check(ok, "battle 101 loads")
	if not ok:
		_finish()
		return
	_battle.show()
	_battle.set_process(false)
	_battle.black_fade.hide()
	_battle.active = _battle.allies[0]
	_battle._state = "menu"
	_battle._refresh_all_ui()

	# --- 数据层：WarPC[525] → TKKon 射程
	var hero: Dictionary = _battle.allies[0]
	var sword := 8044            # 大漠金刀 equip_type=1
	var bow := 8022              # 弓 equip_type=16
	_equip_weapon(hero, sword)
	var sword_range := _battle._attack_range(hero)
	_check(sword_range == 1, "大漠金刀(equip_type=1) 射程=1（单体），实际 %d" % sword_range)
	_equip_weapon(hero, bow)
	var bow_range := _battle._attack_range(hero)
	_check(bow_range == 6, "弓(equip_type=16) 射程=6（远程），实际 %d" % bow_range)
	# 非主角按各自 WarPC[525]
	for mate in _battle.allies:
		if int(mate.get("id", 0)) == 0:
			continue
		var r := _battle._attack_range(mate)
		var raw: Array = GameData.warpc(int(mate["warpc_id"])).get("_raw16", [])
		var kon_index := int(raw[525]) if raw.size() > 525 else 0
		var expect := 1
		if kon_index > 0:
			var shape := GameData.skill_catalog.kon_shape(GameData.tkkon_records[kon_index])
			expect = maxi(1, int(shape.get("range", 1)))
		_check(r == expect, "%s 射程=%d 与 WarPC[525]=%d 一致" % [mate["name"], r, kon_index])

	# --- 行为层：目标格数量与远距离敌人可选
	_equip_weapon(hero, bow)
	_battle.active = hero
	for enemy in _battle.enemies:
		enemy["cell"] = Vector2i(29, 29)
	_battle._update_occupied()
	hero["cell"] = Vector2i(10, 10)
	_battle._update_occupied()
	# 一个 3 格外的敌人：弓能选，刀不能
	var far_enemy: Dictionary = _battle.enemies[0]
	far_enemy["cell"] = Vector2i(13, 10)
	_battle._update_occupied()
	_battle._state = "menu"
	_battle._on_attack_pressed()
	var bow_cells := _battle.overlay.range_cells.size()
	var bow_targets := _battle._targets.size()
	# 曼哈顿距离 <= 6 的菱形：2*6*6 + 2*6 = 84 格（不含自身格）
	_check(bow_cells == 84, "弓的攻击格为菱形 84 格 (r=6)，实际 %d" % bow_cells)
	_check(bow_targets >= 1, "弓能选中 3 格外的敌人，目标数 %d" % bow_targets)
	_battle._state = "menu"
	_battle._targets = []
	_equip_weapon(hero, sword)
	_battle.active = hero
	_battle._state = "menu"
	_battle._on_attack_pressed()
	var sword_cells := _battle.overlay.range_cells.size()
	var sword_targets := _battle._targets.size()
	_check(sword_cells == 4, "大漠金刀的攻击格仍为正交 4 格，实际 %d" % sword_cells)
	_check(sword_targets == 0, "大漠金刀选不到 3 格外的敌人，目标数 %d" % sword_targets)
	_battle._on_cancel()
	_check(_battle._state == "menu" and _battle.overlay.targets.is_empty(),
		"无目标时可取消攻击并返回菜单")
	# 相邻敌人才可选
	far_enemy["cell"] = Vector2i(10, 11)
	_battle._update_occupied()
	_battle._state = "menu"
	_battle._on_attack_pressed()
	_check(_battle._targets.size() >= 1, "大漠金刀能选中相邻敌人")

	_battle._state = "busy"
	_battle.set_process(true)
	for weapon in [
		[8044, 1, [4]], [8012, 6, [5]], [8024, 5, [6]],
		[8067, 4, [4]], [8008, 3, [7]], [8049, 2, [4]],
	]:
		_equip_weapon(hero, int(weapon[0]))
		var action: Dictionary = await _battle._play_attack_anim(hero, far_enemy)
		_check(int(action.get("tkact", -1)) == int(weapon[1]),
			"武器 %d 播放 TKAct %d" % [weapon[0], weapon[1]])
		_check(GameData.action_event_frames(action) == weapon[2],
			"武器 %d 事件帧 %s，实际 %s" % [
				weapon[0], str(weapon[2]), str(GameData.action_event_frames(action))])
		for child in _battle.hud_root.get_children():
			if child is BattleFloatText:
				child.free()
		far_enemy["character"] = {}
		far_enemy["hp"] = 100000
		far_enemy["max_hp"] = 100000
		far_enemy["eva"] = 0
		far_enemy["def"] = 1
		hero["hit"] = 1000
		hero["atk"] = 100
		GameState.character(0)["passive_atk_count"] = 0
		var expected_rng := TksRandom.new(1234)
		var expected_damage := BattleRules.roll_damage(hero, far_enemy, 1.0, expected_rng)
		_battle._rng.reseed(1234)
		await _battle._attack(hero, far_enemy)
		# 伤害数字在缺陷 17 修复后走原版 FONT9696 通道（BattleDamageText），
		# 不再生成 BattleFloatText 标签；两种来源都要收，才能断言「飘字与伤害一致」。
		var damage_labels: Array[String] = []
		for child in _battle.hud_root.get_children():
			if child is BattleFloatText and child.text.begins_with("-"):
				damage_labels.append(child.text)
		var number_layer: Node = _battle.hud_root.get_node_or_null("BattleDamageText")
		if number_layer != null and number_layer.has_method("records"):
			for record: Dictionary in number_layer.records():
				if int(record.get("damage", 0)) < 0:
					damage_labels.append("miss")
				else:
					damage_labels.append("-%d" % int(record.get("damage", 0)))
		_check(expected_damage > 0 and int(far_enemy["hp"]) == 100000 - expected_damage,
			"武器 %d 普通攻击只结算一次伤害" % weapon[0])
		_check(damage_labels == ["-%d" % expected_damage],
			"武器 %d 飘字与伤害一致，实际 %s" % [weapon[0], str(damage_labels)])
	_battle.set_process(false)
	_battle._cleanup()
	_battle.hide()
	await _weapon_save_roundtrip(main, 3, false)
	await _weapon_save_roundtrip(main, 4, true)
	_finish()

func _weapon_save_roundtrip(main: Node, slot: int, native_only: bool) -> void:
	GameState.add_item(8049, 1)
	_check(GameState.equip_item(0, 8049, 0), "装备大刀用于存档 %d" % slot)
	_check(GameState.save_game(slot), "保存武器槽 %d" % slot)
	GameState.add_item(8044, 1)
	GameState.equip_item(0, 8044, 0)
	if native_only:
		var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(GameState.save_path(slot)))
		_check(error == OK, "原生存档回退 %d" % slot)
	main._on_title_load(slot)
	var map := main.get("current_map") as MapScene
	map._abort_scripts_and_walks()
	map.set_process(false)
	_check(int(GameState.character(0).get("equipment", [0])[0]) == 8049,
		"读档 %d 恢复大刀" % slot)
	var ok := _battle._setup_battle(101)
	_check(ok, "读档 %d 重新进入战斗" % slot)
	if not ok:
		return
	_battle.show()
	_battle._state = "busy"
	_battle.set_process(true)
	var hero: Dictionary = _battle.allies[0]
	var action: Dictionary = await _battle._play_attack_anim(hero, _battle.enemies[0])
	_check(int(action.get("tkact", -1)) == 2, "读档 %d 使用大刀动作" % slot)
	_battle.set_process(false)
	_battle._cleanup()
	_battle.hide()

func _equip_weapon(unit: Dictionary, item_id: int) -> void:
	GameState.add_item(item_id, 1)
	var character: Dictionary = GameState.character(int(unit["id"]))
	GameState.equip_item(int(unit["id"]), item_id, 0)
	character = GameState.character(int(unit["id"]))
	unit["character"] = character
	unit["equipment"] = character.get("equipment", [])

func _check(condition: bool, description: String) -> void:
	_checks += 1
	print("BUG080_RANGE ", "OK   " if condition else "FAIL ", description)
	if not condition:
		_errors += 1

func _finish() -> void:
	print("BUG080_ATTACK_RANGE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
