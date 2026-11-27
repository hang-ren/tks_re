extends Node
## 天气舞台的端到端核对：走 MapScene 的真实接线，而不是探针自己挂舞台。
##
## 检查：
##   1. 户外地图（2=桃源鄉）进入后应自动挂上 WeatherStage
##   2. 室内地图（3=南華老仙住所）不应挂载天气舞台
##   3. 环境天气 0/1/2 切换时，舞台三层按天候表开关
##   4. 剧情 SetWeather(1,on) 压过环境天气，关闭后回落到环境天气
##   5. 远景天色层真的有视差配置（motion_scale<1、mirroring=视口）
## 并抓 无天气 / 暴雨 / 烈阳 三张 640×480 原生图做视觉对照。
##
## 用法：
##   godot --path game tests/weather_stage_probe.tscn
## 产出：$SANGUO_WEATHER_SHOT_DIR/stage_{none,storm,sun}.png
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const OUTDOOR_SCENE_ID := 2   # 桃源鄉
const INDOOR_SCENE_ID := 3    # 南華老仙住所
const SCRIPT_ONLY_SCENE_ID := 1   # Black：原版南华开场，有场景图但没有户外空间

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var out_dir := OS.get_environment("SANGUO_WEATHER_SHOT_DIR")
	if out_dir.is_empty():
		out_dir = "/tmp/sanguo-lab"
	DirAccess.make_dir_recursive_absolute(out_dir)

	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)

	var map := await _open_map(sub, OUTDOOR_SCENE_ID)
	var stage: Node = map.weather_stage
	_expect_true("户外地图挂载了天气舞台", stage != null)
	if stage == null:
		_finish()
		return

	for spec in [[0, "none"], [1, "sun"], [2, "storm"], [3, "wind"], [4, "overcast"], [5, "moon"], [6, "thunder"]]:
		await _shoot(sub, map, spec[0], out_dir.path_join("stage_%s.png" % spec[1]))

	await _check_layers(stage, map)
	_check_script_override(stage, map)
	await _check_indoor(sub)
	await _check_script_only(sub)

	_finish()

func _open_map(parent: Node, scene_id: int) -> Node:
	var map := MAP_SCENE.instantiate()
	map.scene_id = scene_id
	parent.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame
	return map

func _shoot(sub: SubViewport, map: Node, weather: int, path: String) -> void:
	map.set_ambient_weather(weather)
	# 雨幕靠 TIME 推进，等一会儿让画面里积累足够雨丝。
	await get_tree().create_timer(1.4).timeout
	await RenderingServer.frame_post_draw
	var image := sub.get_texture().get_image()
	image.save_png(path)
	print("saved ", path, " weather=", weather, " size=", image.get_size())

