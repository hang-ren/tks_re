extends Node
## 真实Main地图前景遮挡截图；位置由原版L1/L2和当前帧偏移找出。
const MAIN: PackedScene = preload("res://app/main/Main.tscn")
var _output := ""

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_output = OS.get_environment("SANGUO_OCCLUSION_SHOTS")
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("visual occlusion probe requires a window and output path")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	main.set_process(false)
	main.fader.hide()
	var old_path := OS.get_environment("SANGUO_OCCLUSION_OLD_SHADER")
	var old_shader: Shader
	if not old_path.is_empty():
		old_shader = Shader.new()
		old_shader.code = FileAccess.get_file_as_string(old_path)
	var rows: Array = []
	for id in [3, 7, 12, 145]:
		main._mount_scene(id, Vector2i(-1, -1), 5)
		var map: MapScene = main.current_map
		map.set_process(false)
		for other in map.entities.values():
			other.set_process(false)
		var hero: EntityRoot = map.player
		# 初始剧情会隐藏#0；此截图夹具明确构造可见主角，不推进剧情。
		hero.set_entity_visible(true)
		hero.stop_walk(5)
		var candidate := _find_case(map, hero)
		if candidate.is_empty():
			push_error("no foreground occlusion case on map%d" % id)
			get_tree().quit(2)
			return
		hero.set_pos(candidate.x, candidate.y, 5)
		hero._update_occlusion()
		map.camera.global_position = hero.global_position
		map.camera.reset_smoothing()
		var material := hero._occlusion_material
		if old_shader != null:
			var previous := ShaderMaterial.new()
			previous.shader = old_shader
			previous.set_shader_parameter("l1_tex", map.l1_texture)
			previous.set_shader_parameter("map_size", map.map_size)
			previous.set_shader_parameter("entity_depth", hero.entity_depth)
			previous.set_shader_parameter("sprite_world", hero.sprite.global_position)
			var tex := hero.sprite.sprite_frames.get_frame_texture(hero.sprite.animation, hero.sprite.frame)
			previous.set_shader_parameter("sprite_size", tex.get_size())
			hero.sprite.material = previous
			await _shot("map%d_before" % id)
			hero.sprite.material = material
			hero._update_occlusion()
		await _shot("map%d_after" % id)
		candidate["scene"] = id
		candidate["depth"] = hero.entity_depth
		candidate["sprite_offset"] = [hero.sprite.offset.x, hero.sprite.offset.y]
		candidate["hero_visible"] = hero.is_visible_in_tree()
		candidate["sprite_visible"] = hero.sprite.is_visible_in_tree()
		candidate["hero_id"] = hero.entity_id
		candidate["hero_block"] = hero.cha_block
		if not hero.sprite.is_visible_in_tree():
			push_error("screenshot would not contain the player")
			get_tree().quit(3)
			return
		print("OCCLUSION_VISUAL scene=", id, " entity=", hero.entity_id, " position=", hero.position,
			" visible=", hero.sprite.is_visible_in_tree(), " depth=", hero.entity_depth)
		rows.append(candidate)
	var file := FileAccess.open(_output.path_join("positions.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(rows, "\t") + "\n")
	main.queue_free()
	await get_tree().process_frame
	print("OCCLUSION_VISUAL PASS maps=4")
	get_tree().quit()

func _find_case(map: MapScene, hero: EntityRoot) -> Dictionary:
	var tex := hero.sprite.sprite_frames.get_frame_texture(hero.sprite.animation, hero.sprite.frame)
	var image := tex.get_image()
	if image.is_compressed():
		image.decompress()
	var l1 := map.l1_texture.get_image()
	var pixels: Array[Vector2i] = []
	for y in range(0, image.get_height(), 3):
		for x in range(0, image.get_width(), 3):
			if image.get_pixel(x, y).a > 0.5:
				pixels.append(Vector2i(x, y))
	var best := {}
	var best_score := 0
	for y in range(120, int(map.map_size.y) - 30, 23):
		for x in range(40, int(map.map_size.x) - 40, 23):
			if map.l2_at(x, y) == 0:
				continue
			var depth := map.debug_depth_at(Vector2i(x, y))
			if depth < 2 or depth > 127:
				continue
			var score := 0
			var drawn := 0
			for pixel in pixels:
				var old := Vector2i(x, y) + pixel
				var at := old + Vector2i(hero.sprite.offset + hero.sprite.position)
				if not Rect2i(Vector2i.ZERO, l1.get_size()).has_point(old) or not Rect2i(Vector2i.ZERO, l1.get_size()).has_point(at):
					continue
				var now_visible := l1.get_pixelv(at).r * 255.0 < depth
				score += int((l1.get_pixelv(old).r * 255.0 < depth) != now_visible)
				drawn += int(now_visible)
			if score > best_score and drawn > pixels.size() / 4:
				best_score = score
				best = {"x": x, "y": y, "differing_samples": score, "opaque_samples": pixels.size(), "visible_samples": drawn}
	return best

func _shot(name: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(640, 480, Image.INTERPOLATE_LANCZOS)
	image.save_png(_output.path_join(name + ".png"))
