extends Node
## 人物（WarPC）数据复审。
##
## 依据：`source/真三国群侠传/WarPC.dat` → `game/assets/data/warpc.json`
## （143 条 × 1054 字节 / 527 word，由 LZSS 解码）。
##
## 本探针核对的是**结构完整性与语义一致性**，不是逐条数值：
##
## 1. 143 条记录里 hp_max 的分布分成两类，这个分界不是随机的：
##    - hp_max > 0 的 36 条，等级 1..35，是**能出场**的角色
##    - hp_max = 0 的 107 条，等级**全是 1**，是未成长的角色条目
##    两组等级范围完全不相交（1..35 vs 1..1），说明不是数据残缺而是刻意如此。
##
## 2. `equip_skill0..3` 四个槽的取值有两类，混装：
##    - **技能类别组头**（type=0 且 sub_count>0），如 43 武术技能、83 辅助技能、
##      32 异术、10 仙术 —— 148 个槽位
##    - **type=1 的具体被动技能**，如 289 抗魔２、302 感应３、276 内息１
##      —— 其余槽位
##    这意味着"角色拥有某类技能"与"角色拥有某个被动"共用同一组槽位，
##    按 ID 本身区分，不靠槽位位置。
##
## 3. `passive1/passive2` 是**另外两个**被动槽，与上面四个不同。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("CHAR_WARPC ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# warpc_records 是 Dictionary（键为角色索引）；统一转成 Array 便于遍历
	var records: Array = []
	var source: Variant = GameData.warpc_records
	if source is Dictionary:
		for key in source.keys():
			var record = source[key]
			if record is Dictionary:
				records.append(record)
	elif source is Array:
		records = source
	if records.is_empty():
		var file := FileAccess.open("res://assets/data/warpc.json", FileAccess.READ)
		if file != null:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Array:
				records = parsed
			file.close()
	if records.is_empty():
		errors.append("cannot load warpc records")
		return

	# ---- 1. 记录数与字段数 ----
	_check("record_count_143", records.size(), 143)
	var first: Dictionary = records[0]
	_check("field_count_87", first.size(), 87)
	# 关键字段必须都在
	for field in ["name_id", "portrait", "level", "hp_max", "atk_base",
			"def_base", "hit_base", "eva_base", "spd_base", "luk_base",
			"mov_base", "wis_base", "equip_skill0", "passive1"]:
		_check("has_%s" % field, first.has(field))

	# ---- 2. hp_max 的两分与等级范围不相交 ----
	var with_hp: Array = []
	var without_hp: Array = []
	for record: Dictionary in records:
		if int(record.get("hp_max", 0)) > 0:
			with_hp.append(record)
		else:
			without_hp.append(record)
	_check("with_hp_count_36", with_hp.size(), 36)
	_check("without_hp_count_107", without_hp.size(), 107)

	var good_levels := {}
	var zero_levels := {}
	for record: Dictionary in with_hp:
		good_levels[int(record.get("level", 0))] = true
	for record: Dictionary in without_hp:
		zero_levels[int(record.get("level", 0))] = true
	# 有 HP 的等级跨 1..35
	var good_min := 999
	var good_max := -1
	for key in good_levels.keys():
		good_min = mini(good_min, int(key))
		good_max = maxi(good_max, int(key))
	_check("with_hp_levels_span", good_min < good_max)
	_check("with_hp_max_level_35", good_max, 35)
	# 无 HP 的等级全是 1
	_check("without_hp_levels_single", zero_levels.size(), 1)
	_check("without_hp_level_is_1", int(zero_levels.keys()[0]), 1)

	# ---- 3. 技能槽的分类：组头 vs type=1 被动 ----
	# 从 TKSkill 取组头集合（skill_records 是 Dictionary，键为技能 ID）
	var head_set := {}
	var type1_set := {}
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		var index := int(record.get("index", -1))
		var kind := int(record.get("type", -1))
		if kind == 0 and int(record.get("sub_count", -1)) > 0:
			head_set[index] = true
		elif kind == 1:
			type1_set[index] = true
	_check("head_set_20", head_set.size(), 20)

	var head_slots := 0
	var type1_slots := 0
	var other_slots := 0
	for record: Dictionary in records:
		for i in 4:
			var value := int(record.get("equip_skill%d" % i, 0))
			if value <= 0:
				continue
			if head_set.has(value):
				head_slots += 1
			elif type1_set.has(value):
				type1_slots += 1
			else:
				other_slots += 1
	# 实测：148 个组头槽位；其余多为 type=1 被动
	_check("head_slot_count_148", head_slots, 148)
	_check("type1_slots_present", type1_slots > 0)
	# 组头 + type1 应覆盖绝大多数（留少量容错给异常数据）
	_check("most_slots_explained",
		head_slots + type1_slots >= 340)

	# ---- 4. passive1/passive2 存的是 **type=2 与 type=3** ----
	# 实测取值如 304(type=2)、339/335/342(type=3)，与 equip_skill 的
	# 组头/type=1 分属不同池子。这是两类槽位的分工，不是同一批数据。
	var type23_set := {}
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if not (record is Dictionary):
			continue
		var kind := int(record.get("type", -1))
		if kind == 2 or kind == 3:
			type23_set[int(record.get("index", -1))] = true
	_check("type23_set_non_empty", type23_set.size() > 0)

	var passive_type23 := 0
	var passive_total := 0
	var passive_other := 0
	for record: Dictionary in records:
		for field in ["passive1", "passive2"]:
			var value := int(record.get(field, 0))
			if value <= 0:
				continue
			passive_total += 1
			if type23_set.has(value):
				passive_type23 += 1
			else:
				passive_other += 1
	_check("passive_slots_used", passive_total > 0)
	# 绝大多数应是 type=2/3
	_check("passive_slots_are_type23", passive_type23 > 0)
	_check("passive_mostly_type23", passive_type23 >= passive_total * 9 / 10)

	# ---- 5. 六维基础值非负 ----
	var negative_stat := 0
	for record: Dictionary in with_hp:
		for field in ["atk_base", "def_base", "hit_base", "eva_base",
				"spd_base", "luk_base", "mov_base", "wis_base"]:
			if int(record.get(field, 0)) < 0:
				negative_stat += 1
	_check("base_stats_non_negative", negative_stat, 0)

	# ---- 6. 装备槽与 equip_id 的对应 ----
	# equip_idx0..3 是运行时索引缓存，equip_id0..3 是物品 ID
	var has_equip := 0
	for record: Dictionary in records:
		var ids := 0
		for i in 4:
			if int(record.get("equip_id%d" % i, 0)) > 0:
				ids += 1
		if ids > 0:
			has_equip += 1
	_check("characters_with_equipment_35", has_equip, 35)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
