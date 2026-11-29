extends Node
## 开窗捕获真实Main地图输入与战斗动作；截图只由显式环境变量开启。
const MAIN: PackedScene = preload("res://app/main/Main.tscn")
var _output := ""
var _lines: PackedStringArray = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	_output = OS.get_environment("SANGUO_ANIMATION_SHOTS")
	if _output.is_empty() or DisplayServer.get_name() == "headless":
		push_error("visual probe requires a window and SANGUO_ANIMATION_SHOTS")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_output)
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_X", "360")
	OS.set_environment("SANGUO_Y", "340")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	var main := MAIN.instantiate()
	add_child(main)
	await get_tree().create_timer(1.0).timeout
	var map: MapScene = main.current_map
	map.set_process(false)
	var hero: EntityRoot = map.player
	map.enable_entity(hero.entity_id)
	var origin := _script_walk_origin(map, hero, hero.position)
	if origin.x < 0:
		push_error("no unobstructed walk corridor in scene 12")
		get_tree().quit(3)
		return
	hero.set_pos(origin.x, origin.y)
	map._update_camera(1.0)
	var inputs := [["move_up"], ["move_up", "move_right"], ["move_right"],
		["move_down", "move_right"], ["move_down"], ["move_down", "move_left"],
		["move_left"], ["move_up", "move_left"]]
	for i in inputs.size():
		hero.set_pos(origin.x, origin.y)
		for action in inputs[i]:
			Input.action_press(action)
		for tick in 3:
			map._handle_player_movement(0.06)
			await get_tree().process_frame
		_lines.append("direction=%d actual=%d animation=%s frame=%d auto=%s texture=%s offset=%s" % [
			i + 1, hero.direction, hero.sprite.animation, hero.sprite.frame, hero.sprite.is_playing(),
			"Cha/%d/dir%d/frame%d" % [hero.cha_block, hero.direction, hero.sprite.frame], hero.sprite.offset])
		await _shot("map_walk_%d" % (i + 1))
		for action in inputs[i]:
			Input.action_release(action)
		map._handle_player_movement(0.06)
		await _shot("map_rest_%d" % (i + 1))
	hero.set_pos(origin.x, origin.y, 3)
	map._update_camera(1.0)
	hero.set_tick(1)
	hero.record.script_wait_ticks = 0
	hero.record.script_tick_count = 0
	map.input_locked = true
	hero.walk_to(origin.x + 64, origin.y)
	for tick in 3:
		map._run_auto_script_tick(false)
		map._handle_player_movement(0.06)
		if not hero.record.busy or hero.sprite.frame != tick + 1:
			push_error("script walk lost its frame under input lock tick=%d state=%s" % [
				tick, [hero.enabled_state, hero.record.busy, hero.sprite.frame,
					hero.position, hero.move_target, hero.record.script_wait_ticks,
					hero.record.script_tick_count, hero.record.walk_step_pixels]])
			get_tree().quit(3)
			return
		_lines.append("script_walk tick=%d frame=%d raw17=%d pos=%s input_locked=%s" % [
			tick + 1, hero.sprite.frame, hero.record.raw[17], hero.position, map.input_locked])
		await _shot("map_script_walk_%d" % (tick + 1))
	hero.walk_to(hero.position.x, hero.position.y + 64)
	map._run_auto_script_tick(false)
	map._handle_player_movement(0.06)
	if hero.sprite.animation != &"walk5" or hero.sprite.frame != 4:
		push_error("script turn did not preserve d17")
		get_tree().quit(4)
		return
	_lines.append("script_turn animation=%s frame=%d raw17=%d pos=%s" % [
		hero.sprite.animation, hero.sprite.frame, hero.record.raw[17], hero.position])
	await _shot("map_script_turn")
	hero.stop_walk()
	map.input_locked = false
	if OS.get_environment("SANGUO_PICKUP_VISUAL") == "1":
		var pickup: EntityRoot = map.entities[903]
		hero.set_pos(pickup.position.x + 50, pickup.position.y)
		await _shot("pickup_before")
		var before := GameState.item_count(8099)
		map.handle_world_click(pickup.record.box.position + Vector2(2, 0))
		_lines.append("pickup903 bag_before=%d bag_after=%d enabled=%s visible=%s" % [before,
			GameState.item_count(8099), pickup.enabled_state, pickup.visible_state])
		if GameState.item_count(8099) != before + 1 or pickup.enabled_state or pickup.visible_state:
			push_error("visual pickup did not grant/disable/hide")
			get_tree().quit(2)
			return
		await get_tree().create_timer(0.2).timeout
		await _shot("pickup_after")
		await get_tree().create_timer(0.8).timeout
	map.hide()
	var battle: BattleScene = main.battle_ui
	battle._setup_battle(101)
	battle.show()
	battle.black_fade.hide()
	battle.active = battle.allies[0]
	battle._refresh_all_ui()
	await _shot("battle_idle")
	var reachable := battle._compute_reachable(battle.active)
	if not reachable.is_empty():
		battle._move_unit_along(battle.active, reachable[reachable.keys()[0]])
		await get_tree().create_timer(0.10).timeout
		await _shot("battle_walk")
		await get_tree().create_timer(0.20).timeout
	battle.active["anim_hold"] = 0.18
	battle._play_attack_anim(battle.active, battle.enemies[0])
	await get_tree().create_timer(0.10).timeout
	await _shot("battle_attack")
	await get_tree().create_timer(0.70).timeout
	await _shot("battle_restored_idle")
	var file := FileAccess.open(_output.path_join("frames.txt"), FileAccess.WRITE)
	file.store_string("\n".join(_lines) + "\n")
	battle._cleanup()
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("ANIMATION_VISUAL PASS shots=", 26 if OS.get_environment("SANGUO_PICKUP_VISUAL") == "1" else 24)
	get_tree().quit()

func _script_walk_origin(map: MapScene, hero: EntityRoot, origin: Vector2) -> Vector2:
	for y in range(maxi(32, int(origin.y) - 160),
			mini(int(map.map_size.y) - 96, int(origin.y) + 160), 16):
		for x in range(maxi(32, int(origin.x) - 160),
				mini(int(map.map_size.x) - 96, int(origin.x) + 160), 16):
			var clear := true
			for offset in range(65):
				if not map.can_walk(Vector2(x + offset, y), hero) \
						or not map.can_walk(Vector2(x + 24, y + offset), hero):
					clear = false
					break
			if clear:
				for dy in range(-24, 25, 8):
					for dx in range(-24, 25, 8):
						if not map.can_walk(Vector2(x + dx, y + dy), hero):
							clear = false
			if clear:
				return Vector2(x, y)
	return Vector2(-1, -1)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(640, 480, Image.INTERPOLATE_LANCZOS)
	image.save_png(_output.path_join(name + ".png"))
