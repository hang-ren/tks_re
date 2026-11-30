extends Node

## BUG-085：普通攻击数量与射程复用。
## 原版 4359A4 的 AI 评分对普通攻击走 43D53C（按 TKKon.exec_mode 标格），
## 与玩家 447DAC case 2000 使用同一份武器射程；六类武器的 TKKon
## target_param 均为 0，普通攻击只结算单体一次伤害。
## 用真实 Main.tscn + 真实 BattleScene 校验：
##   数据层：六类武器普通攻击 aoe_radius=0
##   AI：曲射单位在 3 格外直接出手，不再先走到贴身
##   AI：近战单位仍会移动到可攻击位置
##   玩家：从主菜单选攻击，弓可选远处敌人，刀无法选中射程外敌人

const MAIN := preload("res://app/main/Main.tscn")
const DEFAULT_SAVE_ROOT := "/tmp/bug085_ai_range_saves"

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = DEFAULT_SAVE_ROOT
	if save_root.contains("/full_story_20261117/"):
		push_error("bug085 probe refuses the story run saves")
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
	_battle.black_fade.hide()
	_battle.active = _battle.allies[0]
	_battle._state = "menu"

	var hero: Dictionary = _battle.allies[0]
	var enemy: Dictionary = _battle.enemies[0]

	# --- 数据层：六类武器普通攻击都是单体（target_param=0 → aoe_radius=0）
	for weapon in [8044, 8012, 8024, 8067, 8008, 8049]:
		_equip_weapon(hero, int(weapon))
		var kon_index := _battle._attack_kon_index(hero)
		var shape := GameData.skill_catalog.kon_shape(GameData.tkkon_records[kon_index])
		_check(int(shape.get("aoe_radius", 0)) == 0 and not bool(shape.get("whole_field", false)),
			"武器 %d 普通攻击为单体（kon %d aoe=%d）" % [
				weapon, kon_index, int(shape.get("aoe_radius", 0))])

	# --- AI：曲射单位 3 格外直接攻击，不先移动
	var origin := _open_cell(6)
	var ranged_cell := _open_cell_at(origin, 3)
	_check(origin.x >= 0 and ranged_cell.x >= 0, "找到 3 格距离的合法格")
	if origin.x >= 0 and ranged_cell.x >= 0:
		_place(hero, origin)
		_place(enemy, ranged_cell)
		_prepare_attacker(enemy, 42)          # WarPC#42 → TKKon#94，射程 6
		var before_hp := int(hero["hp"])
		var before_cell: Vector2i = enemy["cell"]
		_battle.active = enemy
		_battle._rng.reseed(1)
		await _battle._ai_turn(enemy)
		_check(enemy["cell"] == before_cell,
			"AI 曲射单位在射程内原地出手，实际 %s → %s" % [before_cell, enemy["cell"]])
		_check(int(hero["hp"]) < before_hp,
			"AI 曲射单位在 3 格外造成伤害，HP %d → %d" % [before_hp, int(hero["hp"])])

	# --- AI：近战单位仍会移动到可攻击位置
	origin = _open_cell(6)
	ranged_cell = _open_cell_at(origin, 2)
	_check(origin.x >= 0 and ranged_cell.x >= 0, "找到 2 格距离的合法格")
	if origin.x >= 0 and ranged_cell.x >= 0:
		_place(hero, origin)
		_restore_hp(hero)
		_place(enemy, ranged_cell)
		_prepare_attacker(enemy, 111)         # WarPC#111 → TKKon#456，射程 1
		var melee_hp := int(hero["hp"])
		_battle.active = enemy
		_battle._rng.reseed(1)
		await _battle._ai_turn(enemy)
		_check(_battle._grid_dist(enemy["cell"], hero["cell"]) <= 1,
			"AI 近战单位移动到贴身，距离 %d" % _battle._grid_dist(enemy["cell"], hero["cell"]))
		_check(int(hero["hp"]) < melee_hp,
			"AI 近战单位贴身攻击造成伤害，HP %d → %d" % [melee_hp, int(hero["hp"])])

	# --- 玩家：主菜单选攻击，弓可攻击远处敌人
	_place(hero, origin)
	_restore_hp(hero)
	_place(enemy, ranged_cell)
	_prepare_attacker(enemy, 111)
	enemy["hp"] = 100000
	enemy["max_hp"] = 100000
	_equip_weapon(hero, 8022)                # 弓 equip_type=16 → TKKon#3，射程 6
	_battle.active = hero
	_battle._open_action_menu(hero)
	_battle._on_attack_pressed()
	_battle._rng.reseed(1)
	var enemy_hp := int(enemy["hp"])
	_check(_battle._is_pending_target(enemy),
		"弓的攻击选择包含远处敌人")
	await _battle._on_board_click(enemy["cell"])
	_check(int(enemy["hp"]) < enemy_hp,
		"弓通过攻击选择对远处敌人造成伤害，HP %d → %d" % [enemy_hp, int(enemy["hp"])])

	# --- 玩家：同位置换成刀（射程 1），攻击选择不包含该敌人
	enemy["hp"] = 100000
	enemy["max_hp"] = 100000
	_equip_weapon(hero, 8044)
	_battle.active = hero
	_battle._open_action_menu(hero)
	_battle._on_attack_pressed()
	enemy_hp = int(enemy["hp"])
	_check(not _battle._is_pending_target(enemy),
		"刀的攻击选择排除射程外敌人")
	await _battle._on_board_click(enemy["cell"])
	_check(int(enemy["hp"]) == enemy_hp, "刀未对 3 格外敌人结算伤害")

	_battle._cleanup()
	_battle.hide()
	_finish()

