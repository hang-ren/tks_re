class_name BattleScene
extends Control

## 一场战斗的流程编排：持有参战单位与输入状态，调用规则/决策/奖励，驱动子场景。
## BattleScene.tscn 持有固定节点树；复刻的公式、映射与播放顺序保持原样。

signal finished(result: int)
signal _unit_turn_done

const BATTLE_UNIT_SCENE: PackedScene = preload("res://features/battle/BattleUnit.tscn")
const UNIT_HUD_SCENE: PackedScene = preload("res://features/battle/components/BattleUnitHud.tscn")
const FLOAT_TEXT_SCENE: PackedScene = preload("res://features/battle/components/BattleFloatText.tscn")
const BATTLE_FONT: Font = preload("res://features/battle/BattleFont.tres")

const GOLD := Color(0.95, 0.84, 0.56)
const TEXT_COLOR := Color(0.93, 0.9, 0.83)
const DIM_TEXT := Color(0.72, 0.69, 0.62)
const RED := Color(0.9, 0.45, 0.4)
const GREEN := Color(0.52, 0.85, 0.55)
const BLUE := Color(0.55, 0.72, 0.95)
const SUMMON_BY_SKILL := {
	222: [58],           # 虎威震南天 → 祝融夫人
	251: [96, 98],       # 闪闪生光 → 大鹏金翅鸟 / 五爪金龙
	224: [104], 225: [100], 226: [93], 227: [99],
	228: [102], 229: [101], 230: [98], 231: [96],
}

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const ACTION_TICK_SECONDS := 0.06
## 原版战场画布就是整屏 640×480：左上信息面板是覆盖在战场之上的 HUD，
## 角色可以走到面板底下（见 refs/screens/bili1.jpg 中敌人被面板遮住上半身）。
const BOARD_AREA := Rect2(0, 0, 640, 480)

static var _manifests: Dictionary = {}

var battle_id := -1
var battle_data: Dictionary = {}
var map_id := -1
var grid: Array = []
var map_width := 1280
var map_height := 960
var turn_limit := 0

@onready var navigation: BattleNavigation = %Navigation
@onready var stage: Node2D = %Stage
@onready var background: Sprite2D = %Background
@onready var overlay: BattleBoardOverlay = %BoardOverlay
@onready var unit_layer: Node2D = %Units
@onready var hud_root: Control = %Hud
@onready var black_fade: ColorRect = %BlackFade

@onready var battle_hud: BattleHud = %BattleHud
var hint_label: Label:
	get:
		return battle_hud.hint_label
@onready var cmd_root: BattleCommandMenu = %CommandMenu
@onready var popup_panel: BattleChoicePopup = %ChoicePopup
@onready var intro: BattleIntro = %BattleIntro
@onready var result_root: BattleResultPanel = %ResultPanel
var _popup_kind: StringName = &""

var units: Array = []
var allies: Array = []
var enemies: Array = []
var active: Dictionary = {}
var _occupied: Dictionary = {}

var _font: Font = BATTLE_FONT
var _stage_scale := 1.0
var _state := "idle"
var _turn_serial := 0
var _round := 1
var _reachable: Dictionary = {}
var _targets: Array = []
var _pending_skill: Dictionary = {}
var _pending_item := -1
var _moved := false
var _fleeing := false
var _auto_mode := false
var _debug_auto := false
var _debug_autoplay := false
var _rng := RandomNumberGenerator.new()
var _rewards := BattleRewards.new()
var _ally_anchor := Vector2.ZERO
var _enemy_anchor := Vector2.ZERO

var _battle_log: Array = []
var _battle_bgm := -1
var _weather_state := 0
## 陷阱格（skill 4-9）、障碍格（skill 197）、已揭示的宝物格（skill 240）
var _trap_cells: Array = []
var _obstacle_cells: Array = []
var _treasure_revealed := false
var _extra_move_pending := false
## 原版 Block B 0x163E 杀敌数：本场击杀累计
var _kills := 0
var _debug_speed := 1.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_auto_mode = OS.get_environment("SANGUO_AUTO") == "1"
	_debug_auto = OS.get_environment("SANGUO_BATTLE_AUTO") == "1"
	_debug_autoplay = OS.get_environment("SANGUO_BATTLE_AUTOPLAY") == "1"
	var env_speed := OS.get_environment("SANGUO_BATTLE_SPEED")
	if env_speed.is_valid_float():
		_debug_speed = clampf(float(env_speed), 1.0, 500.0)
	_configure_views()
	hide()

func _wm_texture(block: int, frame: int) -> Texture2D:
	var manifest := _manifest("wm")
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	return Assets.load_texture("jvg/wm/" + String(frames[frame].get("png", "")))

func _configure_views() -> void:
	battle_hud.configure(_font, _wm_texture, _portrait_texture)

	cmd_root.configure(_font)
	cmd_root.command_selected.connect(_on_command_selected)

	popup_panel.configure(_font)
	popup_panel.entry_selected.connect(_on_popup_entry_selected)
	popup_panel.back_requested.connect(_back_to_menu)

	result_root.configure(_font)

func open(id: int) -> int:
	if visible:
		return -1
	if not _setup_battle(id):
		print("[battle] cannot start battle ", id, " - auto win")
		_cleanup()
		return 1
	_start_speed_scale()
	black_fade.modulate.a = 1.0
	black_fade.visible = true
	show()
	_state = "busy"
	_play_battle_bgm()
	_refresh_all_ui()
	await _fade_to(0.0, 0.25)
	await _show_intro()
	var result: int = await _battle_loop()
	_record_round_flag()
	_record_battle_stats(result)
	await _show_result(result)
	await _fade_to(1.0, 0.3)
	_end_speed_scale()
	hide()
	_cleanup()
	finished.emit(result)
	return result

## 原版 0x43CD89..0x43CE20：战斗收尾时把「本场经过的回合数」写进 flags[354]
## （word_756344，与存档 Block A 0x82C 的 map_timer 共址）。
## 公式：回合数 = (行动计数 0x9D6C80 + 每回合行动数 0x9D6C82/2) / 每回合行动数。
## 剧情要用它：干天鼎 DEFINE 98959360 的 CheckFlag(354,10,-2/1) 决定董卓是否变身。
func _record_round_flag() -> void:
	var actions := _turn_serial
	var per_round := maxi(1, allies.size() + enemies.size())
	var rounds := int((actions + per_round / 2) / per_round)
	# 调试用：剧情分支（干天鼎「十回合内/后」）需要另一条回合数才能验证，
	# 但本作战斗十几回合就能打完，没法自然凑到 10 回合以上。
	var override := OS.get_environment("SANGUO_ROUNDS")
	if override.is_valid_int() and int(override) > 0:
		rounds = int(override)
	GameState.set_flag(354, rounds)
	print("[battle] rounds=", rounds, " actions=", actions, " per_round=", per_round, " flag354=", GameState.get_flag(354))

## 原版 Block B 战绩字段：胜场 0x163A、败场 0x163C、杀敌 0x163E。
## 菜单「团队」页按 win/loss/kill 三项显示。
func _record_battle_stats(result: int) -> void:
	if result == 1:
		GameState.add_counter(GameState.COUNTER_WINS, 1)
	else:
		GameState.add_counter(GameState.COUNTER_LOSSES, 1)
	GameState.add_counter(GameState.COUNTER_KILLS, _kills)

func _setup_battle(id: int) -> bool:
	_cleanup()
	battle_id = id
	battle_data = GameData.battle(id)
	if battle_data.is_empty():
		return false
	map_id = int(battle_data.get("map_id", -1))
	var wd: Dictionary = GameData.warway(map_id)
	grid = wd.get("grid", [])
	if grid.size() < 1024:
		grid = []
		for i in 1024:
			grid.append(0)
		for y in 32:
			for x in 32:
				if x < 2 or y < 2 or x > 29 or y > 29:
					grid[y * 32 + x] = 255
	turn_limit = int(battle_data.get("battle_turn_limit", 0))
	_rewards.reset()
	_trap_cells.clear()
	_obstacle_cells.clear()
	_treasure_revealed = false
	_weather_state = 0
	_kills = 0
	_battle_log.clear()
	_round = 1
	_turn_serial = 0

	_compute_auto_anchors()
	_configure_background()
	_create_units()
	if enemies.is_empty():
		print("[battle] battle ", id, " has no enemies")
		return false
	if OS.get_environment("SANGUO_BATTLE_MELEE") == "1":
		_move_enemies_to_melee()
	_layout_board()
	_state = "busy"
	battle_hud.refresh_party(active, units)
	battle_hud.refresh_active(active)
	_refresh_unit_huds()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		for unit in units:
			print("[battle] ", "ally " if bool(unit["ally"]) else "enemy ", unit["name"], " cell=", unit["cell"])
	return true

func _configure_background() -> void:
	background.texture = null
	background.visible = false
	var info := GameData.battle_map_info(map_id)
	if info.is_empty():
		return
	map_width = int(info.get("width", 1280))
	map_height = int(info.get("height", 960))
	var image_name := String(info.get("image", ""))
	if image_name.is_empty():
		return
	var texture := Assets.load_texture("grp/wsc/" + image_name)
	if texture == null:
		return
	background.texture = texture
	background.visible = true
	var tex_size := Vector2(texture.get_width(), texture.get_height())
	var cover := maxf(640.0 / tex_size.x, 480.0 / tex_size.y)
	background.scale = Vector2(cover, cover)
	background.position = ((Vector2(640, 480) - tex_size * cover) * 0.5).round()

func _create_units() -> void:
	var ally_xy: Array = battle_data.get("ally_xy", [])
	var enemy_xy: Array = battle_data.get("enemy_xy", [])
	var party: Array = GameState.party
	var party_size := mini(party.size(), 6)
	for i in party_size:
		var character_id := int(party[i])
		var unit := _make_party_unit(character_id, i)
		var cell := _resolve_place_req(ally_xy, i)
		if not _can_place(cell):
			cell = _auto_ally_cell(i)
		allies.append(unit)
		units.append(unit)
		_place_unit(unit, cell, 3)
	if allies.is_empty():
		var hero := _make_party_unit(0, 0)
		allies.append(hero)
		units.append(hero)
		_place_unit(hero, _auto_ally_cell(0), 3)

	var enemy_ids: Array = battle_data.get("enemy_ids", [])
	var enemy_levels: Array = battle_data.get("enemy_lv", [])
	var enemy_powers: Array = battle_data.get("enemy_power", [])
	var level_ranges: Array = battle_data.get("enemy_lv_range", [])
	var delays: Array = battle_data.get("enemy_delay", [])
	var valid_enemy_indices: Array = []
	for i in enemy_ids.size():
		if int(enemy_ids[i]) > 0:
			valid_enemy_indices.append(i)
	var enemy_count := mini(valid_enemy_indices.size(), 18)
	if OS.get_environment("SANGUO_BATTLE_COUNT") != "":
		enemy_count = clampi(int(OS.get_environment("SANGUO_BATTLE_COUNT")), 1, enemy_count)
	for placed in enemy_count:
		var i := int(valid_enemy_indices[placed])
		var enemy_id := int(enemy_ids[i])
		var level := 1
		if i < enemy_levels.size() and int(enemy_levels[i]) > 0:
			level = int(enemy_levels[i])
		else:
			var lo := 1
			var hi := 1
			if i * 2 + 1 < level_ranges.size():
				lo = int(level_ranges[i * 2])
				hi = int(level_ranges[i * 2 + 1])
				if hi < lo:
					var swap := lo
					lo = hi
					hi = swap
			level = _rng.randi_range(maxi(1, lo), maxi(1, hi))
		if OS.get_environment("SANGUO_BATTLE_LEVEL") != "":
			level = maxi(1, int(OS.get_environment("SANGUO_BATTLE_LEVEL")))
		var power := int(enemy_powers[i]) if i < enemy_powers.size() else 0
		var unit := _make_enemy_unit(enemy_id, level, placed, int(delays[i]) if i < delays.size() else 0, power)
		# 430F02：旧导出键enemy_lv实际写入阵营9DF761，不是WarPC等级。
		unit["battle_faction"] = int(enemy_levels[i]) & 0xff if i < enemy_levels.size() else 0
		var cell := _resolve_place_req(enemy_xy, i)
		if not _can_place(cell):
			cell = _auto_enemy_cell(placed)
		enemies.append(unit)
		units.append(unit)
		_place_unit(unit, cell, 1)

func _move_enemies_to_melee() -> void:
	if allies.is_empty():
		return
	var origin: Vector2i = allies[0]["cell"]
	var offsets := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for i in enemies.size():
		var foe: Dictionary = enemies[i]
		for offset in offsets:
			var cell: Vector2i = origin + offset
			if _can_place(cell):
				_place_unit(foe, cell, 1)
				break

func _make_party_unit(character_id: int, slot: int) -> Dictionary:
	var character: Dictionary = GameState.character(character_id)
	var record := GameData.warpc(character_id)
	var name := GameState.player_name if character_id == 0 else GameData.character_name(character_id)
	var level := int(character.get("level", 1))
	var block := int(character_id) + 6
	var attack_block := block
	if character_id == 0:
		# 主角的 WarPC[525] 恒为 0，原版回落到 word_9D6C84（按武器类型的 1~6 块）
		block = _hero_weapon_block(character)
		attack_block = block
	else:
		var anim := GameData.attack_anim(character_id)
		if not anim.is_empty():
			attack_block = int(anim.get("block", block))
	var unit := {
		"ally": true,
		"battle_faction": 100,
		"id": character_id,
		"warpc_id": character_id,
		"slot": slot,
		"name": name,
		"level": level,
		"enemy_power": 0,
		"hp": maxi(1, int(character.get("hp", 1))),
		"max_hp": maxi(1, int(character.get("max_hp", 1))),
		"mp": maxi(0, int(character.get("mp", 0))),
		"max_mp": maxi(0, int(character.get("max_mp", 0))),
		"atk": maxi(1, int(character.get("atk", 1))),
		"def": maxi(1, int(character.get("def", 1))),
		"hit": maxi(1, int(character.get("hit", 1))),
		"eva": maxi(1, int(character.get("eva", 1))),
		"spd": maxi(10, int(character.get("spd", 10))),
		"luk": maxi(1, int(character.get("luk", 1))),
		"mov": clampi(int(character.get("mov", 2)), 1, 10),
		"cell": Vector2i(-1, -1),
		"facing": 3,
		"anim_group": 3,
		"anim_kind": "idle",
		"action_active": false,
		"action_record": {},
		"action_frame": 0,
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": character,
		"portrait": int(record.get("portrait", 0)),
		"skills": _unit_skills(character),
		"magic_def": int(character.get("magic_def", 0)),
		"immunity": int(character.get("immunity", 0)),
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": 0,
		"jp_reward": 0,
		"gold_reward": 0,
		"drops": [],
	}
	unit["next_time"] = BattleRules.action_interval(unit) * (0.9 + slot * 0.07)
	unit["node"] = _make_unit_node(unit)
	return unit

