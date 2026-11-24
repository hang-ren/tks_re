extends Node
## Explicitly enabled, local-file control channel for continuous story runs.

const SCREENSHOT_TIMEOUT_MSEC := 3000
## 地图剧情运行只需要低频逻辑拍；自动寻路会单独补回位移预算。
## 直接把 Engine.time_scale 拉到 8 会让所有实体、触发器和脚本每帧重跑，
## 在大地图上把 Godot 主线程推到满载。
const MAP_LOGIC_SCALE_CAP := 2.0
const MAP_LOGIC_CAP_TRIGGER := 8.0
const STORY_MAX_FPS := 60

var run_root := ""
var session_id := ""
var map_speed := 4.0
var battle_speed := 8.0
var reward_multiplier := 1
var auto_dialogue := true
var battle_auto := false
var _busy := false
var _effective_map_speed := MAP_LOGIC_SCALE_CAP
var _next_poll := 0
var _next_snapshot := 0
var _next_advance := 0
var _previous_scale := 1.0
var _previous_max_fps := 0
var _previous_reward_multiplier := ""

@onready var host: Node = get_parent()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run_root = OS.get_environment("SANGUO_STORY_RUN").trim_suffix("/")
	if run_root.is_empty():
		set_process(false)
		return
	if not run_root.is_absolute_path():
		push_error("SANGUO_STORY_RUN must be an absolute directory")
		run_root = ""
		set_process(false)
		return
	for folder in ["requests", "responses", "screenshots"]:
		DirAccess.make_dir_recursive_absolute(run_root.path_join(folder))
	session_id = "%d-%d" % [OS.get_process_id(), Time.get_unix_time_from_system()]
	_previous_scale = Engine.time_scale
	_previous_max_fps = Engine.max_fps
	_previous_reward_multiplier = OS.get_environment("SANGUO_STORY_REWARD_MULTIPLIER")
	Engine.max_fps = STORY_MAX_FPS
	host.get_node("PlayScript").pause_timeout_during_battle = true
	call_deferred("_connect_battle_reset")
	call_deferred("_publish")

func _connect_battle_reset() -> void:
	host.battle_ui.finished.connect(_on_battle_finished)

func _on_battle_finished(_result: int) -> void:
	battle_auto = false
	host.battle_ui._debug_auto = false
	host.battle_ui._debug_autoplay = false

func _exit_tree() -> void:
	var map = host.current_map
	if is_instance_valid(map):
		map.logic_scale_cap = 0.0
		map.debug_walk_speed_multiplier = 1.0
	if not run_root.is_empty():
		Engine.time_scale = _previous_scale
		Engine.max_fps = _previous_max_fps
		OS.set_environment("SANGUO_STORY_REWARD_MULTIPLIER", _previous_reward_multiplier)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	# The legacy automation accepts the focused choice. This run owns narration.
	# 只在 host 真的暴露该属性时赋值；.tscn 实例化路径下类型可能退化为纯 Node。
	if host != null and _has_prop(host, "auto_mode"):
		host.set("auto_mode", false)
	var battle = host.battle_ui
	var minigame = host.minigame_ui
	var dialogue = host.dialogue
	var special: bool = minigame != null and minigame.visible
	var choosing: bool = dialogue != null and dialogue._choice_active
	_effective_map_speed = MAP_LOGIC_SCALE_CAP \
		if map_speed >= MAP_LOGIC_CAP_TRIGGER else map_speed
	Engine.time_scale = 1.0 if special or choosing else (
		battle_speed if battle != null and battle.visible else map_speed)
	var map = host.current_map
	if is_instance_valid(map):
		map.logic_scale_cap = MAP_LOGIC_SCALE_CAP \
			if map_speed >= MAP_LOGIC_CAP_TRIGGER else 0.0
		map.debug_walk_speed_multiplier = map_speed / maxf(1.0, _effective_map_speed)
	if auto_dialogue and not special and not choosing and now >= _next_advance:
		_next_advance = now + 90
		if dialogue != null and dialogue.visible:
			dialogue.advance_now()
		if is_instance_valid(map) and map.speech_bubbles != null \
				and map.speech_bubbles.is_waiting_for_talk_b():
			map.speech_bubbles.confirm_talk_b()
	if not _busy and now >= _next_poll:
		_next_poll = now + 50
		_poll_request()
	if now >= _next_snapshot:
		_next_snapshot = now + 250
		_publish()

func _write_json(path: String, value: Dictionary) -> void:
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		push_error("StoryPilot cannot write " + temporary)
		return
	file.store_string(JSON.stringify(value))
	file.close()
	var error := DirAccess.rename_absolute(temporary, path)
	if error != OK:
		push_error("StoryPilot cannot publish %s: %d" % [path, error])

