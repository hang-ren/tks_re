extends Node
## 结算页（缺陷21）与光标/选中框对齐（缺陷19）的量化探针。
##
## 依据全部来自 `game_restored.exe` 的原版反汇编：
##   43B2D4  队伍行 y=0x4f+0x2a*i(79+42i)、Exp 右端 0xfd(253)、JP 右端 0x17b(379)、
##           数字 y=0x5a(90)，均 44E8E0 右对齐；金钱右端 0x23b(571) y=0x137(311)。
##   43B648  物品 7 行/页，图标 (0x1a3=419, 0x4b+0x1f*r=75+31r)、
##           名字 x=0x1b9(441) y+6、数量右端 0x241(577) y+0xe、页码 0x229(553) y=0x3c(60)。
##   43BFE8  标题滑入 11 帧、落点 x=134/372、y=0x9f(159)、彩色帧 alpha=0x1c/32、
##           投影帧 458020 与彩色帧同原点。
##   42F9C8 + wm 块15 帧头 (-54,-55)：地格菱形中心 = 锚点 +(1,-27)，
##           鼠标反解必须以中心行（365-28=337）为 Y 原点，选中框才和指针重合。

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _waiter_done := false

## 协程不能在调用点拿返回值；单独起一个任务，用 _waiter_done 观察结束。
func _run_waiter(panel: BattleResultPanel, wait_limit: float) -> void:
	await panel.wait_for_confirmation(wait_limit)
	_waiter_done = true

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_RESULT_VISUAL FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 探针自带隔离存档目录（godot_run_headless 不传环境变量）。
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		OS.set_environment("SANGUO_SAVE_ROOT", "/tmp/sanguo_result_visual_saves")
	DirAccess.make_dir_recursive_absolute(OS.get_environment("SANGUO_SAVE_ROOT"))
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main := MAIN.instantiate()
	add_child(main)
	for _frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main battle fixture starts")
	battle.show()
	battle.set_process(false)
	battle._camera_offset = Vector2.ZERO
	battle._layout_board()

	await _check_cell_pick_alignment(battle)
	await _check_title_geometry(battle)
	await _check_page_layout(battle)
	await _check_wait_semantics(battle)

	print("BATTLE_RESULT_VISUAL ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

## ---- 缺陷19：光标位置反解出的格子必须正好是「指针所在的菱形」 ----
func _check_cell_pick_alignment(battle: BattleScene) -> void:
	var wrong_centers := 0
	var wrong_inside := 0
	var max_center_distance := 0.0
	var samples := 0
	var offsets := [
		Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0), Vector2(0, 14), Vector2(0, -14),
		Vector2(20, 10), Vector2(-20, 10), Vector2(20, -10), Vector2(-20, -10),
		Vector2(45, 8), Vector2(-45, 8), Vector2(45, -8), Vector2(-45, -8),
	]
	for gx in range(8, 25):
		for gy in range(12, 25):
			var anchor := BattleBoardOverlay.cell_to_px(gx, gy)
			# wm 块15 帧 110×56、帧头 (-54,-55) → 菱形中心 = 锚点 +(1,-27)。
			var center := anchor + Vector2(1, -27)
			var picked := battle.cell_from_screen(center)
			if picked != Vector2i(gx, gy):
				wrong_centers += 1
			max_center_distance = maxf(max_center_distance,
				(center - (BattleBoardOverlay.cell_to_px(picked.x, picked.y) + Vector2(1, -27))).length())
			for offset: Vector2 in offsets:
				var point: Vector2 = center + offset
				# 只取菱形内部的采样点（半宽55/半高28 的 L1 距离 < 0.9）。
				if absf(offset.x) / 55.0 + absf(offset.y) / 28.0 > 0.9:
					continue
				samples += 1
				if battle.cell_from_screen(point) != Vector2i(gx, gy):
					wrong_inside += 1
	_check(wrong_centers == 0, "every tile center maps back to its own cell (wrong=%d)" % wrong_centers)
	_check(wrong_inside == 0,
		"every in-diamond cursor point picks that tile (wrong=%d / %d)" % [wrong_inside, samples])
	_check(max_center_distance == 0.0,
		"selection box center distance = %.3f (must be 0)" % max_center_distance)
	# 回归对照：修复前用下顶点 365 作 Y 原点，同一批采样点会判错多少。
	var old_wrong := 0
	var old_samples := 0
	for gx in range(8, 25):
		for gy in range(12, 25):
			var center := BattleBoardOverlay.cell_to_px(gx, gy) + Vector2(1, -27)
			for offset: Vector2 in offsets:
				if absf(offset.x) / 55.0 + absf(offset.y) / 28.0 > 0.9:
					continue
				old_samples += 1
				var point: Vector2 = center + offset
				if _pick_with_origin(point, 365.0) != Vector2i(gx, gy):
					old_wrong += 1
	_check(old_wrong > 0,
		"old bottom-vertex origin (365) really was wrong: %d/%d samples" % [old_wrong, old_samples])
	print("[probe] cell pick: old wrong %d/%d (%.1f%%), new wrong %d/%d" % [
		old_wrong, old_samples, 100.0 * float(old_wrong) / float(maxi(1, old_samples)),
		wrong_inside + wrong_centers, samples])