func _unit_skills(character: Dictionary) -> Array:
	var result: Array = []
	for skill_id in character.get("skills", []):
		var id := int(skill_id)
		if id == 98 or id == 99 or id == 0:
			continue
		var record := GameData.skill(id)
		if record.is_empty():
			continue
		result.append(id)
	return result

# Aa.jvg 与 Awt/Awk 的块编号体系不同，块号取自 WarPC[525] -> TKKon -> TKAct。

func _hero_weapon_block(character: Dictionary) -> int:
	var weapon_type := 0
	var equipment: Array = character.get("equipment", [])
	if not equipment.is_empty() and int(equipment[0]) > 0:
		weapon_type = int(GameData.item(int(equipment[0])).get("equip_type", 0))
	match weapon_type:
		1:
			return 1
		2:
			return 6
		4:
			return 5
		8:
			return 4
		16:
			return 3
		32:
			return 2
		_:
			return 1

func _make_enemy_unit(enemy_id: int, level: int, slot: int, delay: int, power: int = 0) -> Dictionary:
	var warpc_id := enemy_id + 35
	var record := GameData.warpc(warpc_id)
	var stats := BattleRules.scaled_enemy_stats(record, level)
	var name := GameData.character_name(warpc_id)
	if name == "？？？":
		name = "敌军"
	var block := warpc_id + 12
	var attack_block := block
	if warpc_id == 36:
		attack_block = _hero_weapon_block(GameState.character(0)) + 42
	else:
		var anim := GameData.attack_anim(warpc_id)
		if not anim.is_empty():
			attack_block = int(anim.get("block", block))
	var drops: Array = []
	for key in ["drop_item0", "drop_item1", "drop_item2"]:
		drops.append(int(record.get(key, 0)))
	var unit := {
		"ally": false,
		"battle_faction": 0,
		"id": enemy_id,
		"warpc_id": warpc_id,
		"slot": slot,
		"name": name,
		"level": level,
		# 原版 4307CC：WarData+58 的原始字节，不是人物等级。
		"enemy_power": power & 0xff,
		"hp": stats["hp"],
		"max_hp": stats["hp"],
		"mp": stats["mp"],
		"max_mp": stats["mp"],
		"atk": stats["atk"],
		"def": stats["def"],
		"hit": stats["hit"],
		"eva": stats["eva"],
		"spd": stats["spd"],
		"luk": stats["luk"],
		"mov": stats["mov"],
		"cell": Vector2i(-1, -1),
		"facing": 1,
		"anim_group": 1,
		"anim_kind": "idle",
		"action_active": false,
		"action_record": {},
		"action_frame": 0,
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": {},
		"portrait": int(record.get("portrait", 0)),
		"skills": GameData.unit_skills(warpc_id),
		"magic_def": int(record.get("magic_def", 0)),
		"immunity": 0,
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": int(record.get("jp_reward", 0)),
		"jp_reward": int(record.get("jp_reward", 0)),
		"gold_reward": int(record.get("gold_reward", 0)),
		"drops": drops,
	}
	unit["next_time"] = BattleRules.action_interval(unit) * (1.0 + slot * 0.05) + delay * 0.04
	unit["node"] = _make_unit_node(unit)
	return unit

## 战场上的一名单位现在是**场景**（BattleUnit.tscn）：精灵与头顶 HUD 归它自己管，
## 不再由 BattleScene 现搓 Node2D + Sprite2D 再用字典键名互指。
func _make_unit_node(unit: Dictionary) -> Node2D:
	var node := BATTLE_UNIT_SCENE.instantiate() as BattleUnit
	node.name = "Unit%d_%d" % [unit["slot"], randi() % 10000]
	unit_layer.add_child(node)
	unit["node"] = node
	unit["sprite"] = node.sprite
	return node

func _place_unit(unit: Dictionary, cell: Vector2i, facing: int) -> void:
	unit["cell"] = cell
	unit["facing"] = facing
	unit["anim_group"] = facing
	unit["node"].position = cell_to_px(cell.x, cell.y)
	unit["node"].z_index = (cell.x + cell.y) * 10 + 20
	_update_occupied()
	_set_unit_frame(unit, true)
	_create_unit_hud(unit)

func _can_place(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= 32 or cell.y >= 32:
		return false
	if not _cell_walkable(cell):
		return false
	return not _cell_occupied(cell)

## 原版 sub_431428：WarWay 中值为 1..5 的格是“放置区”。
## WarData 的 ally_xy/enemy_xy 用 -m 表示“投放到区域类型 m 的随机空格”，
## 正值表示固定坐标，0 表示不使用该槽。
func _place_candidates(region: int) -> Array:
	var result: Array = []
	for y in 32:
		for x in 32:
			var index := y * 32 + x
			if index >= grid.size():
				continue
			if int(grid[index]) != region:
				continue
			var cell := Vector2i(x, y)
			if _cell_occupied(cell):
				continue
			result.append(cell)
	return result

func _req_cell(values: Array, slot: int) -> Vector2i:
	if slot * 2 + 1 >= values.size():
		return Vector2i(-1, -1)
	return Vector2i(int(values[slot * 2]), int(values[slot * 2 + 1]))

func _resolve_place_req(values: Array, slot: int) -> Vector2i:
	var req := _req_cell(values, slot)
	if req.x > 0 and req.y > 0 and not _cell_occupied(req) and _cell_walkable(req):
		return req
	if req.x < 0 and req.x >= -5:
		var candidates := _place_candidates(-int(req.x))
		if not candidates.is_empty():
			return candidates[randi() % candidates.size()]
	return Vector2i(-1, -1)

func _auto_ally_cell(slot: int) -> Vector2i:
	return _auto_cell_near(_ally_anchor, slot, true)

func _auto_enemy_cell(slot: int) -> Vector2i:
	return _auto_cell_near(_enemy_anchor, slot, false)

func _auto_cell_near(anchor: Vector2, slot: int, ally: bool) -> Vector2i:
	var column := slot % 3
	var row := slot / 3
	var target := anchor + Vector2(column * 62, row * 54)
	if not ally:
		target.x = anchor.x - column * 62
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for require_gap in ([true, false] if not ally else [false]):
		best = Vector2i(-1, -1)
		best_dist = INF
		for y in 32:
			for x in 32:
				var cell := Vector2i(x, y)
				if not _can_place(cell):
					continue
				if require_gap and _nearest_unit_gap(cell) < 2:
					continue
				var dist := cell_to_px(x, y).distance_squared_to(target)
				if dist < best_dist:
					best_dist = dist
					best = cell
		if best.x >= 0:
			break
	if best.x >= 0:
		return best
	return Vector2i(8, 15) if ally else Vector2i(22, 15)

func _compute_auto_anchors() -> void:
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for y in 32:
		for x in 32:
			if int(grid[y * 32 + x]) == 255:
				continue
			var p := cell_to_px(x, y)
			min_v = Vector2(minf(min_v.x, p.x), minf(min_v.y, p.y))
			max_v = Vector2(maxf(max_v.x, p.x), maxf(max_v.y, p.y))
	if min_v.x == INF:
		min_v = Vector2(359, 365)
		max_v = Vector2(700, 620)
	var center := (min_v + max_v) * 0.5
	var half_w := (max_v.x - min_v.x) * 0.5
	var drop := (max_v.y - min_v.y) * 0.08
	_ally_anchor = Vector2(center.x - half_w * 0.42, center.y + drop)
	_enemy_anchor = Vector2(center.x + half_w * 0.42, center.y + drop)

func _cell_walkable(cell: Vector2i) -> bool:
	if cell.x < 2 or cell.y < 2 or cell.x > 29 or cell.y > 29:
		return false
	if _obstacle_cells.has(cell):
		return false
	var index := cell.y * 32 + cell.x
	if index >= 0 and index < grid.size() and int(grid[index]) == 255:
		return false
	return true

func _cell_occupied(cell: Vector2i) -> bool:
	return _occupied.has(cell)

func _nearest_unit_gap(cell: Vector2i) -> int:
	var nearest := 99
	for occupied_cell in _occupied.keys():
		var other: Vector2i = occupied_cell
		nearest = mini(nearest, maxi(absi(cell.x - other.x), absi(cell.y - other.y)))
	return nearest

func _distance_field(origin: Vector2i) -> Dictionary:
	navigation.configure(grid, _obstacle_cells)
	return navigation.distance_field(origin)

func _update_occupied() -> void:
	_occupied.clear()
	for unit in units:
		if bool(unit["alive"]):
			_occupied[unit["cell"]] = unit

func _layout_board() -> void:
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for unit in units:
		var cell: Vector2i = unit["cell"]
		var p := cell_to_px(cell.x, cell.y)
		min_v = Vector2(minf(min_v.x, p.x), minf(min_v.y, p.y))
		max_v = Vector2(maxf(max_v.x, p.x), maxf(max_v.y, p.y))
	if min_v.x == INF:
		min_v = Vector2(359, 365)
		max_v = Vector2(700, 600)
	var bounds := Rect2(min_v - Vector2(130, 100), max_v - min_v + Vector2(260, 200))
	if bounds.size.x < 1.0 or bounds.size.y < 1.0:
		bounds.size = Vector2(640, 480)
	_stage_scale = minf(BOARD_AREA.size.x / bounds.size.x, BOARD_AREA.size.y / bounds.size.y)
	_stage_scale = clampf(_stage_scale, 0.34, 1.0)
	stage.scale = Vector2(_stage_scale, _stage_scale)
	stage.position = (BOARD_AREA.position + (BOARD_AREA.size - bounds.size * _stage_scale) * 0.5 - bounds.position * _stage_scale).round()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] bounds=", bounds, " scale=", _stage_scale, " map=", map_id)

func cell_to_px(gx: int, gy: int) -> Vector2:
	return BattleBoardOverlay.cell_to_px(gx, gy)

func cell_center_px(gx: int, gy: int) -> Vector2:
	return cell_to_px(gx, gy) + Vector2(0, -28)

func cell_from_screen(pos: Vector2) -> Vector2i:
	var local := stage.get_global_transform().affine_inverse() * pos
	var a := local.x - 359.0
	var b := local.y - 365.0
	var u := a / 56.0
	var v := b / 28.0
	var gx := roundi(10.0 + (u + v) * 0.5)
	var gy := roundi(15.0 + (v - u) * 0.5)
	if gx < 0 or gy < 0 or gx >= 32 or gy >= 32:
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)

func _process(delta: float) -> void:
	if not visible:
		return
	for unit in units:
		if not bool(unit["alive"]):
			continue
		if bool(unit.get("action_active", false)):
			continue
		var kind := String(unit["anim_kind"])
		# 原版 43709C/Awk：待机每 2 tick 走一帧、一循环后停 3 tick；行走每 tick 一帧。
		var interval := 0.045
		if kind == "idle":
			interval = 0.12
		elif kind == "attack":
			interval = 0.065
		if float(unit.get("anim_hold", 0.0)) > 0.0:
			unit["anim_hold"] = maxf(0.0, float(unit["anim_hold"]) - delta)
			_set_unit_frame(unit, false)
			continue
		unit["anim_timer"] = float(unit["anim_timer"]) + delta
		while float(unit["anim_timer"]) >= interval:
			unit["anim_timer"] = float(unit["anim_timer"]) - interval
			unit["anim_frame"] = int(unit["anim_frame"]) + 1
			if kind == "idle":
				var idle_info := _block_info("Awt", int(unit["block_idle"]))
				var idle_per := int(idle_info.get("per_dir", 4)) if not idle_info.is_empty() else 4
				if int(unit["anim_frame"]) >= idle_per:
					unit["anim_frame"] = 0
					unit["anim_hold"] = 0.18
					break
		_set_unit_frame(unit, false)
	_refresh_unit_huds()

## Awk/Awt 每块按 4 个斜向分组：0=右上(背面) 1=右下(正面) 2=左下(正面) 3=左上(背面)。
## 依据：块内首帧与 Cha.JVG 同角色 8 方向逐像素比对（Awk0≈Cha dir2、Awk8≈dir4、
## Awk16≈dir6、Awk24≈dir8），且 f0==flip(f24)、f8==flip(f16) 证实左右互为镜像。
func _dir_group(delta: Vector2i) -> int:
	var sx := 56.0 * delta.x - 56.0 * delta.y
	var sy := 28.0 * delta.x + 28.0 * delta.y
	if sx > 0.0:
		return 1 if sy > 0.0 else 0
	if sx < 0.0:
		return 2 if sy > 0.0 else 3
	return 1 if sy > 0.0 else 0