func _publish() -> void:
	_write_json(run_root.path_join("state.json"), snapshot())

func _poll_request() -> void:
	var directory := run_root.path_join("requests")
	var files := DirAccess.get_files_at(directory)
	files.sort()
	for filename in files:
		if not filename.ends_with(".json"):
			continue
		_busy = true
		var path := directory.path_join(filename)
		var request = JSON.parse_string(FileAccess.get_file_as_string(path))
		DirAccess.remove_absolute(path)
		var response: Dictionary
		if not request is Dictionary:
			response = {"ok": false, "error": "invalid_request"}
		elif String(request.get("session_id", "")) != session_id:
			response = {"ok": false, "error": "stale_session"}
		else:
			response = await _execute(request)
		response["session_id"] = session_id
		response["at"] = Time.get_unix_time_from_system()
		_write_json(run_root.path_join("responses").path_join(filename), response)
		var journal := FileAccess.open(run_root.path_join("actions.jsonl"), FileAccess.READ_WRITE)
		if journal == null:
			journal = FileAccess.open(run_root.path_join("actions.jsonl"), FileAccess.WRITE)
		if journal != null:
			journal.seek_end()
			journal.store_line(JSON.stringify({"request": request, "response": response}))
			journal.close()
		_busy = false
		_publish()
		break

