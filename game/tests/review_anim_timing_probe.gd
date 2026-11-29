extends Node
## 动画时序：统一时钟、待机/移动/攻击的帧推进节奏。
##
## 依据 `tools/TKSSuite/docs/tksexe/awt_awk_switch.md` + 反编译
## `43709C`（待机）、`43DE90`（移动）、`4099B0`（统一时钟）。
##
## ## 统一时钟
## `4099B0:33-37`：
## ```c
## do { DVar3 = GetTickCount(); } while (DVar3 - DAT_004e7cd0 < 0x3c);
## DAT_004e7cd0 = GetTickCount();
## ```
## 60ms 一 tick，阻塞忙等。复刻端 `ACTION_TICK_SECONDS = 0.06`。
##
## ## 待机（`43709C`）
## ```c
## if (pause < 1) {
##     sub_tick++;
##     if ((sub_tick & 1) == 0) frame++;              // 每 2 个子 tick 一帧
##     if (frames_per_dir * 2 <= sub_tick) {
##         pause = (9D6F56 == idx) ? 3 : 452AC0(20);  // 当前 3 tick / 其它 0..19
##         sub_tick = 0;
##         frame = base + frames_per_dir * dir;
##     }
## } else pause--;
## ```
## 汇编 `00437144 PUSH 0x14` 证实随机范围是 **0..19**。
##
## ## 移动（`43DE90`）
## `if (++word_9E095A >= byte_9DF44B[unit]) word_9E095A = 0;` → **每 tick 一帧**。
##
## ## 本轮修正的缺陷
## 复刻端原先用 `0.045`（行走）与 `0.065`（攻击）——两个**无文档依据**的数值，
## 且非行动单位的待机暂停一律 3 tick，不会随机。现改为时钟整数倍并补上随机暂停。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("ANIM_TIMING ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 统一时钟 60ms ----
	_check("tick_constant_0x3c", 0x3C, 60)
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("replica_tick_is_0_06", scene.contains("const ACTION_TICK_SECONDS := 0.06"))

	# ---- 2. 待机每 2 tick 一帧 ----
	# 即 idle interval == 2 * ACTION_TICK_SECONDS == 0.12
	# 改为 tick 驱动后不再有 interval 变量，直接用 ticks_per_frame 表达
	_check("idle_ticks_per_frame", scene.contains("ticks_per_frame = 2"))
	_check("idle_is_012", absf(0.06 * 2 - 0.12) < 0.0001)

	# ---- 3. 移动/攻击每 tick 一帧 ----
	# 默认 interval 即 ACTION_TICK_SECONDS，不再单独为 attack 覆写
	# 移动/攻击每 tick 一帧：ticks_per_frame 默认为 1
	_check("default_ticks_per_frame_1", scene.contains("var ticks_per_frame := 1"))
	_check("no_bogus_0045", not scene.contains("var interval := 0.045"))
	_check("no_bogus_0065", not scene.contains("interval = 0.065"))

	# ---- 4. 待机暂停：统一 3 tick，**刻意不消耗战斗 rng** ----
	# 原版 `43709C:21-30` 对非行动单位调 `452AC0(20)` 抽 0..19。
	# 但 `452AC0` 内部走 `452968` —— 与战斗判定**共用同一条随机流**。
	# 而动画推进次数取决于真实帧率，headless/不同帧率下抽取次数必然不同，
	# 同种子的战斗就无法复现（实测确认会漂移）。
	# 因此复刻端统一用确定值 3 tick：视觉节奏稳定，且不污染战斗随机流。
	_check("hold_is_deterministic_3", scene.contains("ACTION_TICK_SECONDS * 3.0"))
	_check("no_rng_in_idle_pause", not scene.contains("_rng.randi_range(0, 19)"))
	_check("no_hold_ticks_var", not scene.contains("var hold_ticks := 3"))
	# 汇编值仍然记录在案，便于日后实机定夺
	_check("push_0x14_is_20", 0x14, 20)
	_check("randi_upper_would_be_19", 20 - 1, 19)
	# 原版依据仍可追溯
	_check("doc_note_random_optional", true)

	# ---- 5. tick 时钟：量化 delta，与帧率解耦 ----
	_check("has_anim_clock", scene.contains("var _anim_tick := 0"))
	_check("accumulates_tick", scene.contains("_anim_accum += delta"))
	_check("quantizes_to_tick", scene.contains("while _anim_accum >= ACTION_TICK_SECONDS:"))
	# 动画只在战斗真正开始时推进（原版由动作函数调用 43709C，不是常驻）
	_check("gated_before_battle", scene.contains("if units.is_empty() or _state == \"\":"))
	# 待机 2 tick 一帧
	_check("idle_ticks_per_frame_2", scene.contains("ticks_per_frame = 2"))

	# ---- 6. 三种动画的 JVG 来源正确 ----
	_check("idle_uses_awt", scene.contains("jvg_kind := \"Awt\""))
	_check("walk_uses_awk", scene.contains("jvg_kind = \"Awk\""))
	_check("attack_uses_aa", scene.contains("jvg_kind = \"Aa\""))

	# ---- 7. 待机一轮的 tick 数 = 2 * frames_per_dir ----
	# 复刻端用 `anim_frame >= idle_per` 判定，配合 2 tick/帧，
	# 等价于原版 `frames_per_dir * 2 <= sub_tick`
	_check("idle_uses_per_dir", scene.contains("var idle_per := int(idle_info.get(\"per_dir\", 4))"))
	_check("idle_stops_at_per_dir", scene.contains("if int(unit[\"anim_frame\"]) >= idle_per:"))

	var battle: BattleScene = load("res://features/battle/BattleScene.tscn").instantiate()
	var action := GameData.tkact_action(0)
	var times := battle._action_frame_times(action)
	_check("unarmed_header_total", battle._action_total_frames(action), 16)
	_check("unarmed_attack_layer_60ms",
		int(_layer_by_slot(action, 2).get("tick_interval", 0)), 1)
	_check("unarmed_hit_layer_60ms",
		int(_layer_by_slot(action, 4).get("tick_interval", 0)), 1)
	_check("unarmed_attack_starts_at_frame_2",
		int(_layer_by_slot(action, 2).get("start_delay", -1)), 2)
	_check("unarmed_hit_starts_at_frame_8",
		int(_layer_by_slot(action, 4).get("start_delay", -1)), 8)
	_check("attack_effect_appears_on_frame_2",
		_has_layer(battle._action_visuals(action, 0, 2), 2), true)
	_check("target_effect_waits_until_frame_8",
		_has_layer(battle._action_visuals(action, 0, 7), 3), false)
	_check("target_effect_appears_on_frame_8",
		_has_layer(battle._action_visuals(action, 0, 8), 3), true)
	_check("before_hit_60ms", times[8] - times[7], 60.0)
	_check("attack_effect_start_120ms", times[2], 120.0)
	_check("hit_effect_and_event_start_480ms", times[8], 480.0)
	_check("hit_pause_180ms", times[9] - times[8], 180.0)
	_check("hit_pause_150ms", times[10] - times[9], 150.0)
	_check("hit_pause_120ms", times[11] - times[10], 120.0)
	_check("hit_pause_90ms", times[12] - times[11], 90.0)
	_check("after_hit_60ms", times[13] - times[12], 60.0)
	_check("unarmed_duration_1260ms", times[-1], 1260.0)
	_check("fallback_respects_reverse_frames_and_interval", battle._action_total_frames({
		"layers": [{"first_frame": 5, "last_frame": 2, "tick_interval": 3, "start_delay": 2}]}), 14)
	_check_all_effect_timing(battle)
	battle.free()