## 面向换算：返回 -1 表示「同格/无位移」，调用方应保留原朝向而不是退化成背面。
## 等距投影下 tile 轴是屏幕斜向：delta(0,-1)→屏幕正上、delta(0,+1)→正下、
## delta(+1,0)→右下、delta(-1,0)→左上；_dir_group 的 0/3 组出背面、1/2 组出正面，
## 与 Awt/Aa 四组帧的头发占比一致（0、3 组可见头发约为 1、2 组的 2.3 倍）。
func _facing_toward(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var delta := to_cell - from_cell
	if delta == Vector2i.ZERO:
		return -1
	return _dir_group(delta)

static func _face_unit(unit: Dictionary, group: int) -> void:
	if group < 0:
		return
	unit["facing"] = group
	unit["anim_group"] = group

func _block_info(kind: String, block: int) -> Dictionary:
	var manifest := _manifest(kind)
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return {}
	var frames: Array = blocks[block].get("frames", [])
	if frames.is_empty():
		return {}
	return {"frames": frames, "per_dir": maxi(1, frames.size() / 4)}

static func _manifest(kind: String) -> Dictionary:
	if not _manifests.has(kind):
		_manifests[kind] = Assets.load_json("jvg/" + kind + "/manifest.json")
		if _manifests[kind] == null:
			_manifests[kind] = {"blocks": []}
	return _manifests[kind]

func _set_unit_frame(unit: Dictionary, force: bool) -> void:
	var sprite: Sprite2D = unit["sprite"]
	if sprite == null:
		return
	var kind := String(unit["anim_kind"])
	var block := int(unit["block_idle"])
	var jvg_kind := "Awt"
	if kind == "walk":
		block = int(unit["block_move"])
		jvg_kind = "Awk"
	elif kind == "attack":
		block = int(unit["block_attack"])
		jvg_kind = "Aa"
	var info := _block_info(jvg_kind, block)
	if info.is_empty() and kind != "idle":
		kind = "idle"
		jvg_kind = "Awt"
		info = _block_info(jvg_kind, int(unit["block_idle"]))
	if info.is_empty():
		return
	var frames: Array = info["frames"]
	var per_dir: int = int(info["per_dir"])
	var group := clampi(int(unit["anim_group"]), 0, 3)
	var local := int(unit["anim_frame"]) % per_dir
	var index := clampi(group * per_dir + local, 0, frames.size() - 1)
	if not force and index == int(unit["last_frame"]) and kind == String(unit.get("last_kind", kind)):
		return
	unit["last_frame"] = index
	unit["last_kind"] = kind
	var frame: Dictionary = frames[index]
	var png := String(frame.get("png", ""))
	if png.is_empty():
		return
	sprite.texture = Assets.load_texture("jvg/" + jvg_kind + "/" + png)
	sprite.position = Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0)))

func _action_layer_lookup(action: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for layer in action.get("layers", []):
		result[int(layer.get("slot", 0))] = layer
	return result

func _action_total_frames(action: Dictionary) -> int:
	var total := int(action.get("total_frames", 0))
	for layer in action.get("layers", []):
		var last_frame := int(layer.get("last_frame", -1))
		var delay := int(layer.get("start_delay", 0))
		total = maxi(total, delay + last_frame + 1)
	return maxi(1, total)

## 根据 TKAct 方向表生成当前帧的 Aa/Af 多层贴图。
## 原版按 4×8 方向表取槽位，type 1=角色动作、type 2/3=特效，
## type 4/5 只参与锚点/结束控制，不生成精灵。
func _action_visuals(action: Dictionary, group: int, action_frame: int) -> Array:
	var lookup := _action_layer_lookup(action)
	var dirs: Array = action.get("dirs", [])
	if group < 0 or group >= dirs.size():
		group = 0
	var row: Array = dirs[group] if group < dirs.size() else []
	var visuals: Array = []
	for slot_value in row:
		var slot := int(slot_value)
		if slot <= 0 or not lookup.has(slot):
			continue
		var layer: Dictionary = lookup[slot]
		var layer_type := int(layer.get("type", 0))
		if layer_type != 1 and layer_type != 2 and layer_type != 3:
			continue
		var start_delay := maxi(0, int(layer.get("start_delay", 0)))
		var tick_interval := maxi(1, int(layer.get("tick_interval", 1)))
		# sub_4434BC 保留首帧等待 start_delay，再按 tick_interval 推进图层帧。
		# 延迟期间仍绘制 first_frame；这是运行时 countdown 而非隐藏标记。
		var local_frame := int(floor(float(maxi(0, action_frame - start_delay)) / float(tick_interval)))
		var first_frame := int(layer.get("first_frame", 0))
		var last_frame := int(layer.get("last_frame", -1))
		var frame_direction := int(layer.get("frame_direction", 0))
		if frame_direction == 0:
			frame_direction = 1 if last_frame >= first_frame else -1
		var progressed := first_frame + local_frame * frame_direction
		if last_frame >= first_frame and progressed > last_frame:
			var loop_behavior := int(layer.get("loop_behavior", -2))
			if loop_behavior == -1:
				var span := maxi(1, last_frame - first_frame + 1)
				progressed = first_frame + posmod(progressed - first_frame, span)
			elif loop_behavior == -2:
				progressed = last_frame
			else:
				progressed = loop_behavior
		elif last_frame < first_frame and progressed < last_frame:
			var reverse_loop := int(layer.get("loop_behavior", -2))
			if reverse_loop == -1:
				var reverse_span := maxi(1, first_frame - last_frame + 1)
				progressed = first_frame - posmod(first_frame - progressed, reverse_span)
			elif reverse_loop == -2:
				progressed = last_frame
			else:
				progressed = reverse_loop
		local_frame = progressed
		var jvg_kind := "Aa" if layer_type == 1 else "Af"
		var block := int(layer.get("block", -1))
		var info := _block_info(jvg_kind, block)
		if info.is_empty():
			continue
		var frames: Array = info.get("frames", [])
		if frames.is_empty():
			continue
		var direction_mode := int(layer.get("direction_mode", 0))
		var frame_index := clampi(local_frame, 0, frames.size() - 1)
		if direction_mode == 4 and frames.size() >= 4:
			var per_dir := maxi(1, frames.size() / 4)
			var direction_stride := int(layer.get("dir_frame_offset", 0))
			if direction_stride <= 0 or direction_stride * 4 > frames.size():
				direction_stride = per_dir
			frame_index = clampi(group, 0, 3) * direction_stride + clampi(local_frame, 0, per_dir - 1)
			frame_index = clampi(frame_index, 0, frames.size() - 1)
		var frame: Dictionary = frames[frame_index]
		var png := String(frame.get("png", ""))
		if png.is_empty():
			continue
		var x_offsets: Array = layer.get("x_offsets", [])
		var y_offsets: Array = layer.get("y_offsets", [])
		var offset_index := clampi(group, 0, 3) if direction_mode == 4 else 0
		var x_offset := int(x_offsets[offset_index]) if offset_index < x_offsets.size() else 0
		var y_offset := int(y_offsets[offset_index]) if offset_index < y_offsets.size() else 0
		var move_mode := int(layer.get("move_mode", 0))
		if move_mode == 1 or move_mode == 2:
			# sub_4434BC 的动作步进发生在每个 tick_interval 边界；
			# mode 2 按方向表做斜向往返，mode 1 由上层注入位移增量。
			var advance_count := maxi(0, local_frame - int(layer.get("first_frame", 0)))
			var step_value := int(layer.get("step_value", 0))
			var step_delta := int(layer.get("step_delta", 0))
			if step_delta != 0:
				step_value = step_value * advance_count + step_delta * advance_count * maxi(0, advance_count - 1) / 2
			if move_mode == 2:
				if group == 0 or group == 1:
					x_offset += step_value * 2
				else:
					x_offset -= step_value * 2
				if group == 0 or group == 3:
					y_offset -= step_value
				else:
					y_offset += step_value
			elif move_mode == 1:
				# 原版 mode=1 使用动作级直线位移增量。这里把该增量
				# 注入到 action 运行时副本，避免移动战斗单位本身的格子位置。
				var total_frames := maxi(1, int(action.get("runtime_total_frames", 1)))
				var progress := clampf(float(action_frame) / float(total_frames), 0.0, 1.0)
				var move_delta: Vector2 = action.get("move_mode1_delta", Vector2.ZERO)
				x_offset += int(round(move_delta.x * progress))
				y_offset += int(round(move_delta.y * progress))
		var blend_mode := int(layer.get("blend_mode", 0))
		var blend_value := int(layer.get("blend_param", 255))
		var blend_step := int(layer.get("blend_param_step", 0))
		if blend_step != 0:
			blend_value += blend_step * maxi(0, local_frame - int(layer.get("first_frame", 0)))
		blend_value = clampi(blend_value, 0, 255)
		var modulate := Color.WHITE
		if blend_mode == 1 or blend_mode == 4:
			# mode=1 是普通 alpha；mode=4 是原版亮度 alpha，先保留
			# alpha 语义，避免误用乘法导致特效整体变暗。
			modulate.a = float(blend_value) / 255.0
		visuals.append({
			"texture": Assets.load_texture("jvg/%s/%s" % [jvg_kind, png]),
			"position": Vector2(float(frame.get("x_off", 0)) + x_offset, float(frame.get("y_off", 0)) + y_offset),
			"blend_mode": blend_mode,
			"modulate": modulate,
		})
	return visuals

func _render_action_frame(unit: Dictionary) -> void:
	var node := unit.get("node") as BattleUnit
	if node == null:
		return
	var action: Dictionary = unit.get("action_record", {})
	if action.is_empty():
		node.clear_action_visuals()
		return
	var visuals := _action_visuals(action, int(unit.get("anim_group", 0)), int(unit.get("action_frame", 0)))
	node.set_action_visuals(visuals, false)

func _unit_hud_root(unit: Dictionary) -> Control:
	if unit["hud"].is_empty():
		return null
	return unit["hud"]["root"]

func _create_unit_hud(unit: Dictionary) -> void:
	var root: BattleUnitHud = UNIT_HUD_SCENE.instantiate()
	# hud_root(900) 内取 -50 → 850：高于单位精灵，低于信息栏与指令菜单。
	hud_root.add_child(root)
	root.configure(unit, _font)
	unit["hud"] = {"root": root}

func _refresh_unit_huds() -> void:
	for unit in units:
		var root: Control = _unit_hud_root(unit)
		if root == null:
			continue
		if not bool(unit["alive"]) or not visible:
			root.visible = false
			continue
		root.visible = true
		var foot: Vector2 = unit["node"].get_global_transform().origin
		var hud_pos := foot + Vector2(-35, -112.0 * _stage_scale - 18)
		hud_pos.x = clampf(hud_pos.x, 4.0, 640.0 - 74.0)
		hud_pos.y = maxf(hud_pos.y, 34.0)
		root.position = hud_pos
		(root as BattleUnitHud).refresh(unit, unit == active and _state != "busy")

func _show_intro() -> void:
	# 原版开战标题使用 wm.JVG 块11 的第8帧，时序由固定子场景负责。
	await intro.play(_wm_texture(11, 7))

func _battle_loop() -> int:
	while true:
		if _fleeing:
			return -1
		if _team_dead(enemies):
			return 1
		if _team_dead(allies):
			return 0
		if turn_limit > 0 and _turn_serial > turn_limit * maxi(1, allies.size() + enemies.size()):
			return 2
		var unit := _pick_next_unit()
		if unit.is_empty():
			return -1
		active = unit
		_round = 1 + int(_turn_serial / maxi(1, allies.size() + enemies.size()))
		for other in units:
			other["moved_steps"] = 0
		_turn_serial += 1
		overlay.active_cell = unit["cell"]
		_redraw_board()
		battle_hud.refresh_active(active)
		battle_hud.refresh_party(active, units)
		_begin_turn_effects(unit)
		if bool(unit["alive"]):
			if BattleRules.skip_turn(unit):
				_popup(unit, "无法行动", DIM_TEXT)
				await _delay(0.45)
			elif bool(unit["ally"]) and not _debug_auto:
				await _player_turn(unit)
			else:
				await _ai_turn(unit)
		BattleRules.tick_statuses(unit)
		_end_turn_timing(unit)
		battle_hud.refresh_party(active, units)
		battle_hud.refresh_active(active)
	return -1

func _pick_next_unit() -> Dictionary:
	var best: Dictionary = {}
	for unit in units:
		if not bool(unit["alive"]):
			continue
		if best.is_empty() or float(unit["next_time"]) < float(best["next_time"]):
			best = unit
	if best.is_empty():
		return {}
	var elapsed := float(best["next_time"])
	for unit in units:
		if bool(unit["alive"]):
			unit["next_time"] = float(unit["next_time"]) - elapsed
	return best

## 原版 sub_43292C:52-75：技能对下次行动时序的影响。
## 132/133 额外惩罚、79 提前、121/1/117-119 无额外惩罚、其余 +3。

func _end_turn_timing(unit: Dictionary) -> void:
	if bool(unit["alive"]):
		var penalty := 0
		if int(unit.get("last_skill", -1)) >= 0:
			penalty = BattleRules.skill_timing_penalty(int(unit["last_skill"]))
			unit["last_skill"] = -1
		unit["next_time"] = BattleRules.action_interval(unit) * (1.0 + float(penalty) * 0.5)
	unit["defending"] = false
	overlay.reachable = []
	overlay.targets = []
	overlay.active_cell = Vector2i(-1, -1)
	_redraw_board()
	_clear_commands()
	_close_popup_panel()
	hint_label.text = ""

func _player_turn(unit: Dictionary) -> void:
	_moved = false
	_reachable = _compute_reachable(unit)
	var cells: Array = _reachable.keys()
	overlay.reachable = cells
	overlay.targets = []
	overlay.active_cell = unit["cell"]
	_redraw_board()
	_state = "select_move"
	_build_move_commands(unit)
	hint_label.text = "点击绿色格子移动，或直接选择指令"
	_refresh_all_ui()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] turn ", unit["name"], " cell=", unit["cell"], " mov=", BattleRules.stat(unit, "mov"), " reachable=", cells.size())
	if _debug_autoplay:
		_debug_play_turn(unit)
	await _unit_turn_done
	# 原版 4355C4:73-82：飘击/移动射击施放后附加一次移动；移动技能 335 飙行同样多一次移动
	if (_extra_move_pending or BattleRules.has_passive(unit, "extra_move")) and bool(unit["alive"]):
		_extra_move_pending = false
		_moved = false
		_reachable = _compute_reachable(unit)
		overlay.reachable = _reachable.keys()
		overlay.targets = []
		overlay.active_cell = unit["cell"]
		_redraw_board()
		_state = "select_move"
		_build_move_commands(unit)
		hint_label.text = "可再移动一次"
		_moved = true
		await _unit_turn_done

