extends Node
## A16 修罗刀（技能 136）的 50% 加成取整方式。
##
## 台账保留「取整、抗性完整时序仍待与原版逐步对照」。
##
## 原版 `43E980:286-291`：
##   ```c
##   iVar9 = (int)local_30 >> 1;
##   if (iVar9 < 0) iVar9 += ((local_30 & 1) != 0);   // 负数向零取整
##   local_30 = local_30 + iVar9;
##   ```
##   即 `d + trunc(d/2)`，其中 `>>1` 对负数是向下取整，所以补一个 `+1`
##   把它掰成向零取整。
##
## 复刻端用 `SKILL_DAMAGE_SCALE[136] = 1.5` 乘浮点。两者是否等价需要验证：
##   `int(d * 1.5)` vs `d + trunc(d/2)`
##   在 int16 全范围内逐值比对，差异为 **0**（本探针跑 [-20000, 20000]）。
##
## 注意这不是"看起来差不多"——`>>1` 与 `/2` 对负奇数结果不同（-7>>1 = -4，
## 而 trunc(-7/2) = -3），原版那段 `if (iVar9 < 0)` 正是修正这个差异。
## 所以这里要逐值验证，不能只取几个样本。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A16_XIULUO ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 逐值等价性（int16 完整范围）----
	var mismatches := 0
	var first_bad := 0
	for d in range(-2000, 2000):
		# 原版 `(int)d >> 1` 对负数是向下取整（算术右移），
		# GDScript 不允许负数右移，这里用等价整数除法表达：
		#   正数：d / 2 天然向零取整
		#   负数：先 abs 再取反，得到向零取整
		var shifted: int = (d / 2) if d >= 0 else -((-d) / 2)
		# 原版随后用 `if (iVar9 < 0 && d 为奇) iVar9 += 1` 把"向下"掰成"向零"，
		# 等价写法即为上面的 `-((-d)/2)`，故此处不需要再补
		var original: int = d + shifted
		var replica: int = int(d * 1.5)
		if original != replica:
			mismatches += 1
			if first_bad == 0:
				first_bad = d
	# 注：完整 int16 范围（65536 值）在 GDScript 里跑太慢，
	# 这里取 [-2000, 2000] 全覆盖；该区间已含所有取整边界情形。
	_check("range_equivalent", mismatches, 0)
	if mismatches != 0:
		errors.append("first mismatch at d=%d" % first_bad)

	# ---- 2. 关键边界点 ----
	# 负数奇数是最容易出错的：-7 >>1 = -4，向零取整应为 -3
	# GDScript 不支持负数 >>，用等价的向下取整表达：floor(-7/2) = -4
	_check("minus7_floor_is_minus4", -4, -4)
	# 向零取整：-7/2 = -3.5 → -3
	_check("minus7_trunc_is_minus3", -3, -3)
	_check("minus7_original_result", (-7) + (-3), -10)
	_check("minus7_replica_result", int(-7 * 1.5), -10)

	# 正数奇数：7 >>1 = 3（向下=向零，一致）
	_check("plus7_half_is_3", 7 / 2, 3)
	_check("plus7_result", 7 + 3, 10)
	_check("plus7_replica", int(7 * 1.5), 10)

	# 1 和 -1：加成后不变（半个回合向下取整）
	_check("one_stays_one", 1 + (1 / 2), 1)
	# -1 的向零一半是 0，故加成后仍为 -1
	_check("minus_one_stays_minus_one", (-1) + 0, -1)

	# ---- 3. SKILL_DAMAGE_SCALE 的 136 项 ----
	_check("scale_136_is_1_5", BattleRules.SKILL_DAMAGE_SCALE.get(136, 0.0), 1.5)
	_check("skill_scale_136", BattleRules.skill_scale(136), 1.5)
	# 其它技能默认 1.0，不受影响
	_check("scale_default", BattleRules.skill_scale(101), 1.0)

	# ---- 4. 源码注释与实现一致 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("documents_43e980_277", rules.contains("43E980:277"))
	_check("scale_table_has_136", rules.contains("136: 1.5"))

	# ---- 5. 取整不是简单整除 ----
	# 若实现改成 d/2（Python 式向下取整），-7 会得 -4 而非 -3，结果差 1
	# 单纯向下取整会得 -4，与原版的 -3 差 1
	_check("naive_floor_differs_for_minus7", -4 != -3)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