## 层结构：暴雨只有两层雨幕（不压暗），烈阳只有天色层，关闭后全隐。
func _check_layers(stage: Node, map: Node) -> void:
	var sky: ColorRect = stage.get_node("SkyBack/Sky/Rect")
	var veil: ColorRect = stage.get_node("Fx/Veil")
	var streak: ColorRect = stage.get_node("Fx/Streak")

	map.set_ambient_weather(2)
	# 暴雨只留雨滴：天色层整体不参与（2.5D 平面不做全屏压暗）。
	_expect_true("暴雨 天色层不参与（不压暗）", not sky.visible)
	_expect_true("暴雨 远景雨幕可见", veil.visible)
	_expect_true("暴雨 近景雨丝可见", streak.visible)
	var veil_len := float(veil.material.get_shader_parameter("streak_length"))
	var streak_len := float(streak.material.get_shader_parameter("streak_length"))
	_expect_true("近景雨丝长于远景雨幕（%.3f > %.3f）" % [streak_len, veil_len], streak_len > veil_len)
	var veil_cols := float(veil.material.get_shader_parameter("columns"))
	var streak_cols := float(streak.material.get_shader_parameter("columns"))
	_expect_true("远景雨幕比近景更密（%.0f > %.0f 列）" % [veil_cols, streak_cols], veil_cols > streak_cols)

	var layer: ParallaxLayer = stage.get_node("SkyBack/Sky")
	_expect_true("天色层有视差（motion_scale %.2f < 1）" % layer.motion_scale.x, layer.motion_scale.x < 1.0)
	_expect_true("天色层平铺尺寸等于视口 640×480", layer.motion_mirroring == Vector2(640, 480))
	_expect_true("天色层挂在 ParallaxBackground 下", stage.get_node("SkyBack") is ParallaxBackground)

	var haze: ColorRect = stage.get_node("Fx/Haze")
	map.set_ambient_weather(1)
	_expect_true("烈阳 天色层可见", sky.visible)
	_expect_true("烈阳 无雨幕", not veil.visible)
	_expect_true("烈阳 无雨丝", not streak.visible)
	_expect_true("烈阳 开启热浪层", haze.visible)

	# 热浪只属于烈阳，其余天候必须关闭。
	map.set_ambient_weather(4)
	_expect_true("天阴 不加热浪", not haze.visible)
	map.set_ambient_weather(2)
	_expect_true("暴雨 不加热浪", not haze.visible)

	# 天气压在世界内容（含头顶气泡）之上，但必须低于 HoverHint 与光标层，
	# 保证 UI 不被雨丝糊住。
	var hint_layer: CanvasLayer = map.get_node("HoverHint")
	_expect_true("天空层在世界上层（layer>0）", stage.get_node("SkyBack").layer > 0)
	_expect_true("天空层低于 HoverHint", stage.get_node("SkyBack").layer < hint_layer.layer)
	_expect_true("雨幕层在世界上层（layer>0）", stage.get_node("Fx").layer > 0)
	_expect_true("雨幕层低于 HoverHint", stage.get_node("Fx").layer < hint_layer.layer)

	map.set_ambient_weather(0)
	_expect_true("关闭后三层全隐", not sky.visible and not veil.visible and not streak.visible)

	# 视差实测：配置对了不代表真的会位移。把相机推 100px，
	# 天色层(motion_scale 0.1)应该只动约 10px，否则就是"写了 uniform 但没生效"。
	map.set_ambient_weather(3)
	await get_tree().process_frame
	var sky_rect: ColorRect = stage.get_node("SkyBack/Sky/Rect")
	var camera: Camera2D = map.get_node("Camera")
	var before_x := sky_rect.global_position.x
	camera.global_position.x += 100.0
	await get_tree().process_frame
	await get_tree().process_frame
	var shift := sky_rect.global_position.x - before_x
	_expect_true("天色层随相机产生视差位移（实测 %.1fpx / 相机 100px）" % shift,
		absf(shift) > 0.5 and absf(shift) < 30.0)
	map.set_ambient_weather(0)

## 剧情雨压过环境天气，关闭后回落到环境天气。
func _check_script_override(stage: Node, map: Node) -> void:
	var veil: ColorRect = stage.get_node("Fx/Veil")
	map.set_ambient_weather(1)          # 环境=烈阳，本无雨
	map.set_weather(1, true)            # 剧情开雨
	_expect_true("剧情雨压过环境天气（出现雨幕）", veil.visible)
	map.set_weather(1, false)           # 剧情关雨
	_expect_true("剧情雨关闭后回落到环境天气（烈阳无雨）", not veil.visible)
	map.set_ambient_weather(0)

## 室内地图不该挂天气舞台。
func _check_indoor(sub: SubViewport) -> void:
	var indoor := await _open_map(sub, INDOOR_SCENE_ID)
	_expect_true("室内地图不挂载天气舞台", indoor.weather_stage == null)
	indoor.queue_free()
	await get_tree().process_frame

## 片头/过场脚本场景（Black）不该挂天气：实机启动时它会被判成"户外"，
## 天气与预报 UI 会叠在南华开场演出上。
func _check_script_only(sub: SubViewport) -> void:
	var map := await _open_map(sub, SCRIPT_ONLY_SCENE_ID)
	_expect_true("片头脚本场景不挂天气舞台", map.weather_stage == null)
	map.queue_free()
	await get_tree().process_frame

func _expect_true(label: String, value: bool) -> void:
	_checks += 1
	if not value:
		_errors.append(label)

func _finish() -> void:
	for error in _errors:
		push_error(error)
	print("WEATHER_STAGE ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)
