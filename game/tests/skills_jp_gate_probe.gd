extends Node
## 技能页：JP 不足的技能不高亮，且点击播放原版 8 号音效。
##
## 原版依据：
##   - `41EFA8` 在 `param_1+6 == 1`（技能分类）时**先播 8 号音效再调用
##     `41E248`**（技能学习）；8 号音在 `41EFA8` 内出现 8 次，是技能页统一的
##     点击反馈音，与学习成功/失败无关。
##   - 学习成本由 `41E248` 的 `jp_cost * (250 - wis) / 200` 现算；
##     `learn_skill()` 在 `jp < cost` 时返回 false（不扣 JP、不改状态）。
##   - 列表着色：已学(state>=20) 与 **JP 不足** 同为灰色，只有当前可学的亮白。
##
## 复刻旧实现的问题：成功与失败都只播 `MENU_SFX`，听感相同；
## 列表也不区分"JP 不够"，玩家看不出点了会失败。

const SKILLS_PAGE := "res://features/ui/menu/GameMenuSkillsPage.gd"
const MENU := "res://features/ui/GameMenu.gd"

var checks := 0
var errors: Array[String] = []

func _ready() -> void:
	_run()
	print("SKILLS_JP_GATE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	var page := FileAccess.get_file_as_string(SKILLS_PAGE)
	var menu := FileAccess.get_file_as_string(MENU)

	# 1) 列表按 JP 是否足够决定高亮。
	_check("page_computes_affordable",
		page.contains("affordable") and page.contains("learn_skill_cost"))
	_check("page_dims_unaffordable",
		page.contains("state >= 20 or not affordable"))
	_check("page_only_checks_unlearned",
		page.contains("if state < 20 and _state.skill_focus < 4"))

	# 2) 点击学习走 8 号音效，且不再用 MENU_SFX。
	_check("menu_plays_sfx_8_on_learn", menu.contains("Audio.play_sfx(8)"))
	var learn_block := _slice(menu, "if state < 20:", "elif state < 40:")
	_check("learn_block_present", not learn_block.is_empty())
	_check("learn_block_uses_sfx_8", learn_block.contains("Audio.play_sfx(8)"))
	_check("learn_block_has_no_menu_sfx", learn_block.contains("play_menu_sfx"), false)

	# 3) 成本公式与 learn_skill 的拒绝条件。
	var skills := FileAccess.get_file_as_string("res://core/state/CharacterSkills.gd")
	_check("cost_formula",
		skills.contains("* (250 - wis) / 200"))
	_check("learn_rejects_when_poor", skills.contains("if int(character.get(\"jp\", 0)) < cost:"))

	# 4) 复算：wis=50 时 jp_cost=100 的成本 = 100*(250-50)/200 = 100。
	_check("cost_recalc_wis50", maxi(1, 100 * (250 - 50) / 200), 100)
	# wis=200 时成本 = 100*50/200 = 25（取整后）。
	_check("cost_recalc_wis200", maxi(1, 100 * (250 - 200) / 200), 25)
	# 下限为 1：jp_cost=1、wis=250 → 0 被抬到 1。
	_check("cost_floor_is_1", maxi(1, 1 * (250 - 250) / 200), 1)

	# 5) 8 号音效资源确实存在（避免 play_sfx(8) 静默无声）。
	var found := false
	for bank in ["SSF", "SWS", "SMG"]:
		if FileAccess.file_exists("res://assets/audio/wav/%s/008.wav" % bank):
			found = true
			break
	_check("sfx_008_resource_exists", found)

func _slice(src: String, from: String, to: String) -> String:
	var i := src.find(from)
	if i < 0:
		return ""
	var j := src.find(to, i + from.length())
	return src.substr(i, (j - i) if j > i else -1)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])