func _execute(request: Dictionary) -> Dictionary:
	if request.has("expected_scene"):
		var expected_scene = request.expected_scene
		if not (expected_scene is int or expected_scene is float) \
				or not is_finite(float(expected_scene)):
			return {"ok": false, "error": "invalid_scene",
				"field": "expected_scene", "reason": "expected_finite_number"}
		var map = host.current_map
		var actual_scene := -1 if not is_instance_valid(map) else int(map.scene_id)
		if actual_scene != int(expected_scene):
			return {"ok": false, "error": "scene_changed",
				"expected_scene": int(expected_scene), "actual_scene": actual_scene}
	var operation := String(request.get("op", ""))
	var driver = host.play_driver
	match operation:
		"configure":
			map_speed = clampf(float(request.get("map_speed", map_speed)), 1.0, 8.0)
			battle_speed = clampf(float(request.get("battle_speed", battle_speed)), 1.0, 16.0)
			reward_multiplier = clampi(int(request.get("reward_multiplier", reward_multiplier)), 1, 10)
			OS.set_environment("SANGUO_STORY_REWARD_MULTIPLIER", str(reward_multiplier))
			auto_dialogue = bool(request.get("auto_dialogue", auto_dialogue))
			return {"ok": true, "map_speed": map_speed, "battle_speed": battle_speed,
				"effective_map_speed": MAP_LOGIC_SCALE_CAP \
					if map_speed >= MAP_LOGIC_CAP_TRIGGER else map_speed,
				"reward_multiplier": reward_multiplier, "auto_dialogue": auto_dialogue}
		"play":
			if driver.has_steps() and not driver.finished_all():
				return {"ok": false, "error": "driver_busy"}
			var specification := String(request.get("spec", "")).replace("\n", ";")
			for entry in specification.split(";", false):
				var operation_name := entry.split(":", true, 1)[0].strip_edges()
				if operation_name not in ["walk", "interact", "portal", "wait", "dump",
						"assert", "menu", "menuclose", "click", "eval"]:
					return {"ok": false, "error": "unsupported_play_operation", "op": operation_name}
			if specification.strip_edges().is_empty():
				return {"ok": false, "error": "empty_spec"}
			driver.load_spec(specification)
			driver.halt_on_failure = true
			driver.timeout_seconds = clampf(float(request.get("timeout", 180.0)), 5.0, 1800.0)
			host.play_spec = specification
			host._play_started = true
			return {"ok": true, "steps": driver.steps.size()}
		"stop":
			driver.finished = true
			var map = host.current_map
			if is_instance_valid(map):
				map.pending_click_entity = -1
				map._stop_click_walk()
				map._walk_path.clear()
			return {"ok": true}
		"choice":
			var dialogue = host.dialogue
			var current := _choice_state()
			if not bool(current.get("active", false)):
				return {"ok": false, "error": "no_choice"}
			if String(request.get("token", "")) != String(current.token):
				return {"ok": false, "error": "choice_changed", "choice": current}
			var index := int(request.get("index", -1))
			if index < 0 or index >= dialogue._choice_buttons.size():
				return {"ok": false, "error": "invalid_choice"}
			var selected := String(dialogue._choice_buttons[index].text)
			dialogue._choose(index)
			return {"ok": true, "index": index, "text": selected}
		"click":
			if request.has("battle_token") and (not host.battle_ui.visible \
					or String(request.battle_token) != _battle_input_token()):
				return {"ok": false, "error": "stale_battle_context"}
			var coordinates := _read_coordinate_pair(request)
			if not bool(coordinates.get("ok", false)):
				return coordinates
			var position := Vector2(float(coordinates.x), float(coordinates.y))
			var viewport := get_viewport().get_visible_rect()
			if not viewport.has_point(position):
				return {"ok": false, "error": "outside_viewport", "size": _xy(viewport.size)}
			if host.dialogue._choice_active:
				return {"ok": false, "error": "use_choice_with_token"}
			var button_value = request.get("button", MOUSE_BUTTON_LEFT)
			if not (button_value is int or button_value is float) \
					or not is_finite(float(button_value)):
				return {"ok": false, "error": "invalid_button"}
			var button := int(button_value)
			if button not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT,
					MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				return {"ok": false, "error": "invalid_button"}
			var mouse := InputEventMouseButton.new()
			mouse.position = position
			mouse.global_position = position
			mouse.button_index = button
			mouse.pressed = true
			# Mailbox coordinates are already in the logical viewport, not window pixels.
			get_viewport().push_input(mouse, true)
			await get_tree().process_frame
			mouse = mouse.duplicate()
			mouse.pressed = false
			get_viewport().push_input(mouse, true)
			return {"ok": true, "viewport_position": _xy(position)}
		"mousemove":
			# 只移动指针、不落键。战斗地图 1280×960 大于 640×480 视口，
			# `_advance_battle_camera` 要靠指针停在视口边缘（x≥639 / y≥479）
			# 才滚动相机；没有这个操作，遥控端够不到屏幕外的格子。
			var move_coordinates := _read_coordinate_pair(request)
			if not bool(move_coordinates.get("ok", false)):
				return move_coordinates
			var move_pos := Vector2(float(move_coordinates.x), float(move_coordinates.y))
			var move_viewport := get_viewport().get_visible_rect()
			if not move_viewport.has_point(move_pos):
				return {"ok": false, "error": "outside_viewport", "size": _xy(move_viewport.size)}
			var motion := InputEventMouseMotion.new()
			motion.position = move_pos
			motion.global_position = move_pos
			motion.button_mask = 0
			get_viewport().push_input(motion, true)
			# 邮箱使用逻辑视口坐标，由 Viewport 处理窗口缩放与 HiDPI。
			# 同步系统光标，使后续逐帧悬停与边缘滚动保持在同一位置。
			get_viewport().warp_mouse(move_pos)
			return {"ok": true, "viewport_position": _xy(move_pos)}
		"scrollcamera":
			# 无窗口焦点时 `Input.warp_mouse` 无效，`get_local_mouse_position()`
			# 不会跟随，相机就滚不动。这个操作等价于「把指针停在视口边缘
			# 持续若干 tick」：直接调用游戏自己的 `_advance_battle_camera`，
			# 不修改 `_camera_offset` 本身，滚动步长/夹取/边界全走原逻辑。
			if not host.battle_ui.visible:
				return {"ok": false, "error": "battle_not_visible"}
			var battle = host.battle_ui
			var dx := clampi(int(request.get("dx", 0)), -1, 1)
			var dy := clampi(int(request.get("dy", 0)), -1, 1)
			var ticks := clampi(int(request.get("ticks", 1)), 1, 200)
			if dx == 0 and dy == 0:
				return {"ok": false, "error": "need_dx_or_dy"}
			var area: Rect2 = battle.BOARD_AREA
			var edge := Vector2(
				area.end.x - 1.0 if dx > 0 else (0.0 if dx < 0 else area.size.x * 0.5),
				area.end.y - 1.0 if dy > 0 else (0.0 if dy < 0 else area.size.y * 0.5))
			for _i in ticks:
				battle._advance_battle_camera(battle.ACTION_TICK_SECONDS, edge)
			return {"ok": true, "camera": _xy(battle._camera_offset)}
		"viewprobe":
			# 只读：报告视口/窗口尺寸与「Control 局部 ← canvas」的变换链。
			# 用来核对 `Viewport.push_input(..., true)` 收到的坐标到底
			# 属于哪个坐标系，而不是靠窗口宽高比去猜。
			var vp := get_viewport()
			var window := get_window()
			var battle_node = host.battle_ui
			var chain := {}
			if battle_node != null:
				var gt: Transform2D = battle_node.get_global_transform()
				var gtc: Transform2D = battle_node.get_global_transform_with_canvas()
				chain = {
					"global_origin": _xy(gt.origin),
					"global_scale": _xy(gt.get_scale()),
					"canvas_origin": _xy(gtc.origin),
					"canvas_scale": _xy(gtc.get_scale()),
					"control_size": _xy((battle_node as Control).size),
					"control_position": _xy((battle_node as Control).position),
				}
			return {
				"ok": true,
				"visible_rect_size": _xy(vp.get_visible_rect().size),
				"viewport_size": _xy(vp.size),
				"window_size": [window.size.x, window.size.y],
				"screen_transform_origin": _xy(vp.get_screen_transform().origin),
				"screen_transform_scale": _xy(vp.get_screen_transform().get_scale()),
				"content_scale_factor": vp.get_visible_rect().size.x / maxf(1.0, float(window.size.x)),
				"battle": chain,
			}
		"cellprobe":
			# 只读：把给定的视口坐标反解成棋盘格，并报告它是否在
			# `_reachable` / `overlay.targets` 里。**不派发任何输入、
			# 不改变战斗状态**，用来在不动用行动的前提下核对
			# 「屏幕坐标 → 棋盘格」映射，以及界面上真正会命中的控件。
			if not host.battle_ui.visible:
				return {"ok": false, "error": "battle_not_visible"}
			var probe = host.battle_ui
			var probe_coordinates := _read_coordinate_pair(request)
			if not bool(probe_coordinates.get("ok", false)):
				return probe_coordinates
			var probe_pos := Vector2(float(probe_coordinates.x), float(probe_coordinates.y))
			var probe_cell: Vector2i = probe.cell_from_screen(probe_pos)
			var control_at: Control = probe.get_viewport().gui_get_hovered_control()
			return {
				"ok": true,
				"cell": _xy(Vector2(probe_cell)),
				"state": probe._state,
				"active_cell": _xy(Vector2(probe.active.get("cell", Vector2i(-1, -1)))),
				"in_reachable": probe._reachable.has(probe_cell),
				"reachable_count": probe._reachable.size(),
				"camera": _xy(probe._camera_offset),
				"hovered_control": control_at.name if control_at != null else "",
				# 窗口/视口比例：`push_input` 收到的是窗口像素，而 inspect 报的是
				# 逻辑视口坐标（640×480）。两者差一个缩放，必须动态取。
				"window_size": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
				"viewport_size": _xy(get_viewport().get_visible_rect().size),
				"content_scale": [
					float(get_viewport().get_visible_rect().size.x) / maxf(1.0, float(DisplayServer.window_get_size().x)),
					float(get_viewport().get_visible_rect().size.y) / maxf(1.0, float(DisplayServer.window_get_size().y))],
			}
		"key":
			if host.dialogue._choice_active:
				return {"ok": false, "error": "use_choice_with_token"}
			var code := OS.find_keycode_from_string(String(request.get("key", "")))
			if code == KEY_NONE:
				return {"ok": false, "error": "invalid_key"}
			var key := InputEventKey.new()
			key.keycode = code
			key.physical_keycode = code
			key.pressed = true
			Input.parse_input_event(key)
			await get_tree().process_frame
			key = key.duplicate()
			key.pressed = false
			Input.parse_input_event(key)
			return {"ok": true}
		"battle_auto":
			battle_auto = bool(request.get("enabled", false))
			host.battle_ui._debug_auto = battle_auto
			host.battle_ui._debug_autoplay = battle_auto
			return {"ok": true, "enabled": battle_auto,
				"note": "An already waiting player turn still needs a normal input."}
		"save":
			if not _safe_to_save():
				return {"ok": false, "error": "unsafe_save_state"}
			var slot := int(request.get("slot", -1))
			if slot < 1 or slot > 9:
				return {"ok": false, "error": "invalid_slot"}
			var saved := GameState.save_game(slot)
			var native_saved := GameState.save_native(slot) if saved else false
			var native_path := GameState.native_save_path(slot)
			return {"ok": saved and native_saved and FileAccess.file_exists(native_path),
				"json": ProjectSettings.globalize_path(GameState.save_path(slot)),
				"native": ProjectSettings.globalize_path(native_path),
				"summary": GameState.save_summary(slot)}
		"screenshot":
			return await _capture_screenshot()
		"inspect":
			return {"ok": true, "state": snapshot(true)}
	return {"ok": false, "error": "unknown_operation", "op": operation}

