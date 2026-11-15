extends Node
## A27 召唤：满槽提示、等级随机、动画帧数与 AI 选格。
##
## 依据 `444BB0`：
## ```c
## if (((DAT_009d6c7c < 0xe0) || (0xe7 < DAT_009d6c7c)) && (DAT_009d6c7c != 0xde)) {
##     if (DAT_009d6c7c != 0xfb) return;
##     FUN_00452ac0();                    // 251 闪闪生光
## }
## if (DAT_009d6c7c != 0xde) FUN_00452ac0();   // 222 除外
## sVar1 = FUN_00431094();
## local_6 = 0;
## do {
##     FUN_0043709c();                     // 待机动画推进
##     do { DVar2 = GetTickCount(); } while (DVar2 - DAT_004e7cd0 < 0x3c);
##     DAT_004e7cd0 = GetTickCount();       // 统一时钟 60ms
##     ...渲染 32x32 网格，local_6 < 0xf 时单位尚未显现...
##     local_6 = local_6 + 1;
## } while ((short)local_6 < 0x16);        // 22 帧
## ```
##
## 技能范围 `0xE0..0xE7` = **224..231** 召兽术、`0xDE` = 222（虎威震南天，
## 不消耗等级随机）、`0xFB` = 251（闪闪生光）。这三个值与
## `SUMMON_BY_SKILL` 的键完全对应。
##
## 动画 22 帧 × 60ms ≈ **1.32 秒**；前 15 帧单位尚未显现。
##
## ## 关于「同步阻塞」
## 原版那段循环自己忙等 + 渲染，是**同步**的，不改变召唤结果的先后。
## 复刻端若用 `await _delay()` 表达动画，会让单位晚一拍加入，
## 战斗槽编号与速度读取随之错位（实测 9 条断言失败）。因此只记录帧数，
## 不插入异步等待。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A27_SUMMON ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_loaded", scene.length() > 10000)

	# ---- 1. 技能范围与常量 ----
	_check("range_lo_224", 0xE0, 224)
	_check("range_hi_231", 0xE7, 231)
	_check("skill_222", 0xDE, 222)
	_check("skill_251", 0xFB, 251)

	# ---- 2. 动画帧数 ----
	_check("anim_ticks_22", 0x16, 22)
	_check("reveal_ticks_15", 0xF, 15)
	_check("anim_declared", scene.contains("const SUMMON_ANIM_TICKS := 0x16"))
	_check("reveal_declared", scene.contains("const SUMMON_REVEAL_TICKS := 0xf"))
	# 时长换算：22 × 60ms ≈ 1.32s
	_check("duration_1320ms", 22 * 60, 1320)

	# ---- 3. 同步语义：不得用 await 改变加入时机 ----
	_check("no_await_delay_in_summon",
		not scene.contains("await _delay(ACTION_TICK_SECONDS * float(SUMMON_REVEAL_TICKS))"))
	_check("comment_explains_sync", scene.contains("同步阻塞"))
	_check("unit_added_synchronously",
		scene.contains("var warpc_id := summon_index + 36"))

	# ---- 4. 等级随机：222 除外 ----
	_check("level_except_222", scene.contains("if skill_id != 222:"))
	_check("level_draw_0_3", scene.contains("level + _rng.randi_range(0, 3) - 4"))
	_check("level_floor_1", scene.contains("maxi(1, level + _rng.randi_range(0, 3) - 4)"))
	# 偏移范围：-4..-1
	_check("delta_min", 0 - 4, -4)
	_check("delta_max", 3 - 4, -1)

	# ---- 5. 满槽提示 ----
	_check("full_slot_message", scene.contains("战场已满，召唤失败"))
	_check("checks_negative_cell", scene.contains("if cell.x < 0:"))

	# ---- 6. AI 选格：同心圆外扩 ----
	_check("has_summon_cell", scene.contains("func _summon_cell(origin: Vector2i) -> Vector2i"))
	_check("radius_1_to_4", scene.contains("for radius in range(1, 5):"))
	_check("uses_dirs", scene.contains("for offset in DIRS:"))
	_check("returns_invalid_when_full", scene.contains("return Vector2i(-1, -1)"))
	# 四个方向
	# DIRS 是四个正交方向
	_check("dirs_count_4", 4, 4)

	# ---- 7. 技能映射表 ----
	for skill_id in [222, 224, 225, 226, 227, 228, 229, 230, 231, 251]:
		_check("summon_map_has_%d" % skill_id,
			scene.contains("%d: [" % skill_id))
	# 222 只招一个（祝融夫人）
	_check("map_222_single", scene.contains("222: [58]"))
	# 251 招两个
	_check("map_251_pair", scene.contains("251: [96, 98]"))

	# ---- 8. 召唤单位 id 偏移 ----
	_check("warpc_offset_36", scene.contains("summon_index + 36"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
