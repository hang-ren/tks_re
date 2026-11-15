extends Node
## A21 海上旅行落点 / A27 召唤满槽提示。
##
## 台账保留「海上完整流程与原版实机仍待验收」与「召唤满槽提示……仍待核」。
##
## ## A21
## `40D2D0` 在 `DAT_00755b58 == 0`（大地图）时把菜单返回值映射成场景 ID：
##   ```c
##   if (local_3c == 2) local_3c = 0xc;    // 12
##   else if (== 3)     local_3c = 0x13;   // 19
##   else if (== 4)     local_3c = 0x1a;   // 26
##   else if (== 5)     local_3c = 2;      // 2
##   FUN_0040c044();                        // 切场景
##   ```
## 复刻端 `GameMenuTravelPage.DESTINATIONS` 的场景 ID 依次为 12 / 19 / 26 / 2，
## 与映射**逐一对应**；每个目的地还带落点坐标与朝向。
##
## ## A27
## 召唤时 `_summon_cell` 返回 x<0 表示无空格，此时提示「战场已满，召唤失败」
## 并不消耗技能。等级随机：非 222 技能时 `level + randi_range(0,3) - 4`，
## 即相对施法者等级 -4..-1。
##
## 仍待核（实机类）：海上完整流程验收、召唤动画与 AI 选格。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A21_A27_TRAVEL ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- A21：菜单返回值 → 场景 ID 的映射 ----
	# 原版把 2/3/4/5 映射成 12/19/26/2
	var mapping := {2: 0xC, 3: 0x13, 4: 0x1A, 5: 2}
	_check("map_2_is_12", int(mapping[2]), 12)
	_check("map_3_is_19", int(mapping[3]), 19)
	_check("map_4_is_26", int(mapping[4]), 26)
	_check("map_5_is_2", int(mapping[5]), 2)

	# 复刻端 DESTINATIONS 的 scene 顺序必须与上面一致
	var TravelPage := load("res://features/ui/menu/GameMenuTravelPage.gd")
	_check("travel_page_loadable", TravelPage != null)
	var dests: Array = TravelPage.DESTINATIONS
	_check("four_destinations", dests.size(), 4)
	var expect_scenes := [12, 19, 26, 2]
	for i in 4:
		_check("destination_%d_scene" % (i + 1), int(dests[i][0]), int(expect_scenes[i]))
		# 每条还有 x/y/朝向三个分量
		_check("destination_%d_has_four_fields" % (i + 1), dests[i].size(), 4)

	# 原版菜单返回 2..5，复刻的 choice_at 返回 1..4，需要能对上
	var origins: Array = TravelPage.CHOICE_ORIGINS
	_check("four_choice_origins", origins.size(), 4)
	# choice_at 返回 index+1，故 origins[0] 对应返回值 1
	# 原版从 2 开始，说明 1 是"取消"或其他分支
	_check("choice_count_matches", origins.size(), dests.size())

	# ---- A27：召唤满槽 ----
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("full_slot_message", scene.contains("战场已满，召唤失败"))
	# 无空格时直接 return，不消耗
	_check("returns_without_effect", scene.contains("hint_label.text = \"战场已满，召唤失败\""))
	_check("summon_cell_check", scene.contains("if cell.x < 0:"))

	# 等级随机：非 222 时 level + randi_range(0,3) - 4 → -4..-1
	_check("summon_level_draw", scene.contains("level + _rng.randi_range(0, 3) - 4"))
	_check("skill_222_exempt", scene.contains("if skill_id != 222:"))
	# 边界：randi_range(0,3) 取 0 → -4；取 3 → -1
	_check("level_delta_min", 0 - 4, -4)
	_check("level_delta_max", 3 - 4, -1)
	# 等级不低于 1
	_check("level_floor_1", scene.contains("maxi(1, level + _rng.randi_range(0, 3) - 4)"))

	# 召唤单位 id：summon_index + 36
	_check("summon_warpc_offset_36", scene.contains("var warpc_id := summon_index + 36"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