func _capture_screenshot() -> Dictionary:
	if DisplayServer.get_name() == "headless":
		return {"ok": false, "error": "headless_has_no_screenshot"}
	var completion := {"drawn": false}
	var mark_drawn := func() -> void: completion.drawn = true
	RenderingServer.frame_post_draw.connect(mark_drawn, CONNECT_ONE_SHOT)
	var deadline := Time.get_ticks_msec() + SCREENSHOT_TIMEOUT_MSEC
	# An occluded window can keep processing without submitting another draw.
	while not completion.drawn and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if RenderingServer.frame_post_draw.is_connected(mark_drawn):
		RenderingServer.frame_post_draw.disconnect(mark_drawn)
	if not completion.drawn:
		return {"ok": false, "error": "screenshot_timeout",
			"timeout_msec": SCREENSHOT_TIMEOUT_MSEC}
	var texture := get_viewport().get_texture()
	var image := texture.get_image() if texture != null else null
	if image == null or image.is_empty():
		return {"ok": false, "error": "screenshot_image_unavailable"}
	var path := run_root.path_join("screenshots").path_join(
		"%d.png" % Time.get_ticks_usec())
	var error := image.save_png(path)
	return {"ok": error == OK, "path": path,
		"width": image.get_width(), "height": image.get_height()}

