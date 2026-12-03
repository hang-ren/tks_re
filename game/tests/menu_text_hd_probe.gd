extends Node
## 队伍子页签与解散按钮 8× 字模回归：
## 五张透明 WebP 必须保持原版逻辑尺寸，并由菜单的线性过滤层按 1× 矩形绘制。

const PARTY_PAGE := preload("res://features/ui/menu/GameMenuPartyPage.tscn")
const LABELS := {
	50: ["hd/menu_text/party_team.webp", 496, 240],
	51: ["hd/menu_text/party_notes.webp", 496, 240],
	52: ["hd/menu_text/party_feats.webp", 496, 240],
	53: ["hd/menu_text/party_history.webp", 496, 240],
	54: ["hd/menu_text/dismiss.webp", 488, 264],
}

var _checks := 0
var _errors := 0

func _check(good: bool, what: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_TEXT_HD FAIL ", what)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sprites := GameMenuSprites.new()
	sprites.load_sprites()
	for frame in LABELS:
		var entry: Array = LABELS[frame]
		var rel: String = entry[0]
		var image := Image.load_from_file(Assets.file_path(rel))
		_check(image != null, rel + " decodes")
		if image == null:
			continue
		_check(image.get_size() == Vector2i(int(entry[1]), int(entry[2])),
			"%s is %sx%s (got %s)" % [rel, entry[1], entry[2], image.get_size()])
		_check(image.get_format() == Image.FORMAT_RGBA8,
			rel + " keeps an alpha channel")
		_check(image.get_pixel(0, 0).a == 0.0, rel + " has a transparent background")
		var source := Image.load_from_file(
			Assets.file_path("jvg/Mu/b000/f%04d.png" % frame))
		_check(source != null, "source frame %d remains available" % frame)
		var texture := sprites.text_frame_texture(frame)
		_check(texture != null and texture.get_size() == Vector2(entry[1], entry[2]),
			"frame %d resolves to its 8x texture" % frame)
		var logical := sprites.frame_size(frame)
		_check(logical == Vector2(source.get_width(), source.get_height()),
			"frame %d keeps its original logical rect" % frame)
	_check(sprites.text_frame_texture(49) == null, "unmapped frames do not use HD text")

	var state := GameMenuState.new()
	var data := GameMenuData.new(state)
	var page: GameMenuPartyPage = PARTY_PAGE.instantiate()
	add_child(page)
	page.configure(state, data, sprites)
	_check(page._portrait_layer.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
		"menu text layer uses linear filtering")
	page._portrait_begin()
	for frame in LABELS:
		page._text_frame_blit(frame, 0, 0)
	var entries: Array = page._portrait_layer._entries
	_check(entries.size() == LABELS.size(), "all five HD labels enter the draw layer")
	for index in mini(entries.size(), LABELS.size()):
		var frame: int = LABELS.keys()[index]
		var rect: Rect2 = entries[index]["rect"]
		_check(rect.size == sprites.frame_size(frame),
			"frame %d is drawn at its original logical size" % frame)
	page.queue_free()

	print("MENU_TEXT_HD ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)
