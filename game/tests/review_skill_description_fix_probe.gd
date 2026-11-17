extends Node
## 技能说明里「耗费内力／耗费兽元」的原版文案错误（复刻版已修正）
##
## 用 `TKSkill.dat` 原始字节复核：`mp_cost` = word 43、`cost_res2` = word 40，
## 全表 350 条零误差 —— 所以这 5 处是**发行文案写错**，数据本身正确。
##
## | skill | 名称 | 文案 | 实际 |
## |---|---|---|---|
## | 49 | 背击 | 内力 15 | 10 |
## | 56 | 重锤 | 内力 25 | 30 |
## | 97 | 战令 | 内力 40 | 30 |
## | 166 | 佳人歌 | 内力 80 | 85 |
## | 231 | 召唤金翅鸟 | 兽元 10 | 20 |

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SKILL_DESC_FIX ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 1. 五处文案已改成真实值 ----
	var cases := [
		[49, "耗费内力：10", "耗费内力：15"],
		[56, "耗费内力：30", "耗费内力：25"],
		[97, "耗费内力：30", "耗费内力：40"],
		[166, "耗费内力：85", "耗费内力：80"],
		[231, "耗费兽元：20", "耗费兽元：10"],
	]
	for c in cases:
		var sid := int(c[0])
		var want := String(c[1])
		var unwanted := String(c[2])
		var desc := GameData.skill_description(sid)
		_check("skill_%d_shows_correct" % sid, desc.contains(want), true)
		_check("skill_%d_old_value_gone" % sid, desc.contains(unwanted), false)

	# ---- 2. 数据本身未被改动 ----
	_check("data_49_mp", int(GameData.skill(49).get("mp_cost", 0)), 10)
	_check("data_56_mp", int(GameData.skill(56).get("mp_cost", 0)), 30)
	_check("data_97_mp", int(GameData.skill(97).get("mp_cost", 0)), 30)
	_check("data_166_mp", int(GameData.skill(166).get("mp_cost", 0)), 85)
	_check("data_231_beast", int(GameData.skill(231).get("cost_res2", 0)), 20)

	# ---- 3. 其它技能说明不被误改 ----
	# 208 个技能的内力声明是吻合的，抽查几个
	var intact := [
		[224, "耗费内力：50"],
		[140, "耗费内力：40"],
		[172, "耗费内力："],
	]
	for c in intact:
		var sid := int(c[0])
		var desc := GameData.skill_description(sid)
		_check("other_%d_intact" % sid, desc.contains(String(c[1])), true)

	# 224 召唤野狼兽元是 2，文案应保持
	_check("skill_224_beast_text", GameData.skill_description(224).contains("耗费兽元："), true)

	# ---- 4. 修正表只登记这 5 条 ----
	_check("fix_table_size", GameData.SKILL_DESCRIPTION_FIXES.size(), 5)

	# ---- 4b. 战令(97)：状态名与范围整句改写 ----
	# TKKon#582.inflict_status_lo = 8192 = 0x2000 = bit13 死战（不是 bit29 明镜）
	# exec_mode = 0 表示全场，不是「2 格之内」
	var zl := GameData.skill_description(97)
	_check("zhanling_says_sizhan", zl.contains("死战"), true)
	_check("zhanling_no_mingjing", zl.contains("明镜"), false)
	_check("zhanling_no_two_cells", zl.contains("2格之内"), false)
	_check("zhanling_mp_30", zl.contains("耗费内力：30"), true)
	# 数据侧未变
	_check("data_zhanling_inflict_bit13",
		int(GameData.skill_kon_shape(0, 97).get("inflict", 0)) & 0x2000, 0x2000)

	# ---- 4c. 专注(96)：云身+神行，不是集中+云身 ----
	# TKKon#581.inflict_status_lo = 768 = 0x0300 = bit8 云身 + bit9 神行
	var zz := GameData.skill_description(96)
	_check("zhuanzhu_says_yunshen", zz.contains("云身"), true)
	_check("zhuanzhu_says_shenxing", zz.contains("神行"), true)
	_check("zhuanzhu_no_jizhong", zz.contains("集中"), false)
	_check("data_96_inflict", int(GameData.skill_kon_shape(0, 96).get("inflict", 0)) & 0x300, 0x300)

	# ---- 5. 与真实参数的全局一致性 ----
	# 修完之后，所有声明「耗费内力：N」的技能都应等于 mp_cost
	var mismatch := 0
	var re := RegEx.new()
	re.compile("耗费内力[：:]\\s*(\\d+)")
	for skill_id in GameData.skill_records.keys():
		var sid := int(skill_id)
		var desc := GameData.skill_description(sid)
		var m := re.search(desc)
		if m == null:
			continue
		var claim := int(m.get_string(1))
		var actual := int(GameData.skill(sid).get("mp_cost", 0))
		if claim != actual:
			mismatch += 1
	_check("all_mp_claims_match", mismatch, 0)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
