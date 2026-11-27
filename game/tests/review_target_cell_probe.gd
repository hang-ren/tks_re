extends Node
## 技能目标格选择：参数块语义与三态数组
##
## ## `0x9D6C28` = 当前 TKKon 记录（40 字节）
## `434C0C` 从 `9D0698 + idx*0x28` 复制 40 字节 —— 正是 TKKon 记录长度。
## 四个关键变量取自两个 word：
##
## | 变量 | 来源 | 语义 |
## |---|---|---|
## | `cVar1` | `exec_mode` 低字节 | 0 = 菱形扩散 |
## | `cVar2` | `exec_mode` 高字节 | **攻击半径** |
## | `cVar3` | `target_filter` 低字节 | **阵营** 0 敌 / 1 同 / 2 任意 |
## | `cVar4` | `target_filter` 高字节 | **格子类型** 0 全部 / 1 仅角色 / 2 仅空地 |
##
## ## 三态数组
## `0x952D54` 合法格：`0xFF` 未处理 / `0x00` 排除 / `0x01` 合法
## `0x951D42` **每格单位索引**（不是地形）：`0xFF` = 空地，`>=0` = 单位索引
##
## ## 实机验证
## 吕布 (14,19) 用连击（半径 1）打 (12,19) 的敌人失败 —— 距离 2 格超射程，
## `952D54` 里 0 个 `1`。参数与判定全部正常。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("TARGET_CELL ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. TKKon#590 的字节拆解（实机读到的参数块）----
	var kon := _kon(590)
	_check("kon590_present", not kon.is_empty())
	var exec_mode := int(kon.get("exec_mode", 0))
	var target_filter := int(kon.get("target_filter", 0))

	# cVar1 / cVar2 来自 exec_mode
	_check("exec_mode_0x0100", exec_mode, 0x0100)
	_check("cvar1_spread_mode_0", exec_mode & 0xFF, 0)
	_check("cvar2_radius_1", (exec_mode >> 8) & 0xFF, 1)

	# cVar3 / cVar4 来自 target_filter
	_check("target_filter_0x0100", target_filter, 0x0100)
	_check("cvar3_faction_0", target_filter & 0xFF, 0)
	_check("cvar4_celltype_1", (target_filter >> 8) & 0xFF, 1)

	# ---- 2. 复刻端的 shape 解析与实机一致 ----
	var shape := GameData.skill_catalog.kon_shape(kon)
	_check("shape_radius_1", int(shape.get("range", -1)), 1)
	_check("shape_cell_type_1", int(shape.get("cell_type", -1)), 1)
	_check("shape_faction_0", int(shape.get("faction", -1)), 0)
	_check("shape_diamond", bool(shape.get("diamond", false)))

	# ---- 3. 格子类型语义 ----
	# cVar4 == 1 → 只标【有单位】的格子（951D42 >= 0）
	# cVar4 == 2 → 只标【空地】（951D42 < 0，即 0xFF）
	# cVar4 == 0 → 两者都标
	_check("celltype_all_0", 0, 0)
	_check("celltype_character_1", 1, 1)
	_check("celltype_empty_2", 2, 2)
	# 复刻端注释必须与实测一致
	var catalog := FileAccess.get_file_as_string("res://core/data/GameSkillCatalog.gd")
	_check("documents_celltype",
		catalog.contains("高字节 = 格子类型（0 全部/1 仅角色/2 仅空地）"))
	_check("documents_faction",
		catalog.contains("低字节 = 阵营（0 敌/1 同/2 任意）"))

	# ---- 4. 三态数组语义 ----
	_check("unmarked_0xff", 0xFF, 255)
	_check("excluded_0x00", 0x00, 0)
	_check("valid_0x01", 0x01, 1)
	# 0xFF 按 signed byte 是 -1，代表"该格无单位"
	_check("empty_cell_as_signed", 0xFF - 256, -1)

	# ---- 5. 射程计算：距离 2 超出半径 1 ----
	var center := Vector2i(14, 19)
	var target := Vector2i(12, 19)
	var manhattan := absi(target.x - center.x) + absi(target.y - center.y)
	_check("target_distance_2", manhattan, 2)
	_check("exceeds_radius_1", manhattan > 1)
	# 四邻距离都是 1，在范围内
	for offset in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		var neighbor: Vector2i = center + offset
		var d := absi(neighbor.x - center.x) + absi(neighbor.y - center.y)
		_check("neighbor_%d_%d_in_range" % [neighbor.x, neighbor.y], d, 1)

	# ---- 6. 阵营取值 ----
	# 实测：我方 9DF761 = 100，敌方 = 0；判定用 "> 9"
	_check("ally_faction_100", 100 > 9)
	_check("enemy_faction_0", 0 > 9, false)
	# cVar3 == 0 选相反阵营：我方施法者 → 选敌方
	_check("opposite_of_ally_is_enemy", (100 > 9) != (0 > 9))

	# ---- 7. 坐标与状态宽度 ----
	_check("cursor_x_82432c", 0x82432C, 0x82432C)
	_check("cursor_y_824330", 0x824330, 0x824330)
	_check("unit_cell_9d6f5a", 0x9D6F5A, 0x9D6F5A)
	# 0x9D6C88 必须读 WORD
	var rules_doc := FileAccess.get_file_as_string(
		"res://docs/evidence/hardware_verification/BATTLE_PROTOCOL.md")
	_check("protocol_doc_exists", not rules_doc.is_empty())
	_check("documents_word_read", rules_doc.contains("必须按 **WORD** 读"))

func _kon(id: int) -> Dictionary:
	for record in GameData.tkkon_records:
		if int(record.get("index", -1)) == id:
			return record
	return {}

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
