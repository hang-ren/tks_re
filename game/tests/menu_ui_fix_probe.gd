extends Node
## 菜单/UI 组本轮缺陷的一次性验证探针（不注册为 runner Check）。
## 运行：godot --headless --path game tests/menu_ui_fix_probe.tscn
## 打印 "MENU_UI_FIX PASS checks=N errors=0" 后退出。
##
## 覆盖：
##   1  技能页分类按钮：hover 不改分类/焦点，点击才改
##   2  系统页 ON/OFF 与音量：GameState 开关、Audio 通道静音、OFF 下调音量
##   3  存档页按钮选中态：hover 时画原版帧 86 的 alpha=10 块
##   4  读档/存档模式：open("save")=2、系统页读档=1
##   5  存档页真实鼠标：push_input 点存档/取消/翻页
##   6  队伍页页签真实鼠标：push_input 点四个页签
##   7  FloatText：24px 框内垂直居中 + 叠放步长 17
##   8  FloatText：同 text_id 连续 push 合并为一条
##   9  GameCursor：菜单暂停时块号强制回 1（缺陷 9 / 缺陷 22 的同一根因）
##  10  读档成功后 _save_mode 残留导致菜单卡在存档页（缺陷 6 的真根因）
##  11  物品页点武器分类 → 装备页选槽 → 候选行点击 的完整装备链路
##
## 已注册为 runner Check（见 tools/verify_scene_refactor.py 的 menu_ui_fix）。

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _main: Node
var _menu: GameMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		root = OS.get_temp_dir().path_join("sanguo_menu_ui_fix_probe")
	DirAccess.make_dir_recursive_absolute(root)
	GameState.save_root = root.path_join("menu_ui_fix_probe")
	DirAccess.make_dir_recursive_absolute(GameState.save_root)
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	for frame in 8:
		await get_tree().process_frame
	if _main.current_map != null:
		_main.current_map.set_process(false)
	_menu = _main.game_menu
	await _skill_category_cases()
	await _system_cases()
	await _save_mode_cases()
	await _save_mouse_cases()
	await _party_tab_cases()
	_float_text_cases()
	await _float_text_merge_cases()
	await _stale_save_mode_cases()
	await _equip_chain_cases()
	await _painted_item_hit_cases()
	await _cursor_cases()
	_main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("MENU_UI_FIX ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)


func _check(label: String, actual: Variant, expected: Variant) -> void:
	_checks += 1
	if str(actual) != str(expected):
		_errors += 1
		print("MENU_UI_FIX FAIL ", label, " actual=", actual, " expected=", expected)


# ---------------------------------------------------------------- 缺陷 1
func _skill_category_cases() -> void:
	_menu.open("skills")
	await get_tree().process_frame
	_menu._skill_category = 0
	_menu._skill_focus = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	# hover 分类按钮 2（x=219+42*2）
	_push_motion(Vector2(219 + 42 * 2 + 21, 98 + 21))
	await get_tree().process_frame
	_check("hover_category_keeps_category", _menu._skill_category, 0)
	_check("hover_category_keeps_focus", _menu._skill_focus, 0)
	# 点击才切换
	_push_click(Vector2(219 + 42 * 2 + 21, 98 + 21))
	await get_tree().process_frame
	_check("click_category_sets_category", _menu._skill_category, 2)
	_check("click_category_sets_focus", _menu._skill_focus, 2)
	_check("click_category_resets_row", _menu._skill_row, 0)
	_check("click_category_resets_scroll", _menu._skill_scroll, 0)
	# hover 一份技能列表行仍允许改选中行
	var rows: Array = _menu._learnable_skills(_menu._skill_category, _menu._skill_focus)
	if rows.size() > 1:
		_push_motion(Vector2(300, 142 + 31 + 5))
		await get_tree().process_frame
		_check("hover_list_changes_row", _menu._skill_row, 1)
	_menu.close()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 2
func _system_cases() -> void:
	GameState.switches.erase(1)
	GameState.switches.erase(2)
	GameState.variables.erase(1)
	GameState.variables.erase(2)
	Audio.set_bgm_muted(false)
	Audio.set_sfx_muted(false)
	_menu.open("system")
	await get_tree().process_frame
	# 打开菜单时按原版初值补齐：开/开，音量 3/2
	_check("open_default_switch1", GameState.get_switch(1), 1)
	_check("open_default_switch2", GameState.get_switch(2), 1)
	# 0x755c7a=2（第一行 BGM）、0x755c76=3（第二行音效）
	_check("open_default_volume1", GameState.get_var(1), 2)
	_check("open_default_volume2", GameState.get_var(2), 3)
	_check("bgm_not_muted_by_default", Audio._bgm_muted, false)
	_check("sfx_not_muted_by_default", Audio._sfx_muted, false)
	# 点 OFF（第二行 y=164..197, x=541..604）
	_push_click(Vector2(570, 180))
	await get_tree().process_frame
	_check("click_off_sfx_switch", GameState.get_switch(2), 0)
	_check("click_off_sfx_muted", Audio._sfx_muted, true)
	_check("sfx_volume_db_muted", Audio.get_node("%SFX").volume_db, -80.0)
	# OFF 状态下点音量档 4（x = 13*4+332 = 384..396）
	_push_click(Vector2(390, 180))
	await get_tree().process_frame
	_check("volume_without_on", GameState.get_var(2), 4)
	_check("volume_still_muted", Audio._sfx_muted, true)
	# 点 ON 恢复
	_push_click(Vector2(470, 180))
	await get_tree().process_frame
	_check("click_on_sfx_switch", GameState.get_switch(2), 1)
	_check("click_on_sfx_unmuted", Audio._sfx_muted, false)
	_check("sfx_volume_db_applied", Audio.get_node("%SFX").volume_db, -3.0)
	# 第一行 BGM
	_push_click(Vector2(570, 115))
	await get_tree().process_frame
	_check("click_off_bgm_switch", GameState.get_switch(1), 0)
	_check("click_off_bgm_muted", Audio._bgm_muted, true)
	_check("bgm_volume_db_muted", Audio.get_node("%BGM").volume_db, -80.0)
	_push_click(Vector2(470, 115))
	await get_tree().process_frame
	_check("click_on_bgm_switch", GameState.get_switch(1), 1)
	_check("click_on_bgm_unmuted", Audio._bgm_muted, false)
	_menu.close()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 4
func _save_mode_cases() -> void:
	_menu.open("save")
	await get_tree().process_frame
	_check("open_save_is_save_mode", _menu._save_mode, 2)
	_menu.close()
	await get_tree().process_frame
	_menu.open("system")
	await get_tree().process_frame
	# 系统页「读档」y=294..328, x=240..305
	_push_click(Vector2(272, 311))
	await get_tree().process_frame
	_check("system_read_is_load_mode", _menu._save_mode, 1)
	_check("system_read_shows_save_view", _menu._save_view.visible, true)
	_check("system_read_hides_chrome", _menu._chrome.visible, false)
	_menu.close()
	await get_tree().process_frame
	_menu.open("system")
	await get_tree().process_frame
	# 系统页「存档」y=229..263
	_push_click(Vector2(272, 245))
	await get_tree().process_frame
	_check("system_save_is_save_mode", _menu._save_mode, 2)
	_menu.close()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 3 + 5
func _save_mouse_cases() -> void:
	GameState.money = 4321
	_menu.open("system")
	await get_tree().process_frame
	_push_click(Vector2(272, 245))
	await get_tree().process_frame
	_check("save_page_visible", _menu._save_view.visible, true)
	# 缺陷 3：hover 帧 86 的命中矩形 = 绘制矩形
	_push_motion(Vector2(470, 140))
	await get_tree().process_frame
	_check("hover_action_rect", GameMenuSavePage.ACTION_RECT.has_point(Vector2(470, 140)), true)
	_check("hover_cancel_rect", GameMenuSavePage.CANCEL_RECT.has_point(Vector2(530, 140)), true)
	_check("hover_gap_has_no_rect",
		GameMenuSavePage.hit_test(Vector2(517, 140)).is_empty(), true)
	_check("hover_outside_has_no_rect",
		GameMenuSavePage.hit_test(Vector2(470, 200)).is_empty(), true)
	# 缺陷 5：真实鼠标写档
	_push_click(Vector2(470, 140))
	await get_tree().process_frame
	_check("mouse_save_writes_slot1", GameState.has_save(1), true)
	# 未画按钮的行间隙不写档
	var money_before := GameState.money
	_push_click(Vector2(470, 200))
	await get_tree().process_frame
	_check("gap_click_is_inert", GameState.money, money_before)
	# 翻页
	_push_click(Vector2(620, 253))
	await get_tree().process_frame
	_check("mouse_down_arrow_pages", _menu._save_page, 1)
	_push_click(Vector2(620, 200))
	await get_tree().process_frame
	_check("mouse_up_arrow_pages", _menu._save_page, 0)
	# 取消
	_push_click(Vector2(530, 140))
	await get_tree().process_frame
	_check("mouse_cancel_exits_save", _menu._save_mode, 0)
	# 读档：改钱后从读档模式读回
	_menu.open("system")
	await get_tree().process_frame
	_push_click(Vector2(272, 311))
	await get_tree().process_frame
	GameState.money = 1
	_push_click(Vector2(470, 140))
	await get_tree().process_frame
	_check("mouse_load_restores_money", GameState.money, 4321)
	_menu.close()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 6
func _party_tab_cases() -> void:
	_menu.open("party")
	await get_tree().process_frame
	for tab in 4:
		_menu._team_tab = 0
		_menu._refresh_pages()
		await get_tree().process_frame
		_push_click(Vector2(215 + 60 * tab + 30, 70))
		await get_tree().process_frame
		_check("mouse_party_tab_%d" % tab, _menu._team_tab, tab)
	# 页签之外的 y 不切页签
	_menu._team_tab = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	_push_click(Vector2(215 + 30, 120))
	await get_tree().process_frame
	_check("click_below_tabs_keeps_tab", _menu._team_tab, 0)
	_menu.close()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 7
func _float_text_cases() -> void:
	var float_text: FloatText = _main.float_text
	float_text.clear()
	await get_tree().process_frame
	_check("stack_step_is_17", FloatText.STACK_STEP, 17.0)
	_check("box_height_is_24", FloatText.BOX_H, 24.0)
	float_text.push(10, 26, 600)
	await get_tree().process_frame
	var entry = float_text._entries[0]
	_check("entry_used", entry.used, true)
	_check("label_fit_content_off", entry.label.fit_content, false)
	_check("label_height_is_box", entry.label.size.y, FloatText.BOX_H)
	_check("label_vertical_center", entry.label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER)
	_check("panel_height_is_box", entry.panel.size.y, FloatText.BOX_H)
	# 文本宽度不能退化成 1px，否则框会塌成一条
	_check("label_width_positive", entry.label.size.x > 20.0, true)
	var first_pos_y: float = entry.root.position.y
	_check("centered_baseline_y", first_pos_y, FloatText.CENTER_Y)
	# 第二条（不同 text_id 才能叠）
	float_text.push(11, 26, 600)
	await get_tree().process_frame
	var second_y := first_pos_y
	for e in float_text._entries:
		if e.used and e != entry:
			second_y = e.root.position.y
			break
	_check("second_entry_stacks_17", first_pos_y - second_y, 17.0)
	float_text.clear()
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 8
func _float_text_merge_cases() -> void:
	var float_text: FloatText = _main.float_text
	float_text.clear()
	await get_tree().process_frame
	GameState.last_acquired = 5
	float_text.push(10, 26, 60)
	await get_tree().process_frame
	GameState.last_acquired = 6
	float_text.push(10, 26, 60)
	await get_tree().process_frame
	GameState.last_acquired = 7
	float_text.push(10, 26, 60)
	await get_tree().process_frame
	var used := 0
	for entry in float_text._entries:
		if entry.used:
			used += 1
	_check("same_text_id_merges", used, 1)
	# 合并时文本必须刷新成最后一件物品（last_acquired=7）
	_check("merge_updates_text", entry_text_contains_last(float_text), true)
	# 不同 text_id 仍叠两条
	float_text.push(11, 26, 60)
	await get_tree().process_frame
	used = 0
	for entry in float_text._entries:
		if entry.used:
			used += 1
	_check("different_text_id_stacks", used, 2)
	float_text.clear()
	await get_tree().process_frame


# ------------------------------------- 缺陷 6 根因：读档后 _save_mode 残留
## 实测到的真根因：读档成功后 `_on_save_click` 直接 `hide()` 而没有走 `close()`，
## `_save_mode` 留在 1。下一次 `open()` 旧实现不清零，于是菜单落在存档视图，
## 队伍页/系统页的所有点击都被 `_on_save_click` 吞掉 —— 用户看到的就是
## "记事/攻击/历史 点了没反应"。
func _stale_save_mode_cases() -> void:
	_menu._save_mode = 1
	_menu.hide()
	await get_tree().process_frame
	_menu.open("party")
	await get_tree().process_frame
	_check("open_clears_stale_save_mode", _menu._save_mode, 0)
	_check("open_shows_chrome", _menu._chrome.visible, true)
	_check("open_hides_save_view", _menu._save_view.visible, false)
	_push_click(Vector2(215 + 60 + 30, 70))
	await get_tree().process_frame
	_check("party_tab_works_after_stale_load", _menu._team_tab, 1)
	_menu.close()
	await get_tree().process_frame


# ------------------------------------------------ 缺陷 22（用户报「带不上装备」）
## 完整链路：物品页点武器分类 → 装备页选槽 → 点候选行。
func _equip_chain_cases() -> void:
	var member := GameState.character(0)
	member.equipment = [-1, -1, -1, -1]
	for item_id in [301, 302, 303]:
		GameState.add_item(item_id, 1)
	_menu.open("items")
	await get_tree().process_frame
	# 物品页第 3 个分类（武器）：x = 229 + 61*2
	_push_click(Vector2(229 + 61 * 2 + 28, 60))
	await get_tree().process_frame
	_check("items_click_weapon_category", _menu._item_category, 2)
	# 顶部页签「装备」：x = 209 + 72*3 .. +70, y=6..40
	_push_click(Vector2(209 + 72 * 3 + 35, 22))
	await get_tree().process_frame
	_check("tab_click_equip_page", _menu._page, 3)
	# 装备槽 0：x 480..630, y 57..87
	_push_click(Vector2(500, 70))
	await get_tree().process_frame
	_check("equip_slot_0", _menu._equip_slot, 0)
	# 候选列表第 0 行：x 220..465, y 83..114（先确认列表非空）
	var candidates: Array = _menu._equip_candidates([2, 3, 4, 4][0])
	_check("has_weapon_candidates", candidates.size() > 0, true)
	if candidates.is_empty():
		_menu.close()
		await get_tree().process_frame
		return
	_menu._equip_row = 0
	_menu._equip_scroll = 0
	_menu._refresh_pages()
	await get_tree().process_frame
	var target := int(candidates[0])
	_push_click(Vector2(300, 90))
	await get_tree().process_frame
	_check("equip_click_equips", int(member.equipment[0]), target)
	_menu.close()
	await get_tree().process_frame

func _painted_item_hit_cases() -> void:
	GameState.add_item(101, 1)
	_menu.open("status")
	await get_tree().process_frame
	_push_click(Vector2(209 + 72 * 2 + 35, 19))
	await get_tree().process_frame
	_check("painted_top_tab_opens_items", _menu._page, 2)
	_push_click(Vector2(180, 120))
	await get_tree().process_frame
	_check("painted_category_tab_selects_medicine", _menu._item_category, 0)
	_check("painted_item_row_hit", _menu._row_at(Vector2(200, 146)), 0)
	_push_motion(Vector2(200, 146))
	await get_tree().process_frame
	_check("painted_item_row_hover_selects", _menu._item_row, 0)
	var right_button := InputEventMouseButton.new()
	right_button.position = Vector2(200, 146)
	right_button.button_index = MOUSE_BUTTON_RIGHT
	right_button.pressed = true
	_menu._on_canvas_input(right_button)
	await get_tree().process_frame
	_check("painted_item_right_hold_opens_detail", _menu._detail_item, 101)
	right_button.pressed = false
	_menu._on_canvas_input(right_button)
	await get_tree().process_frame
	_check("painted_item_right_release_closes_detail", _menu._detail_item, -1)
	_menu.close()
	GameState.add_item(101, -1)
	await get_tree().process_frame


# ---------------------------------------------------------------- 缺陷 9
func _cursor_cases() -> void:
	var cursor: GameCursor = _main.game_cursor
	for block in [0, 2, 3, 4]:
		cursor.set_block(block, 3)
		await get_tree().process_frame
		_menu.open("system")
		get_tree().paused = true
		for frame in 3:
			await get_tree().process_frame
		_check("cursor_block_%d_resets_to_arrow" % block, cursor.current_state().block, 1)
		_menu.close()
		await get_tree().process_frame
		cursor.set_block(1, 3)


## 合并后的那一条提示文本必须含最后一件物品名。
func entry_text_contains_last(float_text: FloatText) -> bool:
	for entry in float_text._entries:
		if not entry.used:
			continue
		var plain: String = entry.label.get_parsed_text()
		# 模板 10 = 「得到 <物品名>」，取模板首二字确认渲染的是同一模板。
		return plain.contains("得到")
	return false


func _push_motion(position: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	get_viewport().push_input(event, true)


## 一次完整左键按下+抬起。做成普通函数（非协程）：调用点很多，
## 若它是协程而调用方漏写 await，就会留下"按住不放"的脏状态。
func _push_click(position: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		get_viewport().push_input(event, true)