func _debug_play_turn(unit: Dictionary) -> void:
	await _delay(0.4)
	if _state != "select_move":
		return
	var foe := BattleAI.nearest_foe(unit, units)
	if foe.is_empty():
		_on_wait_pressed()
		return
	if _grid_dist(unit["cell"], foe["cell"]) > 1:
		var field := _distance_field(foe["cell"])
		var best_cell := Vector2i(-1, -1)
		var best_path: Array = []
		var best_dist := 99999
		var current_dist := int(field.get(unit["cell"], 99999))
		for cell in _reachable.keys():
			var path: Array = _reachable[cell]
			var dist := int(field.get(cell, 99999))
			if dist < best_dist or (dist == best_dist and path.size() < best_path.size()):
				best_cell = cell
				best_path = path
				best_dist = dist
		if best_cell != Vector2i(-1, -1):
			await _on_board_click(best_cell)
			await _delay(0.25)
	var targets := _foes_in_range(unit, 1)
	if not targets.is_empty():
		_on_attack_pressed()
		await _delay(0.15)
		await _on_board_click(targets[0]["cell"])
	elif _state == "menu" or _state == "select_move":
		_on_wait_pressed()

func _build_move_commands(unit: Dictionary) -> void:
	_clear_commands()
	_show_action_name("移 動")
	cmd_root.show_commands([
		[&"attack", "攻 击"],
		[&"wait", "待 机"],
		[&"defend", "防 御"],
		[&"flee", "撤 退"],
	])

func _open_action_menu(unit: Dictionary) -> void:
	_state = "menu"
	overlay.reachable = []
	overlay.targets = []
	_redraw_board()
	_clear_commands()
	_show_action_name("")
	# 原版命令菜单矩形 sub_452658(&dword_9D6DE8, 434, 129, 136, 28*n)
	cmd_root.show_commands([
		[&"move", "移 动"],
		[&"attack", "攻 击"],
		[&"skill", "技 能"],
		[&"item", "物 品"],
		[&"defend", "防 御"],
		[&"wait", "待 机"],
	])
	hint_label.text = "选择行动"

func _on_move_pressed() -> void:
	if _state != "menu":
		return
	_state = "select_move"
	_reachable = _compute_reachable(active)
	overlay.reachable = _reachable.keys()
	overlay.targets = []
	_redraw_board()
	_build_move_commands(active)
	hint_label.text = "点击绿色格子移动"

func _clear_commands() -> void:
	cmd_root.clear()

func _show_action_name(text: String) -> void:
	battle_hud.show_action_name(text)

func _on_attack_pressed() -> void:
	if _state != "select_move" and _state != "menu":
		return
	var unit := active
	if unit.is_empty():
		return
	var targets := _foes_in_range(unit, 1)
	if targets.is_empty():
		hint_label.text = "攻击范围内没有敌人"
		return
	_targets = targets
	_pending_skill = {}
	_state = "select_target"
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	_redraw_board()
	hint_label.text = "点击敌人发动攻击"

func _on_skill_pressed() -> void:
	if _state != "menu":
		return
	# 原版 438AFC:58：禁制(18) 清空指令类技能；封印(21) 封禁仙/方/异三系法术。
	if BattleRules.has_status(active, 18) and BattleRules.has_status(active, 21):
		hint_label.text = "受禁制与封印影响，无法使用技能"
		return
	# 原版 4458B0:78：破咒(94) 不受诅咒的 50% 失败率影响
	if BattleRules.has_status(active, 20) and not active.get("skills", []).has(94) and _rng.randi_range(1, 100) <= 50:
		hint_label.text = "诅咒发作，施展失败"
		_end_player_turn()
		return
	var skills: Array = BattleRules.usable_skills(active)
	if skills.is_empty():
		hint_label.text = "尚未习得武功" if active.get("skills", []).is_empty() else "当前状态无法施展任何技能"
		return
	_open_skill_menu()
	_state = "menu"

## 原版 TKSkill 78-82：技能除内力外还可消耗金钱/兽元/灵魂，不足时不可施展。
func _resources_available(skill_id: int) -> bool:
	var cost := GameData.skill_cost(0, skill_id)
	if int(cost["gold"]) > GameState.money:
		return false
	if int(cost["res2"]) > GameState.get_counter(GameState.COUNTER_BEASTS):
		return false
	if int(cost["res3"]) > GameState.get_counter(GameState.COUNTER_SOULS):
		return false
	return true

func _open_skill_menu() -> void:
	_clear_commands()
	_popup_kind = &"skill"
	popup_panel.begin("选择武功", 196)
	for skill_id in BattleRules.usable_skills(active):
		var name := GameData.skill_name(int(skill_id))
		var cost := int(_skill_cost_for(int(skill_id))["mp"])
		var text := "%s   内力 %d" % [name, cost]
		var disabled := false
		if int(active["mp"]) < cost:
			disabled = true
			text += "  (不足)"
		elif not _resources_available(int(skill_id)):
			# 原版 4389B0 结算技能消耗时同时检查金钱/兽元/灵魂。
			disabled = true
			text += "  (资源不足)"
		popup_panel.add_entry(int(skill_id), text, disabled, GameData.skill_description(int(skill_id)))

func _on_popup_entry_selected(entry_id: int) -> void:
	if _popup_kind == &"skill":
		_choose_skill(entry_id)
	elif _popup_kind == &"item":
		_choose_battle_item(entry_id)

func _choose_skill(skill_id: int) -> void:
	var record := GameData.skill(skill_id)
	var cost := _skill_cost_for(skill_id)
	if int(active["mp"]) < int(cost["mp"]):
		return
	if not _resources_available(skill_id):
		return
	var desc := GameData.skill_description(skill_id)
	var name := GameData.skill_name(skill_id)
	var shape := GameData.skill_kon_shape(int(active["id"]), skill_id)
	var heal := int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0
	if shape.is_empty():
		heal = BattleRules.desc_has_any(desc, ["恢复", "治疗", "回复"]) and not BattleRules.desc_has_any(desc, ["恢复体力", "恢复内力"])
	var aoe := int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false))
	if shape.is_empty():
		aoe = BattleRules.desc_has_any(desc, ["全体", "全部", "我方全员", "敌方全体"])
	var range_value := 1
	if not shape.is_empty():
		range_value = maxi(1, int(shape.get("range", 0)))
	else:
		range_value = 1 if BattleRules.desc_has_any(desc, ["近身", "邻近", "自身"]) else 3
	var damage := not heal and not BattleRules.desc_has_any(desc, ["提升", "增加", "上升"])
	var status_bits := int(shape.get("inflict", 0))
	if status_bits == 0:
		status_bits = BattleRules.skill_status_bits(desc)
	_pending_skill = {
		"id": skill_id,
		"name": name,
		"cost": int(cost["mp"]),
		"heal": heal,
		"damage": damage,
		"aoe": aoe,
		"range": range_value,
		"status": status_bits,
		"shape": shape,
		"atk_type": int(record.get("atk_type", 0)),
	}
	_close_popup_panel()
	var targets: Array = []
	if bool(shape.get("whole_field", false)):
		targets = _skill_effect_targets(active, active, shape, heal)
	elif heal:
		targets = _allies_in_range(active, range_value, true)
	else:
		targets = _foes_in_range(active, range_value)
	if targets.is_empty():
		hint_label.text = ("没有需要治疗的目标" if heal else "武功范围内没有目标")
		_open_action_menu(active)
		return
	_targets = targets
	_state = "select_target"
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	_redraw_board()
	hint_label.text = "选择目标施展「%s」" % name

func _skill_cost_for(skill_id: int) -> Dictionary:
	var base := GameData.skill_cost(0, skill_id)
	var reduce := 0
	if bool(active["ally"]):
		reduce = clampi(int(GameState.character(int(active["id"])).get("mp_reduce", 0)), 0, 100)
	var mp := int(base["mp"])
	if mp > 0:
		mp = maxi(1, mp * (100 - reduce) / 100)
	base["mp"] = mp
	return base

func _on_item_pressed() -> void:
	if _state != "menu":
		return
	var entries: Array = []
	for item_id in GameState.items.keys():
		if GameState.item_count(int(item_id)) <= 0:
			continue
		var record := GameData.item(int(item_id))
		if record.is_empty() or not GameState.item_usable(int(item_id)):
			continue
		# 原版 41928C：道具的使用权限含“战斗/非战斗”场合位。
		if not GameState.can_use_item(int(active["id"]), int(item_id), true):
			continue
		entries.append(int(item_id))
	if entries.is_empty():
		hint_label.text = "没有可用的物品"
		return
	_clear_commands()
	_popup_kind = &"item"
	popup_panel.begin("使用物品", 210)
	for item_id in entries:
		var item_name := GameData.item_name(item_id)
		var count := GameState.item_count(item_id)
		var disabled := _item_is_offensive(item_id) and _foes_in_range(active, 3).is_empty()
		popup_panel.add_entry(item_id, "%s ×%d" % [item_name, count], disabled)

func _item_is_offensive(item_id: int) -> bool:
	var record := GameData.item(item_id)
	return (int(record.get("hp_heal", 0)) < 0 or int(record.get("hp_inc", 0)) < 0)

## 原版物品使用是 state 20→22：先选物品，再选目标（447DAC）。
func _choose_battle_item(item_id: int) -> void:
	var record := GameData.item(item_id)
	if record.is_empty():
		return
	_pending_item = item_id
	_pending_skill = {}
	var targets: Array = []
	if _item_is_offensive(item_id):
		targets = _foes_in_range(active, 3)
		_state = "select_target"
	else:
		targets = _living_allies()
		_state = "select_target"
	if targets.is_empty():
		_pending_item = -1
		hint_label.text = "没有可选目标"
		return
	_targets = targets
	_close_popup_panel()
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	_redraw_board()
	hint_label.text = "选择使用目标"

func _back_to_menu() -> void:
	popup_panel.visible = false
	_pending_item = -1
	_open_action_menu(active)

func _use_battle_item(item_id: int) -> void:
	_use_battle_item_on(item_id, active)

func _use_battle_item_on(item_id: int, unit: Dictionary) -> void:
	if GameState.item_count(item_id) <= 0:
		return
	var record := GameData.item(item_id)
	if record.is_empty():
		return
	var healed_hp := 0
	var healed_mp := 0
	var hp_heal := int(record.get("hp_heal", 0))
	var mp_heal := int(record.get("mp_heal", 0))
	if hp_heal > 1000:
		hp_heal = int(float(unit["max_hp"]) * float(hp_heal - 1000) / 100.0)
	elif hp_heal < -1000:
		hp_heal = -int(float(unit["max_hp"]) * float(-hp_heal - 1000) / 100.0)
	if mp_heal > 1000:
		mp_heal = int(float(unit["max_mp"]) * float(mp_heal - 1000) / 100.0)
	if hp_heal > 0:
		var before := int(unit["hp"])
		unit["hp"] = mini(int(unit["max_hp"]), before + hp_heal)
		healed_hp = int(unit["hp"]) - before
		if healed_hp > 0:
			_popup(unit, "+%d" % healed_hp, GREEN)
	elif hp_heal < 0:
		_apply_damage(unit, -hp_heal)
	if mp_heal > 0:
		var before_mp := int(unit["mp"])
		unit["mp"] = mini(int(unit["max_mp"]), before_mp + mp_heal)
		healed_mp = int(unit["mp"]) - before_mp
		if healed_mp > 0:
			_popup(unit, "+%d 内力" % healed_mp, BLUE)
	var cure := (int(record.get("cure_mask1", 0)) & 0xFFFF) | ((int(record.get("cure_mask2", 0)) & 0xFFFF) << 16)
	if cure != 0:
		unit["status"] = int(unit["status"]) & ~cure
	var cause := (int(record.get("cause_mask1", 0)) & 0xFFFF) | ((int(record.get("cause_mask2", 0)) & 0xFFFF) << 16)
	if cause != 0 and bool(unit["alive"]):
		BattleRules.add_status(unit, cause, 3)
		_popup(unit, BattleRules.status_label(cause), Color(0.78, 0.55, 0.95))
	GameState.add_item(item_id, -1)
	_close_popup_panel()
	hint_label.text = "对%s使用了%s" % [String(unit["name"]), GameData.item_name(item_id)]
	_end_player_turn()

func _on_defend_pressed() -> void:
	active["defending"] = true
	_popup(active, "防御", BLUE)
	_end_player_turn()

func _on_wait_pressed() -> void:
	_end_player_turn()

func _on_flee_pressed() -> void:
	_fleeing = true
	hint_label.text = "撤退……"
	_end_player_turn()

func _end_player_turn() -> void:
	if _state == "busy":
		return
	_state = "busy"
	_clear_commands()
	_close_popup_panel()
	overlay.reachable = []
	overlay.targets = []
	_redraw_board()
	if not active.is_empty():
		_set_anim(active, "idle")
	_unit_turn_done.emit()

func _close_popup_panel() -> void:
	popup_panel.visible = false
	if _state == "menu" or _state == "select_move":
		pass

