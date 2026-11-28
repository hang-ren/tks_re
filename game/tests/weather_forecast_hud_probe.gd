extends Node
## 预报 UI 的审查探针：位置/四槽/图标与天气对应/hover 文案与平衡表一致/层级。
##
## 文案必须来自 assets/data/weather_balance.json：UI 与战斗数值共用一份表，
## 这里逐条比对，防止"UI 写 +20%、实际算别的"。
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const OUTDOOR_SCENE_ID := 2

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var balance: Dictionary = Assets.load_json("data/weather_balance.json")
	var weathers: Dictionary = balance.get("weathers", {})
	_expect("平衡表可读且有 6 种天候", weathers.size() == 6)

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
	map.scene_id = OUTDOOR_SCENE_ID
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame

	var hud: Node = map.weather_hud
	_expect("户外地图挂载了预报 UI", hud != null)
	if hud == null:
		_finish(abs_dir)
		return

	# 固定一份预报，避免依赖真实时钟的随机结果。
	hud.refresh_forecast([1, 2, 3, 4])
	var bar: Control = hud.get_node("Bar")
	var icon: ColorRect = hud.get_node("Bar/Icon")
	var hour: Label = hud.get_node("Bar/Hour")
	_expect("只保留一个天气图标", bar.get_child_count() == 3)
	_expect("图标下显示游戏时辰", hour.text == Weather.current_shichen()
		and hour.position.y >= icon.position.y + icon.size.y)
	var rect := Rect2(bar.global_position, bar.size)
	_expect("当前天气在左下安全区", rect.position.x >= 0.0 and rect.position.y > 240.0
		and rect.end.x <= 640.0 and rect.end.y <= 480.0)
	_expect("后三项预报没有悬停内容", hud.tooltip_text_for(1).is_empty()
		and hud.tooltip_text_for(2).is_empty() and hud.tooltip_text_for(3).is_empty())
	for weather in range(1, 7):
		hud.refresh_forecast([weather])
		var spec: Dictionary = weathers.get(str(weather), {})
		_expect("天气 %d 图标可见" % weather, icon.visible)
		var material: ShaderMaterial = icon.material
		_expect("天气 %d 图标与平衡表一致" % weather,
			int(material.get_shader_parameter("kind")) == int(spec.get("icon", -1)))
		var expected := "%s\n%s" % [String(spec.get("name", "")), String(spec.get("summary", ""))]
		_expect("天气 %d 悬停文案与数值表一致" % weather, hud.tooltip_text_for(0) == expected)
		if DisplayServer.get_name() != "headless":
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			sub.get_texture().get_image().save_png(abs_dir.path_join("current_weather_%d.png" % weather))

	# 层级：预报 UI 在天气舞台之上（否则下雨会把它糊住），低于 HoverHint。
	var stage: Node = map.weather_stage
	var hint: CanvasLayer = map.get_node("HoverHint")
	_expect("预报 UI 层级高于天气舞台宿主", hud.layer > map.weather_stage_host.layer)
	_expect("预报 UI 层级低于 HoverHint", hud.layer < hint.layer)

	hud.refresh_forecast([1])
	hud._show_tooltip()
	_expect("悬停说明在图标上方", hud.get_node("Tooltip").visible
		and hud.get_node("Tooltip").position.y < bar.position.y)
	hud._hide_tooltip()
	hud.refresh_forecast([0])
	_expect("无天气时隐藏图标", not bar.visible)
	sub.queue_free()
	await get_tree().process_frame
	_finish(abs_dir)

func _finish(abs_dir: String) -> void:
	var report := {"checks": _checks, "failures": _errors}
	var file := FileAccess.open(abs_dir.path_join("forecast_hud.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	for error in _errors:
		push_error(error)
	print("WEATHER_HUD ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