## 修复前的反解（Y 原点 = 地格下顶点 365），只用于回归对照。
func _pick_with_origin(map_pos: Vector2, origin_y: float) -> Vector2i:
	var x_component := (map_pos.x - 359.0) / 56.0
	var y_component := (map_pos.y - origin_y) / 28.0
	return Vector2i(roundi(10.0 + (x_component + y_component) * 0.5),
		roundi(15.0 + (y_component - x_component) * 0.5))

## ---- 缺陷21-①：「获胜/战败」原始位置 ----
func _check_title_geometry(battle: BattleScene) -> void:
	var panel := battle.result_root
	await panel.play_title_intro(12)
	var g0c: TextureRect = panel.title_row.get_node("G0Color")
	var g0s: TextureRect = panel.title_row.get_node("G0Shadow")
	var g1c: TextureRect = panel.title_row.get_node("G1Color")
	var g1s: TextureRect = panel.title_row.get_node("G1Shadow")
	_check(g0c.position == Vector2(134, 159),
		"victory glyph[0] frame origin = (134,159) per 43BFE8, got %s" % str(g0c.position))
	_check(g1c.position == Vector2(372, 159),
		"victory glyph[1] frame origin = (372,159) per 43BFE8, got %s" % str(g1c.position))
	_check(g0c.size == Vector2(128, 124) and g1c.size == Vector2(128, 124),
		"victory color frames are the 128x124 originals")
	_check(g0s.position == g0c.position and g1s.position == g1c.position,
		"projection frames share the color frame origin (458020 draws at same x/y)")
	_check(is_equal_approx(g0c.modulate.a, 28.0 / 32.0),
		"title alpha = 28/32 (454D24 a6=0x1c)")
	_check(g0c.visible and g0s.visible and g1c.visible and g1s.visible,
		"both victory glyph layers are visible")
	panel.cancel_wait()
	# 战败：两字 x 仍是绝对 134/372（不是「帧宽 + 空档」推出来的）。
	await panel.play_title_intro(13)
	g0c = panel.title_row.get_node("G0Color")
	g1c = panel.title_row.get_node("G1Color")
	_check(g0c.position == Vector2(134, 159) and g1c.position == Vector2(372, 159),
		"defeat glyphs also sit at the absolute (134,159)/(372,159), got %s/%s" % [
			str(g0c.position), str(g1c.position)])
	_check(g0c.size == Vector2(117, 129),
		"defeat glyph[0] keeps its own 117x129 frame (no equal-gap assumption)")
	panel.cancel_wait()

