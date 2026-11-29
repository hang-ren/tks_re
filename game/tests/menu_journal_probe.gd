extends Node
## 记事/功绩翻页输入：原版只认 sub_417F0C 的左右箭头，滚轮不改页码。
## 运行：godot --headless --path game tests/menu_journal_probe.tscn（需 SANGUO_SAVE_ROOT）

const MENU_SCENE := preload("res://features/ui/GameMenu.tscn")

var checks := 0
var errors: Array[String] = []


func _check(good: bool, message: String) -> void:
	checks += 1
	if not good:
		errors.append(message)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		root = "/tmp/sanguo_menu_journal_probe"
		OS.set_environment("SANGUO_SAVE_ROOT", root)
	DirAccess.make_dir_recursive_absolute(root)
	GameState.save_root = root.path_join("menu_journal_probe")
	DirAccess.make_dir_recursive_absolute(GameState.save_root)
	GameState.reset_new_game()
	GameState.add_team_member(1)
	# 7 条记事 → 3 页（原版每页 3 条）。
	GameState.notes = {}
	for index in 7:
		GameState.notes[index] = 1
	var menu: GameMenu = MENU_SCENE.instantiate()
	add_child(menu)
	await get_tree().process_frame
	menu.open("party")
	menu._team_tab = 1
	menu._journal_page = 0
	menu._refresh_pages()
	_check(menu._journal_page == 0, "journal starts on page 1")
	# 右箭头 (480,55) → 第 2 页。
	menu._on_party_click(Vector2(486, 62))
	_check(menu._journal_page == 1, "right arrow flips to page 2")
	menu._on_party_click(Vector2(486, 62))
	_check(menu._journal_page == 2, "right arrow flips to page 3")
	menu._on_party_click(Vector2(486, 62))
	_check(menu._journal_page == 2, "right arrow stops on the last page")
	# 左箭头 (460,50) → 回上一页。
	menu._on_party_click(Vector2(466, 58))
	_check(menu._journal_page == 1, "left arrow flips back")
	menu._scroll(1)
	_check(menu._journal_page == 2, "wheel pages the journal")
	menu._scroll(-1)
	_check(menu._journal_page == 1, "wheel pages back")
	print("MENU_JOURNAL ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	menu.queue_free()
	await get_tree().process_frame
	get_tree().quit(0 if errors.is_empty() else 1)
