extends Node
## 视觉核对：门悬停提示文字 + 隐藏物品高光的真实窗口截图。
##
## 用法（需要窗口，不能在 headless 下跑）：
##   SANGUO_HINT_SHOTS=/tmp/map_hint_shots \
##   godot --path game tests/map_hint_visual_probe.tscn
##
## 产出：
##   portal_hint_xiangtao.png   桃源鄉 #5 门悬停（应出现「左慈仙人的小屋」黄字深蓝底框）
##   portal_hint_hidden.png     鼠标移开后（提示必须消失）
##   portal_hint_disabled.png   同图禁用门 #9（flags&1=0，不应出现提示）
##   glint_near_<scene>.png     玩家站在隐藏物品旁（高光亮）
##   glint_far_<scene>.png      玩家离隐藏物品 700px（高光仍亮，旧实现此时会灭）

const MAIN: PackedScene = preload("res://app/main/Main.tscn")
## 5 张含可见 type110 的图，与 tests/map_glint_probe.gd 的抽样一致。
const GLINT_CASES: Array[int] = [2, 52, 69, 107, 134]
const HINT_SCENE := 2
const HINT_PORTAL := 5
const DISABLED_PORTAL := 9

var _output := ""
var _errors := 0
var _main: Node = null


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_output = OS.get_environment("SANGUO_HINT_SHOTS")
	if _output.is_empty():
		# 未指定时落到工程的独立目录，避免写玩家目录；目录内容随后可肉眼核对。
		_output = "/tmp/sanguo_map_hint_shots"
	if DisplayServer.get_name() == "headless":
		push_error("map_hint_visual_probe requires a real window (screenshots)")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SCENE", str(HINT_SCENE))
	OS.set_environment("SANGUO_SAVE_ROOT", _output.path_join("saves"))
	_main = MAIN.instantiate()
	add_child(_main)
	await get_tree().create_timer(0.6).timeout
	_main.set_process(false)
	if _main.fader != null:
		_main.fader.hide()
	await _shoot_hint()
	await _shoot_glints()
	print("MAP_HINT_VISUAL ", "PASS" if _errors == 0 else "FAIL", " errors=", _errors,
		" output=", _output)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)


func _shoot_hint() -> void:
	var map: MapScene = _main.current_map
	if map == null:
		_errors += 1
		push_error("no map mounted for hint shots")
		return
	map.set_process(false)
	map.player.set_entity_visible(true)
	map.player.stop_walk()
	var portal: EntityRoot = map.entities.get(HINT_PORTAL)
	if portal == null:
		_errors += 1
		push_error("portal %d missing" % HINT_PORTAL)
		return
	# 相机对准门，玩家站到门前的可走地板。
	map.camera.global_position = portal.position
	map.camera.reset_smoothing()
	map.player.set_map_position(portal.position + Vector2(-120, 60))
	var hover := _hover_point(map, portal)
	var screen := hover - map.camera.get_screen_center_position() \
		+ map.get_viewport().get_visible_rect().size * 0.5
	_main.game_cursor.set_override_screen(screen)
	map._update_walk_cursor(0.0)
	# 门指针本身（Cur 块 3）必须仍在绘制——提示文字只是额外的一层。
	if _main.game_cursor.block != portal.cursor_id:
		_errors += 1
		push_error("door cursor block mismatch: %d != %d"
			% [_main.game_cursor.block, portal.cursor_id])
	if OS.get_environment("SANGUO_HINT_DEBUG") == "1":
		print("[hint] hover=", hover, " screen=", screen,
			" text='", map._hover_hint_text_current, "'",
			" canvas=", map._hover_hint_label != null and map._hover_hint_label.visible,
			" box=", Rect2(map._hover_hint_label.position, map._hover_hint_label.size) if map._hover_hint_label != null else Rect2(),
			" cursor_block=", _main.game_cursor.block, " cursor_shown=", _main.game_cursor.shown,
			" cursor_visible=", _main.game_cursor.current_state().get("sprite_visible", false),
			" modal=", map.ui_modal_open(), " player=", map.player != null)
	await _frame(3)
	await _shot("portal_hint_xiangtao")
	_text_pixels_present("portal_hint_xiangtao", true, "hint text is drawn (yellow FCOLOR 20)")
	# 移开：提示必须消失。
	_main.game_cursor.set_override_screen(Vector2(20, 20))
	map._update_walk_cursor(0.0)
	await _frame(3)
	await _shot("portal_hint_hidden")
	_text_pixels_present("portal_hint_hidden", false, "hint text disappears when the mouse leaves")
	# 禁用门 #9：hit-test 因 flags&1=0 不成立，提示同样不能出现。
	var disabled: EntityRoot = map.entities.get(DISABLED_PORTAL)
	if disabled != null:
		map.camera.global_position = disabled.position
		map.camera.reset_smoothing()
		map.player.set_map_position(disabled.position + Vector2(-90, 50))
		var point := _hover_point(map, disabled)
		var screen2 := point - map.camera.get_screen_center_position() \
			+ map.get_viewport().get_visible_rect().size * 0.5
		_main.game_cursor.set_override_screen(screen2)
		map._update_walk_cursor(0.0)
		await _frame(3)
		await _shot("portal_hint_disabled")
