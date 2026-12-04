extends Node
## 存档页手绘视觉与真实交互探针；截图由 GameMenuSavePage 实际渲染。

const DEFAULT_SHOT_DIR := \
	"res://docs/design/handpainted_ui_system_20261204/runtime_captures"

@onready var _menu: GameMenu = $GameMenu

var _checks := 0
var _errors: Array[String] = []
var _shot_dir := ""
var _load_events := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_save_page_visual_probe")
	OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	GameState.save_root = save_root.path_join("save_page_visual_probe")
	if DirAccess.make_dir_recursive_absolute(GameState.save_root) != OK:
		_fail("无法创建隔离存档目录")
		return
	_shot_dir = OS.get_environment("SANGUO_SAVE_PAGE_SHOT_DIR")
	if _shot_dir.is_empty():
		_shot_dir = ProjectSettings.globalize_path(DEFAULT_SHOT_DIR)
	if DisplayServer.get_name() == "headless":
		_fail("截图探针需要开窗运行")
		return
	if DirAccess.make_dir_recursive_absolute(_shot_dir) != OK:
		_fail("无法创建截图目录")
		return

	GameState.reset_new_game()
	GameState.add_character(1)
	GameState.add_character(11)
	GameState.party.assign([0, 1, 11])
	GameState.money = 20000
	_menu.load_requested.connect(func(): _load_events += 1)

	await _save_and_overwrite_slot_one()
	await _flip_and_capture_pages()
	await _capture_cancel_hover()
	await _capture_and_load()
	await Audio.shutdown()
	print("SAVE_PAGE_VISUAL_PROBE ",
		"PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " errors=", _errors.size(),
		" captures=6")
	get_tree().quit(0 if _errors.is_empty() else 1)

func _save_and_overwrite_slot_one() -> void:
	_menu.open("save")
	await _settle()
	var action_point := GameMenuSavePage.action_rect(0).get_center()
	_check("action_rect_is_unchanged",
		GameMenuSavePage.ACTION_RECT == Rect2(452, 127, 64, 28))
	_check("cancel_rect_is_unchanged",
		GameMenuSavePage.CANCEL_RECT == Rect2(519, 127, 65, 28))
	_check("button_gap_remains_inert",
		GameMenuSavePage.hit_test(Vector2(517, 141)).is_empty())
	_check("down_arrow_hit_rect_is_unchanged",
		GameMenuSavePage.hit_test(
			GameMenuSavePage.ARROW_DOWN_RECT.get_center()).get("kind", "") == "down")
	_menu._on_click(action_point)
	await _settle()
	_check("slot_1_first_save_exists", GameState.has_save(1))
	_check("slot_1_first_save_money", _saved_money(1) == 20000)
	_set_hover(action_point)
	await _capture("save_confirm_hover_handpainted")

	GameState.money = 23456
	_menu._on_click(action_point)
	await _settle()
	_check("slot_1_overwrite_updates_money", _saved_money(1) == 23456)
	_set_hover(action_point)
	await _capture("save_populated_handpainted")

func _flip_and_capture_pages() -> void:
	var down_point := GameMenuSavePage.ARROW_DOWN_RECT.get_center()
	_menu._on_click(down_point)
	await _settle()
	_check("down_arrow_moves_to_page_2", _menu._save_page == 1)
	GameState.money = 30500
	_menu._on_click(GameMenuSavePage.action_rect(0).get_center())
	await _settle()
	_check("slot_4_saved_on_page_2", GameState.has_save(4))
	_set_hover(GameMenuSavePage.action_rect(0).get_center())
	await _capture("save_page_2_handpainted")

	_menu._on_click(down_point)
	await _settle()
	_check("down_arrow_moves_to_page_3", _menu._save_page == 2)
	_check("page_3_slots_are_empty",
		not GameState.has_save(7) and not GameState.has_save(8)
			and not GameState.has_save(9))
	await _capture("save_empty_page_3_handpainted")

	var up_point := GameMenuSavePage.ARROW_UP_RECT.get_center()
	_menu._on_click(up_point)
	_menu._on_click(up_point)
	await _settle()
	_check("up_arrow_returns_to_page_1", _menu._save_page == 0)

func _capture_cancel_hover() -> void:
	var cancel_point := GameMenuSavePage.cancel_rect(0).get_center()
	_set_hover(cancel_point)
	_check("cancel_hover_uses_cancel_hit_rect",
		GameMenuSavePage.hit_test(_menu._state.hover).get("kind", "") == "cancel")
	await _capture("save_cancel_hover_handpainted")
	_menu._on_click(cancel_point)
	await _settle()
	_check("cancel_returns_to_menu_page", _menu._save_mode == 0 and _menu.visible)
	_menu.close()
	await _settle()

func _capture_and_load() -> void:
	_menu.open("load")
	await _settle()
	var action_point := GameMenuSavePage.action_rect(0).get_center()
	_set_hover(action_point)
	_check("load_action_hover_uses_action_hit_rect",
		GameMenuSavePage.hit_test(_menu._state.hover).get("kind", "") == "action")
	await _capture("load_confirm_hover_handpainted")
	GameState.money = 1
	_menu._on_click(action_point)
	await _settle()
	_check("read_action_restores_saved_money", GameState.money == 23456)
	_check("read_action_closes_menu", not _menu.visible)
	_check("read_action_emits_load_signal", _load_events == 1)

func _set_hover(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	_menu._on_canvas_input(motion)

func _saved_money(slot: int) -> int:
	var path := GameState.save_path(slot)
	if not FileAccess.file_exists(path):
		return -1
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return -1
	return int(parsed.get("money", -1))

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _capture(name: String) -> void:
	await _settle()
	var image := get_viewport().get_texture().get_image()
	if image.get_size() != Vector2i(640, 480):
		image.resize(640, 480, Image.INTERPOLATE_LANCZOS)
	var error := image.save_png(_shot_dir.path_join(name + ".png"))
	_check("capture_" + name, error == OK)

func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_errors.append(label)
		push_error("SAVE_PAGE_VISUAL_PROBE " + label)

func _fail(message: String) -> void:
	push_error("SAVE_PAGE_VISUAL_PROBE " + message)
	await Audio.shutdown()
	get_tree().quit(2)
