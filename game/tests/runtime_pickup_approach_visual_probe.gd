extends Node
## Capture real Main clicks approaching original hidden items from portal spawns.

const MAIN: PackedScene = preload("res://app/main/Main.tscn")
const CASES: Array[Vector3i] = [Vector3i(6, 921, 2007), Vector3i(59, 1279, 349),
	Vector3i(119, 908, 4338)]

var _output := ""
var _rows: Array[Dictionary] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_output = OS.get_environment("SANGUO_PICKUP_APPROACH_SHOTS")
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("pickup visual probe requires a window and SANGUO_PICKUP_APPROACH_SHOTS")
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
	for spec in CASES:
		GameState.reset_new_game()
		var portal: Dictionary = GameData.entity(spec.z)
		var spawn := Vector2i(int(portal.target_x), int(portal.target_y))
		main._mount_scene(spec.x, spawn, int(portal.raw[56]))
		var map: MapScene = main.current_map
		map.set_process(false)
		for other in map.entities.values():
			other.set_process(false)
		map.player.set_entity_visible(true)
		map.player.stop_walk()
		var target: EntityRoot = map.entities[spec.y]
		var click_point := target.record.box.get_center()
		var item: int = target.record.pickup_groups()[0].item_min
		var before := GameState.item_count(item)
		map.camera.global_position = map.player.global_position
		map.camera.reset_smoothing()
		await _shot("map%d_before" % spec.x)
		if map.entity_at(click_point) != target or not map.can_walk(map.player.position, map.player):
			_fail("invalid click target or portal spawn")
			return
		map.handle_world_click(click_point)
		var ticks := 0
		while map.move_target_active and ticks < 200:
			map._handle_player_movement(MapScene.ENTITY_TICK_SECONDS)
			ticks += 1
			map.camera.global_position = map.player.global_position
			# Give the real renderer each motion update without running map scripts.
			await get_tree().process_frame
		if not target.pickup_taken or GameState.item_count(item) != before + 1 \
				or map.move_target_active or map.player.manual_moving:
			_fail("map%d did not grant and stop after approach" % spec.x)
			return
		await _shot("map%d_after" % spec.x)
		_rows.append({"scene": spec.x, "entity": spec.y, "portal": spec.z,
			"spawn": [spawn.x, spawn.y], "ticks": ticks,
			"final": [map.player.position.x, map.player.position.y],
			"item": item, "before_count": before, "after_count": GameState.item_count(item),
			"move_active": map.move_target_active, "manual_moving": map.player.manual_moving,
			"target_visible": target.visible_state, "target_enabled": target.enabled_state,
			"player_visible": map.player.sprite.is_visible_in_tree()})
		await get_tree().create_timer(0.92).timeout
	var file := FileAccess.open(_output.path_join("result.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(_rows, "\t") + "\n")
	main.queue_free()
	await get_tree().process_frame
	print("PICKUP_APPROACH_VISUAL PASS cases=", _rows.size(), " shots=", _rows.size() * 2)
	get_tree().quit()


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_output.path_join(label + ".png"))


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(2)
