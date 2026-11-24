extends Node
## 8073 从真实菜单到 Main 换图；坐标来自 40D2D0 汇编。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const LANDINGS := [
	[12, Vector2i(388, 509), Vector2(350, 230)],
	[19, Vector2i(449, 415), Vector2(480, 230)],
	[26, Vector2i(775, 637), Vector2(350, 265)],
	[2, Vector2i(370, 470), Vector2(480, 265)],
]

var checks := 0
var errors: Array[String] = []
var main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.set_environment("SANGUO_SCENE", "0")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	main = MAIN_SCENE.instantiate()
	add_child(main)
	await get_tree().process_frame
	main.current_map.process_mode = Node.PROCESS_MODE_DISABLED
	GameState.add_item(8073, 1)
	var menu: GameMenu = main.game_menu
	var travel = menu.get("_travel_view")
	_check("travel_scene_exists", travel is Control)
	if travel is Control:
		await _run_cases(menu, travel)
	get_tree().paused = false
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("MAIN_WORLD_TRAVEL_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error("MAIN_WORLD_TRAVEL_PROBE " + error)
	get_tree().quit(0 if errors.is_empty() else 1)

func _open_item(menu: GameMenu) -> void:
	menu.open("items")
	menu._item_category = int(GameData.item(8073).get("tab_code", 0))
	menu._item_row = menu._inventory_rows(menu._item_category).find(8073)
	menu._item_scroll = menu._item_row
	menu._activate()
	_check("item_waits_for_use_confirmation",
		menu._confirmation_view.visible and not menu._travel_view.visible)
	menu._on_click(Vector2(350, 205))

func _run_cases(menu: GameMenu, travel: Control) -> void:
	_open_item(menu)
	_check("item_opens_travel", travel.visible and menu.visible and get_tree().paused)
	_check("open_does_not_consume", GameState.item_count(8073) == 1)
	_check("top_left_inclusive", travel.choice_at(Vector2(315, 217)) == 1)
	_check("bottom_right_inclusive", travel.choice_at(Vector2(520, 279)) == 4)
	_check("overlap_first_row_wins", travel.choice_at(Vector2(350, 248)) == 1)
	_check("outside_has_no_choice", travel.choice_at(Vector2(314, 230)) == 0)
	menu.close()
	_check("cancel_keeps_menu", menu.visible and not travel.visible and get_tree().paused)
	_check("cancel_keeps_item", GameState.item_count(8073) == 1)
	menu._activate()
	menu._on_click(Vector2(350, 205))
	menu._on_click(Vector2(100, 100))
	_check("outside_click_cancels", menu.visible and not travel.visible
		and GameState.current_scene == 0 and not main.changing)
	menu.close()
	for row in LANDINGS:
		main._mount_scene(0, Vector2i(300, 300), 5)
		main.current_map.process_mode = Node.PROCESS_MODE_DISABLED
		_open_item(menu)
		menu._on_click(row[2])
		_check("choice_%d_closes_menu" % row[0],
			not menu.visible and not get_tree().paused and main.changing)
		var deadline := Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
			if main.current_map.scene_id == int(row[0]):
				main.current_map.process_mode = Node.PROCESS_MODE_DISABLED
			if not main.changing:
				break
		_check("choice_%d_scene" % row[0],
			GameState.current_scene == int(row[0]) and main.current_map.scene_id == int(row[0]))
		_check("choice_%d_spawn" % row[0], main.current_map.player.position == Vector2(row[1]))
		_check("choice_%d_direction" % row[0], main.current_map.player.direction == 5)
		_check("choice_%d_keeps_item" % row[0], GameState.item_count(8073) == 1)
	for scene_id in [2, 12, 19, 26, 201]:
		GameState.current_scene = scene_id
		_open_item(menu)
		_check("scene_%d_still_offers_choices" % scene_id, travel.visible)
		menu._on_click(Vector2(350, 230))
		_check("scene_%d_denied" % scene_id,
			GameState.current_scene == scene_id and not main.changing
				and not menu.visible and not get_tree().paused)
		var shown := false
		for entry in main.float_text._entries:
			if entry.used and entry.timer == 60 and entry.blink and entry.centered:
				shown = entry.label.text.contains("山川社稷图")
		_check("scene_%d_original_message" % scene_id, shown)
		_check("scene_%d_keeps_item" % scene_id, GameState.item_count(8073) == 1)
		main.float_text.clear()
	GameState.current_scene = 0
	_open_item(menu)
	GameState.add_item(8073, -1)
	menu._on_click(Vector2(350, 230))
	_check("missing_item_does_not_travel", not main.changing and GameState.current_scene == 0)
	_check("missing_item_keeps_menu", menu.visible and not travel.visible)
	menu.close()
	GameState.add_item(8073, 1)
	_open_item(menu)
	var shot := OS.get_environment("SANGUO_TRAVEL_SHOT")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		_check("screenshot", get_viewport().get_texture().get_image().save_png(shot) == OK)
	menu.close()
	menu.close()

func _check(label: String, condition: bool) -> void:
	checks += 1
	if not condition:
		errors.append(label)
