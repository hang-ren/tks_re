extends Node
## 剧情雨（原版 SetWeather(1,on)）走新 shader 舞台的验证。
##
## 原版脚本里 SetWeather 只有 4 处、全是 kind=1（雨），集中在张角那段剧情，
## 并且跨越 ChangeScene(191,...)。这里在 191 号场景上真跑一遍：
##   开雨 -> 舞台应进入暴雨表现（雨幕可见）并截图
##   关雨 -> 应回落到环境天气（默认无天气）
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const STORY_SCENE_ID := 191

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var out_dir := OS.get_environment("SANGUO_REVIEW_DIR")
	if out_dir.is_empty():
		out_dir = "user://weather_review"
	var abs_dir := ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)

	var map := MAP_SCENE.instantiate()
	map.scene_id = STORY_SCENE_ID
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame

	var stage: Node = map.weather_stage
	_expect("剧情场景也挂了天气舞台", stage != null)
	if stage == null:
		_finish(abs_dir)
		return

	# 关掉环境天气，只观察剧情雨本身
	map.set_ambient_weather(0)
	await get_tree().create_timer(0.4).timeout

	var veil: ColorRect = stage.get_node("Fx/Veil")
	var rain: Node2D = stage.get_node("RainParticles")
	var particles: GPUParticles2D = stage.get_node("RainParticles/Particles")

	map.set_weather(1, true)
	await get_tree().create_timer(1.2).timeout
	await RenderingServer.frame_post_draw
	sub.get_texture().get_image().save_png(abs_dir.path_join("story_rain_on.png"))
	_expect("剧情开雨后出现远景雨幕", veil.visible)
	_expect("剧情开雨后出现近景 GPU 雨粒子", rain.visible and particles.emitting)
	_expect("剧情雨表现为暴雨天候", int(stage.kind) == 2)
	_expect("剧情雨近景粒子 150 颗", particles.amount == 150)

	map.set_weather(1, false)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	sub.get_texture().get_image().save_png(abs_dir.path_join("story_rain_off.png"))
	_expect("剧情关雨后雨幕消失", not veil.visible)
	_expect("剧情关雨后回落到无环境天气", int(stage.kind) == 0)

	_finish(abs_dir)

func _finish(abs_dir: String) -> void:
	var file := FileAccess.open(abs_dir.path_join("script_rain.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks": _checks, "failures": _errors}, "\t") + "\n")
	for error in _errors:
		push_error(error)
	print("WEATHER_SCRIPT_RAIN ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