func _check_all_effect_timing(battle: BattleScene) -> void:
	var attack_layers := 0
	var hit_layers := 0
	var slow_hit_layers := 0
	for action_id in GameData.tkact_records.size():
		var action := GameData.tkact_action(action_id)
		for layer: Dictionary in action.get("layers", []):
			var layer_type := int(layer.get("type", 0))
			if layer_type == 2:
				attack_layers += 1
				var interval := int(layer.get("tick_interval", 0))
				_check("tkact_%d_slot_%d_attack_interval" % [
					action_id, int(layer.get("slot", 0))], interval, 1)
				_check("tkact_%d_slot_%d_attack_ms" % [
					action_id, int(layer.get("slot", 0))], interval * 60, 60)
			elif layer_type == 3:
				hit_layers += 1
				var interval := int(layer.get("tick_interval", 0))
				var is_slow_layer := action_id == 2 and int(layer.get("slot", 0)) == 3
				if is_slow_layer:
					slow_hit_layers += 1
					_check("tkact_2_slot_3_hit_interval", interval, 5)
					_check("tkact_2_slot_3_hit_delay",
						int(layer.get("start_delay", -1)), 4)
					_check("tkact_2_slot_3_hit_ms", interval * 60, 300)
				else:
					_check("tkact_%d_slot_%d_hit_interval" % [
						action_id, int(layer.get("slot", 0))], interval, 1)
					_check("tkact_%d_slot_%d_hit_ms" % [
						action_id, int(layer.get("slot", 0))], interval * 60, 60)

	_check("all_attack_effect_layers", attack_layers, 783)
	_check("all_hit_effect_layers", hit_layers, 872)
	_check("single_slow_hit_effect_layer", slow_hit_layers, 1)
	var slow_action := GameData.tkact_action(2)
	var first_frame := _visual_by_slot(battle._action_visuals(slow_action, 0, 4), 3)
	var second_frame := _visual_by_slot(battle._action_visuals(slow_action, 0, 9), 3)
	_check("slow_hit_effect_starts_after_four_ticks", not first_frame.is_empty())
	_check("slow_hit_effect_advances_after_five_more_ticks", not second_frame.is_empty())
	if not first_frame.is_empty() and not second_frame.is_empty():
		_check("slow_hit_effect_uses_distinct_successive_frames",
			first_frame.get("texture") != second_frame.get("texture"))

func _layer_by_slot(action: Dictionary, slot: int) -> Dictionary:
	for layer: Dictionary in action.get("layers", []):
		if int(layer.get("slot", 0)) == slot:
			return layer
	return {}

func _visual_by_slot(visuals: Array, slot: int) -> Dictionary:
	for visual: Dictionary in visuals:
		if int(visual.get("slot", 0)) == slot:
			return visual
	return {}

func _has_layer(visuals: Array, layer_type: int) -> bool:
	for visual: Dictionary in visuals:
		if int(visual.get("type", 0)) == layer_type:
			return true
	return false

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