func _on_board_click(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	match _state:
		"select_move":
			if _reachable.has(cell) and cell != active["cell"]:
				await _move_active_to(_reachable[cell])
				if _state == "busy":
					return
				_moved = true
				_open_action_menu(active)
			else:
				var foe := _unit_at(cell)
				if not foe.is_empty() and not bool(foe["ally"]):
					if _grid_dist(active["cell"], foe["cell"]) <= 1:
						await _execute_attack(foe)
					else:
						hint_label.text = "距离太远，请先移动"
		"select_target":
			var target := _unit_at(cell)
			if target.is_empty() or not _targets.has(target):
				return
			if _pending_item >= 0:
				var item_id := _pending_item
				_pending_item = -1
				_state = "busy"
				_clear_commands()
				overlay.targets = []
				overlay.reachable = []
				_redraw_board()
				_show_action_name(String(GameData.item_name(item_id)))
				await _delay(0.25)
				_use_battle_item_on(item_id, target)
				await _delay(0.35)
				_unit_turn_done.emit()
			elif _pending_skill.is_empty():
				await _execute_attack(target)
			else:
				await _execute_skill(target)

func _execute_attack(target: Dictionary) -> void:
	_state = "busy"
	_clear_commands()
	overlay.reachable = []
	overlay.targets = []
	_redraw_board()
	hint_label.text = ""
	await _attack(active, target)
	await _delay(0.15)
	_unit_turn_done.emit()

func _execute_skill(target: Dictionary) -> void:
	var skill := _pending_skill
	_pending_skill = {}
	_state = "busy"
	_clear_commands()
	overlay.reachable = []
	overlay.targets = []
	_redraw_board()
	# 原版 4355C4:73-82：飘击(52)/移动射击(82) 施放后仍可再移动一次
	_extra_move_pending = int(skill.get("id", -1)) in [52, 82]
	var caster := active
	var cost := int(skill.get("cost", 0))
	caster["mp"] = maxi(0, int(caster["mp"]) - cost)
	var extra_cost := GameData.skill_cost(0, int(skill.get("id", -1)))
	# 原版 4458B0:70：修罗刀额外扣 50 气血
	if int(extra_cost["hp"]) > 0:
		caster["hp"] = maxi(0, int(caster["hp"]) - int(extra_cost["hp"]))
		_popup(caster, "-%d" % int(extra_cost["hp"]), RED)
		if int(caster["hp"]) <= 0:
			_kill_unit(caster)
	# 原版 4458B0: 消耗金钱/兽元/灵魂（sub_40CE30 10000=金钱）
	if bool(caster["ally"]):
		if int(extra_cost["gold"]) > 0:
			GameState.add_item(10000, -int(extra_cost["gold"]))
		if int(extra_cost["res2"]) > 0:
			GameState.add_counter(GameState.COUNTER_BEASTS, -int(extra_cost["res2"]))
		if int(extra_cost["res3"]) > 0:
			GameState.add_counter(GameState.COUNTER_SOULS, -int(extra_cost["res3"]))
	_log_battle("%s 施展 %s" % [String(caster["name"]), String(skill.get("name", ""))])
	var skill_id_now := int(skill.get("id", -1))
	active["last_skill"] = skill_id_now
	_apply_weather_skill(skill_id_now)
	if _summon_skill_id(skill_id_now):
		await _play_attack_anim(caster, target, skill_id_now)
		_summon_units(caster, skill_id_now)
		await _delay(0.3)
		_unit_turn_done.emit()
		return
	if await _special_skill(caster, target, skill_id_now):
		await _play_attack_anim(caster, target, skill_id_now)
		await _delay(0.3)
		_unit_turn_done.emit()
		return
	var action_events: Array = []
	var apply_effects := func(resolved_action: Dictionary) -> void:
		_resolve_skill_effects(caster, target, skill, resolved_action, action_events)
	await _play_attack_anim(caster, target, skill_id_now, apply_effects, action_events)
	await _delay(0.2)
	_unit_turn_done.emit()

## 原版 4434BC 在进入 TKAct 帧循环前先调用 4400DC；这里同步完成一次技能事务，
## 视觉浮字/闪烁再由同一动作的事件帧队列触发，避免重复结算或改变 RNG 顺序。
func _resolve_skill_effects(caster: Dictionary, target: Dictionary, skill: Dictionary, action: Dictionary, action_events: Array) -> void:
	var targets: Array = []
	var shape: Dictionary = skill.get("shape", {})
	if bool(skill.get("aoe", false)) and not bool(shape.get("whole_field", false)) and int(shape.get("aoe_radius", 0)) <= 0:
		if bool(skill.get("heal", false)):
			targets = _side_of_caster(caster, true)
		else:
			targets = _side_of_caster(caster, false)
	else:
		targets = _skill_effect_targets(caster, target, shape, bool(skill.get("heal", false)))
	for unit in targets:
		if bool(skill.get("heal", false)):
			var amount := BattleRules.kon_resource_amount(int(shape.get("hp_restore", 0)), int(unit["max_hp"]))
			if amount <= 0:
				amount = 30 + int(caster["level"]) * 4 + int(caster["atk"]) / 2
			var before := int(unit["hp"])
			unit["hp"] = mini(int(unit["max_hp"]), before + amount)
			if int(unit["hp"]) > before:
				_queue_popup_event(action_events, action, unit, "+%d" % (int(unit["hp"]) - before), GREEN)
			var mp_amount := BattleRules.kon_resource_amount(int(shape.get("mp_restore", 0)), int(unit["max_mp"]))
			if mp_amount > 0:
				var before_mp := int(unit["mp"])
				unit["mp"] = mini(int(unit["max_mp"]), before_mp + mp_amount)
				if int(unit["mp"]) > before_mp:
					_queue_popup_event(action_events, action, unit, "+%d 内力" % (int(unit["mp"]) - before_mp), BLUE)
		else:
			var skill_level := 1
			if bool(caster["ally"]):
				skill_level = GameState.skill_level(int(caster["id"]), int(skill.get("id", -1)))
			var skill_id := int(skill.get("id", -1))
			var is_damaging := int(shape.get("hp_damage", 0)) != 0
			var multiplier := (1.55 + float(caster["atk"]) / 600.0) * (1.0 + 0.08 * float(skill_level - 1))
			multiplier *= BattleRules.weather_skill_multiplier(skill_id, _weather_state)
			multiplier *= BattleRules.skill_scale(skill_id)
			var flat_bonus := BattleRules.skill_flat_damage(caster, unit, skill_id, _weather_state)
			var kon_multiplier := BattleRules.kon_hp_damage_multiplier(int(shape.get("hp_damage", 0)), caster, unit, skill_id)
			var extra_hits := int(BattleRules.SKILL_EXTRA_HITS.get(skill_id, 1)) if is_damaging else 0
			if extra_hits > 1:
				_queue_popup_event(action_events, action, caster, "%d 段" % extra_hits, Color(1.0, 0.86, 0.5))
			for hit_index in extra_hits:
				if not bool(unit["alive"]):
					break
				var damage := BattleRules.roll_damage(caster, unit, multiplier * kon_multiplier, _rng)
				if damage >= 0:
					damage += flat_bonus
					if int(skill.get("atk_type", 0)) >= 10:
						damage = BattleRules.reduce_magic_damage(unit, damage)
				if damage < 0:
					if hit_index == 0:
						_queue_popup_event(action_events, action, unit, "MISS", DIM_TEXT)
				else:
					var reflect_chance := BattleRules.passive_chance(unit, "spell_reflect")
					if reflect_chance > 0 and _rng.randi_range(1, 100) <= reflect_chance:
						_queue_popup_event(action_events, action, unit, "反弹", Color(0.75, 0.85, 1.0))
						_log_battle("  %s 将法术反弹" % String(unit["name"]))
						_apply_damage(caster, damage, unit, action, false, action_events)
					else:
						_apply_damage(unit, damage, caster, action, false, action_events)
		var bits := int(skill.get("status", 0))
		if bits != 0 and bool(unit["alive"]):
			BattleRules.add_status(unit, bits, 3)
			_queue_popup_event(action_events, action, unit, BattleRules.status_label(bits), Color(0.78, 0.55, 0.95))
		var cure := int(shape.get("cure", 0))
		if cure != 0 and bool(unit["alive"]):
			unit["status"] = int(unit["status"]) & ~cure
			for bit in 31:
				if cure & (1 << bit):
					unit["status_turns"].erase(bit)
			_queue_popup_event(action_events, action, unit, "解除", Color(0.6, 0.9, 1.0))
	hint_label.text = "施展「%s」" % String(skill.get("name", ""))
	_show_action_name(String(skill.get("name", "")))

## 原版 sub_43D8B0：效果区 = 目标格向四周按 aoe_radius 扩散的菱形，
## 并受 target_filter 的格子类型/阵营过滤；radius<0 表示全场。
func _skill_effect_targets(caster: Dictionary, center: Dictionary, shape: Dictionary, heal: bool) -> Array:
	var radius := int(shape.get("aoe_radius", 0))
	var whole := bool(shape.get("whole_field", false))
	var exclude_center := bool(shape.get("exclude_center", false))
	var faction := int(shape.get("faction", -1))
	var result: Array = []
	# 原版 sub_43D8B0 的效果区对**施法者**做阵营过滤：faction 0=对立、1=同阵营、2=任意。
	# 写死 _living_allies/_living_enemies 会让敌方施法时把自己人当成目标。
	var pool: Array = []
	if faction == 0:
		pool = _side_of_caster(caster, false)
	elif faction == 1:
		pool = _side_of_caster(caster, true)
	elif faction >= 2:
		pool = []
		for unit in units:
			if bool(unit["alive"]):
				pool.append(unit)
	else:
		pool = _side_of_caster(caster, not heal)
	if whole:
		result = pool.duplicate()
	elif radius <= 0:
		result = [center]
	else:
		for unit in pool:
			if _grid_dist(center["cell"], unit["cell"]) <= radius:
				result.append(unit)
	if exclude_center:
		result.erase(center)
	return result

func _skill_shape_for(skill_id: int) -> Dictionary:
	if not bool(active["ally"]):
		return {}
	return GameData.skill_kon_shape(int(active["id"]), skill_id)

func _play_attack_anim(
		attacker: Dictionary,
		target: Dictionary,
		skill_id: int = -1,
		on_started: Callable = Callable(),
		action_events: Array = []
	) -> Dictionary:
	# 原版 sub_449F84：出手前按 target-current 的 delta 定朝向；同格（治疗自己等）保持原朝向。
	_face_unit(attacker, _facing_toward(attacker["cell"], target["cell"]))
	# 被攻击者在出手瞬间就转向攻击者，而不是等受伤动画播完才转。
	_face_unit(target, _facing_toward(target["cell"], attacker["cell"]))
	var action: Dictionary = GameData.skill_anim(int(attacker.get("warpc_id", attacker["id"])), skill_id) if skill_id >= 0 else GameData.attack_anim(int(attacker.get("warpc_id", attacker["id"])))
	if not action.is_empty():
		# GameData 返回的是数据目录中的字典，运行时字段必须写入深拷贝，
		# 否则同一个 TKAct 被下一次出手复用时会残留位移状态。
		action = action.duplicate(true)
	var duration := 0.0
	if not action.is_empty():
		var total_frames := _action_total_frames(action)
		action["runtime_total_frames"] = total_frames
		action["move_mode1_delta"] = target["node"].position - attacker["node"].position
		duration = maxf(ACTION_TICK_SECONDS, float(total_frames) * ACTION_TICK_SECONDS)
		attacker["action_active"] = true
		attacker["action_record"] = action
		attacker["action_frame"] = 0
		_render_action_frame(attacker)
		if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
			print("[battle] action anim ", attacker["name"], " tkact=", int(action.get("tkact", -1)), " layers=", action.get("layers", []).size(), " frames=", total_frames)
	else:
		_set_anim(attacker, "attack")
		var info := _block_info("Aa", int(attacker["block_attack"]))
		var per_dir := 4
		if not info.is_empty():
			per_dir = int(info["per_dir"])
		duration = clampf(float(per_dir) * 0.065, 0.18, 0.65)
	_play_anim_sounds(attacker, duration, skill_id, int(action.get("total_frames", 0)) if not action.is_empty() else 0)
	_set_unit_frame(target, true)
	if on_started.is_valid():
		on_started.call(action)
	_fire_action_events(action_events, 0)
	if not action.is_empty():
		var total := _action_total_frames(action)
		for frame_index in range(1, total):
			await _delay(ACTION_TICK_SECONDS)
			if not bool(attacker.get("alive", false)):
				break
			attacker["action_frame"] = frame_index
			_render_action_frame(attacker)
			_fire_action_events(action_events, frame_index)
		await _delay(ACTION_TICK_SECONDS)
		_fire_action_events(action_events, total, true)
		attacker["action_active"] = false
		attacker["action_record"] = {}
		attacker["action_frame"] = 0
		attacker["node"].clear_action_visuals()
		_set_anim(attacker, "idle")
	else:
		await _delay(duration)
		_fire_action_events(action_events, 1, true)
		_set_anim(attacker, "idle")
	return action

func _queue_popup_event(
		action_events: Array,
		action: Dictionary,
		unit: Dictionary,
		text: String,
		color: Color,
		allow_dead: bool = false,
		frame_hint: int = -1
	) -> void:
	var event_frames := GameData.action_event_frames(action)
	var trigger_frame := 0
	if frame_hint >= 0:
		trigger_frame = frame_hint
	elif not event_frames.is_empty():
		trigger_frame = int(event_frames[action_events.size() % event_frames.size()])
	action_events.append({
		"trigger_frame": trigger_frame,
		"unit": unit,
		"text": text,
		"color": color,
		"allow_dead": allow_dead,
		"fired": false,
	})

func _fire_action_events(action_events: Array, frame: int, flush: bool = false) -> void:
	for event in action_events:
		if bool(event.get("fired", false)):
			continue
		if not flush and int(event.get("trigger_frame", 0)) > frame:
			continue
		event["fired"] = true
		_popup(
			event.get("unit", {}),
			String(event.get("text", "")),
			event.get("color", Color.WHITE),
			0.0,
			bool(event.get("allow_dead", false))
		)

## 原版 TKAct 末尾事件队列：按触发帧播放 SWS 战斗音效（敌我皆播放）。
func _play_anim_sounds(attacker: Dictionary, duration: float, skill_id: int = -1, frame_count: int = 0) -> void:
	var events: Array = []
	if skill_id >= 0:
		events = GameData.skill_sound_events(int(attacker["id"]), skill_id)
	if events.is_empty():
		events = GameData.attack_sound_events(int(attacker["id"]))
	if events.is_empty():
		return
	var timeline := maxi(1, frame_count)
	for event in events:
		var delay_time := duration * clampf(float(event["frame"]) / float(timeline), 0.0, 1.0)
		_play_sfx_delayed(int(event["sound"]), delay_time)

func _play_sfx_delayed(sound_id: int, delay_seconds: float) -> void:
	if delay_seconds <= 0.0:
		Audio.play_sfx(sound_id)
		return
	var timer := get_tree().create_timer(delay_seconds)
	timer.timeout.connect(func(): Audio.play_sfx(sound_id))

func _attack(attacker: Dictionary, target: Dictionary) -> void:
	_log_battle("%s 攻击 %s" % [String(attacker["name"]), String(target["name"])])
	_show_action_name("攻 擊")
	# 被动 314 先发制人：被近身攻击前抢攻一次（反应组 4）。
	if BattleRules.has_passive(target, "first_strike") and _grid_dist(attacker["cell"], target["cell"]) <= BattleRules.passive_value(target, "first_strike", "range", 6):
		var preempt := BattleRules.roll_damage(target, attacker, 0.8, _rng)
		if preempt > 0:
			_popup(target, "先发制人", Color(1.0, 0.9, 0.55))
			_log_battle("  %s 先发制人" % String(target["name"]))
			_apply_damage(attacker, preempt, target)
			if not bool(attacker["alive"]):
				return
	var action: Dictionary = await _play_attack_anim(attacker, target)
	var distance := _grid_dist(attacker["cell"], target["cell"])
	if distance > 1:
		# 被动 307/308 远程反击（反应组 2）
		var ranged_chance := BattleRules.passive_chance(target, "ranged_counter")
		if ranged_chance > 0 and _rng.randi_range(1, 100) <= ranged_chance:
			var shot := BattleRules.roll_damage(target, attacker, 0.8, _rng)
			if shot > 0:
				_popup(target, "远程反击", Color(1.0, 0.85, 0.4))
				_log_battle("  %s 远程反击" % String(target["name"]))
				_apply_damage(attacker, shot, target)
				if not bool(attacker["alive"]):
					return
	var hits := 1
	if bool(attacker["ally"]):
		hits += GameState.combo_extra(int(attacker["id"]))
	if hits > 1:
		_popup(attacker, "%d 连击" % hits, Color(1.0, 0.86, 0.5))
		_log_battle("  %d 连击" % hits)
	var landed := 0
	for hit in hits:
		if not bool(target["alive"]):
			break
		var damage := BattleRules.roll_damage(attacker, target, 1.0, _rng)
		if damage < 0:
			_popup(target, "MISS", DIM_TEXT)
			_log_battle("  %s 闪避了攻击" % String(target["name"]))
			if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
				print("[battle] ", attacker["name"], " -> ", target["name"], " MISS")
			continue
		landed += 1
		_apply_damage(target, damage, attacker, action)
		_log_battle("  %s 受到 %d 点伤害" % [String(target["name"]), damage])
		if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
			print("[battle] ", attacker["name"], " -> ", target["name"], " -", damage, " hp=", target["hp"], "/", target["max_hp"])
		# 被动 303-305 近战反击：受近身攻击时按几率反击
		if bool(target["alive"]) and _grid_dist(attacker["cell"], target["cell"]) <= 1:
			var chance := BattleRules.passive_chance(target, "melee_counter")
			if chance > 0 and _rng.randi_range(1, 100) <= chance:
				var counter := BattleRules.roll_damage(target, attacker, 0.8, _rng)
				if counter > 0:
					_popup(target, "反击", Color(1.0, 0.85, 0.4))
					_log_battle("  %s 近战反击" % String(target["name"]))
					_apply_damage(attacker, counter, target)
		if hit + 1 < hits and bool(target["alive"]):
			await _delay(0.12)

## 天候切换仍由战场编排，元素倍率由 BattleRules 计算。
func _apply_weather_skill(skill_id: int) -> void:
	var state := GameData.weather_state_for_skill(skill_id)
	if state > 0:
		_weather_state = state
		hint_label.text = "天候改变"

func _apply_damage(
		target: Dictionary,
		damage: int,
		attacker: Dictionary = {},
		action: Dictionary = {},
		emit_visual: bool = true,
		action_events: Array = []
	) -> void:
	var hp_before := int(target["hp"])
	target["hp"] = maxi(0, int(target["hp"]) - damage)
	if emit_visual:
		_popup_damage(target, damage, action)
	else:
		_queue_damage_events(action_events, action, target, damage)
	_flash_unit(target, Color(1, 0.4, 0.35))
	# 沈睡：受伤害即解除
	if BattleRules.has_status(target, 26):
		target["status"] = int(target["status"]) & ~(1 << 26)
		target["status_turns"].erase(26)
	# 被动 316 时序回馈：受伤时按几率获得额外行动时序
	var timing_chance := BattleRules.passive_chance(target, "timing_gain")
	if timing_chance > 0 and _rng.randi_range(1, 100) <= timing_chance:
		target["next_time"] = maxf(0.0, float(target["next_time"]) - BattleRules.action_interval(target) * 0.5)
		_popup(target, "时序+", Color(0.75, 0.95, 0.7))
	if int(target["hp"]) <= 0:
		target["_hp_before_death"] = hp_before
		_kill_unit(target, attacker)
	elif not attacker.is_empty():
		_rewards.hit_exp(attacker, target, damage)

## 事件帧分段只影响飘字数量；HP、状态、击杀和奖励仍由上面的单次结算完成。
## 伤害是在动作结束后的既有结算点确定，避免预滚动改变原版 RNG 顺序；
## 后续再把同一事件表接到受击/状态动作的逐帧时序。
func _popup_damage(target: Dictionary, damage: int, action: Dictionary) -> void:
	var segment_count := GameData.action_event_frames(action).size() if not action.is_empty() else 1
	var parts: Array = GameData.split_action_damage(damage, segment_count)
	if parts.size() <= 1:
		_popup(target, "-%d" % damage, RED)
		return
	# 多条记录在同一结算点生成，使用轻微竖向错位保持每段可见；
	# 实际结算仍只发生一次，后续逐帧时序接入时会移除该错位。
	for index in parts.size():
		_popup(target, "-%d" % int(parts[index]), RED, -float(index) * 16.0)

func _queue_damage_events(action_events: Array, action: Dictionary, target: Dictionary, damage: int) -> void:
	var event_frames := GameData.action_event_frames(action)
	var segment_count := maxi(1, event_frames.size())
	var parts: Array = GameData.split_action_damage(damage, segment_count)
	if parts.size() <= 1:
		_queue_popup_event(action_events, action, target, "-%d" % damage, RED, true, 0)
		return
	for index in parts.size():
		_queue_popup_event(action_events, action, target, "-%d" % int(parts[index]), RED, true, int(event_frames[index]))

func _battle_finished() -> bool:
	return _team_dead(enemies) or _team_dead(allies)

## 十八啦反噬（4458B0: skill243）：独立于公共伤害函数，不触发睡眠解除、时序回馈或命中奖励。
func _apply_eighteen_recoil(caster: Dictionary) -> void:
	if not bool(caster.get("alive", false)):
		return
	var hp := int(caster.get("hp", 0))
	if hp > 60:
		caster["hp"] = hp - 60
		_popup(caster, "-60", RED)
		_log_battle("  十八啦反噬 %s -60" % String(caster["name"]))
		return
	caster["hp"] = 0
	_popup(caster, "-%d" % hp, RED)
	_log_battle("  十八啦反噬击破 %s" % String(caster["name"]))
	_kill_unit(caster)

func _log_battle(text: String) -> void:
	_battle_log.append(text)
	if _battle_log.size() > 40:
		_battle_log.pop_front()

func _flash_unit(unit: Dictionary, color: Color) -> void:
	var sprite: Sprite2D = unit["sprite"]
	if sprite == null:
		return
	sprite.modulate = color
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.25)

