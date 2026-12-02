extends Node

const MAIN := preload("res://app/main/Main.tscn")
const BOARD_AREA := Rect2(0, 0, 640, 480)

var _checks := 0
var _errors := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("battle_viewport_interaction_probe requires isolated saves")
		get_tree().quit(2)
		return
	_run()

func _run() -> void:
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map := main.get("current_map") as MapScene
	var battle := main.get("battle_ui") as BattleScene
	var cursor := main.get("game_cursor") as GameCursor
	_check(map != null and battle != null and cursor != null, "real Main scene mounts battle and map")
	if map == null or battle == null or cursor == null:
		_finish()
		return
	map.set_process(false)
	OS.set_environment("SANGUO_BATTLE_COUNT", "18")
	var setup_ok := battle._setup_battle(101)
	OS.unset_environment("SANGUO_BATTLE_COUNT")
	_check(setup_ok, "battle 101 loads through Main battle scene")
	if not setup_ok:
		_finish()
		return
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.active = battle.allies[0]
	battle._state = "menu"
	battle._refresh_all_ui()

	var stage_parent := battle.stage.get_parent() as Control
	_check(battle.stage.scale == Vector2.ONE, "battle stage keeps source pixel scale")
	_check(stage_parent != null and stage_parent.clip_contents, "battle stage is viewport-clipped")
	_check(battle.background.get_parent() == battle.stage, "WSC background follows battle camera")

	# 取格基准是**菱形中心**：wm 块15 地格帧 110×56、帧头锚点 (-54,-55)，
	# 42F9C8 的输出是锚点，菱形中心 = 锚点 +(1,-27)。旧探针拿锚点当中心，
	# 在「中心反解」修正后语义就对不上了。
	var center_pick_ok := true
	var anchor_pick_ok := true
	var vertex_pick_ok := true
	for y in 32:
		for x in 32:
			var expected := Vector2i(x, y)
			var anchor: Vector2 = battle.cell_to_px(x, y)
			var center: Vector2 = anchor + BattleScene.TILE_CENTER_OFFSET
			var world_center: Vector2 = battle.stage.get_global_transform() * center
			var local_center: Vector2 = battle.get_global_transform().affine_inverse() \
				* world_center
			for point_offset: Vector2 in [Vector2.ZERO, Vector2(30, 0), Vector2(-30, 0),
				Vector2(0, 14), Vector2(0, -14), Vector2(20, 10), Vector2(-20, 10),
				Vector2(20, -10), Vector2(-20, -10)]:
				# 只取菱形内部（半宽 55 / 半高 28 的 L1 距离 < 0.9）
				if absf(point_offset.x) / 55.0 + absf(point_offset.y) / 28.0 > 0.9:
					continue
				if battle.cell_from_screen(local_center + point_offset) != expected:
					center_pick_ok = false
			# 42F9C8 锚点本身（菱形下边内侧 1px）也必须反解回本格。
			var world_anchor: Vector2 = battle.stage.get_global_transform() * anchor
			var local_anchor: Vector2 = battle.get_global_transform().affine_inverse() \
				* world_anchor
			if battle.cell_from_screen(local_anchor) != expected:
				anchor_pick_ok = false
	_check(center_pick_ok, "diamond center + interior offsets map to their own cell")
	_check(anchor_pick_ok, "42F9C8 anchor (1px inside the diamond) maps to its own cell")
	# 方向性写死：菱形下顶点（锚点 +(1,1)）由 4 格共享，本实现固定判给右下 (x+1,y+1)；
	# 若以后有人把原点改回下顶点，这条会立刻失败。
	for cell: Vector2i in [Vector2i(10, 15), Vector2i(17, 19), Vector2i(4, 27)]:
		var anchor: Vector2 = battle.cell_to_px(cell.x, cell.y)
		var vertex: Vector2 = anchor + Vector2(1, 1)
		var world_vertex: Vector2 = battle.stage.get_global_transform() * vertex
		var local_vertex: Vector2 = battle.get_global_transform().affine_inverse() \
			* world_vertex
		if battle.cell_from_screen(local_vertex) != cell + Vector2i(1, 1):
			vertex_pick_ok = false
	_check(vertex_pick_ok,
		"shared bottom vertex resolves to the bottom-right cell (direction is pinned)")
	_check(_errors == 0, "all 1024 original grid cells map at center/anchor/interior points")

	await _check_camera_behavior(battle)
	var expected_cell := Vector2i(8, 15)
	var camera_world_point: Vector2 = battle.stage.get_global_transform() \
		* battle.cell_to_px(expected_cell.x, expected_cell.y)
	var camera_local_point: Vector2 = battle.get_global_transform().affine_inverse() \
		* camera_world_point
	_check(battle.cell_from_screen(camera_local_point) == expected_cell,
		"grid picking remains aligned after camera scrolling")

	var hovered: Dictionary = battle.allies[1] if battle.allies.size() > 1 else battle.allies[0]
	battle.active = battle.allies[0]
	battle._hovered_status_node_id = -1
	var hover_world_point := battle.stage.get_global_transform() \
		* battle.cell_to_px(int(hovered.cell.x), int(hovered.cell.y))
	var hover_point := battle.get_global_transform().affine_inverse() \
		* hover_world_point
	battle._update_battle_hover(hover_point)
	_check(battle.battle_hud.name_label.text == String(hovered.name),
		"hovered unit supplies the active HP and MP panel")
	var empty_hover_point := Vector2.ZERO
	var found_empty_hover := false
	for y in 32:
		for x in 32:
			var cell := Vector2i(x, y)
			if not battle._unit_at(cell).is_empty():
				continue
			var projected := battle.stage.get_global_transform() * battle.cell_to_px(x, y)
			var local := battle.get_global_transform().affine_inverse() * projected
			if BOARD_AREA.has_point(local):
				empty_hover_point = local
				found_empty_hover = true
				break
		if found_empty_hover:
			break
	_check(found_empty_hover, "visible empty hover fixture exists")
	battle._update_battle_hover(empty_hover_point)
	_check(battle.overlay.show_hover,
		"hover frame still follows the pointer while the action menu is open")
	_check(battle.battle_hud.name_label.text == String(battle.active.name),
		"empty-cell hover falls back to the acting unit")

	var attacker: Dictionary = battle.active
	attacker["cell"] = Vector2i(10, 10)
	for enemy: Dictionary in battle.enemies:
		enemy["cell"] = Vector2i(20, 20)
	battle._state = "menu"
	battle._on_attack_pressed()
	_check(battle._state == "select_target" and battle._targets.is_empty(),
		"attack enters target selection with no adjacent enemy")
	_check(battle.overlay.range_cells.size() == 4 and battle.overlay.targets.is_empty(),
		"empty-target attack still displays all four adjacent cells")

	var unit_node := attacker["node"] as BattleUnit
	unit_node.set_action_visuals([{"texture": unit_node.sprite.texture}], true)
	_check(unit_node.sprite.visible and unit_node.action_sprites[0].visible,
		"spell layer draws over the visible unit sprite")
	unit_node.clear_action_visuals()

	var commands: Array = battle._battle_command_rows(attacker)
	battle.cmd_root.show_commands(commands)
	var panel := battle.cmd_root.get_node("Panel") as Panel
	var first_button := battle.cmd_root.get_node("Commands").get_child(0) as Button
	var left_label := first_button.get_node("LeftText") as Label
	var right_label := first_button.get_node("RightText") as Label
	_check(panel.size.y == commands.size() * BattleCommandMenu.ROW_HEIGHT,
		"command panel height matches the original row geometry")
	_check(left_label.text == "移" and right_label.text == "動",
		"command text is split into the original two columns")
	_check(first_button.position + left_label.position + left_label.size / 2.0 == Vector2(474, 143)
		and first_button.position + right_label.position + right_label.size / 2.0 == Vector2(525, 143),
		"command glyph centers match the original two-column row")
	battle.cmd_root.show_commands([[&"fixture", "武术技能"]])
	var command_rows := battle.cmd_root.get_node("Commands")
	var category_button := command_rows.get_child(command_rows.get_child_count() - 1) as Button
	_check(category_button.get_node("LeftText").text == "武术"
		and category_button.get_node("RightText").text == "技能",
		"four-character categories split evenly across the original text columns")
	battle.cmd_root.show_commands([[&"move", "移 動", true]])
	var disabled_move := battle.cmd_root.get_node("Commands").get_child(0) as Button
	var hidden_text_states := true
	for color_name in ["font_color", "font_hover_color", "font_hover_pressed_color",
			"font_pressed_color", "font_focus_color", "font_disabled_color"]:
		if disabled_move.get_theme_color(color_name).a != 0.0:
			hidden_text_states = false
	_check(disabled_move.disabled and hidden_text_states,
		"command rows hide the Button text layer in every state")
	cursor.set_active(true)
	cursor.set_shown(true)
	var cursor_before := cursor.current_state()
	map._update_walk_cursor(0.0)
	var cursor_during := cursor.current_state()
	_check(not bool(cursor_during["shown"])
		and int(cursor_during["block"]) == int(cursor_before["block"]),
		"map interaction cursor is hidden without hover changes during battle")
	battle.hide()
	map._update_walk_cursor(0.0)
	_check(bool(cursor.current_state()["shown"]), "map cursor visibility restores after battle")
	cursor.set_active(false)

	battle._cleanup()
	battle.hide()
	_finish()

