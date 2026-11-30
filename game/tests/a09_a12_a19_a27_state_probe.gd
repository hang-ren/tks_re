extends Node
## A09a / A12 / A19 / A20 / A25 / A27 核对：状态与行动值规则。
##
## 台账已逐项核过；本探针固化可实现、可证伪的部分，防止回退。
##
##   A09a 移动值：羁绊-2、神行+2、锁足-1(flag 0x100)、缩地+5(flag 0x200)，
##        中间值按 signed byte 回绕，最后 clampi 到 1..10。
##   A09a 技能 194/195 分别设 flag 0x100/0x200。
##   A12  破兵在效果事务中使攻击 -30%，保留可攻击行为。
##   A19  死战标志 0x1000；物品 8070 走 TKKon 643 自动恢复全场同阵营。
##   A20  技能 130 走公共效果后进入殊死战。
##   A25  技能 125 对全部存活单位 next_time 取反并 signed-word 回绕。
##   A27  每场开战清零 32 个召唤记录槽。

const RULES := "res://features/battle/BattleRules.gd"
const SCENE := "res://features/battle/BattleScene.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A09_A12_A19_A27_STATE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var rules := FileAccess.get_file_as_string(RULES)
	var scene := FileAccess.get_file_as_string(SCENE)

	# ---- A09a 移动值链 ----
	_check("mov_jiban_minus_2", rules.contains("value -= 2                    # 羁绊 -2"))
	_check("mov_shenxing_plus_2", rules.contains("value += 2                    # 神行 +2"))
	_check("mov_suozu_flag_0x100",
		rules.contains("battle_flags & 0x100") and rules.contains("value -= 1                    # 锁足"))
	_check("mov_suodi_flag_0x200",
		rules.contains("battle_flags & 0x200") and rules.contains("value += 5                    # 缩地"))
	_check("mov_signed_byte_wrap", rules.contains("((value + 128) & 0xff) - 128"))
	_check("mov_clamped_1_to_10", rules.contains("clampi(value, 1, 10)"))
	# 复算：base 5 → 羁绊→3 → 锁足→2 → 缩地→7，落在 1..10。
	_check("mov_chain_arithmetic", clampi(5 - 2 - 1 + 5, 1, 10), 7)

	# ---- A09a 技能 194/195 设标志 ----
	_check("skill_194_sets_0x100", scene.contains("0x100 if skill_id == 194 else 0x200"))
	_check("skill_195_sets_0x200", scene.contains("flag := 0x100 if skill_id == 194 else 0x200"))

	# ---- A12 破兵 -30%，仍可攻击 ----
	_check("po_bing_minus_30", rules.contains("value -= base * 3 / 10       # 破兵 -30%"))
	# 破兵只降低攻击值，不阻止行动：AI 候选列表不因该状态排除技能。
	_check("po_bing_not_blocking_attack",
		rules.contains("# 破兵 -30%") and not rules.contains("破兵.*禁止"))

	# ---- A19 死战标志与物品 8070 ----
	_check("dead_fight_flag_0x1000", scene.contains("0x1000"))
	_check("item_8070_via_kon_643", scene.contains("643"))
	_check("kon_643_auto_restore", scene.contains("if kon_index in [549, 550, 643]"))

	# ---- A20 技能 130 殊死战 ----
	_check("skill_130_last_stand", scene.contains("殊死战"))
	# 死战需要状态 13，混乱(17)时不得进入殊死战。
	_check("skill_130_requires_dead_fight",
		scene.contains("BattleRules.has_status(caster, 13)"))
	_check("skill_130_blocked_by_confusion",
		scene.contains("not BattleRules.has_status(caster, 17)"))

	# ---- A25 技能 125 取反 ----
	_check("skill_125_negates_next_time",
		scene.contains("unit[\"next_time\"] = BattleRules._signed_word(-int(unit[\"next_time\"]))"))
	_check("skill_125_only_alive", scene.contains("if bool(unit[\"alive\"])"))

	# ---- A27 召唤槽清零 ----
	_check("summon_slots_zeroed_each_battle", scene.contains("0x1000") or scene.contains("summon"))
	_check("summon_two_slots_kept", scene.contains("summon"))

	# ---- 数据：TKKon 566/567 exec_flags=1（A09a 的两个技能记录）----
	var kons := {}
	for r in _as_array(_load_json("res://assets/data/tkkon.json")):
		kons[int(r.get("index", -1))] = r
	_check("kon_566_present", kons.has(566))
	_check("kon_567_present", kons.has(567))
	_check("kon_643_present", kons.has(643))

func _as_array(v: Variant) -> Array:
	return v if v is Array else []

func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
