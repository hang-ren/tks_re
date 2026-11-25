extends Node
## 缺陷 9 / 22：菜单打开后指针块号必须回到默认箭头（Cur 块 1），
## 不能残留地图悬停产生的禁止符(0)/气泡(2)/门(3)/抓取手(4)。
##
## 用真实 Main（含 MapScene + GameCursor + GameMenu），通过 GameMenu.open() 的
## 真实 pausable 语义（get_tree().paused=true）触发地图暂停。
##
## 运行：godot --headless --path game tests/menu_hover_cursor_probe.tscn

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		root = OS.get_temp_dir().path_join("sanguo_menu_cursor_probe")
	GameState.save_root = root.path_join("menu_hover_cursor_probe")
	DirAccess.make_dir_recursive_absolute(GameState.save_root)
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_STORY_RUN", root.path_join("pilot"))
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	if main.current_map != null:
		main.current_map.set_process(false)
	var menu: GameMenu = main.game_menu
	var cursor: GameCursor = main.game_cursor
	await _case(menu, cursor, 0)
	await _case(menu, cursor, 2)
	await _case(menu, cursor, 3)
	await _case(menu, cursor, 4)
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("MENU_HOVER_CURSOR ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)

func _case(menu: GameMenu, cursor: GameCursor, block: int) -> void:
	cursor.set_block(block, 3)
	await get_tree().process_frame
	_check("block_%d_before_open" % block, cursor.current_state().block, block)
	menu.open("system")
	await get_tree().process_frame
	# 菜单打开，SceneTree 已暂停；GameCursor 是 ALWAYS，下一帧必须把块号拉回 1。
	await get_tree().process_frame
	await get_tree().process_frame
	_check("block_%d_resets_in_menu" % block, cursor.current_state().block, 1)
	_check("block_%d_menu_paused" % block, get_tree().paused, true)
	menu.close()
	await get_tree().process_frame

func _check(label: String, actual: Variant, expected: Variant) -> void:
	_checks += 1
	if str(actual) != str(expected):
		_errors += 1
		print("MENU_HOVER_CURSOR FAIL ", label, " actual=", actual, " expected=", expected)