func _xy(value: Vector2) -> Array:
	return [snappedf(value.x, 0.01), snappedf(value.y, 0.01)]

func _read_coordinate_pair(request: Dictionary) -> Dictionary:
	for field in ["x", "y"]:
		if not request.has(field):
			return {"ok": false, "error": "invalid_coordinate",
				"field": field, "reason": "missing"}
		var value = request[field]
		if not (value is int or value is float) or not is_finite(float(value)):
			return {"ok": false, "error": "invalid_coordinate",
				"field": field, "reason": "expected_finite_number"}
	return {"ok": true, "x": float(request.x), "y": float(request.y)}

func _battle_cell_input(battle: Node, cell: Vector2i) -> Dictionary:
	return {"cell": _xy(Vector2(cell)),
		"input_position": _xy(battle.stage.to_global(battle.cell_to_px(cell.x, cell.y)))}

func _battle_input_token() -> String:
	var battle = host.battle_ui
	return JSON.stringify([session_id, battle.battle_id, battle._battle_generation,
		battle._turn_serial, battle._input_revision, battle._state, battle.active.get("id", -1),
		str(battle.active.get("cell", Vector2i(-1, -1))), battle.popup_panel.visible,
		battle.result_root.waiting, battle._pending_item,
		battle._pending_skill.get("id", -1),
		battle.popup_panel._scroll.scroll_vertical if battle.popup_panel.visible else 0
		]).sha256_text()

func _battle_buttons(node: Node, clip: Rect2 = Rect2()) -> Array:
	var buttons: Array = []
	for child in node.get_children():
		if not child is Button or not child.is_visible_in_tree() or child.is_queued_for_deletion():
			continue
		var rect: Rect2 = child.get_global_rect()
		var hit := rect if clip.size == Vector2.ZERO else rect.intersection(clip)
		var entry := {"text": child.text, "disabled": child.disabled,
			"rect": [_xy(rect.position), _xy(rect.size)],
			"input_position": _xy(hit.get_center()) if hit.has_area() else []}
		if child.has_meta("entry_id"):
			entry["entry_id"] = int(child.get_meta("entry_id"))
		buttons.append(entry)
	return buttons

func _shop_button(button: Button, clip: Rect2 = Rect2()) -> Dictionary:
	var rect := button.get_global_rect()
	var hit := rect if clip.size == Vector2.ZERO else rect.intersection(clip)
	return {"text": button.text, "disabled": button.disabled,
		"input_position": _xy(hit.get_center()) if hit.has_area() else []}

func _shop_state(detail: bool) -> Dictionary:
	var shop = host.shop_ui
	if shop == null or not shop.visible:
		return {"visible": false}
	return shop.inspect_state(detail)

