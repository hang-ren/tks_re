extends Node
## 场景菜单的确定性回归：35组语义快照，可选开窗截图。
## 必须在启动进程前设置 SANGUO_SAVE_ROOT=/tmp/...；探针另用其 menu_scene_probe 子目录。
## SANGUO_MENU_PROBE_EXPECT 覆盖基准；SANGUO_MENU_PROBE_OUTPUT 写出实际结果。
## SANGUO_MENU_SHOT_DIR 非空时需开窗运行；截图不入库。

const DEFAULT_EXPECT := "res://tests/baseline/scene_menu_20261112.json"

@onready var menu: GameMenu = $GameMenu
@onready var shop: ShopUI = $ShopUI
var counts := {"menu_closed": 0, "shop_closed": 0, "loaded": 0, "dismissed": []}
var results: Array = []
var _shot_dir: String
var _elapsed: float = 0.0
var _finished: bool = false

func _ready() -> void:
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		_fail("请在启动前设置临时 SANGUO_SAVE_ROOT，避免修改玩家存档。", 2)
		return
	GameState.save_root = save_root.path_join("menu_scene_probe")
	if DirAccess.make_dir_recursive_absolute(GameState.save_root) != OK:
		_fail("无法创建临时存档目录 " + GameState.save_root, 2)
		return
	_shot_dir = OS.get_environment("SANGUO_MENU_SHOT_DIR")
	if not _shot_dir.is_empty():
		if DisplayServer.get_name() == "headless":
			_fail("SANGUO_MENU_SHOT_DIR 截图需要开窗运行。", 2)
			return
		if DirAccess.make_dir_recursive_absolute(_shot_dir) != OK:
			_fail("无法创建截图目录 " + _shot_dir, 2)
			return
	menu.closed.connect(func(): counts.menu_closed += 1)
	menu.load_requested.connect(func(): counts.loaded += 1)
	menu.member_dismissed.connect(func(member_id): counts.dismissed.append(member_id))
	shop.closed.connect(func(): counts.shop_closed += 1)
	seed(1337)
	# 商店库存来自原版 PRNG（GameState.rng），必须一起固定，
	# 否则每次运行库存顺序都不同，stock 快照不可复现。
	GameState.rng.reseed(1337)
	GameState.reset_new_game()
	GameState.add_character(1)
	GameState.add_character(11)
	GameState.party.assign([0, 1, 11])
	GameState.money = 20000
	GameState.character(0)["jp"] = 500
	for category in 6:
		var picked := 0
		for item in GameData.item_by_index:
			if int(item.get("tab_code", -1)) == category:
				GameState.add_item(int(item.get("item_id", -1)), 10)
				picked += 1
				if picked >= 15:
					break
	GameState.notes = {0: 1, 1: 1, 2: 1, 3: 1, 4: 2, 5: 2}
	for page in ["status", "skills", "items", "equip", "party", "system"]:
		menu.open(page)
		await capture("menu_" + page)
		if page == "items" and not _shot_dir.is_empty():
			var detail_press := InputEventMouseButton.new()
			detail_press.position = Vector2(200, 146)
			detail_press.button_index = MOUSE_BUTTON_RIGHT
			detail_press.pressed = true
			menu._on_canvas_input(detail_press)
			await capture("menu_items_right_hold")
			detail_press.pressed = false
			menu._on_canvas_input(detail_press)
			await capture("menu_items_right_release")
			var travel_view: GameMenuTravelPage = menu._travel_view
			travel_view.configure(menu._state, menu._data, menu._sprites)
			menu._state.travel_choice = 1
			travel_view.show()
			travel_view.queue_redraw()
			await capture("travel_page")
			travel_view.hide()
		menu.close()
	menu.open("skills")
	for category in 4:
		menu._on_click(Vector2(220 + 42 * category, 100))
		menu._scroll(11)
		await capture("skill_category_%d" % category)
		results.append(["skills", category, menu._skill_row, menu._skill_scroll, menu._learnable_skills(category)])
		if category == 0 and not _shot_dir.is_empty():
			var saved_jp := int(GameState.character(0).get("jp", 0))
			menu._skill_row = 0
			menu._skill_scroll = 0
			GameState.character(0)["jp"] = 0
			menu._refresh_pages()
			await capture("skills_unaffordable")
			GameState.character(0)["jp"] = saved_jp
			menu._refresh_pages()
			menu._on_skill_click(Vector2(310, 157))
			await capture("skills_learning_confirmation")
			menu._state.confirmation_choice = 1
			menu._confirmation_view.queue_redraw()
			await capture("skills_learning_confirmation_cancel")
			menu._state.confirmation_choice = 0
			menu._confirmation_view.queue_redraw()
			menu._on_click(Vector2(350, 205))
			await capture("skills_learned")
	menu.close()
	menu.open("items")
	for category in 6:
		menu._on_click(Vector2(230 + 61 * category, 60))
		menu._scroll(11)
		var rows: Array = menu._inventory_rows(category)
		menu._detail_item = int(rows[menu._item_row]) if not rows.is_empty() else -1
		menu._canvas.queue_redraw()
		await capture("items_detail_%d" % category)
		results.append(["items", category, menu._item_row, menu._item_scroll, menu._detail_item, rows])
	menu.close()
	menu.open("equip")
	for slot in 4:
		menu._on_click(Vector2(500, 60 + 39 * slot))
		menu._scroll(4)
		if slot == 0 and not _shot_dir.is_empty():
			var saved_row := menu._equip_row
			var saved_scroll := menu._equip_scroll
			var motion := InputEventMouseMotion.new()
			motion.position = Vector2(280, 100)
			menu._on_canvas_input(motion)
			await capture("equip_hover_preview")
			menu._equip_row = saved_row
			menu._equip_scroll = saved_scroll
			menu._refresh_pages()
		await capture("equip_slot_%d" % slot)
		results.append(["equip", slot, menu._equip_row, menu._equip_scroll, menu._equip_candidates([2, 3, 4, 4][slot])])
	menu._activate()
	await capture("equip_after_action")
	results.append(["equipment_after_action", GameState.character(0).get("equipment", []).duplicate()])
	menu.close()
	menu.open("party")
	for tab in 4:
		menu._on_click(Vector2(215 + 60 * tab + 30, 70))
		await capture("party_tab_%d" % tab)
		if tab == 1:
			menu._scroll(1)
			await capture("party_journal_page_2")
	menu._on_click(Vector2(216, 60))
	menu._on_click(Vector2(580, 305))
	results.append(["party_after_dismiss", GameState.party.duplicate()])
	menu.close()
	menu.open("save")
	menu._on_save_click(Vector2(470, 135))
	menu._canvas.queue_redraw()
	await capture("save_populated")
	var save_summary: Dictionary = menu._save_index(1)
	save_summary.erase("time")
	results.append(["save", GameState.has_save(1), save_summary])
	menu._scroll(2)
	await capture("save_empty_page_3")
	menu._save_page = 0
	menu._save_mode = 1
	GameState.money = 1
	menu._on_save_click(Vector2(470, 135))
	results.append(["load", GameState.money, menu.visible, get_tree().paused])
	for category in 5:
		shop.open(1, category)
		for tab in shop._tabs.size():
			shop._select_tab(tab)
			await capture("shop_category_%d_tab_%d" % [category, tab])
			results.append(["stock", category, tab, shop._current_items().duplicate()])
		shop._close()
	shop.open(1, 0)
	if not _shot_dir.is_empty():
		var saved_stock := _shop_stock_copy(shop)
		var scroll_stock: Array[int] = []
		for record in GameData.item_by_index:
			var item_id := int(record.get("item_id", -1))
			if int(record.get("tab_code", -1)) == 0 and int(record.get("price", 0)) > 0:
				scroll_stock.append(item_id)
		if scroll_stock.size() > ShopUI.ROWS_PER_PAGE:
			shop._stock_items.assign(scroll_stock)
			shop._rebuild()
			shop._change_page(1)
			await capture("shop_scrolled_page_2")
			shop._change_page(-1)
			shop._stock_items.assign(saved_stock)
			shop._rebuild()
		var detail_press := InputEventMouseButton.new()
		detail_press.position = Vector2(200, ShopUI.PAINTED_ROW_TOP + 11)
		detail_press.button_index = MOUSE_BUTTON_RIGHT
		detail_press.pressed = true
		shop._gui_input(detail_press)
		await capture("shop_right_hold")
		detail_press.pressed = false
		shop._gui_input(detail_press)
		await capture("shop_right_release")
		shop._add_quantity(shop._selected_item, 1)
		await capture("shop_cancel_pending")
		shop._cancel_order()
		await capture("shop_cancelled")
	for quantity in 3:
		shop._add_quantity(shop._selected_item, [1, 5, 99][quantity])
		if not _shot_dir.is_empty():
			await capture("shop_buy_quantity_%d" % [1, 5, 99][quantity])
		results.append(["buy", quantity, shop._selected_item,
			GameState.item_count(shop._selected_item), GameState.money,
			shop._total, shop._pending.duplicate()])
	if not _shot_dir.is_empty():
		await capture("shop_buy_confirm")
	var bought_item: int = shop._selected_item
	shop._execute_action()
	results.append(["buy_commit", bought_item, GameState.item_count(bought_item),
		GameState.money, shop._total, shop._pending.duplicate()])
	await capture("shop_after_buys")
	shop._set_mode(1)
	var sold_item: int = shop._selected_item
	for quantity in 3:
		shop._add_quantity(sold_item, [1, 5, 99][quantity])
		if not _shot_dir.is_empty() and quantity == 2:
			await capture("shop_sell_order")
		results.append(["sell", quantity, sold_item, GameState.item_count(sold_item),
			GameState.money, shop._total, shop._pending.duplicate()])
	if not _shot_dir.is_empty():
		await capture("shop_sell_confirm")
	shop._execute_action()
	results.append(["sell_commit", sold_item, GameState.item_count(sold_item),
		GameState.money, shop._total, shop._pending.duplicate()])
	await capture("shop_after_sells")
	shop._set_mode(0)
	GameState.money = 0
	shop._add_quantity(shop._selected_item, 1)
	shop._execute_action()
	results.append(["no_money", shop._total, shop._pending.duplicate()])
	shop._close()
	shop._close()
	results.append(["signals", counts])
	var actual := _serialize(results)
	var output := OS.get_environment("SANGUO_MENU_PROBE_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			_fail("无法写入结果 " + output, 2)
			return
		file.store_string(actual)
		file.close()
	var expected_path := OS.get_environment("SANGUO_MENU_PROBE_EXPECT")
	if expected_path.is_empty():
		expected_path = DEFAULT_EXPECT
	var expected = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
	if not expected is Array:
		_fail("基准不是有效JSON数组：" + expected_path, 3)
		return
	var parsed_actual: Array = JSON.parse_string(actual)
	if parsed_actual != expected:
		for index in mini(parsed_actual.size(), expected.size()):
			if parsed_actual[index] != expected[index]:
				push_error("MENU_SCENE_PROBE snapshot %d differs: %s" % [index, str(parsed_actual[index])])
		_fail("菜单语义快照与基准不一致：" + expected_path, 4)
		return
	_finished = true
	print("MENU_SCENE_PROBE PASS snapshots=", results.size(), " signals=", counts)
	# 无头探针在约一秒内触发大量菜单音效；先停止 voice，给音频线程一轮释放时间。
	for child in Audio.get_children():
		if child is AudioStreamPlayer:
			child.stop()
	Audio.set("_sfx_playback", null)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _shop_stock_copy(shop_ui: ShopUI) -> Array[int]:
	var stock: Array[int] = []
	stock.assign(shop_ui._stock_items)
	return stock

func _serialize(snapshots: Array) -> String:
	var lines: PackedStringArray = []
	for snapshot in snapshots:
		lines.append("  " + JSON.stringify(snapshot, "", true, true))
	return "[\n" + ",\n".join(lines) + "\n]\n"

func _process(delta: float) -> void:
	if _finished:
		return
	_elapsed += delta
	if _elapsed > 30.0:
		_fail("菜单场景探针超时。", 5)

func _fail(message: String, code: int) -> void:
	_finished = true
	push_error("MENU_SCENE_PROBE " + message)
	get_tree().quit(code)

func capture(label: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not _shot_dir.is_empty():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_dir.path_join(label + ".png"))