func _kill_unit(unit: Dictionary, killer: Dictionary = {}) -> void:
	if not bool(unit["alive"]):
		return
	_rewards.accumulate_enemy_reward(unit, killer, _rng)
	_remove_unit(unit)

## 原版 43C988/43C734：死亡清理与杀敌计数，不负责普通攻击的奖励累积。
func _remove_unit(unit: Dictionary) -> void:
	if not bool(unit["alive"]):
		return
	# 原版击破提示在死亡清理前入队；先显示浮字，再隐藏 HUD/标记死亡，
	# 避免 _popup 的存活过滤把最后一条“击破”吞掉。
	_popup(unit, "击破", GOLD, 0.0, true)
	unit["alive"] = false
	unit["hp"] = 0
	_update_occupied()
	var hud: Control = _unit_hud_root(unit)
	if hud != null:
		hud.visible = false
	_log_battle("  %s 被击破" % String(unit["name"]))
	if not bool(unit["ally"]):
		_kills += 1
	var tween := create_tween()
	tween.tween_property(unit["node"], "modulate:a", 0.0, 0.55)

func _ai_turn(unit: Dictionary) -> void:
	_state = "busy"
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] AI turn ", unit["name"], " cell=", unit["cell"])
	await _delay(0.25)
	if not bool(unit["alive"]):
		_unit_turn_done.emit()
		return
	var target := BattleAI.nearest_foe(unit, units)
	if target.is_empty():
		_end_ai_turn()
		return
	# 已进入技能射程则先施法（原版 sub_4359A4 行动价值评估的简化版）
	if await _ai_try_skill(unit, target):
		return
	if _grid_dist(unit["cell"], target["cell"]) <= 1:
		await _attack(unit, target)
		_end_ai_turn()
		return
	var reachable := _compute_reachable(unit)
	var field := _distance_field(target["cell"])
	var best_path := BattleAI.movement_path(reachable, field, BattleAI.skill_reach(unit))
	if best_path.size() > 1:
		if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
			print("[battle] ", unit["name"], " target=", target["cell"], " move to=", best_path.back(), " steps=", best_path.size() - 1)
		await _move_unit_along(unit, best_path)
		await _delay(0.12)
		# 移动后再判定一次：此时可能已进入技能射程
		if await _ai_try_skill(unit, target):
			return
		if _grid_dist(unit["cell"], target["cell"]) <= 1 and bool(target["alive"]):
			await _attack(unit, target)
	_end_ai_turn()