func _menu_state(detail: bool) -> Dictionary:
	var menu = host.game_menu
	var result := {"visible": menu.visible, "page": menu._page}
	if not menu.visible:
		return result
	var member := int(GameState.party[clampi(menu._party_index, 0,
		maxi(0, GameState.party.size() - 1))]) if not GameState.party.is_empty() else -1
	result.merge({"member_id": member, "party_index": menu._party_index,
		"save_mode": menu._save_mode, "travel_visible": menu._travel_view.visible})
	if not detail or member < 0 or menu._save_mode > 0 or menu._travel_view.visible:
		return result
	var roster: Array = []
	for index in GameState.party.size():
		roster.append({"member_id": int(GameState.party[index]),
			"input_position": [100, 40 + 79 * index]})
	result["roster"] = roster
	var rows: Array = []
	if menu._page == 1:
		result.merge({"category": menu._skill_category, "focus": menu._skill_focus,
			"scroll": menu._skill_scroll, "selected_row": menu._skill_row})
		# BUG-063：必须把 focus 一起传进去。`_learnable_skills` 的 slot_focus
		# 分支（focus >= 4）列的是 state 20..39 的**已学技能**，类别分支才列
		# 10..19 的可学技能；少传 focus 会让报告与屏幕上的列表不一致。
		var skills: Array = menu._learnable_skills(menu._skill_category, menu._skill_focus)
		for row in mini(10, maxi(0, skills.size() - menu._skill_scroll)):
			var index: int = menu._skill_scroll + row
			var skill_id := int(skills[index][0])
			rows.append({"index": index, "skill_id": skill_id,
				"name": GameData.skill_display_name(skill_id), "state": int(skills[index][1]),
				"cost": GameState.learn_skill_cost(member, skill_id),
				"input_position": [310, 157 + 31 * row]})
		var slots: Array = []
		var equipped: Array = GameState.characters[member].get("skill_slots", [])
		for index in 6:
			slots.append({"index": index,
				"skill_id": int(equipped[index]) if index < equipped.size() else -1,
				"user_slot": GameState.user_skill_slot(index),
				"input_position": [530, 82 + 35 * index]})
		result["slots"] = slots
		result["total_rows"] = skills.size()
	elif menu._page == 2 or menu._page == 3:
		if menu._page == 3:
			var slots: Array = []
			var equipped: Array = GameState.characters[member].get("equipment", [])
			for index in 4:
				slots.append({"index": index,
					"item_id": int(equipped[index]) if index < equipped.size() else -1,
					"input_position": [512, 60 + 39 * index]})
			result["slots"] = slots
		var category: int = menu._item_category if menu._page == 2 else \
			[2, 3, 4, 4][clampi(menu._equip_slot, 0, 3)]
		var scroll: int = menu._item_scroll if menu._page == 2 else menu._equip_scroll
		var inventory: Array = menu._inventory_rows(category) if menu._page == 2 else \
			menu._equip_candidates(category)
		result.merge({"category": category, "scroll": scroll,
			"equip_slot": menu._equip_slot, "total_rows": inventory.size()})
		var limit := 10 if menu._page == 2 else 12
		var first_y := 118 if menu._page == 2 else 98
		for row in mini(limit, maxi(0, inventory.size() - scroll)):
			var item_id := int(inventory[scroll + row])
			rows.append({"index": scroll + row, "item_id": item_id,
				"name": GameData.item_name(item_id), "quantity": GameState.item_count(item_id),
				"input_position": [300, first_y + 31 * row]})
	result["rows"] = rows
	return result

func _title_state(detail: bool) -> Dictionary:
	var title = host.get_parent().title_screen
	var result := {"visible": title.visible, "slots_visible": title._slot_panel.visible}
	if not detail or not title.visible:
		return result
	var menu: Array = []
	var actions := ["new_game", "continue", "quit"]
	for index in title._menu_buttons.size():
		var entry := _shop_button(title._menu_buttons[index])
		entry["action"] = actions[index]
		if title._slot_panel.visible:
			entry["input_position"] = []
		menu.append(entry)
	result["menu"] = menu
	var slots: Array = []
	if title._slot_panel.visible:
		for index in title._slot_list.get_child_count():
			var row: Node = title._slot_list.get_child(index)
			var entry := _shop_button(row.get_node("LoadButton") as Button)
			var label := row.get_node("Summary") as Label
			entry["slot"] = index + 1
			entry["summary"] = label.text
			slots.append(entry)
		result["back"] = _shop_button(title._slot_back)
	result["slots"] = slots
	return result

func _safe_to_save() -> bool:
	var map = host.current_map
	return is_instance_valid(map) and host._debug_controllable() \
		and not map.walk_in_progress() and not map.move_target_active \
		and not map.player.moving and not host.get_parent().changing \
		and (not host.play_driver.has_steps() or host.play_driver.finished_all())

func _choice_state() -> Dictionary:
	var dialogue = host.dialogue
	if dialogue == null or not dialogue._choice_active:
		return {"active": false}
	var options: Array = []
	for button in dialogue._choice_buttons:
		options.append(String(button.text))
	var question := String(dialogue._choice_question.text)
	return {"active": true, "question": question, "options": options,
		"token": JSON.stringify([session_id, dialogue._choice_sequence, question, options]).sha256_text()}

