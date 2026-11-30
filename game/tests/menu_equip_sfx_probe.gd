extends Control
## 菜单音效接线回归：装备/卸下/技能装配/技能卸下/装备页页签 是否播原版音效 id。
##
## 原版 id 的证据（录像取证脚本与打分为证，见交付说明）：
##   SSF 005 = 换装/装配成功确认音。录像 Recording_2026_11_23_20_46_56.mp4 中
##     4 处独立观测（装备页换武器 240.70s、换防具 172.25s、技能槽装配 210.69s、
##     技能槽替换 258.81s），归一化互相关 0.88~0.95，残差 0.05 左右；
##     这 4 处都是"状态真的变了"的时刻，普通点击仍是 SSF 000 波形族。
##   SSF 023 + SSF 007 = 装备页"武器/防具/飾品"分类页签点击音，两段间隔 0.183s
##     （117.492/117.676、274.198/274.381，分数 0.55~0.92，残差 0.02~0.03）。
##
## 运行：与 menu_equip_hit_probe 一样用隔离存档根；无头即可。

var checks := 0
var errors: Array[String] = []
var menu: GameMenu

func _ready() -> void:
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_menu_sfx_probe")
		print("[probe] SANGUO_SAVE_ROOT unset; using ", save_root)
	GameState.save_root = save_root.path_join("menu_equip_sfx_probe")
	if DirAccess.make_dir_recursive_absolute(GameState.save_root) != OK:
		_fail("无法创建临时存档目录 " + GameState.save_root)
		_finish()
		return
	menu = $GameMenu
	GameState.reset_new_game()
	GameState.add_character(1)
	GameState.add_character(11)
	GameState.party.assign([0, 1, 11])
	GameState.money = 100000
	for category in 6:
		var picked := 0
		for item_id in GameData.item_records.keys():
			if int(GameData.item(int(item_id)).get("tab_code", -1)) == category:
				GameState.add_item(int(item_id), 10)
				picked += 1
				if picked >= 15:
					break
	menu.open("equip")
	await get_tree().process_frame
	await get_tree().process_frame
	await _run()
	await _finish()

func _run() -> void:
	_check("const_equip_confirm_is_5", GameMenu.EQUIP_CONFIRM_SFX, 5)
	_check("const_equip_tab_pair", str(GameMenu.EQUIP_TAB_SFX), str([23, 7]))
	_check("const_equip_tab_gap", snappedf(GameMenu.EQUIP_TAB_SFX_GAP, 0.001), 0.183)
	# 三个 id 的音效资源必须真的存在，否则断言"播放了 5"只是自欺。
	for sound_id in [5, 23, 7]:
		_check("asset_exists_%03d.wav" % sound_id,
			FileAccess.file_exists("res://assets/audio/wav/SSF/%03d.wav" % sound_id))

	# ---- 1. 换装 → SSF 5 ----
	menu._party_index = 0
	menu._equip_slot = 0
	menu._equip_row = 0
	menu._equip_scroll = 0
	menu._refresh_pages()
	var rows: Array = menu._equip_candidates(2)
	var target_row := 0
	var equipped_before := int(GameState.character(menu._member_id())["equipment"][0])
	for i in mini(rows.size(), 12):
		if int(rows[i]) != equipped_before:
			target_row = i
			break
	_clear_voices()
	menu._on_equip_click(Vector2(300, 85 + 31 * target_row))
	await get_tree().process_frame
	_check("equip_changed_slot", int(GameState.character(menu._member_id())["equipment"][0]), int(rows[target_row]))
	_check("equip_plays_ssf_5", _played().has(5))

	# ---- 2. 右键卸下装备 → SSF 5 ----
	_clear_voices()
	var before_unequip := int(GameState.character(menu._member_id())["equipment"][0])
	_click(Vector2(500, 70), MOUSE_BUTTON_RIGHT)
	await get_tree().process_frame
	_check("unequip_emptied_slot", int(GameState.character(menu._member_id())["equipment"][0]), -1)
	_check("unequip_plays_ssf_5", _played().has(5) and before_unequip > 0)

	# ---- 3. 装备页分类页签 → SSF 23，0.183s 后叠 SSF 7 ----
	_clear_voices()
	menu._on_equip_click(Vector2(296, 60))
	_check("equip_tab_plays_ssf_23", _played().has(23))
	_check("equip_tab_defers_ssf_7", not _played().has(7))
	await get_tree().create_timer(0.30, true, false, true).timeout
	_check("equip_tab_then_plays_ssf_7", _played().has(7))

	# ---- 4. 技能装配 → SSF 5 ----
	menu._party_index = 1
	var assigned: bool = await _try_skill_slot(0, false)
	_check("skill_assign_plays_ssf_5", assigned)
	# ---- 5. 技能卸下 → SSF 5 ----
	var cleared: bool = await _try_skill_slot(2, true)
	_check("skill_clear_plays_ssf_5", cleared)

## 在技能页给 slot 装/卸一个技能，返回是否真的触发并播了 SSF 5。
## clear=true 时先把技能塞进槽，再点同一行触发"卸下"分支。
func _try_skill_slot(slot: int, clear_test: bool) -> bool:
	var skill_type := GameState.skill_slot_type(slot)
	var skill_id := -1
	for candidate in range(0, 344):
		var record := GameData.skill(candidate)
		if record.is_empty():
			continue
		if int(record.get("type", 0)) != skill_type:
			continue
		skill_id = candidate
		break
	if skill_id < 0:
		return false
	var character := GameState.character(menu._member_id())
	character["skill_states"][skill_id] = 25
	if clear_test:
		if not GameState.assign_skill_slot(menu._member_id(), slot, skill_id):
			return false
	menu._page = 1
	menu._skill_focus = slot + 4
	menu._skill_scroll = 0
	menu._skill_row = 0
	menu._refresh_pages()
	var rows: Array = menu._learnable_skills(menu._skill_category, slot + 4)
	var index := -1
	for i in rows.size():
		if int(rows[i][0]) == skill_id:
			index = i
			break
	if index < 0 or index >= 10:
		return false
	_clear_voices()
	menu._on_skill_click(Vector2(310, 142 + 31 * index + 5))
	await get_tree().process_frame
	return _played().has(5)

func _clear_voices() -> void:
	var voices: Dictionary = Audio.get("_voice_sounds")
	voices.clear()

func _played() -> Array:
	var voices: Dictionary = Audio.get("_voice_sounds")
	return voices.values()

func _click(position: Vector2, button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = button
		event.pressed = pressed
		menu._on_canvas_input(event)

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if str(actual) != str(expected):
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _fail(message: String) -> void:
	errors.append(message)

func _finish() -> void:
	await get_tree().process_frame
	if menu != null and is_instance_valid(menu):
		menu.close()
		menu.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	if errors.is_empty():
		print("MENU_EQUIP_SFX PASS checks=", checks)
	else:
		print("MENU_EQUIP_SFX FAIL checks=", checks, " errors=", errors.size())
		for error in errors:
			print("  - ", error)
	get_tree().quit(0 if errors.is_empty() else 1)