## sub_4458B0 / 43E980 中按技能索引硬编码的独特机制。
## 返回 true 表示该技能已完全处理，不再走通用伤害流程。
func _special_skill(caster: Dictionary, target: Dictionary, skill_id: int) -> bool:
	match skill_id:
		196:
			# 异位：交换两个单位的位置
			if not bool(target["alive"]):
				return false
			var a_cell: Vector2i = caster["cell"]
			var b_cell: Vector2i = target["cell"]
			_move_unit_to_cell(caster, b_cell)
			_move_unit_to_cell(target, a_cell)
			_popup(caster, "异位", Color(0.8, 0.75, 1.0))
			_log_battle("  与%s交换了位置" % String(target["name"]))
			return true
		167:
			# 当前发行样本 4458B0：按活跃参战顺序选最低 HP；强化阶级>2只减半。
			var lowest := BattleRules.lowest_hp_unit(units)
			if lowest.is_empty():
				return true
			_popup(lowest, "陌上桑", Color(0.95, 0.62, 0.9))
			var power := int(lowest.get("enemy_power", 0)) & 0xff
			# 447122 使用 MOVSX byte；128..255 按负数比较。
			if power > 2 and power < 128:
				var lost_hp := int(lowest["hp"]) / 2
				lowest["hp"] = int(lowest["hp"]) - lost_hp
				_popup(lowest, "-%d" % lost_hp, RED)
				_log_battle("  陌上桑使 %s 的生命减半" % String(lowest["name"]))
			else:
				_log_battle("  陌上桑抹去了 %s" % String(lowest["name"]))
				_remove_unit(lowest)
			return true
		140:
			# 泼风刀：破坏敌方武器
			BattleRules.add_status(target, 1 << 0, 5)
			_popup(target, "破兵", Color(0.85, 0.6, 0.95))
			_log_battle("  %s 的武器被破坏" % String(target["name"]))
			return false
		194:
			BattleRules.add_status(target, 1 << 4, 5)
			_popup(target, "锁足", Color(0.85, 0.7, 0.9))
			return false
		195:
			BattleRules.add_status(caster, 1 << 9, 5)
			_popup(caster, "缩地", Color(0.7, 0.9, 1.0))
			return false
		200, 219:
			# 必杀一击 / 刺客豫让：伤害 = 目标当前 HP + 1
			if not bool(target["alive"]):
				return false
			_popup(target, "必杀", Color(1.0, 0.3, 0.25))
			_log_battle("  必杀一击命中 %s" % String(target["name"]))
			_apply_damage(target, int(target["hp"]) + 1)
			return true
		44:
			# 合击：联合相邻队友，每人一次
			await _joint_attack(caster, target, true)
			return true
		75:
			# 引导射击：联合全场弓手齐射
			await _joint_attack(caster, target, false)
			return true
		130:
			# 浴血奋战：殊死战，循环攻击直到一方倒下
			await _death_match(caster, target)
			return true
		238:
			# 打点：收买全部敌人（转为中立撤离）
			var bought := 0
			for unit in _living_enemies() if bool(caster["ally"]) else _living_allies():
				if _rng.randi_range(1, 100) <= 60:
					unit["alive"] = false
					unit["hp"] = 0
					_update_occupied()
					var hud: Control = _unit_hud_root(unit)
					if hud != null:
						hud.visible = false
					var tween := create_tween()
					tween.tween_property(unit["node"], "modulate:a", 0.0, 0.5)
					bought += 1
			_popup(caster, "收买 %d 人" % bought, GOLD)
			_log_battle("  打点收买了 %d 名敌人" % bought)
			if bought == 0:
				return false
			return true
		239:
			# 探宝：摸取战利品，80/15/5 级联
			await _treasure_dig(caster)
			return true
		4, 5, 6, 7, 8, 9:
			# 陷阱：陷阱类型 = skill - 3，落在目标格
			_trap_cells.append({"cell": target["cell"], "kind": skill_id - 3, "ally": bool(caster["ally"])})
			_popup(target, "设伏", Color(0.8, 0.78, 0.5))
			_log_battle("  在 (%d,%d) 布下陷阱" % [target["cell"].x, target["cell"].y])
			return true
		146:
			# 间谍：显示全场陷阱
			_reveal_traps()
			_popup(caster, "谍报", Color(0.7, 0.85, 1.0))
			return true
		240:
			# 直觉：显示全场宝物
			_reveal_treasures()
			_popup(caster, "寻宝", GOLD)
			return true
		234, 235, 236:
			# 估价/审视/评量：显示敌人情报
			var lines: Array = []
			for unit in _living_enemies() if bool(caster["ally"]) else _living_allies():
				lines.append("%s HP %d/%d 攻%d 防%d" % [String(unit["name"]), int(unit["hp"]), int(unit["max_hp"]), int(unit["atk"]), int(unit["def"])])
			hint_label.text = " | ".join(lines).left(120)
			_popup(caster, "情报", Color(0.8, 0.9, 0.85))
			_log_battle("  " + "；".join(lines))
			return true
		125:
			# 逆势而行：当前单位行动时序取反（提前/延后）
			var interval := BattleRules.action_interval(caster)
			caster["next_time"] = maxf(0.0, interval - float(caster["next_time"]))
			_popup(caster, "逆势", Color(0.7, 0.9, 1.0))
			return true
		197:
			# 设置障碍：在目标格生成阻挡
			_obstacle_cells.append(target["cell"])
			_update_occupied()
			_popup(target, "落石", Color(0.7, 0.7, 0.62))
			_log_battle("  在 (%d,%d) 设置了障碍" % [target["cell"].x, target["cell"].y])
			return true
		242:
			# 原始 TKT #9743：掷一颗骰子，单数全体己方受伤50，双数恢复50。
			var dice := _rng.randi_range(1, 6)
			_popup(caster, "双数" if dice % 2 == 0 else "单数", GOLD)
			for unit in _side_of_caster(caster, true):
				if dice % 2 == 0:
					var hp_before := int(unit["hp"])
					unit["hp"] = mini(int(unit["max_hp"]), hp_before + 50)
					if int(unit["hp"]) > hp_before:
						_popup(unit, "+%d" % (int(unit["hp"]) - hp_before), GREEN)
				else:
					_apply_damage(unit, 50)
			return true
		243:
			# 原版 4400DC:case 0xf3：抽取0..8，生成0或40..110临时基础伤害；
			# 事务结束时恢复原始 hp_damage，再由4458B0独立处理反噬。
			var shape := GameData.skill_kon_shape(int(caster["id"]), skill_id)
			var restored_hp_damage := int(shape.get("hp_damage", 0))
			var exec_flags := int(shape.get("exec_flags", 0))
			var transaction := BattleRules.eighteen_transaction(_rng, restored_hp_damage)
			var base_damage := int(transaction["temporary_hp_damage"])
			var roll := int(transaction["roll"])
			_popup(caster, "十八啦 %d" % roll, GOLD)
			var damage_roll := BattleRules.resolve_fixed_effect_damage(caster, target, base_damage, _rng, exec_flags)
			if damage_roll < 0:
				_popup(target, "MISS", DIM_TEXT)
			elif damage_roll > 0:
				if (exec_flags & 4) == 0:
					damage_roll = BattleRules.reduce_magic_damage(target, damage_roll)
				_apply_damage(target, damage_roll, caster)
			_log_battle("  十八啦 %d 点，基础伤害 %d，实际伤害 %d" % [roll, base_damage, maxi(0, damage_roll)])
			# 4458B0 在4400DC恢复原始字段后比较 hp_damage；原鲁肃TKKon#629为0，
			# 施术者生命>60扣60，否则归零。该自伤不走普通伤害事务。
			if not _battle_finished() and restored_hp_damage == 0:
				_apply_eighteen_recoil(caster)
			return true
		172, 173, 174, 175:
			# 辩才：说服/劝诱/和解/囔嚷，按勇气 + 医术计算成功率
			var member := GameState.character(int(caster["id"])) if bool(caster["ally"]) else {}
			var base := 40 + int(member.get("courage", 50)) / 2 + int(member.get("wisdom", 50)) / 4
			var chance := clampi(base, 10, 90)
			_popup(caster, "%d%%" % chance, Color(0.85, 0.85, 0.6))
			if _rng.randi_range(1, 100) <= chance:
				BattleRules.add_status(target, 1 << 16, 2)
				_log_battle("  辩才奏效，%s 动摇" % String(target["name"]))
			else:
				_log_battle("  辩才被识破")
			return true
	return false

## 合击(44) / 引导射击(75)：联合队友对同一目标出手。
func _joint_attack(caster: Dictionary, target: Dictionary, adjacent_only: bool) -> void:
	var partners: Array = [caster]
	for unit in _living_allies() if bool(caster["ally"]) else _living_enemies():
		if unit == caster:
			continue
		if adjacent_only and _grid_dist(caster["cell"], unit["cell"]) > 1:
			continue
		partners.append(unit)
	_popup(caster, "%d 人合击" % partners.size(), GOLD)
	for partner in partners:
		if not bool(target["alive"]):
			break
		var damage := BattleRules.roll_damage(partner, target, 1.0, _rng)
		if damage > 0:
			_apply_damage(target, damage)
			_log_battle("  %s 合击 %d" % [String(partner["name"]), damage])
		await _delay(0.12)

## 浴血奋战(130)：双方轮流攻击直到一方倒下。
func _death_match(caster: Dictionary, target: Dictionary) -> void:
	_popup(caster, "殊死战", Color(1.0, 0.5, 0.4))
	BattleRules.add_status(caster, 1 << 13, 3)
	BattleRules.add_status(target, 1 << 13, 3)
	for round_index in 6:
		if not bool(caster["alive"]) or not bool(target["alive"]):
			break
		var damage := BattleRules.roll_damage(caster, target, 1.2, _rng)
		if damage > 0:
			_apply_damage(target, damage)
		await _delay(0.15)
		if not bool(target["alive"]):
			break
		var back := BattleRules.roll_damage(target, caster, 1.2, _rng)
		if back > 0:
			_apply_damage(caster, back)
		await _delay(0.15)
	_log_battle("  殊死战结束")

## 探宝(239)：80/15/5 级联摸取战利品。
func _treasure_dig(caster: Dictionary) -> void:
	var roll := _rng.randi_range(1, 100)
	var count := 1
	if roll > 95:
		count = 3
	elif roll > 80:
		count = 2
	var pool: Array = []
	for enemy in enemies:
		for item_id in enemy.get("drops", []):
			if int(item_id) > 0:
				pool.append(int(item_id))
	if pool.is_empty():
		pool = [8037, 8038]
	for i in count:
		var item_id := int(pool[_rng.randi_range(0, pool.size() - 1)])
		_rewards.add_drop(item_id, 1)
		_popup(caster, "得 " + GameData.item_name(item_id), GOLD)
		await _delay(0.2)
	_log_battle("  探宝获得 %d 件" % count)

func _reveal_traps() -> void:
	_redraw_board()

func _reveal_treasures() -> void:
	_treasure_revealed = true
	_redraw_board()

## 单位走到陷阱格时触发：伤害 = 陷阱类型 × 固定基数。
## 移动技能 334 飘浮免疫陷阱，337 解除陷阱会直接拆除。
func _check_trap(unit: Dictionary) -> void:
	for i in range(_trap_cells.size() - 1, -1, -1):
		var trap: Dictionary = _trap_cells[i]
		if trap["cell"] != unit["cell"]:
			continue
		if bool(trap["ally"]) == bool(unit["ally"]):
			continue
		if BattleRules.has_passive(unit, "float_move"):
			_log_battle("  %s 飘浮避开陷阱" % String(unit["name"]))
			continue
		if BattleRules.has_passive(unit, "disarm_trap"):
			_trap_cells.remove_at(i)
			_popup(unit, "解陷", Color(0.7, 0.95, 0.75))
			_log_battle("  %s 解除了陷阱" % String(unit["name"]))
			_redraw_board()
			continue
		if BattleRules.has_status(unit, 12):
			_log_battle("  %s 御风避开陷阱" % String(unit["name"]))
			_trap_cells.remove_at(i)
			continue
		var damage := maxi(1, 30 * int(trap["kind"]))
		_apply_damage(unit, damage)
		_popup(unit, "陷阱 %d" % damage, Color(0.9, 0.5, 0.4))
		_trap_cells.remove_at(i)
		_redraw_board()
		return

## 移动技能 338-340 自愈 / 341-342 回气：每移动 1 格恢复上限的百分比。
func _apply_move_regen(unit: Dictionary) -> void:
	if bool(unit["ally"]):
		var heal_pct := BattleRules.passive_value(unit, "move_heal", "pct", 0)
		if heal_pct > 0 and int(unit["hp"]) < int(unit["max_hp"]):
			var amount := maxi(1, int(int(unit["max_hp"]) * heal_pct / 100.0))
			unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + amount)
		var mp_pct := BattleRules.passive_value(unit, "move_mp", "pct", 0)
		if mp_pct > 0 and int(unit["mp"]) < int(unit["max_mp"]):
			var mp_amount := maxi(1, int(int(unit["max_mp"]) * mp_pct / 100.0))
			unit["mp"] = mini(int(unit["max_mp"]), int(unit["mp"]) + mp_amount)

func _move_unit_to_cell(unit: Dictionary, cell: Vector2i) -> void:
	unit["cell"] = cell
	unit["node"].position = cell_to_px(cell.x, cell.y)
	unit["node"].z_index = (cell.x + cell.y) * 10 + 20
	_update_occupied()

## 原版 sub_444BB0 召唤分发（映射见 SUMMON_BY_SKILL）。
func _summon_skill_id(skill_id: int) -> bool:
	return SUMMON_BY_SKILL.has(skill_id)

func _summon_units(caster: Dictionary, skill_id: int) -> void:
	var picks: Array = SUMMON_BY_SKILL.get(skill_id, [])
	if picks.is_empty():
		return
	var summon_index := int(picks[0])
	if picks.size() > 1:
		summon_index = int(picks[_rng.randi_range(0, picks.size() - 1)])
	var level := int(caster["level"])
	if skill_id != 222:
		level = maxi(1, level + _rng.randi_range(0, 3) - 4)
	var cell := _summon_cell(caster["cell"])
	if cell.x < 0:
		hint_label.text = "战场已满，召唤失败"
		return
	var warpc_id := summon_index + 36
	var unit := _make_summon_unit(warpc_id, level)
	allies.append(unit)
	units.append(unit)
	_place_unit(unit, cell, 3)
	unit["next_time"] = float(caster["next_time"])
	_popup(unit, "召唤", Color(0.72, 0.86, 1.0))
	_log_battle("  召唤出 %s" % String(unit["name"]))

func _summon_cell(origin: Vector2i) -> Vector2i:
	for radius in range(1, 5):
		for offset in DIRS:
			var cell: Vector2i = origin + offset * radius
			if _can_place(cell):
				return cell
	return Vector2i(-1, -1)

func _make_summon_unit(warpc_id: int, level: int) -> Dictionary:
	var record := GameData.warpc(warpc_id)
	var stats := BattleRules.scaled_enemy_stats(record, level)
	var name := GameData.character_name(warpc_id)
	if name == "？？？":
		name = "召唤兽"
	var block := warpc_id + 12
	var attack_block := block
	var anim := GameData.attack_anim(warpc_id)
	if not anim.is_empty():
		attack_block = int(anim.get("block", block))
	var unit := {
		"ally": true,
		"id": -100 - warpc_id,
		"warpc_id": warpc_id,
		# 431094：召唤物与队伍同侧，但阵营字节为20，不能生成普通奖励。
		"battle_faction": 20,
		"slot": allies.size(),
		"name": name,
		"level": level,
		"enemy_power": 0,
		"hp": stats["hp"],
		"max_hp": stats["hp"],
		"mp": stats["mp"],
		"max_mp": stats["mp"],
		"atk": stats["atk"],
		"def": stats["def"],
		"hit": stats["hit"],
		"eva": stats["eva"],
		"spd": stats["spd"],
		"luk": stats["luk"],
		"mov": stats["mov"],
		"cell": Vector2i(-1, -1),
		"facing": 3,
		"anim_group": 3,
		"anim_kind": "idle",
		"action_active": false,
		"action_record": {},
		"action_frame": 0,
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": {},
		"portrait": int(record.get("portrait", 0)),
		"skills": GameData.unit_skills(warpc_id),
		"magic_def": int(record.get("magic_def", 0)),
		"immunity": 0,
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": 0,
		"jp_reward": 0,
		"gold_reward": 0,
		"drops": [],
		"summon": true,
	}
	unit["node"] = _make_unit_node(unit)
	return unit

func _compute_reachable(unit: Dictionary) -> Dictionary:
	navigation.configure(grid, _obstacle_cells)
	return navigation.reachable(unit["cell"], BattleRules.stat(unit, "mov"), _occupied)

func _move_active_to(path: Array) -> void:
	_state = "busy"
	_clear_commands()
	_close_popup_panel()
	overlay.reachable = []
	overlay.targets = []
	_redraw_board()
	hint_label.text = ""
	await _move_unit_along(active, path)
	_state = "menu"

func _move_unit_along(unit: Dictionary, path: Array) -> void:
	if path.size() <= 1:
		return
	_set_anim(unit, "walk")
	unit["moved_steps"] = path.size() - 1
	for i in range(1, path.size()):
		var next: Vector2i = path[i]
		unit["anim_group"] = _dir_group(next - unit["cell"])
		unit["facing"] = unit["anim_group"]
		var target_pos := cell_to_px(next.x, next.y)
		var tween := create_tween()
		tween.tween_property(unit["node"], "position", target_pos, 0.26)
		await tween.finished
		unit["cell"] = next
		unit["node"].z_index = (next.x + next.y) * 10 + 20
		_update_occupied()
		if unit == active:
			overlay.active_cell = next
			_redraw_board()
		_check_trap(unit)
		if not bool(unit["alive"]):
			break
		_apply_move_regen(unit)
	_set_anim(unit, "idle")

