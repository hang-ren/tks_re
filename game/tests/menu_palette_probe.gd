extends Node
## 451FA0 的 32 组 RGB 入参、44B028 索引与真实菜单笔画像素回归。

const MENU := preload("res://features/ui/GameMenu.tscn")
const SOURCE_RGB := [
	[0, 0, 0], [128, 128, 128], [128, 0, 0], [128, 128, 0],
	[0, 128, 0], [0, 128, 128], [0, 0, 128], [128, 0, 128],
	[128, 64, 0], [128, 0, 64], [64, 128, 0], [0, 128, 64],
	[64, 0, 128], [0, 64, 128], [0, 0, 0], [0, 0, 0],
	[244, 242, 220], [192, 192, 192], [255, 0, 0], [255, 255, 0],
	[0, 255, 0], [0, 255, 255], [0, 0, 255], [255, 0, 255],
	[255, 128, 64], [255, 64, 128], [128, 255, 64], [64, 255, 128],
	[128, 64, 255], [64, 128, 255], [52, 62, 84], [255, 255, 255],
]

var _checks := 0
var _errors := 0
var _pixel_counts := {}
var _menu: GameMenu

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_PALETTE FAIL ", description)

func _expected(index: int) -> Color:
	var source: Array = SOURCE_RGB[index]
	var r := int(source[0]) >> 3
	var g := int(source[1]) >> 2
	var b := int(source[2]) >> 3
	return Color8((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2))

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		push_error("menu_palette_probe requires isolated saves")
		get_tree().quit(2)
		return
	for index in 32:
		var actual := MenuFont.palette(index)
		_check(actual.is_equal_approx(_expected(index)),
			"zero-based palette %d matches 451FA0 RGB565" % index)
		_check(actual.r >= 0.0 and actual.r <= 1.0
			and actual.g >= 0.0 and actual.g <= 1.0
			and actual.b >= 0.0 and actual.b <= 1.0,
			"palette %d stays within normalized RGB range" % index)
	GameState.reset_new_game()
	_menu = MENU.instantiate()
	add_child(_menu)
	var shots := OS.get_environment("SANGUO_MENU_PALETTE_SHOTS")
	if not shots.is_empty():
		if DisplayServer.get_name() == "headless":
			_check(false, "menu pixel checks require a window")
		else:
			_check(DirAccess.make_dir_recursive_absolute(shots) == OK,
				"create menu color screenshot directory")
			await _window_cases(shots)
	_menu.close()
	_menu.queue_free()
	await get_tree().process_frame
	var output_path := OS.get_environment("SANGUO_MENU_PALETTE_OUTPUT")
	if not output_path.is_empty():
		var file := FileAccess.open(output_path, FileAccess.WRITE)
		_check(file != null, "write menu palette pixel evidence")
		if file != null:
			file.store_string(JSON.stringify(_pixel_counts, "\t"))
			file.close()
	await Audio.shutdown()
	print("MENU_PALETTE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)

func _window_cases(shots: String) -> void:
	_menu.open("status")
	var image := await _capture(shots.path_join("status.png"))
	_check_pixels(image, "status_value_cream", Rect2i(280, 87, 70, 43), 16)
	_check_pixels(image, "status_label_cyan", Rect2i(220, 60, 60, 24), 21)
	_check_pixels(image, "roster_name_yellow", Rect2i(80, 4, 90, 23), 19)
	_check_pixels(image, "roster_hp_green", Rect2i(80, 27, 47, 23), 20)
	_check_pixels(image, "roster_mp_cyan", Rect2i(80, 50, 47, 23), 21)
	_menu.close()

	GameState.items = {102: 3, 103: 2}
	_menu.open("items")
	_menu._item_category = 0
	_menu._item_row = 0
	_menu._item_scroll = 0
	_menu._refresh_pages()
	image = await _capture(shots.path_join("items.png"))
	_check_pixels(image, "item_selected_dark_red", Rect2i(285, 105, 200, 24), 2)
	_check_pixels(image, "item_unselected_cream", Rect2i(285, 136, 200, 24), 16)
	_menu.close()

	var member := GameState.character(0)
	member.skill_states = {303: 10}
	member.skills = []
	member.jp = 0
	_menu.open("skills")
	_menu._skill_category = 2
	_menu._skill_focus = 2
	_menu._skill_row = 0
	_menu._skill_scroll = 0
	_menu._refresh_pages()
	image = await _capture(shots.path_join("skills_unaffordable.png"))
	_check_pixels(image, "skill_unaffordable_gray", Rect2i(240, 145, 170, 24), 1)
	_menu.close()

func _capture(path: String) -> Image:
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(path) == OK, "save " + path.get_file())
	image.resize(640, 480, Image.INTERPOLATE_NEAREST)
	return image

func _check_pixels(image: Image, label: String, region: Rect2i, index: int) -> void:
	var expected := _expected(index)
	var count := 0
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			if image.get_pixel(x, y).is_equal_approx(expected):
				count += 1
	_pixel_counts[label] = {"color": expected.to_html(false), "pixels": count}
	_check(count >= 10, "%s has opaque glyph pixels in #%s" % [label, expected.to_html(false)])
