extends Node
## 全50个原版隐藏物品的光标/点击命中覆盖，以及真实点击发放/重进持久化。
var _checks := 0
var _failures: Array[String] = []
var _samples := 0
var _click_hits := 0
var _cursor_hits := 0
var _rows: Array = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	GameState.reset_new_game()
	_state_bit_semantics()
	_sprite_pixel_cases()
	var pickups: Array = []
	for record in GameData.entities.values():
		if int(record.get("type", 0)) == 110:
			pickups.append(record)
	pickups.sort_custom(func(a, b): return int(a.index) < int(b.index))
	for record in pickups:
		var map := _mount(int(record.scene))
		var entity: EntityRoot = map.entities[int(record.index)]
		var box: Rect2 = entity.record.box
		var direct := 0
		var expected := 0
		var cursor := 0
		var click := 0
		for yi in 5:
			for xi in 5:
				# 包含原版矩形右/下边界；原版比较为<=。
				var point := box.position + box.size * Vector2(xi / 4.0, yi / 4.0)
				_samples += 1
				expected += 1
				if map._cursor_hits(entity, point):
					direct += 1
				var hovered: EntityRoot = map._cursor_hit_entity(point)
				var clicked: EntityRoot = map.entity_at(point)
				if hovered == entity:
					cursor += 1
				if clicked == entity:
					click += 1
		_cursor_hits += cursor
		_click_hits += click
		_rows.append({"id": entity.entity_id, "scene": record.scene, "box": str(box), "samples": expected, "cursor": cursor, "click": click})
		_expect(direct, 25 if (int(record.flags) & 5) == 5 else 0, "pickup%d original rectangle and flags" % entity.entity_id)
		_expect(click, cursor, "pickup%d cursor/click agree" % entity.entity_id)
		entity.set_entity_enabled(false)
		_expect(map._cursor_hits(entity, box.get_center()), false, "disabled pickup%d cannot intercept" % entity.entity_id)
		map.free()
	# 桃源乡#903固定物品8099，可重复重置存档，点击原始框内靠上点。
	for attempt in 10:
		GameState.reset_new_game()
		var map := _mount(12)
		var entity: EntityRoot = map.entities[903]
		var box := entity.record.box
		map.player.set_pos(entity.position.x + 50, entity.position.y)
		var before := GameState.item_count(8099)
		map.handle_world_click(box.position + Vector2(2, 0))
		_expect(GameState.item_count(8099), before + 1, "real click grants attempt%d" % attempt)
		map.handle_world_click(box.position + Vector2(2, 0))
		_expect(GameState.item_count(8099), before + 1, "repeat click no duplicate attempt%d" % attempt)
		await get_tree().create_timer(0.92).timeout
		map.free()
		map = _mount(12)
		_expect(map.entities[903].enabled_state, false, "pickup remains disabled after reload%d" % attempt)
		_expect(map._cursor_hits(map.entities[903], box.get_center()), false, "reloaded pickup cannot intercept%d" % attempt)
		map.free()
	var output := OS.get_environment("SANGUO_INTERACTION_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify({"rows": _rows, "checks": _checks, "failures": _failures}, "\t") + "\n")
	print("MAP_INTERACTION ", "PASS" if _failures.is_empty() else "FAIL", " pickups=", pickups.size(), " samples=", _samples,
		" cursor_hits=", _cursor_hits, " click_hits=", _click_hits, " checks=", _checks)
	for failure in _failures:
		push_error(failure)
	get_tree().quit(0 if _failures.is_empty() else 1)

## 原版脚本命令的四种状态位语义：
## SetEnabled 只改 bit0，SetVisible 只改 bit1，Enable/Disable 同时改两位。
## 这条回归覆盖 record.flags（光标命中实际读取的字段）和运行时布尔状态必须同步。
func _state_bit_semantics() -> void:
	var map := _mount(12)
	var entity: EntityRoot = map.entities[903]
	var original_flags := int(entity.record.flags)
	var base := original_flags & ~3

	entity.record.flags = base
	entity.enabled_state = false
	entity.visible_state = false
	map.set_entity_enabled_state(903, true)
	_expect(int(entity.record.flags), base | 1, "SetEnabled sets only bit0")
	_expect(entity.enabled_state, true, "SetEnabled runtime enabled")
	_expect(entity.visible_state, false, "SetEnabled preserves visible")

	map.set_entity_visible_state(903, true)
	_expect(int(entity.record.flags), base | 3, "SetVisible sets only bit1")
	_expect(entity.enabled_state, true, "SetVisible preserves enabled")
	_expect(entity.visible_state, true, "SetVisible runtime visible")

	map.disable_entity(903)
	_expect(int(entity.record.flags), base, "Disable clears bit0 and bit1")
	_expect(entity.enabled_state, false, "Disable runtime enabled")
	_expect(entity.visible_state, false, "Disable runtime visible")

	map.enable_entity(903)
	_expect(int(entity.record.flags), base | 3, "Enable sets bit0 and bit1")
	_expect(entity.enabled_state, true, "Enable runtime enabled")
	_expect(entity.visible_state, true, "Enable runtime visible")

	entity.record.flags = original_flags
	entity.enabled_state = (original_flags & 1) != 0
	entity.visible_state = (original_flags & 2) != 0
	map.free()

func _sprite_pixel_cases() -> void:
	var map := _mount(12)
	var entity := map.player
	var frames := SpriteFrames.new()
	for frame in 2:
		var image := Image.create(4, 3, false, Image.FORMAT_RGBA8)
		image.fill(Color.TRANSPARENT)
		image.set_pixel(frame, 1, Color(1, 1, 1, 1.0 / 255.0))
		frames.add_frame(&"default", ImageTexture.create_from_image(image))
	entity.sprite.sprite_frames = frames
	entity.sprite.animation = &"default"
	entity.sprite.offset = Vector2(-7, -11)
	for frame in 2:
		entity.sprite.frame = frame
		for centered in [false, true]:
			entity.sprite.centered = centered
			for flip_h in [false, true]:
				entity.sprite.flip_h = flip_h
				for flip_v in [false, true]:
					entity.sprite.flip_v = flip_v
					for scale_value in [Vector2.ONE, Vector2(1.5, 2)]:
						entity.sprite.scale = scale_value
						for y in range(-1, 4):
							for x in range(-1, 5):
								var local := Vector2(x + 0.5, y + 0.5) + entity.sprite.offset
								if centered:
									local -= Vector2(2, 1.5)
								var point := entity.sprite.to_global(local)
								var tx := 3 - x if flip_h else x
								var ty := 2 - y if flip_v else y
								_expect(map._sprite_pixel_hit(entity, point),
									tx == frame and ty == 1, "sprite alpha frame/transform")
	_expect(map._cursor_alpha_masks.size(), 2, "one alpha mask per immutable frame")
	map.free()

func _mount(id: int) -> MapScene:
	var map := (load(MapScene.scene_path_for(id)) as PackedScene).instantiate() as MapScene
	add_child(map)
	map.enter(Vector2i(-1, -1), 0)
	map.set_process(false)
	for entity in map.entities.values():
		entity.set_process(false)
	return map

func _expect(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_failures.append("%s actual=%s expected=%s" % [label, actual, expected])