func _set_anim(unit: Dictionary, kind: String) -> void:
	if String(unit["anim_kind"]) != kind:
		unit["anim_kind"] = kind
		unit["anim_frame"] = 0
		unit["anim_timer"] = 0.0
		unit["anim_hold"] = 0.0
		_set_unit_frame(unit, true)

func _unit_at(cell: Vector2i) -> Dictionary:
	for unit in units:
		if bool(unit["alive"]) and unit["cell"] == cell:
			return unit
	return {}

func _foes_in_range(unit: Dictionary, range_value: int) -> Array:
	var result: Array = []
	for other in units:
		if not bool(other["alive"]):
			continue
		if bool(other["ally"]) == bool(unit["ally"]):
			continue
		if _grid_dist(unit["cell"], other["cell"]) <= range_value:
			result.append(other)
	return result

func _allies_in_range(unit: Dictionary, range_value: int, include_self: bool) -> Array:
	var result: Array = []
	for other in units:
		if not bool(other["alive"]) or not bool(other["ally"]):
			continue
		if other == unit and not include_self:
			continue
		if _grid_dist(unit["cell"], other["cell"]) <= range_value:
			result.append(other)
	return result

func _living_allies() -> Array:
	var result: Array = []
	for unit in units:
		if bool(unit["alive"]) and bool(unit["ally"]):
			result.append(unit)
	return result

func _living_enemies() -> Array:
	var result: Array = []
	for unit in units:
		if bool(unit["alive"]) and not bool(unit["ally"]):
			result.append(unit)
	return result

## 原版 sub_43D53C:134-158 / sub_43D8B0:162-195 的阵营判定以**施法者**为基准
## （byte_9DF761 按 10 分组比较），不是以玩家视角。敌方施法时其“同阵营”是其它敌人，
## “对立阵营”才是我方；因此所有效果区池都必须相对施法者求，不能写死 _living_allies。
func _side_of_caster(caster: Dictionary, same: bool) -> Array:
	var result: Array = []
	for unit in units:
		if not bool(unit["alive"]):
			continue
		if (bool(unit["ally"]) == bool(caster["ally"])) != same:
			continue
		result.append(unit)
	return result

func _target_cells(targets: Array) -> Array:
	var cells: Array = []
	for unit in targets:
		cells.append(unit["cell"])
	return cells

func _grid_dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

func _begin_turn_effects(unit: Dictionary) -> void:
	if not bool(unit["alive"]):
		return
	# 中毒：生命与内力各 -15%
	if BattleRules.has_status(unit, 27):
		var poison_hp := maxi(1, int(int(unit["max_hp"]) * 0.15))
		var poison_mp := maxi(1, int(int(unit["max_mp"]) * 0.15))
		unit["hp"] = maxi(0, int(unit["hp"]) - poison_hp)
		unit["mp"] = maxi(0, int(unit["mp"]) - poison_mp)
		_popup(unit, "毒 -%d" % poison_hp, Color(0.6, 0.5, 0.9))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	# 燃烧：生命 -15%（期间受到伤害加倍在 _roll_damage 中处理）
	if BattleRules.has_status(unit, 22):
		var burn := maxi(1, int(int(unit["max_hp"]) * 0.15))
		unit["hp"] = maxi(0, int(unit["hp"]) - burn)
		_popup(unit, "燃 -%d" % burn, Color(0.95, 0.55, 0.3))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	# 封印 / 冰冻：流失内力与生命
	if BattleRules.has_status(unit, 21):
		var seal_hp := maxi(1, int(int(unit["max_hp"]) * 0.10))
		var seal_mp := maxi(1, int(int(unit["max_mp"]) * 0.10))
		unit["hp"] = maxi(0, int(unit["hp"]) - seal_hp)
		unit["mp"] = maxi(0, int(unit["mp"]) - seal_mp)
		_popup(unit, "封 -%d" % seal_hp, Color(0.7, 0.6, 0.95))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	if BattleRules.has_status(unit, 23):
		var ice_mp := maxi(1, int(int(unit["max_mp"]) * 0.25))
		unit["mp"] = maxi(0, int(unit["mp"]) - ice_mp)
		_popup(unit, "冰 -%d" % ice_mp, Color(0.6, 0.8, 1.0))
	# 针灸：每次行动回复已失去生命/内力的 50%
	if BattleRules.has_status(unit, 30):
		var lost_hp := int(unit["max_hp"]) - int(unit["hp"])
		var lost_mp := int(unit["max_mp"]) - int(unit["mp"])
		if lost_hp > 0:
			unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + int(lost_hp * 0.5))
			_popup(unit, "+%d" % int(lost_hp * 0.5), GREEN)
		if lost_mp > 0:
			unit["mp"] = mini(int(unit["max_mp"]), int(unit["mp"]) + int(lost_mp * 0.5))

func _team_dead(team: Array) -> bool:
	for unit in team:
		if bool(unit["alive"]):
			return false
	return true

func _refresh_all_ui() -> void:
	battle_hud.refresh_party(active, units)
	battle_hud.refresh_active(active)
	_refresh_unit_huds()

func _portrait_texture(portrait_id: int) -> Texture2D:
	# 原版 Fa.JVG 每角色两块：2*id = 70×70 大头像、2*id+1 = 35×35 小头像。
	# portrait_id=0 是主角，对应 Fa 块0，不能当作「无头像」跳过。
	if portrait_id < 0:
		return null
	var manifest := _manifest("Fa")
	var blocks: Array = manifest.get("blocks", [])
	var block := portrait_id * 2
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frames.is_empty():
		return null
	var png := String(frames[0].get("png", ""))
	if png.is_empty():
		return null
	return Assets.load_texture("jvg/Fa/" + png)

func _popup(
		unit: Dictionary,
		text: String,
		color: Color,
		vertical_offset: float = 0.0,
		allow_dead: bool = false
	) -> void:
	if unit.is_empty() or (not allow_dead and not bool(unit["alive"])):
		return
	var label: BattleFloatText = FLOAT_TEXT_SCENE.instantiate()
	hud_root.add_child(label)
	var foot: Vector2 = unit["node"].get_global_transform().origin
	label.play(_font, text, color, foot + Vector2(-40, -108.0 * _stage_scale - 24 + vertical_offset))

func _show_result(result: int) -> void:
	result_root.begin_result()
	var result_sprite := 13
	var log_lines: Array = []
	var exp_lines: Array = []
	if result == 1:
		result_sprite = 12
		var living := _living_allies()
		_rewards.grant_rewards(living, _rng)
		exp_lines.append("[color=#8ff0f0]获得 Exp[/color]  [color=#ffe066]%d[/color]" % _rewards.shared_exp)
		exp_lines.append("[color=#8ff0f0]获得 JP [/color]  [color=#ffe066]%d[/color]" % _rewards.jp_pool)
		if _rewards.granted_gold > 0:
			exp_lines.append("[color=#8ff0f0]获得金钱[/color]  [color=#ffe066]%d[/color]" % _rewards.granted_gold)
		for line in _rewards.level_lines:
			exp_lines.append("[color=#9fd6ff]%s[/color]" % String(line))
		log_lines = _battle_log.duplicate()
		if log_lines.is_empty():
			log_lines.append("敌军已被击退。")
	elif result == 2:
		log_lines.append("超过回合限制，被迫撤退。")
	elif result == -1:
		log_lines.append("队伍脱离了战斗。")
	else:
		log_lines.append("队伍败下阵来……")
	# 失败时不显示上一场的掉落；奖励事务仍只在胜利时提交。
	await result_root.show_lines(result_sprite, exp_lines, _rewards.drop_lines if result == 1 else [], log_lines)
	_rewards.write_back_party(allies)
	hint_label.text = ""
	_clear_commands()
	_refresh_unit_huds()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] result=", result, " exp=", _rewards.exp_pool, " jp=", _rewards.jp_pool, " gold=", _rewards.gold_pool, " drops=", _rewards.drop_lines)
	var result_shot := OS.get_environment("SANGUO_RESULT_SHOT")
	if not result_shot.is_empty():
		await _delay(1.4)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var shot_err := image.save_png(result_shot)
		print("[battle] result shot=", result_shot, " err=", shot_err)
	var wait_limit := 1.2 if (_auto_mode or _debug_auto) else 3.0
	if OS.get_environment("SANGUO_BATTLE_HOLD_RESULT") == "1":
		wait_limit = 60.0
	await result_root.wait_for_confirmation(wait_limit)

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if result_root.waiting:
		if event is InputEventMouseButton and event.pressed:
			result_root.confirmed = true
			accept_event()
		return
	if event is InputEventMouseMotion:
		var cell := cell_from_screen(event.position)
		overlay.hover = cell
		overlay.show_hover = _state == "select_move" or _state == "select_target"
		_redraw_board()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			_on_cancel()
			accept_event()
			return
		if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
			return
		if _state == "select_move" or _state == "select_target":
			var cell := cell_from_screen(mouse.position)
			if cell.x >= 0:
				await _on_board_click(cell)
				accept_event()
		return

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if result_root.waiting:
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE or event.keycode == KEY_ESCAPE):
			result_root.confirmed = true
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		_on_cancel()
		get_viewport().set_input_as_handled()

func _on_cancel() -> void:
	if _state == "select_target":
		_state = "menu"
		_targets = []
		_pending_skill = {}
		overlay.targets = []
		overlay.reachable = _compute_reachable(active).keys()
		_redraw_board()
		_open_action_menu(active)
	elif popup_panel.visible:
		_close_popup_panel()
		_open_action_menu(active)
	elif _state == "menu" and not _moved:
		_state = "select_move"
		_reachable = _compute_reachable(active)
		overlay.reachable = _reachable.keys()
		_redraw_board()
		_build_move_commands(active)

func _fade_to(alpha: float, duration: float) -> void:
	black_fade.visible = true
	var tween := create_tween()
	tween.tween_property(black_fade, "modulate:a", alpha, maxf(0.01, duration))
	await tween.finished
	if alpha <= 0.01:
		black_fade.visible = false

## 调试用时间倍速：战斗期间把 Engine.time_scale 抬到 N（默认 1 = 原速）。
## 只压缩播放时长，不改变回合顺序、伤害、命中与奖励。一局 5 回合的普通战斗原速
## 约 2 分钟，整条主线几十场战斗无法在验收里跑完。
func _start_speed_scale() -> void:
	if _debug_speed > 1.0:
		Engine.time_scale = _debug_speed

func _end_speed_scale() -> void:
	Engine.time_scale = 1.0

func _delay(seconds: float) -> void:
	var remaining := maxf(0.0, seconds)
	while remaining > 0.0:
		await get_tree().process_frame
		remaining -= get_process_delta_time()

func _play_battle_bgm() -> void:
	# 原版 sub_43CA64 按玩家平均等级挑 23/24/25 号曲目。
	var total := 0
	var count := 0
	for unit in allies:
		total += int(unit.get("level", 1))
		count += 1
	var avg := 1 if count == 0 else int(float(total) / float(count))
	var track := 23
	if avg >= 30:
		track = 25
	elif avg >= 15:
		track = 24
	_battle_bgm = track
	Audio.play_bgm(track, true)

func _restore_scene_bgm() -> void:
	if _battle_bgm < 0:
		return
	_battle_bgm = -1
	var scene_id := GameState.current_scene
	if scene_id >= 0:
		var music := GameState.music_for_scene(scene_id)
		if music >= 0:
			Audio.play_bgm(music, true)
			return
	var fallback := GameData.scene_default_music(scene_id)
	if fallback >= 0:
		Audio.play_bgm(fallback, true)
	else:
		Audio.stop_bgm()

func _cleanup() -> void:
	for unit in units:
		var node: Node = unit.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	units.clear()
	allies.clear()
	enemies.clear()
	active = {}
	_occupied.clear()
	_reachable.clear()
	_targets.clear()
	_pending_skill = {}
	_pending_item = -1
	background.texture = null
	background.visible = false
	if overlay != null:
		overlay.reachable = []
		overlay.targets = []
		overlay.active_cell = Vector2i(-1, -1)
		_redraw_board()
	if hud_root != null:
		for child in hud_root.get_children():
			child.queue_free()
	if cmd_root != null:
		cmd_root.clear()
	popup_panel.clear()
	popup_panel.visible = false
	_popup_kind = &""
	result_root.visible = false
	black_fade.visible = false
	# 行动名框在战斗结束路径上不会回到 _open_action_menu，必须显式复位，
	# 否则下一场开局会带着上一场的「移 動」框且信息栏保持收起。
	_show_action_name("")
	_restore_scene_bgm()
	_state = "idle"
	_fleeing = false
	result_root.waiting = false
	battle_hud.clear()

func _ai_try_skill(unit: Dictionary, target: Dictionary) -> bool:
	var decision := BattleAI.choose_skill(unit, target, units, _rng)
	if decision.is_empty():
		return false
	_pending_skill = decision["skill"]
	var victim: Dictionary = decision["victim"]
	if victim.is_empty():
		return false
	var old_active := active
	active = unit
	await _execute_skill(victim)
	active = old_active
	return true

func _on_command_selected(command: StringName) -> void:
	match command:
		&"move": _on_move_pressed()
		&"attack": _on_attack_pressed()
		&"skill": _on_skill_pressed()
		&"item": _on_item_pressed()
		&"defend": _on_defend_pressed()
		&"wait": _on_wait_pressed()
		&"flee": _on_flee_pressed()

func _redraw_board() -> void:
	overlay.update_markers(_trap_cells, _obstacle_cells, units, _treasure_revealed)
	overlay.queue_redraw()

func _end_ai_turn() -> void:
	_state = "busy"
	_set_anim(active, "idle")
	_unit_turn_done.emit()
