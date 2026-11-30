extends Node
## 装备说明的展示层修正
##
## 原版发行文本有两处装备说明与数据不符，属文案错误，复刻版不照搬：
##
## | 物品 | 原版文案 | 真实字段 | 修正为 |
## |---|---|---|---|
## | 烽火石(536) | 攻击＋5、闪避＋5 | atk=5 hit=5 | 攻击＋5、命中＋5 |
## | 无道戒(547) | 闪避＋50 | vit=5 | 移动＋5 |
## | 无心戒(548) | 移动＋5 | dodge=50 | 闪避＋50 |
##
## 后两条是三枚「上古仙人戒指」的说明串行：454 与 455 的属性段写反了。

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("ITEM_DESC_FIX ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var grenade := GameData.item_description(536)   # 烽火石
	var wudao := GameData.item_description(547)     # 无道戒
	var wuxin := GameData.item_description(548)     # 无心戒

	# ---- 1. 烽火石：命中而非闪避 ----
	_check("fenghuo_has_hit", grenade.contains("命中＋5"))
	_check("fenghuo_no_dodge", not grenade.contains("闪避"))

	# ---- 2. 无道戒：移动而非闪避 ----
	_check("wudao_has_move", wudao.contains("移动＋5"))
	_check("wudao_no_dodge", not wudao.contains("闪避"))

	# ---- 3. 无心戒：闪避而非移动 ----
	_check("wuxin_has_dodge", wuxin.contains("闪避＋50"))
	_check("wuxin_no_move", not wuxin.contains("移动"))

	# ---- 4. 数据本身未被改动 ----
	_check("data_fenghuo_atk", int(GameData.item(536).get("atk", 0)), 5)
	_check("data_fenghuo_hit", int(GameData.item(536).get("hit", 0)), 5)
	_check("data_fenghuo_dodge", int(GameData.item(536).get("dodge", 0)), 0)
	_check("data_wudao_vit", int(GameData.item(547).get("vit", 0)), 5)
	_check("data_wudao_dodge", int(GameData.item(547).get("dodge", 0)), 0)
	_check("data_wuxin_dodge", int(GameData.item(548).get("dodge", 0)), 50)
	_check("data_wuxin_vit", int(GameData.item(548).get("vit", 0)), 0)

	# ---- 5. 只在这三件上替换，不误伤他人 ----
	# 六无玄冥石(item_id 549) 的文案含「闪避＋20」，不该被改动
	var liuwu := GameData.item_description(549)
	_check("other_item_dodge_intact", liuwu.contains("闪避＋20"))
	# 普通武器：青釭剑(item_id 8012) 含「攻击＋22、命中＋14」
	var qinggang := GameData.item_description(8012)
	_check("normal_weapon_intact",
		qinggang.contains("攻击＋22") and qinggang.contains("命中＋14"))

	# ---- 6. 修正表只登记这三件 ----
	_check("fix_table_size", GameData.ITEM_DESCRIPTION_FIXES.size(), 3)

	# ---- 7. 词的语义一致性（用全表统计支撑） ----
	# hit → 命中：106 处吻合 0 处不符；vit → 移动：5 吻合
	_check("hit_is_mingzhong", "命中" in grenade)
	_check("vit_is_yidong", "移动" in wudao)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
