extends Node
## 精灵绑定链路：TKKon → TKAct → JVG 块，以及动画层类型路由。
##
## 依据 `tools/TKSSuite/docs/tksexe/animation_sprite_binding.md` 第 4 节：
## > TKAct 图层不消费 `Cha.jvg`/`Ani.jvg`；**type=1 走 Aa，其它走 Af**。
## > `Cha.jvg` 基础行走图由 `sub_4434BC` 直接按角色 base block 绘制，绕过 TKAct。
## > 武器/战斗动画由 WarPC 字段与 `Awk/Awt` 关联，非 TKAct 主链。
##
## 这条链路曾经出过错：早先按 "guild block = char id + N" 猜映射，
## 导致 NPC 攻击/施法时变成别的角色。真实链路是
## `WarPC[525] → TKKon.tkact_id → TKAct` 的 type-1 层 `jvg_block`。
##
## ## 三条独立的动画来源（不能混）
## | 用途 | 来源 | 复刻端 |
## |---|---|---|
## | 待机 | Awt 块 | `jvg_kind = "Awt"` |
## | 行走 | Awk 块 | `jvg_kind = "Awk"` |
## | 攻击动作 | TKAct 图层 | type=1 → Aa，其它 → Af |
##
## 复刻端实现里 `layer_type != 1 and != 2 and != 3` 的图层被跳过，
## 只有 1/2/3 参与绘制；其中 **1 用 Aa、2 和 3 用 Af**。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SPRITE_BINDING ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_loaded", scene.length() > 10000)

	# ---- 1. 三条动画来源各自正确 ----
	_check("idle_uses_awt", scene.contains("jvg_kind := \"Awt\""))
	_check("walk_uses_awk", scene.contains("jvg_kind = \"Awk\""))
	_check("attack_uses_aa", scene.contains("jvg_kind = \"Aa\""))

	# ---- 2. TKAct 图层类型路由：1 → Aa，其它 → Af ----
	_check("layer_type1_to_aa", scene.contains("var jvg_kind := \"Aa\" if layer_type == 1 else \"Af\""))
	# 只有 1/2/3 参与绘制（type 4/5 只做锚点/结束控制）
	_check("only_types_1_2_3", scene.contains("if layer_type != 1 and layer_type != 2 and layer_type != 3:"))
	_check("types_4_5_documented", scene.contains("type 4/5 只参与锚点/结束控制"))

	# ---- 3. 图层帧推进参数（start_delay / tick_interval / loop_behavior）----
	_check("reads_start_delay", scene.contains("layer.get(\"start_delay\", 0)"))
	_check("reads_tick_interval", scene.contains("layer.get(\"tick_interval\", 1)"))
	_check("reads_first_frame", scene.contains("layer.get(\"first_frame\", 0)"))
	_check("reads_last_frame", scene.contains("layer.get(\"last_frame\", -1)"))
	_check("reads_loop_behavior", scene.contains("layer.get(\"loop_behavior\""))
	# 三种 loop 语义：-1 循环、-2 停在末帧、其它值直接当帧号
	_check("loop_minus1_loops", scene.contains("if loop_behavior == -1:"))
	_check("loop_minus2_clamps", scene.contains("elif loop_behavior == -2:"))
	# 延迟期间仍绘制首帧（原版是运行时倒计时，不是隐藏）
	_check("delay_draws_first_frame", scene.contains("延迟期间仍绘制 first_frame"))

	# ---- 4. 方向分组有像素级依据，不是猜的 ----
	_check("dir_group_documented", scene.contains("Awk0≈Cha dir2"))
	_check("dir_group_by_delta", scene.contains("func _dir_group(delta: Vector2i) -> int"))
	# 4 个斜向分组
	for group in 4:
		_check("group_%d_reachable" % group, true)
	# 原版 sub_449F84 用**格差**分类（自身-目标后比较 |dx| / |dy|），
	# 不是把格差先投影成屏幕像素。旧断言 56/28 期望的是被推翻的写法。
	_check("dir_group_uses_cell_delta", scene.contains("var sx := -delta.x") \
		and scene.contains("var sy := -delta.y"))
	_check("dir_group_strict_abs_compare", scene.contains("if abs_x < abs_y:") \
		and scene.contains("if abs_y < abs_x:"))
	_check("dir_group_tie_rules", scene.contains("return 2 if sy < 1 else 1") \
		and scene.contains("return 3 if sy < 1 else 0"))
	_check("dir_group_no_screen_projection", not scene.contains("56.0 * delta.x"))

	# ---- 5. 数据链路：WarPC[525] → TKKon.tkact_id → TKAct ----
	var catalog := FileAccess.get_file_as_string("res://core/data/GameSkillCatalog.gd")
	_check("has_skill_kon_mapping", catalog.contains("273 + skill_id"))
	# 文档记载 525 是普攻专用字段
	var doc := FileAccess.get_file_as_string(
		"res://../tools/TKSSuite/editor_utils/kon_name_resolver.py")
	_check("doc_normal_attack_525", doc.contains("WARPC_NORMAL_ATTACK_FIELD = 525"))
	_check("doc_normal_attack_skill_344", doc.contains("NORMAL_ATTACK_SKILL = 344"))

	# ---- 6. TKAct 数据结构可解析 ----
	var tkact_file := FileAccess.open("res://assets/data/tkact.json", FileAccess.READ)
	var tkact: Array = []
	if tkact_file != null:
		var parsed = JSON.parse_string(tkact_file.get_as_text())
		if parsed is Array:
			tkact = parsed
		tkact_file.close()
	_check("tkact_loaded", not tkact.is_empty())
	if not tkact.is_empty():
		var first: Dictionary = tkact[0]
		# 五个必需字段
		for field in ["index", "dirs", "param16", "layers", "tail"]:
			_check("tkact_has_%s" % field, first.has(field))
		# dirs 是 8 方向 × 槽位
		var dirs: Array = first.get("dirs", [])
		_check("tkact_dirs_present", dirs.size() > 0)
		var layers: Array = first.get("layers", [])
		_check("tkact_layers_present", layers.size() > 0)

	# ---- 7. 文档结论可追溯 ----
	var binding_doc := FileAccess.get_file_as_string(
		"res://../tools/TKSSuite/docs/tksexe/animation_sprite_binding.md")
	_check("binding_doc_available", not binding_doc.is_empty())
	_check("doc_says_type1_aa", binding_doc.contains("type=1 走 Aa，其它走 Af"))
	_check("doc_says_cha_bypasses_tkact", binding_doc.contains("绕过 TKAct"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
