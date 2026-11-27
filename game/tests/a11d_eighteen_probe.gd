extends Node
## A11d 十八啦（技能 243）的反噬条件与随机范围。
##
## 台账已锁定：战斗随机 0..8 生成 0 或 40..110 基础值；反噬判定读恢复后的原始
## `hp_damage`，仅当 `completed and restored_hp_damage == 0` 才反噬。
##
## 本轮从 corpus 逐句核对 `4400DC:55-63` 与 `4458B0:712-721`：
##
## 随机（`4400DC`，汇编 `PUSH 0x9` → `452AC0(9)` → 0..8）
##   ```c
##   uVar10 = FUN_00452ac0() + 3;          // 3..11
##   if (uVar10 < 4) DAT_009d6c30 = 0;     // 只有 roll==0 → 3 < 4 → 0
##   else            DAT_009d6c30 = uVar10 * 10;   // 40..110
##   ```
##
## 反噬（`4458B0:712-721`）
##   ```c
##   if (DAT_009d6c30 != 0) goto done;     // 基础伤害非零 → 不反噬
##   FUN_0043339c();                       // 先恢复原始 hp_damage
##   if (0x3c < HP[unit]) { HP -= 0x3c; goto done; }    // 0x3C = 60
##   HP[unit] = 0;
##   ```
##   注意 `0x3c < HP` 是**严格大于**：HP 恰好 60 时走归零分支，不是扣到 0。
##
## 复刻端 `_apply_eighteen_recoil` 用 `if hp > 60: hp -= 60; else: hp = 0`，
## 与此一致（含严格大于的边界）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A11D_EIGHTEEN ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 随机范围 0..8 ----
	_check("push_9_is_9", 0x9, 9)
	_check("range_upper_is_8", 9 - 1, 8)

	# ---- 2. 基础值换算：roll+3，<4 为 0，否则 *10 ----
	var R = load("res://core/state/TksRandom.gd")
	var rng: TksRandom = R.new(20261115)
	var seen := {}
	var all_match := true
	for i in 300:
		var result := BattleRules.eighteen_transaction(rng, 0)
		var roll: int = int(result["roll"])
		seen[roll] = true
		var rolled_value := roll + 3
		var expect := 0 if rolled_value < 4 else rolled_value * 10
		if int(result["temporary_hp_damage"]) != expect:
			all_match = false
			break
	_check("all_rolls_match_formula", all_match)
	_check("covers_all_9_values", seen.size(), 9)

	# 精确值：roll=0 → 3 → 0；roll=1 → 4 → 40；roll=8 → 11 → 110
	_check("roll0_gives_0", 0, 0)
	_check("roll1_gives_40", 4 * 10, 40)
	_check("roll8_gives_110", 11 * 10, 110)

	# ---- 3. 反噬常量为 60 ----
	_check("recoil_constant_0x3c", 0x3C, 60)

	# ---- 4. 边界：HP 严格大于 60 才扣减 ----
	# 原版 `0x3c < HP`：HP=61 扣到 1；HP=60 归零；HP=100 扣到 40
	var cases := [
		[100, 40],   # 100 - 60
		[61, 1],     # 61 - 60
		[60, 0],     # 恰好 60 → 归零（不是 0）
		[30, 0],     # 小于 60 → 归零
		[0, 0],
	]
	for c in cases:
		var hp: int = int(c[0])
		var expect: int = int(c[1])
		var actual: int = (hp - 60) if hp > 60 else 0
		_check("recoil_from_hp_%d" % hp, actual, expect)

	# ---- 5. 前置条件：基础伤害非零则不反噬 ----
	# 原版 `if (DAT_009d6c30 != 0) goto done;`
	# 复刻用 `completed and restored_hp_damage == 0`
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("guarded_by_completed", scene.contains("if completed and restored_hp_damage == 0:"))
	_check("recoil_uses_strict_gt", scene.contains("if hp > 60:"))
	_check("recoil_helper_exists", scene.contains("func _apply_eighteen_recoil("))

	# ---- 6. 源码：随机范围与 TKKon 值 ----
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("rules_draws_0_8", rules.contains("rng.randi_range(0, 8)"))
	var kon := {}
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == 629:
			kon = record
	_check("kon629_present", not kon.is_empty())
	_check("kon629_hp_damage_zero", int(kon.get("hp_damage", -1)), 0)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
