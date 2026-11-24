extends Node
## 原版406E50独立Python期望 + 真实EntityRoot着色器GPU逐像素验证。
@onready var map: MapScene = $Viewport/Map
@onready var entity: EntityRoot = $Viewport/Map/World/Entities/Entity
@onready var viewport: SubViewport = $Viewport
var _checks := 0
var _errors: Array[String] = []
var _gpu_rows: Array = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	GameState.reset_new_game()
	map.set_process(false)
	map.camera.enabled = false
	entity.set_process(false)
	_depth_cases()
	_full_map_depth()
	if OS.get_environment("SANGUO_OCCLUSION_GPU") == "1":
		if DisplayServer.get_name() == "headless":
			_errors.append("GPU validation requires a window")
		else:
			await _gpu_cases()
	var output := OS.get_environment("SANGUO_OCCLUSION_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify({"checks": _checks, "gpu": _gpu_rows, "errors": _errors}, "\t") + "\n")
	for error in _errors.slice(0, 20):
		push_error(error)
	print("MAP_OCCLUSION ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks, " gpu_cases=", _gpu_rows.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _depth_cases() -> void:
	map.map_size = Vector2(32, 32)
	map.l2_width = 32
	map.l2_height = 32
	map.l2_bytes.resize(1024)
	map.l2_bytes.fill(1)
	entity.record = EntityRecord.from_dict(GameData.entities[0].duplicate(true))
	entity.entity_depth = 7
	entity.record.box = Rect2(10, 10, 9, 7)
	map.l2_bytes[11 * 32 + 11] = 3
	_expect(map.compute_entity_depth(entity), 3, "one-pixel stripe between old three-pixel samples")
	map.l2_bytes.fill(255)
	_expect(map.compute_entity_depth(entity), 1, "255 is sentinel")
	map.l2_bytes.fill(1)
	map.l2_bytes[17 * 32 + 19] = 2
	_expect(map.compute_entity_depth(entity), 1, "exclusive right/bottom edges")
	entity.record.box = Rect2(-2, -2, 5, 5)
	map.l2_bytes[0] = 4
	_expect(map.compute_entity_depth(entity), 4, "clipped top/left")
	entity.record.box = Rect2(29, 29, 5, 5)
	map.l2_bytes[31 * 32 + 31] = 2
	_expect(map.compute_entity_depth(entity), 1, "original excludes clipped final row/column")
	entity.record.box = Rect2(32, 5, 4, 4)
	_expect(map.compute_entity_depth(entity), 7, "fully outside retains d22")
	entity.record.box = Rect2(0, 0, 5, 5)
	entity.record.flags |= 0x4000
	_expect(map.compute_entity_depth(entity), 7, "skip occlusion retains d22")
	entity.record.flags &= ~0x4000
	entity.record.box = Rect2(0, 0, 9, 7)
	entity.set_pos(20, 21)
	_expect(entity.record.box.position, Vector2(16, 18), "SetPos odd extents use integer halves")
	_expect(entity.record.raw.slice(18, 20), [16, 18], "SetPos updates raw box")
	var data: Dictionary = GameData.entities[0].duplicate(true)
	EntityRecord.apply_spawn(data, Vector2i(150, 160), 3)
	var spawned := EntityRecord.from_dict(data)
	_expect(spawned.box.position, Vector2(141, 152), "spawn updates box")
	map._apply_entity_override(entity) # no override is intentionally harmless
	GameState.set_entity_state(0, "x", 80)
	GameState.set_entity_state(0, "y", 90)
	entity.entity_id = 0
	map._apply_entity_override(entity)
	_expect(entity.record.box.position, Vector2(76, 87), "save override updates box")
	GameState.reset_new_game()

func _full_map_depth() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline/original_map_depth_20261112.json"))
	var entities := 0
	var points := 0
	for row in fixture.maps:
		map.scene_id = int(row.scene)
		map.scene_info = GameData.scene(map.scene_id)
		map.map_size = Vector2(map.scene_info.width, map.scene_info.height)
		map._load_collision_layers()
		var records := {}
		for data in GameData.scene_entities(map.scene_id):
			records[int(data.index)] = data
		for expected in row.entities:
			var id := int(expected[0])
			entity.record = EntityRecord.from_dict(records[id])
			entity.entity_depth = entity.record.terrain_depth
			entity.position = Vector2(entity.record.x, entity.record.y)
			_expect(map.compute_entity_depth(entity), int(expected[1]), "map%d entity%d raw box" % [map.scene_id, id])
			entities += 1
		entity.record = EntityRecord.from_dict(GameData.entities[0].duplicate(true))
		map.player = entity
		var index := 0
		for x in range(3, map.l2_width, 37):
			for y in range(3, map.l2_height, 37):
				_expect(map.debug_depth_at(Vector2i(x, y)), int(row.points[index]), "map%d point%d" % [map.scene_id, index])
				index += 1
		points += index
	print("MAP_DEPTH original maps=", fixture.maps.size(), " entities=", entities, " points=", points)
	map.player = null

func _gpu_cases() -> void:
	var data: Dictionary = GameData.entities[0].duplicate(true)
	EntityRecord.apply_spawn(data, Vector2i(50, 55), 1)
	data.raw[26] = 7
	data.raw[27] = -4
	map.map_size = Vector2(128, 128)
	map.l2_width = 128
	map.l2_height = 128
	map.l2_bytes.resize(128 * 128)
	map.l2_bytes.fill(4)
	var l1 := Image.create(128, 128, false, Image.FORMAT_L8)
	var l1_values := [0, 2, 4, 6, 255]
	for y in 128:
		for x in 128:
			l1.set_pixel(x, y, Color(float(l1_values[(x / 5 + y / 7) % 5]) / 255.0, 0, 0))
	map.l1_texture = ImageTexture.create_from_image(l1)
	entity.setup(EntityRecord.from_dict(data), map, map.frame_sequence)
	_expect(entity.sprite.position, Vector2(7, -4), "original d26/d27 rendering offset")
	entity.set_process(false)
	var texture_image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			texture_image.set_pixel(x, y, Color.WHITE if (x + y * 2) % 5 != 0 else Color.TRANSPARENT)
	var frames := SpriteFrames.new()
	frames.add_frame(&"default", ImageTexture.create_from_image(texture_image))
	entity.sprite.sprite_frames = frames
	entity.sprite.animation = &"default"
	entity.sprite.frame = 0
	entity.sprite.show()
	entity.shadow.hide()
	entity.sprite.offset = Vector2(-13, -27)
	var old_shader := OS.get_environment("SANGUO_OCCLUSION_SHADER")
	if not old_shader.is_empty():
		var shader := Shader.new()
		shader.code = FileAccess.get_file_as_string(old_shader)
		entity._occlusion_material.shader = shader
	var cases := ["offset", "centered", "flip", "sprite_scale", "map_transform", "sprite_rotation", "entity_offset", "signed_depth"]
	for label in cases:
		map.transform = Transform2D.IDENTITY
		entity.sprite.transform = Transform2D.IDENTITY
		entity.sprite.centered = label == "centered"
		entity.sprite.offset = Vector2(-13, -27)
		if label == "sprite_scale":
			entity.sprite.scale = Vector2(1.5, 2)
			entity.sprite.position = Vector2(0.125, 0.25)
		if label == "map_transform":
			map.position = Vector2(15.125, 7.25)
			map.scale = Vector2(1.25, 1.5)
		if label == "sprite_rotation":
			entity.sprite.rotation = 0.3
		if label == "entity_offset":
			entity.sprite.position = entity.record.draw_offset
		map.l2_bytes.fill(140 if label == "signed_depth" else 4)
		entity.depth_dirty = true
		entity._update_occlusion()
		entity.sprite.flip_h = label == "flip"
		if not old_shader.is_empty():
			entity._occlusion_material.set_shader_parameter("sprite_world", entity.sprite.global_position)
			entity._occlusion_material.set_shader_parameter("sprite_size", Vector2(16, 16))
		await RenderingServer.frame_post_draw
		var actual := viewport.get_texture().get_image()
		var mismatch := 0
		var visible_pixels := 0
		for y in 128:
			for x in 128:
				var world := Vector2(x + 0.5, y + 0.5)
				var local := entity.sprite.to_local(world) - entity.sprite.offset
				if entity.sprite.centered:
					local += Vector2(8, 8)
				var expected := false
				if local.x >= 0 and local.y >= 0 and local.x < 16 and local.y < 16:
					var tx := floori(local.x)
					if entity.sprite.flip_h:
						tx = 15 - tx
					var sample := map.to_local(world)
					expected = label != "signed_depth" and texture_image.get_pixel(tx, floori(local.y)).a > 0.5 and l1.get_pixel(floori(sample.x), floori(sample.y)).r * 255.0 < 4.0
				var drawn := actual.get_pixel(x, y).a > 0.5
				visible_pixels += int(drawn)
				if drawn != expected:
					mismatch += 1
		_gpu_rows.append({"case": label, "mismatch": mismatch, "visible": visible_pixels})
		_expect(mismatch, 0, "GPU " + label)
		var shot_dir := OS.get_environment("SANGUO_OCCLUSION_SHOTS")
		if not shot_dir.is_empty():
			DirAccess.make_dir_recursive_absolute(shot_dir)
			actual.save_png(shot_dir.path_join(label + ".png"))

	# Identical sprite pixels must render identically with and without depth masking.
	map.transform = Transform2D.IDENTITY
	entity.sprite.transform = Transform2D.IDENTITY
	entity.sprite.centered = false
	entity.sprite.offset = Vector2(-13, -27)
	entity.sprite.flip_h = false
	entity.sprite.modulate = Color(0.8, 0.7, 0.9, 0.75)
	texture_image.fill(Color(0.65, 0.4, 0.2, 0.6))
	frames.set_frame(&"default", 0, ImageTexture.create_from_image(texture_image))
	l1.fill(Color.BLACK)
	map.l1_texture.update(l1)
	map.l2_bytes.fill(1)
	entity.depth_dirty = true
	entity._update_occlusion()
	await RenderingServer.frame_post_draw
	var unmasked := viewport.get_texture().get_image()
	map.l2_bytes.fill(4)
	entity.depth_dirty = true
	entity._update_occlusion()
	await RenderingServer.frame_post_draw
	var masked := viewport.get_texture().get_image()
	var color_mismatches := 0
	for y in 128:
		for x in 128:
			var a := unmasked.get_pixel(x, y)
			var b := masked.get_pixel(x, y)
			if absf(a.r - b.r) > 1.0 / 255.0 or absf(a.g - b.g) > 1.0 / 255.0 \
					or absf(a.b - b.b) > 1.0 / 255.0 or absf(a.a - b.a) > 1.0 / 255.0:
				color_mismatches += 1
	_gpu_rows.append({"case": "color_alpha_modulation", "mismatch": color_mismatches})
	_expect(color_mismatches, 0, "GPU masked sprite color and alpha")

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_errors.append("%s actual=%s expected=%s" % [label, actual, expected])
