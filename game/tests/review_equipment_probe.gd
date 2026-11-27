extends Node
## 武器 / 防具 / 饰品复审。
##
## 依据：`source/真三国群侠传/TKItem.dat` → `game/assets/data/tkitem.json`（600 条）。
##
## `tab_code` 六分类实测：0=90、1=99、**2=150**、**3=100**、**4=100**、5=61。
##
## ## 三类装备的属性分工（这不是约定，是数据本来的形状）
## | 类别 | 条数 | 非零属性 |
## |---|---|---|
## | 武器 tab=2 | 150 | 仅 `atk`(92) 与 `hit`(88) |
## | 防具 tab=3 | 100 | 仅 `def_`(48) 与 `dodge`(32) |
## | 饰品 tab=4 | 100 | 六维全能：atk14/def_19/hit20/dodge23/spd9/luk13/spi1/vit7 |
##
## 也就是说武器**不给防御**、防具**不给攻击**、只有饰品跨维度。
## 若有实现让武器加防御，那就是错的。
##
## ## attach_skill
## 三类装备都带 `attach_skill`：武器 34 条、防具 26 条、饰品 16 条，
## 其中绝大多数指向 **type=1 的被动技能**（33/24/13 条）。
## 少数不是——那部分是待查项，本探针把数量固定下来便于后续追踪。
##
## 注意字段名：`def_` 带下划线（`def` 是 GDScript 保留字）。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("EQUIP_REVIEW ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 六分类条数 ----
	# 注意：GameData.item_records 是**以 item_id 为键**的 Dictionary，
	# 同 item_id 的记录会互相覆盖，遍历它拿不到全部 600 条。
	# 这里直接读原始 json 数组（600 条、index 唯一），才是全表。
	var all_items: Array = []
	var file := FileAccess.open("res://assets/data/tkitem.json", FileAccess.READ)
	if file != null:
		var parsed = JSON.parse_string(file.get_as_text())
		if parsed is Array:
			all_items = parsed
		file.close()
	_check("loaded_600_items", all_items.size(), 600)

	var counts := {}
	for item: Dictionary in all_items:
		var tab := int(item.get("tab_code", -1))
		counts[tab] = int(counts.get(tab, 0)) + 1
	_check("tab0_count_90", int(counts.get(0, 0)), 90)
	_check("tab1_count_99", int(counts.get(1, 0)), 99)
	_check("tab2_weapon_150", int(counts.get(2, 0)), 150)
	_check("tab3_armor_100", int(counts.get(3, 0)), 100)
	_check("tab4_accessory_100", int(counts.get(4, 0)), 100)
	_check("tab5_special_61", int(counts.get(5, 0)), 61)

	# 收集三类装备
	var weapons: Array = []
	var armors: Array = []
	var accessories: Array = []
	for item: Dictionary in all_items:
		match int(item.get("tab_code", -1)):
			2: weapons.append(item)
			3: armors.append(item)
			4: accessories.append(item)

	# type=1 被动集合（attach_skill 的绝大多数指向它）
	var type1 := {}
	for key in GameData.skill_records.keys():
		var record = GameData.skill_records[key]
		if record is Dictionary and int(record.get("type", -1)) == 1:
			type1[int(record.get("index", -1))] = true

	# ---- 2. 武器只加 atk / hit，不加防御 ----
	var weapon_atk := 0
	var weapon_hit := 0
	var weapon_def := 0
	var weapon_other := 0
	for item: Dictionary in weapons:
		if int(item.get("atk", 0)) != 0: weapon_atk += 1
		if int(item.get("hit", 0)) != 0: weapon_hit += 1
		if int(item.get("def_", 0)) != 0: weapon_def += 1
		# 速度/幸运/灵力/体力若有非零，记下来（应为 0）
		if int(item.get("spd", 0)) != 0 or int(item.get("luk", 0)) != 0 \
				or int(item.get("spi", 0)) != 0 or int(item.get("vit", 0)) != 0:
			weapon_other += 1
	_check("weapon_atk_92", weapon_atk, 92)
	_check("weapon_hit_88", weapon_hit, 88)
	_check("weapon_never_gives_def", weapon_def, 0)
	_check("weapon_no_secondary_stats", weapon_other, 0)

	# ---- 3. 防具只加 def_ / dodge，不加攻击 ----
	var armor_def := 0
	var armor_dodge := 0
	var armor_atk := 0
	for item: Dictionary in armors:
		if int(item.get("def_", 0)) != 0: armor_def += 1
		if int(item.get("dodge", 0)) != 0: armor_dodge += 1
		if int(item.get("atk", 0)) != 0: armor_atk += 1
	_check("armor_def_48", armor_def, 48)
	_check("armor_dodge_32", armor_dodge, 32)
	_check("armor_never_gives_atk", armor_atk, 0)

	# ---- 4. 饰品跨维度（六维都有非零）----
	var acc_atk := 0
	var acc_def := 0
	var acc_hit := 0
	var acc_dodge := 0
	var acc_spd := 0
	var acc_luk := 0
	var acc_spi := 0
	var acc_vit := 0
	for item: Dictionary in accessories:
		if int(item.get("atk", 0)) != 0: acc_atk += 1
		if int(item.get("def_", 0)) != 0: acc_def += 1
		if int(item.get("hit", 0)) != 0: acc_hit += 1
		if int(item.get("dodge", 0)) != 0: acc_dodge += 1
		if int(item.get("spd", 0)) != 0: acc_spd += 1
		if int(item.get("luk", 0)) != 0: acc_luk += 1
		if int(item.get("spi", 0)) != 0: acc_spi += 1
		if int(item.get("vit", 0)) != 0: acc_vit += 1
	_check("acc_atk_14", acc_atk, 14)
	_check("acc_def_19", acc_def, 19)
	_check("acc_hit_20", acc_hit, 20)
	_check("acc_dodge_23", acc_dodge, 23)
	_check("acc_spd_9", acc_spd, 9)
	_check("acc_luk_13", acc_luk, 13)
	_check("acc_spi_1", acc_spi, 1)
	_check("acc_vit_7", acc_vit, 7)

	# ---- 5. attach_skill 的构成 ----
	var counts_by_tab := {2: [0, 0], 3: [0, 0], 4: [0, 0]}  # [总数, 其中 type=1]
	for pair in [[2, weapons], [3, armors], [4, accessories]]:
		var tab: int = int(pair[0])
		var bucket: Array = pair[1]
		for item: Dictionary in bucket:
			var skill := int(item.get("attach_skill", 0))
			if skill <= 0:
				continue
			counts_by_tab[tab][0] += 1
			if type1.has(skill):
				counts_by_tab[tab][1] += 1
	_check("weapon_attach_34", int(counts_by_tab[2][0]), 34)
	_check("weapon_attach_type1_33", int(counts_by_tab[2][1]), 33)
	_check("armor_attach_26", int(counts_by_tab[3][0]), 26)
	_check("armor_attach_type1_24", int(counts_by_tab[3][1]), 24)
	_check("accessory_attach_16", int(counts_by_tab[4][0]), 16)
	_check("accessory_attach_type1_13", int(counts_by_tab[4][1]), 13)

	# ---- 6. 实现侧：装备属性描述表用 def_ 而非 def ----
	# `def` 是 GDScript 保留字；原始 TKItem 字段是 `def_`，
	# 装备属性描述表（GameData 的 pairs）必须按这个键名读。
	var data_src := FileAccess.get_file_as_string("res://core/data/GameData.gd")
	_check("reads_def_underscore", data_src.contains("[\"def_\", \"防御\"]"))
	_check("reads_atk", data_src.contains("[\"atk\", \"攻击\"]"))
	_check("reads_hit", data_src.contains("[\"hit\", \"命中\"]"))
	_check("reads_dodge", data_src.contains("[\"dodge\", \"闪避\"]"))
	# spi/vit 的语义容易被误读，代码里已注明加到哪里
	_check("spi_vit_annotated", data_src.contains("spi/vit 在原版 42234C"))
	# 物品表读取按 tab_code 分类
	var menu := FileAccess.get_file_as_string("res://features/ui/menu/GameMenuEquipmentPage.gd")
	_check("equipment_page_filters_by_slot", menu.contains("equip_slot"))

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
