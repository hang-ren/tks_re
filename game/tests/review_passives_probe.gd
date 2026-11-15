extends Node
## 被动技能（type=1/2/3，共 92 条）复审。
##
## 依据：`TKSkill.dat` → `game/assets/data/tkskill.json`。
##
## ## 三类被动不是按名字硬编码，而是按**数值字段**生效
##
## | type | 条数 | 内容 | 生效字段 |
## |---|---|---|---|
## | 1 | 51 | 生命/内力/命中/闪避/攻击/防御/速度 +% ×3 档、连击 3 档、8 组抗性 3 档 | `atk_count`、`immunity1/2`、`trigger_prob` |
## | 2 | 28 | 近战/远程/法术反击、先发制人、时序回馈、损伤赔偿、环境探索、国色天香、有福同享、国士无双 | `trigger_prob` 等 |
## | 3 | 13 | 移动+1/2/3、飘浮、飙行、搜寻宝物、解除陷阱、自愈 3 档、回气 3 档 | — |
##
## 三个关键实例：
##   #273/274/275 二/三/四连击 → `atk_count` = 1/2/3（**追加次数**，不是总次数）
##   #279/282/285 无隙/破邪/避瘴 → `immunity2` = 3/48/768
##   #297 铁壁１ → `immunity1` = 3，且 `trigger_prob` = **50**（其余多为 100）
##
## 因此源码里搜不到「无隙」「破邪」这些中文名**不代表没实现**——
## 它们通过 `immunity1/2` 合成 32 位掩码、`trigger_prob` 作抗性值来实现。
## 若按名字去 grep 会得出「7 个被动未实现」的错误结论。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("PASSIVE_REVIEW ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

## 按技能 ID 取记录；skill_records 是以 ID 为键的 Dictionary
func _skill(id: int) -> Dictionary:
	var record = GameData.skill_records.get(id)
	return record if record is Dictionary else {}

func _run() -> void:
	# 用 json 数组读全表（skill_records 是以 ID 为键的字典，这里数量对得上，
	# 但为稳妥仍走数组路径）
	var all_skills: Array = []
	var file := FileAccess.open("res://assets/data/tkskill.json", FileAccess.READ)
	if file != null:
		var parsed = JSON.parse_string(file.get_as_text())
		if parsed is Array:
			all_skills = parsed
		file.close()
	_check("loaded_350_skills", all_skills.size(), 350)

	# ---- 1. 三类被动的条数 ----
	var by_type := {1: [], 2: [], 3: []}
	for record: Dictionary in all_skills:
		var kind := int(record.get("type", -1))
		if by_type.has(kind):
			by_type[kind].append(record)
	_check("type1_count_51", by_type[1].size(), 51)
	_check("type2_count_28", by_type[2].size(), 28)
	_check("type3_count_13", by_type[3].size(), 13)

	# ---- 2. 连击三档：atk_count 1/2/3（追加次数）----
	var combo := {273: 1, 274: 2, 275: 3}
	for id: int in combo.keys():
		var record := _skill(id)
		_check("skill_%d_exists" % id, not record.is_empty())
		_check("skill_%d_atk_count" % id, int(record.get("atk_count", -1)), int(combo[id]))
		_check("skill_%d_trigger_100" % id, int(record.get("trigger_prob", 0)), 100)
	# 递增关系：三者是 1/2/3 而不是 2/3/4
	_check("combo_is_extra_count", int(_skill(273).get("atk_count", 0)), 1)

	# ---- 3. 无隙/破邪/避瘴 的 immunity2 ----
	var immunity := {279: 3, 282: 48, 285: 768}
	for id: int in immunity.keys():
		var record := _skill(id)
		_check("skill_%d_immunity2" % id, int(record.get("immunity2", -1)), int(immunity[id]))
		_check("skill_%d_has_no_immunity1" % id, int(record.get("immunity1", 0)), 0)

	# ---- 4. 铁壁１ 特殊：immunity1=3 且 trigger_prob=50 ----
	var iron := _skill(297)
	_check("skill297_immunity1_3", int(iron.get("immunity1", -1)), 3)
	_check("skill297_trigger_50", int(iron.get("trigger_prob", -1)), 50)
	# 铁壁三档按阶递增：297=50、298=75、299=100（不是都 50）
	_check("skill298_trigger_75", int(_skill(298).get("trigger_prob", -1)), 75)
	_check("skill299_trigger_100", int(_skill(299).get("trigger_prob", -1)), 100)

	# ---- 5. 抗性掩码合成：immunity1 低位 + immunity2<<16 ----
	# 无隙 immunity2=3 → 合成后 bit17/bit18
	var wuxi := _skill(279)
	var mask := (int(wuxi.get("immunity1", 0)) & 0xffff) \
		| ((int(wuxi.get("immunity2", 0)) & 0xffff) << 16)
	# 3 << 16 = 0x30000 = bit16 + bit17
	_check("wuxi_mask_is_0x30000", mask, 0x30000)
	_check("wuxi_bit16", (mask >> 16) & 1, 1)
	_check("wuxi_bit17", (mask >> 17) & 1, 1)
	# 破邪 immunity2=48 = 0x30 → bit20/21
	var poxie := _skill(282)
	var mask2 := ((int(poxie.get("immunity2", 0)) & 0xffff) << 16)
	_check("poxie_mask_is_bit20_21", mask2, 0x300000)
	# 避瘴 immunity2=768 = 0x300 → bit24/25
	var bizhang := _skill(285)
	var mask3 := ((int(bizhang.get("immunity2", 0)) & 0xffff) << 16)
	_check("bizhang_mask_is_bit24_25", mask3, 0x3000000)

	# ---- 6. 源码：按字段而非按名字 ----
	var stats := FileAccess.get_file_as_string("res://core/state/CharacterStats.gd")
	_check("composes_mask", stats.contains("int(skill.get(\"immunity1\", 0)) & 0xffff"))
	_check("shifts_immunity2", stats.contains("int(skill.get(\"immunity2\", 0)) & 0xffff) << 16"))
	_check("uses_trigger_prob", stats.contains("int(skill.get(\"trigger_prob\", 0)) & 0xff"))
	var rules := FileAccess.get_file_as_string("res://features/battle/BattleRules.gd")
	_check("reads_atk_count", rules.contains("atk_count"))
	var scene := FileAccess.get_file_as_string("res://features/battle/BattleScene.gd")
	_check("scene_reads_atk_count", scene.contains("atk_count"))

	# ---- 7. 八个抗性组各有三档且 ID 连续 ----
	var groups := {276: "内息", 279: "无隙", 282: "破邪", 285: "避瘴",
		288: "抗魔", 291: "鬼才", 294: "天才", 297: "铁壁"}
	for base: int in groups.keys():
		for offset in 3:
			var record := _skill(base + offset)
			_check("group_%d_%d_exists" % [base, offset], not record.is_empty())
			_check("group_%d_%d_is_type1" % [base, offset],
				int(record.get("type", -1)), 1)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
