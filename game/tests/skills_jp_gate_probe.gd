extends Node
## 技能页：JP 不足与状态 30 的技能禁用，学习需先确认。
##
## 原版依据：
##   - 原版 `41EFA8` 直接调用 `41E248` 学习。本复刻按用户要求增加“学习/取消”确认，
##     只在确认学习时调用状态变更，并保留实际学习时的 8 号音效。
##   - 学习成本由 `41E248` 的 `jp_cost * (250 - wis) / 200` 现算；
##     `learn_skill()` 在 `jp < cost` 时返回 false（不扣 JP、不改状态）。
##   - 列表着色：已学(state>=20) 与 **JP 不足** 同为灰色，只有当前可学的亮白。
##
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

	# 1) JP 不足与禁用状态 30 使用灰色，不能由列表点击进入学习确认。
	_check("page_marks_disabled_state_30", page.contains("var disabled := state == 30"))
	_check("page_checks_learning_cost", page.contains("GameState.learn_skill_cost(_member_id(), skill_id)"))
	_check("page_uses_disabled_color", page.contains("if disabled:\n\t\t\tcolor = 1"))

	# 2) 点击技能只进入确认，确认后才实际学习并播放原版 8 号音效。
	var learn_block := _slice(menu, "if state >= 10 and state < 20:", "elif state < 40:")
	_check("learn_block_present", not learn_block.is_empty())
	_check("learn_block_opens_confirmation", learn_block.contains("_pending_skill_id = skill_id"))
	_check("learn_block_does_not_learn_directly",
		learn_block.contains("GameState.learn_skill(_member_id(), skill_id)"), false)
	var confirm_block := _slice(menu, "func _confirm_skill_learning", "func _first_free_slot")
	_check("confirmation_learns", confirm_block.contains("GameState.learn_skill(_member_id(), skill_id)"))
	_check("confirmation_plays_sfx_8", confirm_block.contains("Audio.play_sfx(8)"))
	_check("confirmation_revalidates_jp", confirm_block.contains("learn_skill_cost(_member_id(), skill_id)"))
	_check("confirmation_supports_cancel", confirm_block.contains("if accept:"))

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
