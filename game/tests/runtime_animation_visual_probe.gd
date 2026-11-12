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
	var origin := hero.position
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
	print("ANIMATION_VISUAL PASS shots=", 22 if OS.get_environment("SANGUO_PICKUP_VISUAL") == "1" else 20)
	get_tree().quit()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(640, 480, Image.INTERPOLATE_LANCZOS)
	image.save_png(_output.path_join(name + ".png"))
