extends Node
## 全图实体生成核对，刻意检查实际Sprite资源，避免逻辑visible值掩盖多余精灵。
var _rows: Array = []
var _errors: Array[String] = []

func _ready() -> void:
	GameState.reset_new_game()
	var ids: Array = GameData.scenes.keys()
	ids.sort()
	var entities := 0
	var forbidden := 0
	var phantom_visible := 0
	for id in ids:
		var map := (load(MapScene.scene_path_for(int(id))) as PackedScene).instantiate() as MapScene
		add_child(map)
		map.set_process(false)
		# 与enter使用相同实体生成入口；此专项不加载背景/碰撞，单独核对资源选择。
		map._build_entities(Vector2i(-1, -1), 0)
		for entity in map.entities.values():
			entities += 1
			var rec: EntityRecord = entity.record
			if rec.anim_set != 0:
				continue
			forbidden += 1
			var sprite: AnimatedSprite2D = entity.sprite
			var has_frame := sprite.sprite_frames != null and sprite.sprite_frames.has_animation(sprite.animation) and sprite.sprite_frames.get_frame_count(sprite.animation) > 0
			if has_frame and sprite.is_visible_in_tree():
				phantom_visible += 1
			if has_frame or sprite.visible:
				_rows.append({"scene": id, "id": entity.entity_id, "type": rec.type, "d9": rec.anim_set,
					"d51": rec.cha_block, "flags": rec.flags, "loaded_frame": has_frame, "visible_in_tree": sprite.is_visible_in_tree()})
				_errors.append("scene%d entity%d type%d d9=0 loaded or showed a sprite" % [id, entity.entity_id, rec.type])
			entity.set_entity_visible(true)
			if sprite.is_visible_in_tree():
				_errors.append("scene%d entity%d SetVisible exposed a nonvisual entity" % [id, entity.entity_id])
		map.free()
	var output := OS.get_environment("SANGUO_ENTITY_RENDER_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify({"maps": ids.size(), "entities": entities, "no_sprite_records": forbidden,
			"phantom_visible": phantom_visible, "violations": _rows}, "\t") + "\n")
	print("MAP_ENTITY_RENDER ", "PASS" if _errors.is_empty() else "FAIL", " maps=", ids.size(), " entities=", entities,
		" no_sprite_records=", forbidden, " phantom_visible=", phantom_visible, " errors=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)
