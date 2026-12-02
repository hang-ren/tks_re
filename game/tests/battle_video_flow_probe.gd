extends Node
## 录像连续操作回归，沿真实 Main 与鼠标事件执行菜单和战场输入。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0
var _main: Node
var _battle: BattleScene
var _pilot: Node
var _turn_finished := false
var _turns_done := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_VIDEO_FLOW FAIL ", description)

func _frames(count: int = 4) -> void:
	for frame in count:
		await get_tree().process_frame

func _click(point: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	await _pilot._execute({"op": "click", "x": point.x, "y": point.y, "button": button})
	await _frames()

func _hover(point: Vector2) -> void:
	await _pilot._execute({"op": "mousemove", "x": point.x, "y": point.y})
	if DisplayServer.get_name() != "headless":
		await _frames()
		print("BATTLE_VIDEO_FLOW hover requested=", point,
			" actual=", _battle.get_local_mouse_position(), " cell=", _battle.overlay.hover)

func _command(command: StringName) -> void:
	var label := ""
	for row: Array in _battle._battle_command_rows(_battle.active):
		if row[0] == command:
			label = row[1]
	for button: Button in _battle.cmd_root.get_node("Commands").get_children():
		if button.is_queued_for_deletion() or not button.is_visible_in_tree():
			continue
		if not label.is_empty() and button.text == label:
			await _click(button.get_global_rect().get_center())
			return
	_check(false, "visible command exists " + String(command))

func _entry(entry_id: int) -> void:
	for entry: Dictionary in _pilot._battle_buttons(_battle.popup_panel._list,
			_battle.popup_panel._scroll.get_global_rect()):
		if int(entry.get("entry_id", -1)) == entry_id and not bool(entry.disabled):
			await _click(Vector2(entry.input_position[0], entry.input_position[1]))
			return
	_check(false, "visible popup entry exists %d" % entry_id)

func _cell_point(cell: Vector2i) -> Vector2:
	return _battle.stage.to_global(_battle.cell_to_px(cell.x, cell.y))

func _wait_state(state: String) -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while _battle._state != state and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_battle._state == state, "flow reaches state " + state)

func _wait_turn_done() -> void:
	var deadline := Time.get_ticks_msec() + 6000
	while not _turn_finished and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame

func _run_player_turn(unit: Dictionary) -> void:
	_turn_finished = false
	await _battle._player_turn(unit)
	_turn_finished = true

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty() or root.contains("/full_story_20261117/"):
		push_error("battle_video_flow_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	_main = MAIN.instantiate()
	add_child(_main)
	await _frames(8)
	_main.current_map.set_process(false)
	_main.title_screen.hide()
	_pilot = _main.diagnostics.get_node("StoryPilot")
	_battle = _main.battle_ui
	_check(_battle._setup_battle(9), "real Main mounts the battle fixture")
	_battle.show()
	_battle.black_fade.hide()
	_battle._debug_autoplay = false
	_battle._unit_turn_done.connect(func(): _turns_done += 1)
	var unit: Dictionary = _battle.allies[0]
	_battle.active = unit
	for other: Dictionary in _battle.units:
		other.cell = Vector2i(29, 29)
	_battle._place_unit(unit, Vector2i(10, 15), 3)
	unit.mov = 3
	unit.status = 0
	unit.character.skill_slots = [69, 99, -1, -1, -1, -1]
	unit.character.passives = [338, 341]
	unit.max_hp = 31
	unit.hp = 10
	unit.max_mp = 99
	unit.mp = 1
	unit.skills = range(70, 83)
	GameState.items = {102: 3}
	_run_player_turn(unit)
	await _frames()
	_check(_battle._state == "menu" and _battle.cmd_root.get_node("Panel").visible,
		"each player turn begins at the command menu")
	_check(_battle.overlay.reachable.is_empty() and _battle._reachable.is_empty(),
		"the command menu has no premature movement range")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(_battle._state == "inspect" and not _battle.cmd_root.get_node("Panel").visible,
		"right click closes the first command layer")
	await _click(_cell_point(unit.cell))
	_check(_battle._state == "menu", "left clicking the actor reopens commands")
	await _command(&"move")
	_check(_battle._state == "select_move" and not _battle.cmd_root.get_node("Panel").visible,
		"movement selection hides commands and displays its range")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(_battle._state == "menu", "right click cancels movement selection")
	await _command(&"move")
	var origin: Vector2i = unit.cell
	var destination: Vector2i = origin
	for cell: Vector2i in _battle._reachable:
		if _battle._grid_dist(origin, cell) == 1:
			destination = cell
			break
	var action_time := int(unit.get("action_time", 0))
	var old_facing := int(unit.facing)
	await _click(_cell_point(destination))
	await _wait_state("menu")
	_check(unit.cell == destination and _battle._moved,
		"movement returns to the post-movement command menu")
	var post_rows: Array = _battle._battle_command_rows(unit)
	var post_move_rows: Array = post_rows.filter(func(row): return StringName(row[0]) == &"move")
	_check(post_move_rows.size() == 1 and post_move_rows[0].size() > 2
		and bool(post_move_rows[0][2]),
		"post-movement commands keep a disabled move row")
	_check(int(unit.hp) == 10 and int(unit.mp) == 1,
		"movement preview grants no recovery before commitment")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(_battle._state == "select_move" and unit.cell == origin and not _battle._moved,
		"right click undoes movement and reopens its selection")
	_check(int(unit.action_time) == action_time and int(unit.facing) == old_facing,
		"undo restores action time and facing")
	_check(_battle._occupied.has(origin) and not _battle._occupied.has(destination),
		"undo restores occupied cells")
	await _click(_cell_point(destination))
	await _wait_state("menu")
	await _command(&"defend")
	await _wait_turn_done()
	_check(_turn_finished and _turns_done == 1,
		"confirmed movement completes exactly one action")
	_check(int(unit.hp) == 10 and int(unit.mp) == 2,
		"movement recovery uses net distance and one integer truncation")

	unit.max_hp = 100
	unit.hp = 29
	_run_player_turn(unit)
	await _frames()
	await _command(&"move")
	var trap_origin: Vector2i = unit.cell
	var trap_destination := trap_origin
	for cell: Vector2i in _battle._reachable:
		if _battle._grid_dist(trap_origin, cell) == 1:
			trap_destination = cell
			break
	_battle._trap_cells = [{"cell": trap_destination, "ally": false, "kind": 1}]
	await _click(_cell_point(trap_destination))
	await _wait_state("menu")
	_check(unit.cell == trap_destination and int(unit.hp) == 29 \
			and _battle._trap_cells.size() == 1,
		"trap does not interrupt the movement path; it resolves after arrival")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(unit.cell == trap_origin and int(unit.hp) == 29
		and _battle._trap_cells.size() == 1,
		"movement undo preserves health and the original trap")
	await _click(_cell_point(trap_destination))
	await _wait_state("menu")
	await _command(&"defend")
	await _wait_turn_done()
	_check(_turn_finished and bool(unit.alive) and int(unit.hp) == 1
		and _battle._trap_cells.is_empty() and unit.cell == trap_destination,
		"movement confirmation recovers before resolving its traversed trap")
	_check(_battle._occupied.has(trap_destination)
		and not _battle._occupied.has(trap_origin),
		"trap settlement preserves the actor destination and occupied cells")
	var auto_origin: Vector2i = unit.cell
	var auto_destination := auto_origin + Vector2i(1, 0)
	unit.hp = 29
	_battle._trap_cells = [{"cell": auto_destination, "ally": false, "kind": 1}]
	await _battle._move_unit_along(unit, [auto_origin, auto_destination])
	_check(bool(unit.alive) and int(unit.hp) == 1 and _battle._trap_cells.is_empty(),
		"automated movement recovers before resolving its traversed trap")
	_check(unit.cell == auto_destination and _battle._occupied.has(auto_destination)
		and not _battle._occupied.has(auto_origin),
		"automated movement settlement preserves destination occupancy")
	unit.max_hp = 31
	unit.hp = 10
	_battle._moved = false
	unit.mp = 99
	var foe: Dictionary = _battle.enemies[0]
	_battle._place_unit(foe, unit.cell + Vector2i(-1, 0), 3)
	_battle._open_action_menu(unit)
	await _frames()
	await _command(&"item")
	_check(_battle.popup_panel.visible and not _battle.popup_panel._title.text.is_empty(),
		"item list has its original heading")
	await _entry(102)
	_check(_battle._state == "select_target" and not _battle.cmd_root.get_node("Panel").visible
		and not _battle.popup_panel.visible, "item target mode exposes the board")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(_battle.popup_panel.visible and _battle._popup_kind == &"item"
		and _battle._pending_item == -1, "target cancellation returns to the item list")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	_check(_battle._state == "menu" and not _battle.popup_panel.visible,
		"second cancellation returns to commands")
	await _command(&"attack")
	_check(_battle._pending_item == -1 and _battle._pending_skill.is_empty(),
		"attack after item cancellation carries no stale item")
	_check(_battle.overlay.range_cells.size() > 0
		and _battle.overlay.targets.has(foe.cell), "range and legal targets are distinct")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	await _command(&"skill:69")
	var fire_arrow := -1
	for skill_id in range(70, 83):
		if GameData.skill_name(skill_id).replace(" ", "").contains("火箭"):
			fire_arrow = skill_id
	_check(fire_arrow >= 0, "the original fire-arrow record exists")
	if fire_arrow >= 0:
		await _entry(fire_arrow)
		_check(_battle._state == "select_target" and not _battle.cmd_root.get_node("Panel").visible,
			"skill target selection closes the menu")
		var camera := _battle._camera_offset
		await _hover(_cell_point(foe.cell))
		_check(_battle._camera_offset == camera, "hover preserves the current camera")
		_check(_battle.overlay.effect_cells.size() > 1
			and _battle.overlay.effect_targets.has(foe.cell),
			"fire arrow previews its effect area and actual affected units")
		_check(_battle.battle_hud.info_panel_root.visible
			and _battle.battle_hud.action_frame.position.y == 427,
			"hover displays target information and the actor action at the bottom")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(root.path_join("fire_arrow_target.png"))
		await _hover(_cell_point(unit.cell))
		await _hover(Vector2(200, 200))
		_check(not _battle.battle_hud.info_panel_root.visible
			and _battle.battle_hud.action_frame.position.y == 6,
			"actor-to-empty hover restores the compact selection display")
		await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
		_check(_battle.popup_panel.visible and _battle._popup_kind == &"skill",
			"skill target cancellation returns to its category")
		await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)
	unit.character.skill_slots = [113, 99, -1, -1, -1, -1]
	unit.skills = [113]
	unit.mp = 999
	_battle._open_action_menu(unit)
	await _frames()
	await _command(&"skill:113")
	_check(not _battle.popup_panel.visible and int(_battle._pending_skill.get("id", -1)) == 113,
		"standalone command enters target selection directly")
	await _click(Vector2(200, 200), MOUSE_BUTTON_RIGHT)

	_battle._extra_move_pending = true
	_run_player_turn(unit)
	await _frames()
	await _command(&"defend")
	await _wait_state("select_move")
	_check(_battle._extra_move_only and not _battle.cmd_root.get_node("Panel").visible,
		"extra movement has a dedicated movement-only phase")
	_check(_battle._selection_action_name == "飙 行"
		and _battle.battle_hud.action_frame.visible,
		"extra movement shows 飙行 in the top-left action frame")
	var before := _turns_done
	var extra_destination: Vector2i = unit.cell
	for cell: Vector2i in _battle._reachable:
		if cell != unit.cell:
			extra_destination = cell
			break
	await _click(_cell_point(extra_destination))
	var deadline := Time.get_ticks_msec() + 6000
	while not _turn_finished and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_turn_finished and _turns_done == before + 1 and _battle._state == "busy",
		"extra movement ends the turn without exposing another attack")
	_battle.cancel()
	_main.queue_free()
	await _frames()
	await Audio.shutdown()
	print("BATTLE_VIDEO_FLOW ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)