func _check_camera_behavior(battle: BattleScene) -> void:
	var original_canvas := Vector2i(battle.map_width, battle.map_height)
	battle.map_width = 1200
	battle.map_height = 1000
	battle._state = "menu"
	var edges := [
		[Vector2(0, 240), Vector2(-1, 0)],
		[Vector2(639, 240), Vector2(1, 0)],
		[Vector2(320, 0), Vector2(0, -1)],
		[Vector2(320, 479), Vector2(0, 1)],
		[Vector2(0, 0), Vector2(-1, -1)],
		[Vector2(639, 479), Vector2(1, 1)],
		# 窗口右/下边界：缩放后指针贴边反算出 x==640 / y==480，也必须滚动
		# （见 battle/_advance_battle_camera 的 on_border 注释）。
		[Vector2(640, 240), Vector2(1, 0)],
		[Vector2(320, 480), Vector2(0, 1)],
	]
	for edge: Array in edges:
		battle._camera_offset = Vector2(64, 64)
		battle._camera_tick_accum = 0.0
		var moved := battle._advance_battle_camera(0.06, edge[0])
		_check(moved and battle._camera_offset == Vector2(64, 64) + edge[1] * 16.0,
			"original outermost pixel scrolls 16 logical pixels at %s" % edge[0])
		_check(battle.stage.position == -battle._camera_offset,
			"camera offset moves the clipped stage at %s" % edge[0])

	for point: Vector2 in [Vector2(1, 240), Vector2(638, 240),
		Vector2(320, 1), Vector2(320, 478), Vector2(320, 240),
		Vector2(-1, 240), Vector2(320, -1)]:
		battle._camera_offset = Vector2(64, 64)
		battle._camera_tick_accum = 0.03
		_check(not battle._advance_battle_camera(0.06, point) \
			and battle._camera_offset == Vector2(64, 64) \
			and battle._camera_tick_accum == 0.0,
			"interior and outside points clear scrolling at %s" % point)

	for state: String in ["menu", "inspect", "select_move", "select_target", "select_cell",
		"idle", "busy"]:
		battle._state = state
		battle._camera_offset = Vector2(64, 64)
		battle._camera_tick_accum = 0.0
		var moved := battle._advance_battle_camera(0.06, Vector2(639, 240))
		_check(moved == (state != "idle" and state != "busy"),
			"edge scrolling follows the player interaction state %s" % state)
	battle._state = "menu"
	battle.popup_panel.show()
	battle._camera_offset = Vector2(64, 64)
	battle._camera_tick_accum = 0.0
	_check(battle._advance_battle_camera(0.06, Vector2(639, 240)) \
		and battle._camera_offset == Vector2(80, 64),
		"the menu popup retains original edge scrolling")
	battle.popup_panel.hide()

	battle._camera_offset = Vector2(64, 64)
	battle._camera_tick_accum = 0.0
	_check(not battle._advance_battle_camera(0.03, Vector2(639, 240)) \
		and not battle._advance_battle_camera(0.029, Vector2(639, 240)),
		"camera waits for the original 60ms tick")
	_check(battle._advance_battle_camera(0.0011, Vector2(639, 240)) \
		and battle._camera_offset == Vector2(80, 64),
		"accumulated 60ms advances one camera tick")
	battle._camera_tick_accum = 0.0
	_check(battle._advance_battle_camera(0.12, Vector2(639, 240)) \
		and battle._camera_offset == Vector2(112, 64),
		"two elapsed camera ticks retain both 16-pixel steps")

	var shift := InputEventKey.new()
	shift.keycode = KEY_SHIFT
	shift.physical_keycode = KEY_SHIFT
	shift.shift_pressed = true
	shift.pressed = true
	Input.parse_input_event(shift)
	await get_tree().process_frame
	battle._camera_tick_accum = 0.0
	var shift_moved := battle._advance_battle_camera(0.06, Vector2(639, 240))
	var shift_release := InputEventKey.new()
	shift_release.keycode = KEY_SHIFT
	shift_release.physical_keycode = KEY_SHIFT
	Input.parse_input_event(shift_release)
	await get_tree().process_frame
	_check(shift_moved and battle._camera_offset == Vector2(136, 64),
		"Shift scrolls the original 24 logical pixels per tick")

	battle._camera_offset = Vector2.ONE
	battle._camera_tick_accum = 0.0
	_check(battle._advance_battle_camera(0.06, Vector2.ZERO) \
		and battle._camera_offset == Vector2.ZERO \
		and not battle._advance_battle_camera(0.06, Vector2.ZERO),
		"top-left camera limits clamp and stop further scrolling")
	battle._camera_offset = Vector2(559, 519)
	battle._camera_tick_accum = 0.0
	_check(battle._advance_battle_camera(0.06, Vector2(639, 479)) \
		and battle._camera_offset == Vector2(560, 520) \
		and not battle._advance_battle_camera(0.06, Vector2(639, 479)),
		"bottom-right limits clamp at original canvas minus 640 by 480")
	battle.map_width = original_canvas.x
	battle.map_height = original_canvas.y
	battle._camera_offset = Vector2.ZERO
	battle._camera_tick_accum = 0.0
	battle._layout_board()
	battle._state = "select_move"

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors += 1
		print("BATTLE_VIEWPORT_INTERACTION FAIL ", description)

func _finish() -> void:
	print("BATTLE_VIEWPORT_INTERACTION ",
		"PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