func snapshot(detail: bool = false) -> Dictionary:
	var map = host.current_map
	var driver = host.play_driver
	var party: Array = []
	for member in GameState.party:
		var character: Dictionary = GameState.characters.get(int(member), {})
		var entry := {"id": int(member), "name": GameData.character_name(int(member))}
		for field in ["level", "exp", "exp_next", "hp", "max_hp", "mp", "max_mp", "jp", "atk", "def",
				"spd", "mov", "equipment", "skill_slots", "wisdom", "benevolence", "courage"]:
			if character.has(field):
				entry[field] = character[field]
		if detail:
			entry["skill_states"] = character.get("skill_states", {})
			entry["skills"] = character.get("skills", [])
		party.append(entry)
	var dialogue = host.dialogue
	var battle = host.battle_ui
	var result := {
		"session_id": session_id, "pid": OS.get_process_id(),
		"at": Time.get_unix_time_from_system(), "paused": get_tree().paused,
		"speed": Engine.time_scale, "map_speed": map_speed,
		"effective_map_speed": _effective_map_speed, "battle_speed": battle_speed,
		"reward_multiplier": reward_multiplier,
		"auto_dialogue": auto_dialogue, "save_root": GameState.save_root,
		"viewport": _xy(get_viewport().get_visible_rect().size),
		"scene": -1 if not is_instance_valid(map) else int(map.scene_id),
		"scene_name": "" if not is_instance_valid(map) else GameData.scene_name(map.scene_id),
		"title": host.get_parent().title_screen.visible,
		"title_ui": _title_state(detail),
		"opening": host.get_parent().opening_cutscene.visible,
		"position": [] if not is_instance_valid(map) or map.player == null else _xy(map.player.position),
		"controllable": host._debug_controllable(),
		"safe_to_save": _safe_to_save(), "money": GameState.money, "party": party,
		"items": GameState.items, "counters": GameState.counters,
		"choice": _choice_state(),
		"dialogue": {"visible": dialogue != null and dialogue.visible,
			"text": "" if dialogue == null else dialogue._text_label.get_parsed_text()},
		"driver": {"index": driver.index, "count": driver.steps.size(),
			"finished": driver.finished, "failures": driver.failures,
			"step": "" if driver.index >= driver.steps.size() else driver.steps[driver.index].raw},
		"menu": _menu_state(detail),
		"shop": _shop_state(detail),
		"minigame": host.minigame_ui.visible, "ending": host.ending_ui.visible,
		"battle": {"visible": battle.visible, "state": battle._state,
			"round": battle._round, "auto": battle_auto},
	}
	var opening = host.get_parent().opening_cutscene
	if opening.visible:
		result["opening_caption"] = {
			"text": opening._caption.text,
			"ready": opening._prompt.visible and opening._waiting,
		}
	if is_instance_valid(map):
		result["locked"] = map.input_locked
		result["player_act"] = map.player_act
		result["moving"] = map.walk_in_progress() or map.move_target_active or map.player.moving
		result["vms"] = map.vm_scripts.keys()
	if detail:
		result["flags"] = GameState.flags
		var entities: Array = []
		if is_instance_valid(map):
			for entity in map.entities.values():
				if not is_instance_valid(entity) or entity.record == null:
					continue
				var entry := {"id": entity.entity_id, "position": _xy(entity.position),
					"enabled": entity.enabled_state, "visible": entity.visible_state,
					"type": entity.entity_type, "flags": int(entity.record.flags),
					"box": [_xy(entity.record.box.position), _xy(entity.record.box.size)],
					"interact_distance": map.interact_distance(entity),
					"interactive": entity.enabled_state and (int(entity.record.flags) & 5) == 5
						and int(entity.entity_type) in [5, 20, 110, 200],
					"within_interact_range": map.player != null and map.within_interact_range(entity),
					"running_script": map.vm_scripts.has(entity.entity_id)}
				var chains := {}
				for chain in 3:
					chains[["a", "b", "c"][chain]] = {
						"max_stage": GameData.entity_max_stage(entity.entity_id, chain),
						"stage": map._current_stage(entity.entity_id, chain),
						"define_id": map._current_define_for_chain(entity.entity_id, chain)}
				entry["script_chains"] = chains
				if entity.entity_type == 10:
					entry["blocked"] = map.is_entity_blocked(entity.entity_id)
					entry["destination"] = entity.record.portal_scene
					entry["direction_mask"] = entity.record.direction_mask
					entry["depth_condition"] = entity.record.depth_condition
				entities.append(entry)
		result["entities"] = entities
		var units: Array = []
		if battle.visible:
			for unit in battle.units:
				var entry := {}
				for field in ["id", "warpc_id", "battle_slot", "battle_faction", "battle_flags",
						"ai_controlled", "name", "hp", "max_hp", "mp", "max_mp", "alive", "ally"]:
					if unit.has(field):
						entry[field] = unit[field]
				entry.merge(_battle_cell_input(battle, unit.get("cell", Vector2i.ZERO)))
				units.append(entry)
		result.battle["units"] = units
		result.battle["rewards"] = {
			"multiplier": battle._rewards.reward_multiplier,
			"base_exp_pool": battle._rewards.exp_pool,
			"base_jp_pool": battle._rewards.jp_pool,
			"base_gold_pool": battle._rewards.gold_pool,
			"granted_exp": battle._rewards.granted_exp,
			"granted_jp": battle._rewards.granted_jp,
			"granted_gold": battle._rewards.granted_gold}
		if battle.visible:
			result.battle["id"] = battle.battle_id
			result.battle["random_encounter"] = battle._random_encounter
			result.battle["generation"] = battle._battle_generation
			result.battle["hint"] = battle.hint_label.text
			result.battle["turn_serial"] = battle._turn_serial
			# 相机偏移：地图 1280×960 > 视口 640×480，靠它滚动看另外半张棋盘。
			# 暴露出来才能验证 `mousemove` 是否真的驱动了滚动。
			result.battle["camera"] = _xy(battle._camera_offset)
			result.battle["map_size"] = [battle.map_width, battle.map_height]
			# 悬停格：用来在**不消耗行动**的前提下校准「屏幕坐标 → 棋盘格」
			# 的换算是否和游戏一致（`_update_battle_hover` → `overlay.hover`）。
			result.battle["hover"] = [battle.overlay.hover.x, battle.overlay.hover.y] \
				if battle.overlay.show_hover else []
			# 只读：`_gui_input` 最近一次真正收到的鼠标坐标与反解格，
			# 用来确认遥控端坐标与战斗内部坐标是否同一语义。
			result.battle["last_mouse"] = {
				"position": _xy(battle.last_mouse_input_position),
				"cell": _xy(Vector2(battle.last_mouse_input_cell)),
				"canvas_local": _xy(battle.last_mouse_canvas_local),
				"canvas_origin": _xy(battle.last_mouse_global_canvas),
				"control_origin": _xy(battle.last_mouse_control_origin)}
			result.battle["input_token"] = _battle_input_token()
			result.battle["active"] = {} if battle.active.is_empty() else {
				"id": int(battle.active.get("id", -1)),
				"warpc_id": int(battle.active.get("warpc_id", -1)),
				"name": battle.active.get("name", ""),
				"ally": battle.active.get("ally", false),
				"ai_controlled": battle.active.get("ai_controlled", false),
				"attack_range": battle._attack_range(battle.active),
				"battle_faction": int(battle.active.get("battle_faction", 0)),
				"cell": _xy(Vector2(battle.active.get("cell", Vector2i.ZERO)))}
			var reachable: Array = []
			for cell in battle._reachable:
				reachable.append(_battle_cell_input(battle, cell))
			result.battle["reachable"] = reachable
			var targets: Array = []
			for cell in battle.overlay.targets:
				targets.append(_battle_cell_input(battle, cell))
			result.battle["targets"] = targets
			result.battle["commands"] = _battle_buttons(battle.cmd_root.get_node("Commands"))
			result.battle["result_waiting"] = battle.result_root.waiting
			result.battle["pending_item"] = battle._pending_item
			result.battle["popup"] = {"visible": battle.popup_panel.visible,
				"kind": String(battle._popup_kind)}
			if battle.popup_panel.visible:
				var scroll_rect: Rect2 = battle.popup_panel._scroll.get_global_rect()
				result.battle.popup["scroll_rect"] = [
					_xy(scroll_rect.position), _xy(scroll_rect.size)]
				result.battle.popup["scroll_position"] = battle.popup_panel._scroll.scroll_vertical
				result.battle.popup["entries"] = _battle_buttons(battle.popup_panel._list,
					scroll_rect)
				result.battle.popup["back"] = _xy(battle.popup_panel.global_position + Vector2(2, 2))
				result.battle.popup["back_button"] = MOUSE_BUTTON_RIGHT
	return result


## 属性是否存在且可写（避免对纯 Node 赋值触发 SCRIPT ERROR）。
func _has_prop(obj: Object, prop: String) -> bool:
	for p in obj.get_property_list():
		if String(p.get("name", "")) == prop:
			return (int(p.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0
	return false
