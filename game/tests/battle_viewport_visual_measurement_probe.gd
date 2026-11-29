extends Node

const MAIN := preload("res://app/main/Main.tscn")
const WINDOW_SIZES := [Vector2i(640, 480), Vector2i(1280, 960)]
const SAMPLE_BACKGROUND := Color(0.125, 0.25, 0.375, 1.0)

var _checks := 0
var _errors: Array[String] = []
var _measurements: Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("battle_viewport_visual_measurement_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	main.title_screen.hide()
	main.game_cursor.set_shown(false)
	main.current_map.set_process(false)
	main.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main battle fixture starts")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.background.hide()
	battle.overlay.hide()
	battle.battle_hud.hide()
	battle.hud_root.hide()
	battle.cmd_root.clear()
	battle.popup_panel.hide()
	(battle.get_node("Backdrop") as ColorRect).color = SAMPLE_BACKGROUND
	battle._camera_offset = Vector2.ZERO
	battle._layout_board()
	var unit: Dictionary = battle.allies[0]
	var unit_node := unit["node"] as BattleUnit
	var sprite := unit_node.sprite
	for other: Dictionary in battle.units:
		(other["node"] as CanvasItem).visible = other == unit
	unit_node.hud.hide()
	unit_node.clear_action_visuals()
	unit["anim_kind"] = "idle"
	unit["anim_group"] = 0
	unit["anim_frame"] = 0
	battle._set_unit_frame(unit, true)
	unit_node.position = Vector2(320, 320)
	battle.active = unit
	var texture := sprite.texture
	var source_frame: Dictionary = battle._block_info("Awt", int(unit["block_idle"]))["frames"][0]
	var source_path := "res://assets/jvg/Awt/" + String(source_frame["png"])
	var source := sprite.texture.get_image()
	var source_bounds := source.get_used_rect()
	_check(source_bounds.has_area(), "fixed original character frame contains pixels")

	for window_size: Vector2i in WINDOW_SIZES:
		DisplayServer.window_set_size(window_size)
		await _frames(8)
		_check(battle.stage.scale == Vector2.ONE \
			and unit_node.scale == Vector2.ONE and sprite.scale == Vector2.ONE,
			"stage and same character retain unit logical scale at %s" % window_size)
		_check(sprite.texture == texture \
			and int(unit["anim_frame"]) == 0,
			"same original frame remains selected at %s" % window_size)
		var record := _node_record(battle, unit, source_bounds)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var rendered := get_viewport().get_texture().get_image()
			var image_scale := Vector2(rendered.get_size()) \
				/ get_viewport().get_visible_rect().size
			var source_origin := sprite.get_global_transform_with_canvas().origin
			var expected_bounds := Rect2(
				(source_origin + Vector2(source_bounds.position)) * image_scale,
				Vector2(source_bounds.size) * image_scale)
			var measured_bounds := _rendered_bounds(rendered, expected_bounds)
			var logical_size := Vector2(measured_bounds.size) / image_scale
			record["render_size"] = [rendered.get_width(), rendered.get_height()]
			record["image_scale"] = [image_scale.x, image_scale.y]
			record["measured_bounds"] = _rect_data(measured_bounds)
			record["measured_logical_size"] = [logical_size.x, logical_size.y]
			_check(absf(logical_size.x - source_bounds.size.x) <= 1.0 \
				and absf(logical_size.y - source_bounds.size.y) <= 1.0,
				"rendered same-frame bounds match original logical pixels at %s" % window_size)
			var color_error := _source_color_error(source, rendered, source_origin, image_scale)
			record["normal_max_rgb_error"] = color_error
			_check(color_error < 0.02,
				"opaque original sprite pixels keep their source brightness at %s" % window_size)
			var image_path := save_root.path_join("scale_%dx%d.png" % [
				window_size.x, window_size.y])
			_check(rendered.save_png(image_path) == OK,
				"same-frame window screenshot saves at %s" % window_size)
		_measurements.append(record)

	var map_width_before := battle.map_width
	var map_height_before := battle.map_height
	battle.map_width = 2048
	battle.map_height = 1536
	battle._layout_board()
	_check(battle.stage.scale == Vector2.ONE \
		and sprite.texture == texture,
		"larger battle canvas retains the same source frame and logical scale")
	battle.map_width = map_width_before
	battle.map_height = map_height_before
	battle._layout_board()

	# 原版 0043C734 段的受击反馈不是给底图染色，而是把当前 Awt 帧叠画出来
	# （h<8 时带 (8-h)/2 的抖动偏移），15 tick 后清除。
	# alpha 是 32 级混合度而不是 0..255 字节：0x454d9b `CMP a6,0x0` /
	# 0x454da1 `CMP a6,0x1f` / 0x454dce `MOV AX,0x20; SUB AX,a6` → 混合 = a6/32。
	# 0x443feb 的 `PUSH 0x14` = 20 → 20/32 = 0.625（同函数画结算标题用 0x1c=28/32）。
	battle._flash_unit(unit, Color(1.0, 0.4, 0.35))
	_check(int(unit.get("_hit_flash", 0)) == 15 \
		and unit_node.hit_overlay.visible \
		and unit_node.hit_overlay.texture == sprite.texture \
		and is_equal_approx(unit_node.hit_overlay.modulate.a, 20.0 / 32.0),
		"damage feedback relays the original 15 tick alpha-20/32 hit overlay")
	_check(sprite.modulate == Color.WHITE,
		"hit feedback leaves the base sprite untinted")
	for i in 15:
		battle._tick_hit_flash()
	_check(not unit_node.hit_overlay.visible and not unit.has("_hit_flash"),
		"hit overlay clears itself after the original tick budget")
	await get_tree().create_timer(0.4).timeout
	_check(sprite.modulate.is_equal_approx(Color.WHITE) \
		and unit_node.modulate.is_equal_approx(Color.WHITE) \
		and sprite.material == null,
		"normal base sprite returns to white modulation and default material after damage")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var rendered := get_viewport().get_texture().get_image()
		var image_scale := Vector2(rendered.get_size()) / get_viewport().get_visible_rect().size
		var recovery_error := _source_color_error(source, rendered,
			sprite.get_global_transform_with_canvas().origin, image_scale)
		_check(recovery_error < 0.02, "post-damage rendered source brightness fully recovers")
		_measurements.append({"post_damage_max_rgb_error": recovery_error})

	var file := FileAccess.open(save_root.path_join("visual_measurements.json"), FileAccess.WRITE)
	_check(file != null, "window and sprite measurements open for recording")
	if file != null:
		file.store_string(JSON.stringify({
			"character_id": int(unit.get("id", -1)),
			"character_name": String(unit.get("name", "")),
			"idle_block": int(unit.get("block_idle", -1)),
			"frame_index": 0,
			"source_path": source_path,
			"source_size": [source.get_width(), source.get_height()],
			"source_bounds": _rect_data(source_bounds),
			"measurements": _measurements,
		}, "\t"))
		file.close()
	battle.cancel()
	main.queue_free()
	await _frames(2)
	await Audio.shutdown()
	print("BATTLE_VIEWPORT_VISUAL_MEASUREMENT %s checks=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "FAIL", _checks, _errors.size()])
	for error in _errors:
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _node_record(battle: BattleScene, unit: Dictionary, source_bounds: Rect2i) -> Dictionary:
	var window_size := DisplayServer.window_get_size()
	var viewport_size := get_viewport().get_visible_rect().size
	var node := unit["node"] as BattleUnit
	return {
		"window_size": [window_size.x, window_size.y],
		"viewport_size": [viewport_size.x, viewport_size.y],
		"battle_canvas": [battle.map_width, battle.map_height],
		"camera_offset": [battle._camera_offset.x, battle._camera_offset.y],
		"stage_scale": [battle.stage.scale.x, battle.stage.scale.y],
		"unit_scale": [node.scale.x, node.scale.y],
		"sprite_scale": [node.sprite.scale.x, node.sprite.scale.y],
		"sprite_modulate": [node.sprite.modulate.r, node.sprite.modulate.g,
			node.sprite.modulate.b, node.sprite.modulate.a],
		"source_bounds": _rect_data(source_bounds),
		"stretch_mode": ProjectSettings.get_setting("display/window/stretch/mode"),
		"stretch_aspect": ProjectSettings.get_setting("display/window/stretch/aspect", "keep"),
	}

func _rendered_bounds(image: Image, expected: Rect2) -> Rect2i:
	var scan := Rect2i(expected.grow(2)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var background := image.get_pixel(0, 0)
	var minimum := scan.end
	var maximum := Vector2i(-1, -1)
	for y in range(scan.position.y, scan.end.y):
		for x in range(scan.position.x, scan.end.x):
			var color := image.get_pixel(x, y)
			if absf(color.r - background.r) < 0.005 \
				and absf(color.g - background.g) < 0.005 \
				and absf(color.b - background.b) < 0.005:
				continue
			minimum = Vector2i(mini(minimum.x, x), mini(minimum.y, y))
			maximum = Vector2i(maxi(maximum.x, x), maxi(maximum.y, y))
	return Rect2i(minimum, maximum - minimum + Vector2i.ONE) \
		if maximum.x >= 0 else Rect2i()

func _source_color_error(source: Image, rendered: Image,
		origin: Vector2, image_scale: Vector2) -> float:
	var maximum := 0.0
	var samples := 0
	for y in range(0, source.get_height(), 3):
		for x in range(0, source.get_width(), 3):
			var expected := source.get_pixel(x, y)
			if expected.a < 0.99:
				continue
			var point := Vector2i((origin + Vector2(x + 0.5, y + 0.5)) * image_scale)
			var actual := rendered.get_pixelv(point)
			maximum = maxf(maximum, maxf(absf(expected.r - actual.r),
				maxf(absf(expected.g - actual.g), absf(expected.b - actual.b))))
			samples += 1
	_check(samples > 0, "brightness comparison samples opaque original pixels")
	return maximum

func _rect_data(rect: Rect2i) -> Array:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y]

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(description)
