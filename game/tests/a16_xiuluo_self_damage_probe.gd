extends Node
## A16 核对：修罗刀（技能 136）的自损与伤害倍率。
##
## 原版依据：
##   - `4458B0:52-53`：扣完内力后，若 `DAT_009d6c7c == 0x88`（技能 136），
##     施术者当前 HP `+= -0x32`（-50），不设下限，随后统一把负值钳到 0；
##   - `4400DC`：136 在基础伤害上加其一半（`SKILL_DAMAGE_SCALE[136] = 1.5`），
##     **不进入烈阳变倍伤**；相邻 137 枭雄刀才进烈阳变（旧 WEATHER_BOOST[1]，已移入 LegacyWeatherEvidence 证据表）；
##   - TKT 9237 说明「损伤自身50点生命值…造成额外150％的伤害值」。
##
## 旧实现缺自损；本探针同时锁住自损与「不进烈阳变」两条。

const SCENE := "res://features/battle/BattleScene.gd"
const RULES := "res://features/battle/BattleRules.gd"
const LEGACY := "res://features/world/weather/LegacyWeatherEvidence.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A16_XIULUO_SELF_DAMAGE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var scene_src := FileAccess.get_file_as_string(SCENE)
	var rules_src := FileAccess.get_file_as_string(RULES)
	var legacy_src := FileAccess.get_file_as_string(LEGACY)

	# 1) 自损 50：技能 136 分支存在，扣 50 并钳到 0。
	_check("skill_136_self_damage_exists", scene_src.contains("if skill_id == 136"))
	var block := _slice(scene_src, "if skill_id == 136", "# 4458B0 clears slots")
	_check("skill_136_block_present", not block.is_empty())
	_check("skill_136_deducts_50", block.contains("- 50"))
	_check("skill_136_clamps_to_zero", block.contains("maxi(0"))

	# 2) 伤害倍率 1.5，且 136 不在烈阳变表内。
	_check("skill_136_scale_is_1_5", rules_src.contains("136: 1.5"))
	# 旧 WEATHER_BOOST 已移出运行时，只作历史证据保留。
	_check("skill_136_not_in_legacy_boost",
		legacy_src.contains("1: [70, 33, 41, 137]"))
	_check("skill_137_in_legacy_boost",
		legacy_src.contains("137]") and not legacy_src.contains("1: [70, 33, 41, 136"))
	_check("runtime_rules_do_not_apply_legacy_boost",
		rules_src.contains("LegacyEvidence."), false)

	# 3) 文本与实现一致：用技能记录里的 skill_desc_id 取描述，不硬编码 ID。
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	var desc := ""
	var desc_id := -1
	var first_skill := {}
	for r in _as_array(_load_json("res://assets/data/tkskill.json")):
		if int(r.get("index", -1)) == 136:
			first_skill = r
	_check("skill_136_record_present", not first_skill.is_empty())
	desc_id = int(first_skill.get("skill_desc_id", -1))
	_check("skill_136_desc_id_is_9637", desc_id, 9637)
	if tkt is Dictionary:
		desc = str(tkt.get(str(desc_id), ""))
	_check("tkt_9237_present", not desc.is_empty())
	_check("tkt_desc_says_50_hp", desc.contains("50点生命值"))
	_check("tkt_desc_says_150", desc.contains("150"))

	# 4) 技能 136 记录存在且需装备修罗刀。
	var skills := {}
	for r in _as_array(_load_json("res://assets/data/tkskill.json")):
		skills[int(r.get("index", -1))] = r
	_check("skill_136_present", skills.has(136))
	_check("tkt_desc_requires_knife", desc.contains("修罗刀"))

func _slice(src: String, from: String, to: String) -> String:
	var i := src.find(from)
	if i < 0:
		return ""
	var j := src.find(to, i + from.length())
	return src.substr(i, (j - i) if j > i else -1)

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
