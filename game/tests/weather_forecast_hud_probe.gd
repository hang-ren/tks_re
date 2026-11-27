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
	# 等滑入动画落位后再量边界，避免把过渡帧当成最终布局。
	await get_tree().create_timer(0.4).timeout

	var slots: Array = []
	for i in 4:
		slots.append(hud.get_node("Bar/Slot%d" % i))
	_expect("四个槽位齐全", slots.size() == 4)

	for i in 4:
		var slot: Control = slots[i]
		var weather := int(slot.get_meta("weather", 0))
		_expect("槽 %d 记录了天气 %d" % [i, 1 + i], weather == 1 + i)
		var spec: Dictionary = weathers.get(str(weather), {})
		var icon: ColorRect = slot.get_node("Icon")
		_expect("槽 %d 图标可见" % i, icon.visible)
		var material: ShaderMaterial = icon.material
		_expect("槽 %d 图标 kind=%d 与平衡表一致" % [i, int(spec.get("icon", -1))],
			int(material.get_shader_parameter("kind")) == int(spec.get("icon", -1)))
		# 文案：名称 + 摘要，必须与平衡表逐字一致。
		var expected := "%s\n%s" % [String(spec.get("name", "")), String(spec.get("summary", ""))]
		_expect("槽 %d hover 文案与平衡表一致" % i, hud.tooltip_text_for(i) == expected)
		# 位置：必须落在 640×480 内且留边。
		var rect := Rect2(slot.global_position, slot.size)
		_expect("槽 %d 在左下角安全区内" % i,
			rect.position.x >= 0.0 and rect.position.y >= 0.0
			and rect.end.x <= 640.0 and rect.end.y <= 480.0)
		_expect("槽 %d 位于画面下半部" % i, rect.position.y > 240.0)

	# 层级：预报 UI 在天气舞台之上（否则下雨会把它糊住），低于 HoverHint。
	var stage: Node = map.weather_stage
	var hint: CanvasLayer = map.get_node("HoverHint")
	_expect("预报 UI 层级高于天气舞台宿主", hud.layer > map.weather_stage_host.layer)
	_expect("预报 UI 层级低于 HoverHint", hud.layer < hint.layer)

	# 当前时辰应比预告更亮（dim 参数更小）。
	var dim0 := float(slots[0].get_node("Icon").material.get_shader_parameter("dim"))
	var dim3 := float(slots[3].get_node("Icon").material.get_shader_parameter("dim"))
	_expect("当前时辰比第 4 格更亮", dim0 < dim3)

	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	sub.get_texture().get_image().save_png(abs_dir.path_join("forecast_hud.png"))
	print("saved forecast_hud.png")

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