func _prepare_attacker(unit: Dictionary, warpc_id: int) -> void:
	unit["warpc_id"] = warpc_id
	unit["skills"] = []
	unit["character"] = {}
	unit["mp"] = 0
	unit["max_mp"] = 100
	unit["atk"] = 100
	unit["hit"] = 999
	unit["eva"] = 0
	unit["def"] = 1
	unit["alive"] = true
	unit["status"] = 0
	unit["battle_flags"] = 0
	unit["hp"] = 100000
	unit["max_hp"] = 100000

func _restore_hp(unit: Dictionary) -> void:
	unit["hp"] = 100000
	unit["max_hp"] = 100000
	unit["alive"] = true
	unit["hit"] = 999
	unit["eva"] = 0
	unit["def"] = 1

func _place(unit: Dictionary, cell: Vector2i) -> void:
	unit["cell"] = cell
	unit["node"].position = _battle.cell_to_px(cell.x, cell.y)
	_battle._update_occupied()

func _open_cell(min_y: int) -> Vector2i:
	for y in range(maxi(2, min_y), 30):
		for x in range(2, 30):
			var cell := Vector2i(x, y)
			if _battle._cell_walkable(cell) and _battle._unit_at(cell).is_empty():
				return cell
	return Vector2i(-1, -1)

func _open_cell_at(origin: Vector2i, distance: int) -> Vector2i:
	if origin.x < 0:
		return Vector2i(-1, -1)
	for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var cell: Vector2i = origin + step * distance
		var clear := true
		for i in range(1, distance + 1):
			var point: Vector2i = origin + step * i
			if not _battle._cell_walkable(point) or not _battle._unit_at(point).is_empty():
				clear = false
				break
		if clear:
			return cell
	return Vector2i(-1, -1)

func _equip_weapon(unit: Dictionary, item_id: int) -> void:
	GameState.add_item(item_id, 1)
	GameState.equip_item(int(unit["id"]), item_id, 0)
	var character: Dictionary = GameState.character(int(unit["id"]))
	character["passive_atk_count"] = 0
	unit["character"] = character
	unit["equipment"] = character.get("equipment", [])

func _check(condition: bool, description: String) -> void:
	_checks += 1
	print("BUG085_AI_RANGE ", "OK   " if condition else "FAIL ", description)
	if not condition:
		_errors += 1

func _finish() -> void:
	print("BUG085_AI_ATTACK_RANGE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
