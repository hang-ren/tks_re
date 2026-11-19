extends Node
## 针对性回归：验证 range==0 && aoe_radius>0 的指令技能在原版语义下
## 是以施法者为中心做菱形扩散，且这类技能的 target_param 低字节（扩散开关）为 0。
## 依据：tools/TKSSuite/docs/编辑器逆向逻辑核验进度.md §4.3b（43D8B0）
##       v15 = target_param 高字节（效果面积层数）；v16 = 低字节（扩散开关）

const PAGE := "res://features/battle/BattleScene.gd"

func _ready() -> void:
	var errors := 0
	var checks := 0

	# 1) BattleScene 必须保留 aoe 分支，且位于 heal/foes_in_range 之前
	var source := FileAccess.get_file_as_string(PAGE)
	checks += 1
	if source.find("int(shape.get(\"aoe_radius\", 0)) > 0:") < 0:
		print("FAIL aoe branch missing in BattleScene._choose_skill")
		errors += 1
	checks += 1
	var aoe_pos := source.find("int(shape.get(\"aoe_radius\", 0)) > 0:")
	var foes_pos := source.find("targets = _foes_in_range(active, range_value)")
	if aoe_pos < 0 or foes_pos < 0 or aoe_pos > foes_pos:
		print("FAIL aoe branch is not before _foes_in_range fallback")
		errors += 1
	checks += 1
	if source.find("_skill_effect_targets(active, active, shape, heal, skill_id)") < 0:
		print("FAIL aoe branch does not center on caster")
		errors += 1

	# 2) 逐个核对受影响技能的原始字段：range==0 && aoe>0 && 低字节==0
	var kon_records: Array = GameData.tkkon_records if "tkkon_records" in GameData else []
	var cases := [[158, 6], [587, 1], [10, 3], [27, 3], [600, 2], [582, 2], [48, 3], [51, 2], [53, 1]]
	if kon_records.is_empty():
		print("SKIP kon table unavailable; source checks only")
	else:
		for pair in cases:
			var kon_index: int = pair[0]
			var want_aoe: int = pair[1]
			if kon_index >= kon_records.size():
				continue
			var kon: Dictionary = kon_records[kon_index]
			var shape: Dictionary = GameData.skill_catalog_shape(kon) if GameData.has_method("skill_catalog_shape") else {}
			if shape.is_empty():
				# fallback：本地复算，公式与 GameSkillCatalog.kon_shape 一致
				shape = _kon_shape(kon)
			checks += 1
			if int(shape.get("range", -99)) != 0:
				print("FAIL kon#%d range=%d want 0" % [kon_index, int(shape.get("range", -99))])
				errors += 1
			checks += 1
			if int(shape.get("aoe_radius", -99)) != want_aoe:
				print("FAIL kon#%d aoe=%d want %d" % [kon_index, int(shape.get("aoe_radius", -99)), want_aoe])
				errors += 1
			checks += 1
			if (int(kon.get("target_param", 0)) & 0xFF) != 0:
				print("FAIL kon#%d target_param low byte != 0" % kon_index)
				errors += 1

	print("AOE_SELF_CENTERED %s checks=%d errors=%d" % ["PASS" if errors == 0 else "FAIL", checks, errors])
	get_tree().quit(1 if errors > 0 else 0)

func _kon_shape(kon: Dictionary) -> Dictionary:
	var sb := func(v: int) -> int: return v - 256 if v >= 128 else v
	var em := int(kon.get("exec_mode", 0))
	var tp := int(kon.get("target_param", 0))
	var tf := int(kon.get("target_filter", 0))
	return {
		"range": sb.call((em >> 8) & 0xFF),
		"aoe_radius": sb.call((tp >> 8) & 0xFF),
		"cell_type": (tf >> 8) & 0xFF,
		"faction": tf & 0xFF,
	}
