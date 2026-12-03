extends Node
## 4× 头像资源与运行时入口回归：
## Fa 大头像 280×280、Fa 小头像 140×140、Mu 菜单头像 280×280，
## 同时确认原版 70/35 源仍保留并可作为回退。

const DIALOGUE := preload("res://features/ui/DialogueBox.tscn")
const LAYER_SCENE := preload("res://features/ui/menu/GameMenuPortraitLayer.tscn")

var _checks := 0
var _errors := 0

func _check(good: bool, what: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("PORTRAIT_HD FAIL ", what)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_check_assets("fa_large", 90, Vector2i(280, 280))
	_check_assets("fa_small", 90, Vector2i(140, 140))
	_check_assets("mu", 31, Vector2i.ZERO)
	_check_sources()
	_check_runtime_entries()
	_check_menu_layer()
	_check_dialogue()
	print("PORTRAIT_HD ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	get_tree().quit(0 if _errors == 0 else 1)

func _check_assets(kind: String, count: int, fixed_size: Vector2i) -> void:
	var root := "hd/portraits/" + kind
	var files := Array(DirAccess.get_files_at(Assets.file_path(root)))
	files = files.filter(func(name: String) -> bool: return name.ends_with(".webp"))
	_check(files.size() == count, "%s has %d files (got %d)" % [kind, count, files.size()])
	for index in count:
		var rel := "%s/%03d.webp" % [root, index]
		_check(FileAccess.file_exists(Assets.file_path(rel)), rel + " exists")
		var image := Image.load_from_file(Assets.file_path(rel))
		_check(image != null, rel + " decodes")
		if image == null:
			continue
		_check(image.get_format() == Image.FORMAT_RGB8
			or image.get_format() == Image.FORMAT_RGBA8,
			"%s decodes to 8-bit RGB/RGBA (got %s)" % [rel, image.get_format()])
		if fixed_size != Vector2i.ZERO:
			_check(image.get_size() == fixed_size,
				"%s is %s (got %s)" % [rel, fixed_size, image.get_size()])
		elif index != 19:
			_check(image.get_size() == Vector2i(280, 280),
				"%s is 280x280 (got %s)" % [rel, image.get_size()])
		else:
			_check(image.get_size() == Vector2i(280, 276),
				"%s keeps its 69px logical height (got %s)" % [rel, image.get_size()])

func _check_sources() -> void:
	var large := Image.load_from_file(Assets.file_path("jvg/Fa/b000/f0000.png"))
	var small := Image.load_from_file(Assets.file_path("jvg/Fa/b001/f0000.png"))
	_check(large != null and large.get_size() == Vector2i(70, 70),
		"original Fa large remains 70x70")
	_check(small != null and small.get_size() == Vector2i(35, 35),
		"original Fa small remains 35x35")
	var fallback_large := GameData._fa_portrait_texture(0, false)
	var fallback_small := GameData._fa_portrait_texture(0, true)
	_check(fallback_large != null and fallback_large.get_size() == Vector2(70, 70),
		"Fa large fallback returns the original frame")
	_check(fallback_small != null and fallback_small.get_size() == Vector2(35, 35),
		"Fa small fallback returns the independent original frame")

func _check_runtime_entries() -> void:
	var large := GameData.portrait_texture(0, GameData.PORTRAIT_FA_LARGE)
	var small := GameData.portrait_texture(0, GameData.PORTRAIT_FA_SMALL)
	var menu := GameData.portrait_texture(0, GameData.PORTRAIT_MENU)
	_check(large != null and large.get_size() == Vector2(280, 280),
		"primary large portrait resolves to 4x")
	_check(small != null and small.get_size() == Vector2(140, 140),
		"primary small portrait resolves to 4x")
	_check(menu != null and menu.get_size() == Vector2(280, 280),
		"menu portrait resolves to 4x")
	_check(GameData.portrait_texture(89, GameData.PORTRAIT_FA_LARGE) != null,
		"last Fa portrait resolves")
	_check(GameData.portrait_texture(30, GameData.PORTRAIT_MENU) != null,
		"last Mu menu portrait resolves")
	_check(GameData.portrait_texture(-1, GameData.PORTRAIT_FA_LARGE) == null,
		"negative portrait id stays empty")
	_check(GameData.mu_frame_texture(211) == menu,
		"Mu frame 211 delegates to HD portrait 0")
	_check(GameData.mu_frame_texture(241).get_size() == Vector2(280, 280),
		"Mu frame 241 delegates to HD portrait 30")
	_check(GameData.mu_frame_texture(242).get_size() == Vector2(30, 30),
		"Mu frames after the portrait range keep their original size")

func _check_menu_layer() -> void:
	var sprites := GameMenuSprites.new()
	sprites.load_sprites()
	_check(sprites.frame_texture(211).get_size() == Vector2(280, 280),
		"menu sprite lookup returns the HD portrait")
	_check(sprites.frame_size(211) == Vector2(70, 70),
		"menu sprite lookup keeps the 70x70 logical rect")
	_check(sprites.frame_size(230) == Vector2(70, 69),
		"menu portrait 19 keeps its original 70x69 rect")
	var weapon_icon := sprites.frame_texture(62)
	var armor_icon := sprites.frame_texture(64)
	var accessory_icon := sprites.frame_texture(66)
	_check(weapon_icon != null and weapon_icon.get_size() == Vector2(216, 216),
		"weapon equipment icon resolves to its 8x asset")
	_check(armor_icon != null and armor_icon.get_size() == Vector2(200, 208),
		"armor equipment icon resolves to its 8x asset")
	_check(accessory_icon != null and accessory_icon.get_size() == Vector2(208, 208),
		"accessory equipment icon resolves to its 8x asset")
	_check(sprites.frame_size(62) == Vector2(27, 27)
		and sprites.frame_size(64) == Vector2(25, 26)
		and sprites.frame_size(66) == Vector2(26, 26),
		"equipment icons keep their original logical rects")
	for frame in [58, 59, 60, 61]:
		var skill_icon := sprites.frame_texture(frame)
		_check(skill_icon != null and skill_icon.get_size() == Vector2(592, 576),
			"skill icon frame %d resolves to its 16x asset" % frame)
		_check(sprites.frame_size(frame) == Vector2(37, 36),
			"skill icon frame %d keeps its original 37x36 rect" % frame)
	var layer = LAYER_SCENE.instantiate()
	add_child(layer)
	layer.add_entry(sprites.frame_texture(211), Rect2(0, 0, 70, 70))
	_check(layer.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR,
		"portrait layer uses linear filtering")
	layer.queue_free()

func _check_dialogue() -> void:
	var record := GameData.warpc(1)
	var entity_id := int(record.get("entity_link", -1))
	_check(entity_id >= 0, "Cao Cao has a linked entity")
	var dialogue := DIALOGUE.instantiate()
	add_child(dialogue)
	var texture: Texture2D = dialogue._portrait_for_entity(entity_id)
	_check(texture != null and texture.get_size() == Vector2(280, 280),
		"dialogue portrait resolves to the 4x asset")
	dialogue.queue_free()
