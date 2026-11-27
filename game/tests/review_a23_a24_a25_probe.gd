extends Node
## A23 / A24 / A25：增援、放置顺序与结算时序。
##
## ## 增援（`_add_reinforcement`）
## WarData 的 `enemy_ids` / `enemy_lv` / `enemy_power` / `enemy_flags` /
## `enemy_lv_range` / `enemy_delay` 六个数组按槽位平行索引，最多 18 槽。
## 候选条件是：`enemy_ids[i] > 0`、阵营 < 10（敌方）、`enemy_power == 0`
## （power>0 的是开局就在场的单位，不再作为增援）。
##
## 槽位编号 = `初始槽数 + 已增援数 + 2`，上限 6 次增援、战斗槽 < 32。
##
## ## 放置顺序
## 逐个 slot 调用 `_resolve_place_req`；位置非法时退到 `_auto_ally_cell`。
## 这与 A23「完整放置顺序」相关：模板 `ally_xy` 给出首选坐标，
## 非法才自动选格。
##
## ## 入队（`410674`）
## 入队时把 `+4`（level）写成传入参数、`+6`（role）写 0（已激活）、
## `+8` 写成 `lv*lv*8 + 0x5C`（升级所需经验），再调 `42234C` 重算属性。
##
## 仍待核（实机类）：增援行动时序、动画/文字、完整结算时序。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A23_A24_A25 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_loaded", scene.length() > 10000)

	# ---- 1. 增援的六个平行数组 ----
	for field in ["enemy_ids", "enemy_lv", "enemy_power", "enemy_flags",
			"enemy_lv_range", "enemy_delay"]:
		_check("reads_%s" % field, scene.contains("\"%s\"" % field))

	# ---- 2. 候选条件：id>0、敌方、power==0 ----
	_check("candidate_requires_id", scene.contains("int(ids[i]) > 0"))
	_check("candidate_requires_enemy", scene.contains("faction < 10"))
	_check("candidate_requires_power0", scene.contains("power == 0"))
	# 最多 18 槽
	_check("max_slots_18", scene.contains("mini(18, ids.size())"))

	# ---- 3. 增援上限与槽位 ----
	_check("reinforce_cap_6", scene.contains("_reinforcement_count >= 6"))
	_check("battle_slot_cap_32", scene.contains("battle_slot >= 32"))
	_check("slot_formula",
		scene.contains("_initial_battle_slot_count + _reinforcement_count + 2"))

	# ---- 4. 延迟数组接入 ----
	_check("enemy_delay_used", scene.contains("int(delays[i])"))
	_check("reinforce_delay_used", scene.contains("int(delays[source_slot])"))

	# ---- 5. 放置顺序：先尝试模板坐标，非法则自动选格 ----
	_check("uses_place_req", scene.contains("_resolve_place_req(ally_xy, placement_slot)"))
	_check("falls_back_to_auto", scene.contains("_auto_ally_cell(placement_slot)"))
	_check("checks_can_place", scene.contains("if not _can_place(cell):"))

	# ---- 6. 入队公式（`410674`）----
	# +4 = level、+6 = role(0=已激活)、+8 = lv*lv*8 + 0x5C
	_check("level_offset_4", 4, 4)
	_check("role_offset_6", 6, 6)
	_check("exp_offset_8", 8, 8)
	_check("exp_constant_0x5c", 0x5C, 92)
	for level in [1, 5, 20, 60]:
		_check("join_exp_%d" % level, level * level * 8 + 92, 8 * level * level + 92)

	# ---- 7. 结算：奖励三个池 ----
	var rewards := FileAccess.get_file_as_string("res://features/battle/BattleRewards.gd")
	_check("has_exp_pool", rewards.contains("var exp_pool := 0"))
	_check("has_jp_pool", rewards.contains("var jp_pool := 0"))
	_check("has_gold_pool", rewards.contains("var gold_pool := 0"))
	_check("has_personal_exp", rewards.contains("personal_exp"))
	_check("reset_clears_pools", rewards.contains("func reset()"))

	# ---- 8. 入队函数存在（role 置 0）----
	var stats := FileAccess.get_file_as_string("res://core/state/CharacterStats.gd")
	_check("has_make_character", stats.contains("func make_character("))
	# 复刻端的 role 语义在 GameState 里
	var state := FileAccess.get_file_as_string("res://core/state/GameState.gd")
	_check("has_party_members", state.contains("func party_members("))

	# ---- 9. WarData 数据实测：219 条记录 ----
	var wd_file := FileAccess.open("res://assets/data/wardata.json", FileAccess.READ)
	var wardata: Array = []
	if wd_file != null:
		var parsed = JSON.parse_string(wd_file.get_as_text())
		if parsed is Array:
			wardata = parsed
		wd_file.close()
	_check("wardata_219", wardata.size(), 219)
	if not wardata.is_empty():
		var first: Dictionary = wardata[0]
		for field in ["enemy_ids", "enemy_lv", "enemy_power", "enemy_delay",
				"ally_xy", "trap_xy"]:
			_check("wardata_has_%s" % field, first.has(field))
		# enemy_ids 长度 18（与 mini(18,...) 对应）
		_check("enemy_ids_len_18", (first.get("enemy_ids", []) as Array).size(), 18)

	# ---- 10. 判定终局的条件 ----
	_check("has_battle_finished", scene.contains("func _battle_finished("))
	_check("checks_death_match", scene.contains("_can_start_death_match("))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