func _shoot_glints() -> void:
	for scene_id in GLINT_CASES:
		var pickup := _first_visible_pickup(scene_id)
		if pickup < 0:
			continue
		GameState.reset_new_game()
		_main._mount_scene(scene_id, Vector2i(-1, -1), 0)
		await _frame(4)
		var map: MapScene = _main.current_map
		if map == null:
			continue
		map.set_process(false)
		if _main.fader != null:
			_main.fader.hide()
		var entity: EntityRoot = map.entities.get(pickup)
		if entity == null:
			continue
		map.camera.global_position = entity.position
		map.camera.reset_smoothing()
		# 玩家错开 72px，避免角色精灵盖住高光本身（高光要能被看见才谈得上验收）。
		map.player.set_entity_visible(true)
		map.player.set_map_position(entity.position + Vector2(-72, 24))
		entity._process_glint(0.06)
		await _frame(3)
		_check_glint_state(entity, pickup, scene_id, 72.0, "near")
		await _shot("glint_near_%03d" % scene_id)
		# 远离：旧实现（96px 门限）在这里会灭，新实现必须仍亮。
		map.player.set_map_position(entity.position + Vector2(-700, 300))
		entity._process_glint(0.06)
		await _frame(2)
		_check_glint_state(entity, pickup, scene_id, 700.0, "far")
		await _shot("glint_far_%03d" % scene_id)


## 高光必须同时满足：可见标志、在场景树里、贴图非空、当前在视口内。
func _check_glint_state(entity: EntityRoot, pickup: int, scene_id: int,
		distance: float, tag: String) -> void:
	if entity.glint == null:
		_errors += 1
		push_error("no glint node on pickup %d in scene %d" % [pickup, scene_id])
		return
	var ok := entity.glint.visible and entity.glint.is_visible_in_tree() \
		and entity.glint.texture != null
	if not ok:
		_errors += 1
		push_error("glint %s check failed for pickup %d scene %d (visible=%s in_tree=%s)"
			% [tag, pickup, scene_id, entity.glint.visible,
				entity.glint.is_visible_in_tree()])
	print("[glint] scene=", scene_id, " pickup=", pickup, " ", tag,
		" distance=", distance, " visible=", entity.glint.visible,
		" alpha=", entity.glint.modulate.a)


func _first_visible_pickup(scene_id: int) -> int:
	for record in GameData.scene_entities(scene_id):
		if int(record.get("type", 0)) != 110:
			continue
		if (int(record.get("flags", 0)) & 2) != 0:
			return int(record.index)
	return -1


## 提示文字用 FCOLOR 20 纯黄 (255,255,0)；这里直接数画面里的黄色像素，
## 比 "画布 visible=true" 更硬：渲染层没画出来一样会失败。
func _text_pixels_present(shot_name: String, expected: bool, label: String) -> void:
	var path := _output.path_join(shot_name + ".png")
	var image := Image.load_from_file(path)
	if image == null:
		_errors += 1
		push_error("cannot reload screenshot %s" % path)
		return
	image.convert(Image.FORMAT_RGB8)
	var found := 0
	for y in range(0, image.get_height(), 2):
		for x in range(0, image.get_width(), 2):
			var color := image.get_pixel(x, y)
			if color.r > 0.92 and color.g > 0.92 and color.b < 0.28:
				found += 1
	var ok := found > 20 if expected else found <= 20
	if not ok:
		_errors += 1
		push_error("%s: yellow pixels=%d expected=%s" % [label, found, expected])
	print("[assert] ", label, " yellow=", found)


func _hover_point(map: MapScene, entity: EntityRoot) -> Vector2:
	var box := map._entity_box_rect(entity)
	var candidates: Array = [box.get_center()]
	for fy in [0.5, 0.3, 0.7]:
		for fx in [0.5, 0.3, 0.7]:
			candidates.append(box.position + box.size * Vector2(fx, fy))
	for point in candidates:
		if map._cursor_hit_entity(point) == entity:
			return point
	return box.get_center()


func _frame(count: int) -> void:
	for _i in count:
		await get_tree().process_frame


func _shot(name: String) -> void:
	# 等两帧让 queue_redraw 真正落到画面上，再截图。
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _output.path_join(name + ".png")
	var error := image.save_png(path)
	if error != OK:
		_errors += 1
		push_error("screenshot failed: %s (%d)" % [path, error])
	else:
		print("[shot] ", path, " ", image.get_size())
