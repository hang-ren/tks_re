extends Node
## 11.2 截图交付：独立验收目录保存大地图/室外城镇/战场/室内的无天气与六天气。
## 不写 docs/weather_review 基线；输出目录 user://weather_acceptance。
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const DIALOGUE_SCENE := preload("res://features/ui/DialogueBox.tscn")
const CASES := [[0, "none"], [1, "sun"], [2, "storm"], [3, "wind"], [4, "overcast"], [5, "moon"], [6, "thunder"]]

var _dir := ""
var _shots := 0
var _errors: Array[String] = []

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var output_dir := OS.get_environment("SANGUO_WEATHER_ACCEPTANCE_DIR")
	_dir = ProjectSettings.globalize_path("user://weather_acceptance" if output_dir.is_empty() else output_dir)
	DirAccess.make_dir_recursive_absolute(_dir)
	if Weather != null:
		Weather.save_dir = "user://weather_acceptance_clock"
		Weather.set_fixed_weather(0)

	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)

	for scene: Array in [[0, "world0"], [2, "map2"], [19, "street19"]]:
		await _shoot_map(sub, int(scene[0]), str(scene[1]))
	await _shoot_map(sub, 3, "indoor3")
	await _shoot_battle(sub)

	Weather.set_fixed_weather(0)
	for error in _errors:
		push_error(error)
	print("WEATHER_SHOTS ", "PASS" if _errors.is_empty() else "FAIL",
		" shots=", _shots, " failures=", _errors.size(), " dir=", _dir)
	get_tree().quit(0 if _errors.is_empty() else 1)

func _shoot_map(sub: SubViewport, scene_id: int, prefix: String) -> void:
	var map := MAP_SCENE.instantiate()
	map.scene_id = scene_id
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame
	var cases: Array = [[0, "none"]] if scene_id == 3 else CASES
	for spec: Array in cases:
		var weather := int(spec[0])
		if weather > 0:
			Weather.set_fixed_weather(-1)
			Weather.force_weather(weather)
		else:
			Weather.set_fixed_weather(0)
		if map.weather_hud != null:
			map.weather_hud.visible = weather > 0
			if weather > 0 and int(map.weather_hud._slots[0].get_meta("weather")) != weather:
				_errors.append("%s 当前预报与截图天气不一致" % prefix)
		await _capture(sub, prefix + "_" + str(spec[1]))
		if scene_id == 2 and weather == 2:
			await _check_particle_pixels(sub, map.weather_stage)
			await _shoot_dialogue(sub, map)
	if scene_id == 3 and (map.weather_stage != null or map.weather_hud != null):
		_errors.append("室内截图出现天气舞台或预报")
	map.queue_free()
	await get_tree().process_frame

func _shoot_dialogue(sub: SubViewport, map: Node) -> void:
	var ui := CanvasLayer.new()
	ui.layer = 10
	sub.add_child(ui)
	var dialogue := DIALOGUE_SCENE.instantiate()
	ui.add_child(dialogue)
	dialogue.show_line("南華老仙", "雨势渐急，且看天候变化。")
	dialogue._text_label.visible_characters = -1
	if ui.layer <= map.weather_stage_host.layer:
		_errors.append("对白层级未高于天气")
	await _capture(sub, "map2_storm_dialogue")
	ui.queue_free()
	await get_tree().process_frame

func _shoot_battle(sub: SubViewport) -> void:
	GameState.reset_new_game()
	GameState.current_scene = 2
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var battle: Node = BATTLE_SCENE.instantiate()
	sub.add_child(battle)
	battle.show()
	battle._setup_battle(101)
	battle.active = battle.allies[0]
	battle._focus_camera_on(battle.active)
	battle._state = "menu"
	battle.set_process(false)
	battle._refresh_all_ui()
	battle._open_action_menu(battle.active)
	if battle.cmd_root.z_index <= battle.weather_stage_host.z_index:
		_errors.append("战斗命令菜单层级未高于天气")
	await get_tree().process_frame
	for spec: Array in CASES:
		Weather.set_fixed_weather(int(spec[0]))
		battle._refresh_weather_visual()
		await _capture(sub, "battle_" + str(spec[1]))
	Weather.set_fixed_weather(0)
	battle.queue_free()
	await get_tree().process_frame

func _capture(sub: SubViewport, name: String) -> void:
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var image := sub.get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != Vector2i(640, 480):
		_errors.append("%s 截图尺寸或内容无效" % name)
		return
	var error := image.save_png(_dir.path_join(name + ".png"))
	if error != OK:
		_errors.append("%s 截图保存失败 %d" % [name, error])
		return
	_shots += 1
	print("shot ", name, " ", image.get_size(), " draw=",
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func _check_particle_pixels(sub: SubViewport, stage: Node) -> void:
	var veil: ColorRect = stage.get_node("Fx/Veil")
	var rain: Node2D = stage.get_node("RainParticles")
	veil.hide()
	await RenderingServer.frame_post_draw
	var with_rain := sub.get_texture().get_image()
	rain.hide()
	await RenderingServer.frame_post_draw
	var without_rain := sub.get_texture().get_image()
	var changed := 0
	# 桃源乡静态地面区域，避开人物与预报 HUD。
	for y in range(250, 350):
		for x in range(350, 480):
			if not with_rain.get_pixel(x, y).is_equal_approx(without_rain.get_pixel(x, y)):
				changed += 1
	if changed == 0:
		_errors.append("GPU 雨粒子独立上屏像素为空")
	print("particle_only_pixels=", changed)
	veil.show()
	stage.apply(2)
