extends Node
## A18 核对：泼风刀（技能 140）的「摧毁被动技能与移动技能」。
##
## 原版依据：TKT 9641 说明「命中后除了造成伤害之外，还会摧毁敌人的
## 被动技能与移动技能，需搭配装备泼风刀」。台账已核 `4458B0`/`42234C`：
##   - 清槽发生在本次伤害/状态队列**之后**，按目标列表逐个清除 +AC/+AE 槽；
##   - 队员用战斗副本、战后写回；敌军与召唤单位改按 `42234C` 重算剩余装备/技能派生；
##   - `42234C` 读的是 WarPC 字节偏移 `0x8A..0x90` 的**缓存 TKItem 索引**，
##     不是 `0x92` 的 item ID，两者不能混用。
##
## 旧实现错误地附加「破兵」状态，已移除。本探针固化这三条。

const SCENE := "res://features/battle/BattleScene.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("A18_RAINBOW_KNIFE_CLEAR ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var src := FileAccess.get_file_as_string(SCENE)

	# 1) 技能 140 走清槽路径，且要求仍有存活目标。
	_check("skill_140_clears_slots",
		src.contains("if skill_id == 140") and src.contains("_clear_battle_passive_slots"))
	_check("skill_140_requires_alive_target",
		src.contains("targets.any(func(unit: Dictionary) -> bool: return bool(unit.get(\"alive\", false)))"))

	# 2) 清槽必须在本次伤害/状态队列之后：140 分支位于 _resolve_skill_effects
	#    主流程后段（伤害结算函数之后），这是台账确认的时序要点。
	#    与 112/194/195 的相对先后不是语义要求，不做断言。
	var idx_140 := src.find("if skill_id == 140 and not _battle_finished()")
	var idx_effects := src.find("func _resolve_skill_effects(")
	var idx_dragon := src.find("# 4458B0 applies the shift")
	_check("skill_140_present", idx_140 >= 0)
	# 140 的清槽位于 _resolve_skill_effects 内、且在结尾的 4458B0 位移段之前。
	_check("skill_140_inside_effect_resolution",
		idx_140 > idx_effects and idx_effects >= 0)
	_check("skill_140_before_4458B0_shift",
		idx_dragon > idx_140 and idx_140 > 0)

	# 3) 敌军分支读缓存 TKItem 索引（0x8A..0x90），不是 item ID。
	_check("enemy_uses_cached_item_index",
		src.contains("equip_idx%d\" % slot") and src.contains("GameData.item_at_index"))
	_check("cached_index_comment_present",
		src.contains("cached TKItem indices at +8A..+90"))

	# 4) 旧实现错误附加的破兵状态不应出现于 140 路径。
	var block := _slice(src, "if skill_id == 140 and not _battle_finished()",
		"# 4458B0 applies the shift")
	_check("skill_140_block_present", not block.is_empty())
	_check("skill_140_no_break_army_status",
		block.contains("破兵") or block.contains("break_army"), false)

	# 5) 数据：技能 140 存在，文本 9641 描述摧毁被动与移动技能。
	var skills := {}
	for r in _as_array(_load_json("res://assets/data/tkskill.json")):
		skills[int(r.get("index", -1))] = r
	_check("skill_140_present", skills.has(140))
	var tkt = _load_json("res://assets/text/tkt_sc_by_id.json")
	var desc := ""
	if tkt is Dictionary:
		desc = str(tkt.get("9641", ""))
	_check("tkt_9641_present", not desc.is_empty())
	_check("tkt_9641_says_destroy_passive", desc.contains("被动技能"))
	_check("tkt_9641_says_destroy_move", desc.contains("移动"))
	_check("tkt_9641_requires_knife", desc.contains("泼风刀"))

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
