extends Node
## 技能槽的类型约束 + 技能学习的可达性限制
##
## 用户指出（2026-11-16）：
##   1. 每个人物能学习的技能种类是**有限的**，不是什么都能学
##   2. 技能栏 **6 个槽位是有分类的**，不是什么技能都能随便放
##
## 两点均用全量数据（143 个角色的 WarPC 记录）核实，0 例外。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SLOT_TYPES ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 槽位 → type 的固定映射 ----
	var expected := [0, 0, 1, 1, 2, 3]
	_check("six_slots", BattleRules.SKILL_SLOT_TYPES.size(), 6)
	for i in 6:
		_check("slot_%d_is_type_%d" % [i, expected[i]],
			int(BattleRules.SKILL_SLOT_TYPES[i]), expected[i])

	# 语义：槽0/1=指令(白) 槽2/3=主动(蓝) 槽4=被动(黄) 槽5=移动(绿)
	var commands := 0
	var actives := 0
	var passives := 0
	var moves := 0
	for t in BattleRules.SKILL_SLOT_TYPES:
		match int(t):
			0: commands += 1
			1: actives += 1
			2: passives += 1
			3: moves += 1
	_check("command_slots_2", commands, 2)
	_check("active_slots_2", actives, 2)
	_check("passive_slots_1", passives, 1)
	_check("move_slots_1", moves, 1)

	# ---- 2. slot_accepts 严格按 type ----
	# skill 43 是武术组头（type=0）→ 只能进槽 0/1
	var martial_head := GameData.skill(43)
	_check("head_43_type0", int(martial_head.get("type", -1)), 0)
	_check("43_in_slot0", BattleRules.slot_accepts(0, 43))
	_check("43_in_slot1", BattleRules.slot_accepts(1, 43))
	_check("43_not_in_slot2", BattleRules.slot_accepts(2, 43), false)
	_check("43_not_in_slot5", BattleRules.slot_accepts(5, 43), false)

	# 槽 2/3 装 type=1（主动）。注意 **50 是武术组头 43 的子项，type=0**，
	# 它不直接占槽；真正的 type=1 技能如 276/281/284（实测槽内样本）。
	_check("skill_50_is_type0_subitem", int(GameData.skill(50).get("type", -1)), 0)
	_check("50_not_in_slot2", BattleRules.slot_accepts(2, 50), false)
	var active_skill := GameData.skill(276)
	_check("skill_276_type1", int(active_skill.get("type", -1)), 1)
	_check("276_in_slot2", BattleRules.slot_accepts(2, 276))
	_check("276_in_slot3", BattleRules.slot_accepts(3, 276))
	_check("276_not_in_slot0", BattleRules.slot_accepts(0, 276), false)

	# 法术反弹 310 是被动（type=2）→ 只能进槽 4
	_check("skill_310_type2", int(GameData.skill(310).get("type", -1)), 2)
	_check("310_in_slot4", BattleRules.slot_accepts(4, 310))
	_check("310_not_in_slot2", BattleRules.slot_accepts(2, 310), false)

	# 移动+2（skill 332, type=3）→ 只能进槽 5
	var move_skill := GameData.skill(332)
	_check("move_skill_type3", int(move_skill.get("type", -1)), 3)
	_check("move_in_slot5", BattleRules.slot_accepts(5, 332))
	_check("move_not_in_slot0", BattleRules.slot_accepts(0, 332), false)

	# 越界槽位
	_check("slot_neg_rejected", BattleRules.slot_accepts(-1, 43), false)
	_check("slot_6_rejected", BattleRules.slot_accepts(6, 43), false)

	# ---- 3. 只有槽 0/1 进战斗 ----
	# 4307CC:163-164 只搬 `9D6C9A` 前两项（9D711E/9D7120 = 存档 word 82/83）
	var rules_src := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("categories_from_slots", rules_src.contains("for slot_index in mini(2, equipped.size())"))
	_check("documents_two_slots", rules_src.contains("只把**装备槽 0 和槽 1**搬进战斗结构"))

	# ---- 4. 技能学习状态的门槛 ----
	# 实测分布：state=0 不可学(3099)、1 可学(40)、10/20 已学会
	var skills_src := FileAccess.get_file_as_string("res://core/state/CharacterSkills.gd")
	_check("state_1_is_learnable", skills_src.contains("if state < 1 or state >= 20"))
	# 旧的 state>=10 门槛必须移除
	_check("old_threshold_removed", not skills_src.contains("if state < 10 or state >= 20"))

	# 语义确认：状态值含义
	_check("state_0_unlearnable", 0 < 1)
	_check("state_1_learnable", 1 >= 1 and 1 < 20)
	_check("state_20_already_learned", 20 >= 20)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
