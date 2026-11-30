extends Node

const MAIN := preload("res://app/main/Main.tscn")
const TEST_CELL := Vector2i(10, 15)

var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("battle_board_overlay_video_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	var main := MAIN.instantiate()
	add_child(main)
	await _frames(8)
	main.title_screen.hide()
	main.game_cursor.set_shown(false)
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main battle fixture starts")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.background.hide()
	battle.unit_layer.hide()
	battle.battle_hud.hide()
	battle.hud_root.hide()
	battle.cmd_root.clear()
	battle.popup_panel.hide()
	battle.stage.position = Vector2.ZERO
	var overlay := battle.overlay
	overlay.active_cell = Vector2i(-1, -1)
	overlay.update_markers([], [], [], false)

	for role in [
		["range_cells", 1],
		["reachable", 8],
		["targets", 7],
		["effect_cells", 23],
		["effect_targets", 10],
	]:
		_clear_cells(overlay)
		overlay.set(role[0], [TEST_CELL])
		overlay._cell_sprites.clear()
		overlay.queue_redraw()
		await _frames(3)
		var frame := int(role[1])
		_check(overlay._cell_sprites.has(frame),
			"%s draws original wm15 frame %d" % [role[0], frame])
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(_matches_frame_pixel(overlay, frame),
				"%s renders the original resource pixels" % role[0])

	for role in ["reachable", "targets"]:
		_clear_cells(overlay)
		overlay.set(role, [TEST_CELL])
		overlay.show_hover = true
		overlay.hover = TEST_CELL
		overlay._cell_sprites.clear()
		overlay.queue_redraw()
		await _frames(3)
		_check(overlay._cell_sprites.has(24),
			"hover keeps the wm15 frame 24 border over %s" % role)

	for layers in [
		["range_cells", "targets", 1, 7],
		["effect_cells", "effect_targets", 23, 10],
	]:
		_clear_cells(overlay)
		overlay.set(layers[0], [TEST_CELL])
		overlay.set(layers[1], [TEST_CELL])
		overlay._cell_sprites.clear()
		overlay.queue_redraw()
		await _frames(3)
		_check(not overlay._cell_sprites.has(int(layers[2])) \
			and overlay._cell_sprites.has(int(layers[3])),
			"%s replaces %s on the same cell" % [layers[1], layers[0]])

	_clear_cells(overlay)
	overlay.range_cells = [Vector2i(6, 15)]
	overlay.reachable = [Vector2i(7, 14)]
	overlay.targets = [Vector2i(8, 13)]
	overlay.effect_cells = [Vector2i(9, 12)]
	overlay.effect_targets = [Vector2i(10, 11)]
	overlay.show_hover = true
	overlay.hover = Vector2i(8, 13)
	overlay.queue_redraw()
	await _frames(3)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		_check(image != null and image.save_png(
			save_root.path_join("battle_board_overlay.png")) == OK,
			"original-frame comparison screenshot is saved")
	battle.cancel()
	main.queue_free()
	await _frames(2)
	await Audio.shutdown()
	print("BATTLE_BOARD_OVERLAY_VIDEO %s checks=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "FAIL", _checks, _errors.size()])
	for error in _errors:
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _clear_cells(overlay: BattleBoardOverlay) -> void:
	overlay.range_cells = []
	overlay.reachable = []
	overlay.targets = []
	overlay.effect_cells = []
	overlay.effect_targets = []
	overlay.show_hover = false

func _matches_frame_pixel(overlay: BattleBoardOverlay, frame: int) -> bool:
	var texture: Texture2D = overlay._cell_sprites.get(frame)
	if texture == null:
		return false
	var source := texture.get_image()
	var rendered := get_viewport().get_texture().get_image()
	if source == null or rendered == null:
		return false
	var frame_data: Dictionary = overlay._frames[frame]
	var pixel := Vector2i(54, 28)
	while pixel.x < source.get_width() and source.get_pixelv(pixel).a < 0.99:
		pixel.x += 1
	if pixel.x >= source.get_width():
		return false
	var local := BattleBoardOverlay.cell_to_px(TEST_CELL.x, TEST_CELL.y) \
		+ Vector2(frame_data.x_off, frame_data.y_off) + Vector2(pixel)
	var viewport_position := overlay.get_global_transform_with_canvas() * local
	var image_scale := Vector2(rendered.get_size()) / get_viewport().get_visible_rect().size
	var sample := Vector2i(viewport_position * image_scale)
	var expected := source.get_pixelv(pixel)
	var actual := rendered.get_pixelv(sample)
	return absf(expected.r - actual.r) < 0.04 \
		and absf(expected.g - actual.g) < 0.04 \
		and absf(expected.b - actual.b) < 0.04

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(description)