## ---- 缺陷21-②：lm.gxp 结算页文字/图片布局与内容 ----
func _check_page_layout(battle: BattleScene) -> void:
	var panel := battle.result_root
	var rows := [
		{"slot": 0, "portrait": 0, "exp": 123, "jp": 45, "leveled": true},
		{"slot": 2, "portrait": 5, "exp": 7, "jp": 0, "leveled": false},
	]
	var drops: Array = []
	for index in 9:
		drops.append({"item_id": 8037 + index, "count": index + 1})
	await panel.play_title_intro(12)
	await panel.enter_page(rows, 1234, drops)
	var row0: Control = panel.rows_root.get_node("Row0")
	var row2: Control = panel.rows_root.get_node("Row2")
	var exp0: Label = row0.get_node("Exp")
	var jp0: Label = row0.get_node("Jp")
	var exp2: Label = row2.get_node("Exp")
	var jp2: Label = row2.get_node("Jp")
	_check(exp0.text == "123" and jp0.text == "45", "row0 exp/jp text = 123/45")
	_check(exp2.text == "7" and jp2.text == "0", "row2 exp/jp text = 7/0")
	_check(exp0.get_global_rect().end.x == 253.0,
		"exp column right edge = 253 (0xfd), got %.1f" % exp0.get_global_rect().end.x)
	_check(jp0.get_global_rect().end.x == 379.0,
		"jp column right edge = 379 (0x17b), got %.1f" % jp0.get_global_rect().end.x)
	_check(exp0.get_global_rect().position.y == 90.0,
		"row0 numbers top = 90 (0x5a), got %.1f" % exp0.get_global_rect().position.y)
	_check(exp2.get_global_rect().position.y == 90.0 + 42.0 * 2.0,
		"row2 numbers top = 90+42*2 = 174, got %.1f" % exp2.get_global_rect().position.y)
	_check(panel.money_label.text == "1234", "money text = 1234")
	_check(panel.money_label.get_global_rect().end.x == 571.0
		and panel.money_label.get_global_rect().position.y == 311.0,
		"money at right edge 571 / y 311, got %s" % str(panel.money_label.get_global_rect()))
	var portrait0: TextureRect = row0.get_node("Portrait")
	_check(portrait0.texture != null
		and portrait0.texture == GameData.portrait_texture(0, GameData.PORTRAIT_FA_SMALL)
		and portrait0.texture.get_width() >= 35 and portrait0.texture.get_height() >= 35
		and portrait0.size == Vector2(35, 35),
		"row0 portrait keeps 35x35 layout with the HD small face")
	_check(portrait0.get_global_rect().position == Vector2(88, 79),
		"portrait frame origin = (88,79), got %s" % str(portrait0.get_global_rect().position))
	var lvup0: TextureRect = row0.get_node("LvUp")
	_check(lvup0.texture != null and lvup0.texture.get_width() == 41,
		"leveled row draws wm block14 'Lv Up' tag (41x15)")
	_check(not (row2.get_node("LvUp") as TextureRect).visible,
		"non-leveled row has no Lv Up tag")
	var item0: Control = panel.items_root.get_node("Item0")
	_check((item0.get_node("Icon") as TextureRect).get_global_rect().position == Vector2(419, 74),
		"item0 icon at (419,74) [0x1a3, 0x4b-1], got %s" % str(
			(item0.get_node("Icon") as TextureRect).get_global_rect().position))
	_check((item0.get_node("Name") as Label).get_global_rect().position.x == 441.0,
		"item name x = 441 (0x1b9)")
	_check((item0.get_node("Name") as Label).get_global_rect().position.y == 81.0,
		"item name y = row+6 = 81")
	_check((item0.get_node("Count") as Label).get_global_rect().end.x == 577.0,
		"item count right edge = 577 (0x241)")
	_check((item0.get_node("Name") as Label).text == GameData.item_name(8037),
		"item name text comes from the item table")
	_check((item0.get_node("Count") as Label).text == "1", "item0 count text = 1")
	_check(panel.page_label.visible and panel.page_label.text == "1/2",
		"9 drops -> 2 pages, page label 1/2 at (553,60)")
	_check(panel.page_label.get_global_rect().position == Vector2(553, 60),
		"page label at (553,60), got %s" % str(panel.page_label.get_global_rect().position))
	var down := InputEventKey.new()
	down.keycode = KEY_PAGEDOWN
	down.pressed = true
	_check(panel.handle_page_key(down), "PageDown is consumed by the result page")
	_check(panel.page_label.text == "2/2", "page turns to 2/2")
	_check((panel.items_root.get_node("Item1") as Control).get_node("Name").text \
		== GameData.item_name(8037 + 8), "page 2 starts at the 9th drop")
	panel.cancel_wait()

## ---- 缺陷21-③：必须点击/按键才消失 ----
func _check_wait_semantics(battle: BattleScene) -> void:
	var panel := battle.result_root
	await panel.play_title_intro(12)
	await panel.enter_page([], 0, [])
	_waiter_done = false
	_run_waiter(panel, -1.0)
	for _frame in 60:
		await get_tree().process_frame
	_check(panel.waiting and panel.visible,
		"result page stays visible after 60 idle frames (no auto timeout)")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel._gui_input(click)
	_check(panel.confirmed, "mouse click confirms the result page")
	for _frame in 10:
		await get_tree().process_frame
	_check(_waiter_done and not panel.waiting and not panel.visible,
		"panel hides only after the click")
	# 自动/无头模式仍有界：wait_limit 到期才返回（原版没有这条，是重制版为
	# 自动战斗/回归探针加的保护，语义在 BattleScene._show_result 里注明）。
	_waiter_done = false
	_run_waiter(panel, 0.15)
	for _frame in 40:
		await get_tree().process_frame
	_check(_waiter_done and not panel.waiting,
		"bounded wait returns without input (auto/headless guard)")
