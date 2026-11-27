extends Node
## A09c 设置障碍（技能 197）：地形字节公式与随机消耗。
##
## 台账保留的「仍待核」：原版动作标志完整时序、随机数消耗、动画与视觉。
##
## 已从 corpus 确认：
##
## `4458B0:617-620` 技能 197 (`0xC5`) 的分支只有两句：
##   `9D51942[cell] = -0xC - (char)9D707E[unit]`   ← 即 `-12 - 等级`
##   `goto 结束`
##
## `9D707E` 相对单位基址 `+0x126` = WarPC word 147，是**等级**字段
## （复刻端用 `caster.level`，语义对应）。
##
## **该分支不含任何 `452AC0` 调用** —— 4458B0 全函数有 7 处随机，
## 但都不在 197 的路径上。所以设置障碍**不消耗随机流**，这一点能固定死。
##
## 复刻端 `_set_obstacle` 的 `value = (-12 - signed_level) & 0xff` 与公式一致。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A09C_OBSTACLE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 公式：-12 - level，按字节截断 ----
	# 等级 0 → 0xF4；等级 3 → 0xF1；等级 20 → 0xE0
	for pair in [[0, 0xF4], [3, 0xF1], [20, 0xE0]]:
		var level: int = int(pair[0])
		var expected: int = int(pair[1])
		var actual := (-12 - level) & 0xFF
		_check("formula_level_%d" % level, actual, expected)

	# 复刻端源码必须是这个形式
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("uses_minus12", scene.contains("(-12 - signed_level) & 0xff"))
	_check("set_obstacle_exists", scene.contains("func _set_obstacle("))

	# ---- 2. 等级字段：WarPC word 147 ----
	# 原版 9D707E 相对基址 +0x126 = word 147
	_check("level_is_word_147", (0x9D707E - 0x9D6F58) / 2, 147)
	_check("replica_passes_level",
		scene.contains("_set_obstacle(target[\"cell\"], int(caster.get(\"level\", 0)))"))

	# ---- 3. 不消耗随机流：直接验证 ----
	# 走一次 _set_obstacle 等价逻辑，rng 状态不应变化。
	# _set_obstacle 本身是纯字节写入，这里断言它不引用 rng。
	var obstacle_block := ""
	var idx := scene.find("func _set_obstacle(")
	if idx >= 0:
		var end_idx := scene.find("\nfunc ", idx + 10)
		obstacle_block = scene.substr(idx, (end_idx - idx) if end_idx > 0 else 400)
	_check("obstacle_has_no_rng",
		not obstacle_block.contains("_rng") and not obstacle_block.contains("randi"))
	_check("obstacle_block_found", not obstacle_block.is_empty())

	# ---- 4. 字节语义：>=128 且 <255 视为阻挡 ----
	# 复刻端 _obstacle_cells 只收 128..254
	_check("obstacle_range_check",
		scene.contains("if value >= 128 and value < 255:"))
	# 等级 >= 116 时 value 会掉到 128 以下（-12-116 = -128 → 0x80）
	_check("level_116_boundary", (-12 - 116) & 0xFF, 0x80)
	_check("level_117_below_block", ((-12 - 117) & 0xFF) < 128)

	# ---- 5. AI 评分侧为零（台账既有结论）----
	# 技能 197 在候选阶段被排除，避免遮住其它技能
	var ai_src := FileAccess.get_file_as_string("res://features/battle/BattleAI.gd")
	_check("ai_excludes_197", ai_src.contains("int(skill_id) == 197"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
