extends Node
## 战斗标题取证：开战标题（wm 块11 四字）与结算标题（wm 块12/13 投影+彩色两字）。
## 起真实 Main/一键 BattleScene，把两个面板单独 layout 后截图，便于与
## docs/ref_frames/result_577.png（原版「战败」幕帘）做像素对照。

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_TITLE_SHOT FAIL ", description)

func _shot(name: String) -> void:
	var directory := OS.get_environment("SANGUO_TITLE_SHOTS")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := directory.path_join(name + ".png")
	_check(get_viewport().get_texture().get_image().save_png(path) == OK,
		"window screenshot " + name)

## 确认结算页对「任意鼠标键 / 任意键盘键 / 任意手柄键」都会关闭，
## 并且不会自行消失（wait_for_confirmation 无限等待）。
func _check_confirmation(battle: BattleScene) -> void:
	var panel := battle.result_root
	# 3a. 无输入时一直等待
	panel.begin_result()
	panel.show_lines(13, [], [], [])
	var started := Time.get_ticks_msec()
	for _frame in 90:
		await get_tree().process_frame
	_check(panel.waiting and panel.visible, "result page stays until confirmed (no auto timeout)")
	_check(Time.get_ticks_msec() - started >= 0, "result page waited through 90 frames")
	# 3b. 任意鼠标键（右键，非左键）
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	panel._gui_input(right)
	_check(panel.confirmed, "any mouse button confirms (right button accepted)")
	panel.cancel_wait()
	# 3c. 任意键盘键（字母 A，非 Enter/Space/Esc）
	panel.begin_result()
	panel.show_lines(13, [], [], [])
	var key := InputEventKey.new()
	key.keycode = KEY_A
	key.pressed = true
	panel._gui_input(key)
	_check(panel.confirmed, "any keyboard key confirms (KEY_A accepted)")
	panel.cancel_wait()
	# 3d. 手柄键
	panel.begin_result()
	panel.show_lines(13, [], [], [])
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	panel._gui_input(pad)
	_check(panel.confirmed, "any joypad button confirms")
	panel.cancel_wait()
	# 3e. 通过 BattleScene._gui_input 的转发路径也能确认
	panel.begin_result()
	panel.show_lines(13, [], [], [])
	var forwarded := InputEventMouseButton.new()
	forwarded.button_index = MOUSE_BUTTON_MIDDLE
	forwarded.pressed = true
	battle._gui_input(forwarded)
	_check(panel.confirmed, "BattleScene forwards any mouse button to the result page")
	panel.cancel_wait()
	# 3f. 走真实输入管线（Input.parse_input_event → _unhandled_input），
	#     等价于 story_battle_skip_probe 用 ESC/ENTER/SPACE 跳过结算的做法。
	for code in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE, KEY_Q]:
		panel.begin_result()
		panel.show_lines(13, [], [], [])
		await get_tree().process_frame
		var live := InputEventKey.new()
		live.keycode = code
		live.physical_keycode = code
		live.pressed = true
		Input.parse_input_event(live)
		Input.flush_buffered_events()
		await get_tree().process_frame
		await get_tree().process_frame
		_check(panel.confirmed, "real input pipeline accepts %s on the result page" % OS.get_keycode_string(code))
		var release := InputEventKey.new()
		release.keycode = code
		release.physical_keycode = code
		release.pressed = false
		Input.parse_input_event(release)
		Input.flush_buffered_events()
		panel.cancel_wait()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		# 本探针自己也要能被单独启动（godot_run_project 不传环境变量），
		# 默认落到系统临时目录，绝不碰真实存档。
		save_root = "/tmp/sanguo_title_probe_saves"
		OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	DirAccess.make_dir_recursive_absolute(save_root)
	if OS.get_environment("SANGUO_TITLE_SHOTS").is_empty():
		OS.set_environment("SANGUO_TITLE_SHOTS", "/tmp/sanguo_title_shots")
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main loads battle 9")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.active = battle.allies[0]

	# ---- 1) 开战标题：块11 四字 = 4 组（彩色 + 投影） ----
	var intro_glyphs: Array = battle._wm_intro_glyphs(11, 4)
	_check(intro_glyphs.size() == 4, "intro takes 4 glyph pairs from wm block 11")
	var intro_ok := true
	for glyph in intro_glyphs:
		var color: Texture2D = glyph.get("color")
		var shadow: Texture2D = glyph.get("shadow")
		if color == null or shadow == null:
			intro_ok = false
			continue
		# 每组的投影帧必须比彩色帧大，且是同字的投影（原版 8 帧成对）
		if shadow.get_width() <= color.get_width() or shadow.get_height() <= color.get_height():
			intro_ok = false
	_check(intro_ok, "each intro glyph has a larger project (shadow) frame")
	_check(intro_glyphs[0]["color"] == battle._wm_texture(11, 0)
		and intro_glyphs[3]["color"] == battle._wm_texture(11, 6)
		and intro_glyphs[3]["shadow"] == battle._wm_texture(11, 7),
		"intro glyph pairs are (f0,f1) .. (f6,f7) of wm block 11")
	battle.intro.play(intro_glyphs)
	await get_tree().process_frame
	var row: Control = battle.intro.get_node("Glyphs")
	# 4 字 = 8 个 TextureRect：偶数序是投影、奇数序是彩色
	_check(row.get_child_count() == 8, "intro lays out 8 layers (4 shadows + 4 colors)")
	var colors_total := 0
	for index in 4:
		colors_total += int(intro_glyphs[index]["color"].get_width())
	var band_left := 320.0 - colors_total * 0.5
	var intro_shadow: TextureRect = row.get_node("G0Shadow")
	var intro_color: TextureRect = row.get_node("G0Color")
	_check(intro_color.visible and intro_shadow.visible, "intro first glyph layers are visible")
	_check(intro_color.position.x == roundf(band_left),
		"first colored glyph starts at %.1f (centered 4-glyph band)" % roundf(band_left))
	_check(intro_shadow.position == intro_color.position + Vector2(-6, -6),
		"projection frame origin is (-6,-6) from the colored frame origin")
	await _shot("intro_title")
	battle.intro.hide()

	# ---- 2) 结算标题：43BFE8 的绝对落点（不是「帧宽 + 空档」推出来的） ----
	await battle.result_root.play_title_intro(13)
	var title_row: Control = battle.result_root.title_row
	_check(title_row.get_child_count() == 4, "defeat title = 2 colors + 2 shadows (was 4 loose glyphs)")
	var defeat: Array = battle.result_root._title_glyph_pairs(13)
	_check(defeat.size() == 2 and defeat[0]["color"] == battle._wm_texture(13, 0)
		and defeat[0]["shadow"] == battle._wm_texture(13, 1)
		and defeat[1]["color"] == battle._wm_texture(13, 2)
		and defeat[1]["shadow"] == battle._wm_texture(13, 3),
		"defeat title pairs are (f0,f1) and (f2,f3) of wm block 13")
	var d0c: TextureRect = title_row.get_node("G0Color")
	var d0s: TextureRect = title_row.get_node("G0Shadow")
	var d1c: TextureRect = title_row.get_node("G1Color")
	var d1s: TextureRect = title_row.get_node("G1Shadow")
	_check(d0c.position == Vector2(134, 159),
		"defeat glyph[0] frame origin = (134,159) (43BFE8: 28*10-146, y=0x9f), got %s" % str(d0c.position))
	_check(d1c.position == Vector2(372, 159),
		"defeat glyph[1] frame origin = (372,159) (43BFE8: 652-28*10), got %s" % str(d1c.position))
	_check(d0s.position == d0c.position and d1s.position == d1c.position,
		"projection frame shares the color frame origin (458020 draws at same x/y)")
	_check(is_equal_approx(d0c.modulate.a, 28.0 / 32.0),
		"title color alpha = 28/32 (454D24 a6=0x1c)")
	_check(d0c.visible and d0s.visible and d1c.visible and d1s.visible,
		"both defeat glyphs draw color + projection layers")
	# 幕布：43BFE8 的上下两条**纯色带**（不是整面淡入）。
	#   f=0 不画；f=1..6 顶 6f/底 12f；f>=7 固定顶 42 / 底 84（上沿 396）。
	#   颜色：战败 0x43c095 读 word[0xA2C530] = 451F08(0x80,0,0)。
	var tops: Array = []
	var bottoms: Array = []
	var bottom_ys: Array = []
	for f in 11:
		battle.result_root._set_curtain(f)
		var top: ColorRect = battle.result_root.curtain_top
		var bottom: ColorRect = battle.result_root.curtain_bottom
		tops.append(top.size.y if top.visible else 0.0)
		bottoms.append(bottom.size.y if bottom.visible else 0.0)
		bottom_ys.append(bottom.position.y if bottom.visible else 0.0)
	_check(tops == [0.0, 6.0, 12.0, 18.0, 24.0, 30.0, 36.0, 42.0, 42.0, 42.0, 42.0],
		"curtain top height f=0..10 = 0,6f..,42 → %s (43BFE8 0x43c22b f*6 / 0x43c240 PUSH 0x2a)" % str(tops))
	_check(bottoms == [0.0, 12.0, 24.0, 36.0, 48.0, 60.0, 72.0, 84.0, 84.0, 84.0, 84.0],
		"curtain bottom height f=0..10 = 0,12f..,84 → %s (0x43c287 f*12 / 0x43c2b4 PUSH 0x54)" % str(bottoms))
	_check(bottom_ys[10] == 396.0 and bottom_ys[3] == 480.0 - 36.0,
		"curtain bottom top edge = 480-h (f=10 → 396 = 0x18c) → %s" % str(bottom_ys))
	_check(battle.result_root.curtain_top.color.is_equal_approx(Color8(128, 0, 0))
		and battle.result_root.curtain_bottom.color.is_equal_approx(Color8(128, 0, 0)),
		"defeat curtain color = RGB(128,0,0) (451F08(0x80,0,0))，录像采样 131,0,0")
	# 收尾画面只保留战场与标题（43BFE8 只画 43A050 + 标题 + 幕布）。
	battle._battle_hud_visible(false)
	battle.result_root._set_curtain(3)
	await _shot("result_curtain_grow3")
	battle.result_root._set_curtain(10)
	await _shot("result_curtain_defeat")
	battle._battle_hud_visible(true)
	battle.result_root.cancel_wait()

	await battle.result_root.play_title_intro(12)
	var v1c: TextureRect = battle.result_root.title_row.get_node("G1Color")
	_check(v1c.position == Vector2(372, 159) and v1c.visible,
		"victory glyph[1] also lands at (372,159) and draws its second layer")
	_check(battle.result_root.curtain_top.color.is_equal_approx(Color(0, 0, 0))
		and battle.result_root.curtain_bottom.color.is_equal_approx(Color(0, 0, 0)),
		"victory curtain color = 0 黑 (43BFE8 0x43c059 MOV word[EBP-0xa],0)")
	await _shot("result_title_victory")
	battle.result_root.cancel_wait()

	# ---- 3) 结算页必须「点击/按键」才消失（不能自己超时走掉） ----
	await _check_confirmation(battle)

	# ---- 4) 真实战败收尾流程：HUD 收起 + 红幕布 + 确认后直接返回（无 lm.gxp）----
	# BattleScene._show_result(-1) 就是真实战败路径（43BFE8 param_1 != 1 →
	# 不调 43B7FC，没有结算页）。这里跑一遍确认不挂、HUD 收起、幕布到位。
	battle._show_result(-1)
	await get_tree().create_timer(0.85).timeout
	var panel := battle.result_root
	_check(panel.waiting and panel.visible, "live defeat result opens and waits for confirm")
	_check(panel.curtain_top.visible and is_equal_approx(panel.curtain_top.size.y, 42.0)
		and panel.curtain_bottom.visible and is_equal_approx(panel.curtain_bottom.size.y, 84.0),
		"live defeat result curtain at 42/84 after the 11-frame slide")
	_check(not battle.battle_hud.visible, "live defeat result hides the battle HUD (43BFE8 draws only 43A050)")
	await _shot("result_defeat_live")
	panel.confirmed = true
	for _frame in 30:
		await get_tree().process_frame
	_check(not panel.waiting and not panel.visible,
		"defeat result returns on confirm and never opens the lm.gxp page")

	print("BATTLE_TITLE_SHOT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
