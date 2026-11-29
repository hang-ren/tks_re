extends Node
## A14 核对：战令（TKSkill 97）的效果与文本冲突。
##
## 台账候选（2013 说明）：战令效果/说明不符。
##
## 原版事实（实测）：
##   - TKT 9598（skill_desc_id）写「使距离发动者2格之内 的所有己方人物获得『明镜』状态」；
##   - 战斗效果来自 WarPC 的 `raw[273 + skill_id]` → TKKon 索引
##     （`GameSkillCatalog.gd:182`），skill 97 → raw[370]；
##   - 138 个角色的 raw[370] 全部指向 **TKKon#582**（另有 5 个角色为 0 = 未学）；
##   - TKKon#582 的 `inflict_status_lo = 8192` = bit13，是「死战」而非「明镜」。
##
## 结论：原版**文本与数据冲突**。复刻沿用 TKKon 数据（死战），不按 2013 版改文本或行为。
## 本探针固化该冲突事实，防止未来被"修正"成文本描述。

const SKILL_ID := 97

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A14_ZHANLING_TEXT_CONFLICT ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# 1) 文本：TKT 9598 描述「明镜」，2 格范围。
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	var desc := ""
	if tkt is Dictionary:
		desc = str(tkt.get("9598", ""))
	_check("tkt_9598_says_mingjing", desc.contains("明镜"))
	_check("tkt_9598_says_two_cells", desc.contains("2格"))

	# 2) TKSkill 97 的 desc 指向 9598。
	var skills := _as_array(_load_json("res://assets/data/tkskill.json"))
	var skill := {}
	for r in skills:
		if int(r.get("index", -1)) == SKILL_ID:
			skill = r
			break
	_check("skill_97_present", not skill.is_empty())
	_check("skill_97_desc_is_9598", int(skill.get("skill_desc_id", -1)), 9598)

	# 3) 所有角色经 raw[273 + skill_id] 指向同一个 TKKon。
	var warpcs := _as_array(_load_json("res://assets/data/warpc.json"))
	var idx := 273 + SKILL_ID
	var mapped := {}
	for r in warpcs:
		# 注意：GDScript 里 `x or []` 返回 bool，不能用作默认值。
		var raw := _as_array(r.get("_raw16"))
		if raw.size() <= idx:
			continue
		var v := int(raw[idx])
		if v <= 0:
			continue
		mapped[v] = int(mapped.get(v, 0)) + 1
	_check("skill_97_maps_to_single_kon", mapped.size() <= 1)
	_check("skill_97_kon_is_582", int(mapped.keys()[0]) if mapped.size() > 0 else -1, 582)

	# 4) TKKon 582 的状态位是 8192（bit13 死战），不是「明镜」。
	var kons := _as_array(_load_json("res://assets/data/tkkon.json"))
	var kon := {}
	for r in kons:
		if int(r.get("index", -1)) == 582:
			kon = r
			break
	_check("tkkon_582_present", not kon.is_empty())
	_check("tkkon_582_status_bit_is_8192", int(kon.get("inflict_status_lo", -1)), 8192)

	# 5) 索引公式与实现一致（273 + skill_id）。
	var src := FileAccess.get_file_as_string(
		"res://core/data/GameSkillCatalog.gd")
	_check("catalog_uses_273_plus_skill", src.contains("273 + skill_id"))

func _as_array(v: Variant) -> Array:
	return v if v is Array else []

func _load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed != null else []

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
