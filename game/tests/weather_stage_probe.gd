extends Node
## 共享天气舞台端到端核对：地图与战场装载同一份 WeatherStage.tscn，
## 近景雨层复用 WeatherOverlay 粒子，远景 shader 保留。
##
## 检查：
##   1. 地图 host 挂载在 WeatherStageHost(CanvasLayer 5)，低于预报(7)/HoverHint(8)
##   2. 战场 host 在 BackgroundLayer 之后、Hud 之前
##   3. 暴雨/雷霆 GPU 雨粒子 150/110 颗；其余天气关闭；关闭立即隐藏
##   4. 同天气 apply 幂等；两实例材质隔离
##   5. 六天气层开关、640×480、鼠标 IGNORE、室内/Black 不挂
const MAP_SCENE := preload("res://features/world/map/MapScene.tscn")
const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const STAGE_SCENE := preload("res://features/world/map/weather/WeatherStage.tscn")
const OUTDOOR_SCENE_ID := 2
const INDOOR_SCENE_ID := 3
const SCRIPT_ONLY_SCENE_ID := 1

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	if Weather != null:
		Weather.save_dir = "user://weather_stage_probe"
		Weather.set_fixed_weather(0)
	var map := await _open_map(OUTDOOR_SCENE_ID)
	var stage = map.weather_stage
	_expect("户外地图挂载天气舞台", stage != null)
	if stage == null:
		_finish()
		return
	_expect("地图舞台挂在 CanvasLayer(5)", stage.get_parent() == map.weather_stage_host)
	_expect("地图使用唯一 WeatherStage 场景",
		stage.scene_file_path == "res://features/world/map/weather/WeatherStage.tscn")
	_expect("地图舞台层=5", map.weather_stage_host.layer == 5)
	_expect("舞台低于预报层(7)", map.weather_stage_host.layer < 7)
	_expect("舞台低于 HoverHint(8)", map.weather_stage_host.layer < map.get_node("HoverHint").layer)

	_check_sizes(stage)
	_check_layers(map, stage)
	_check_particles(map, stage)
	_check_mouse(stage)
	_check_idempotent(map, stage)
	await _check_isolation()
	await _check_lifecycle()
	await _check_battle()
	await _check_indoor(INDOOR_SCENE_ID, "室内")
	await _check_indoor(SCRIPT_ONLY_SCENE_ID, "Black/片头")

	_finish()

func _open_map(scene_id: int) -> Node:
	var sub := SubViewport.new()
	sub.size = Vector2i(640, 480)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	var map := MAP_SCENE.instantiate()
	map.scene_id = scene_id
	sub.add_child(map)
	map.set_process(false)
	map.set_process_unhandled_input(false)
	map.enter(Vector2i(-1, -1), 0)
	await get_tree().process_frame
	return map

func _check_sizes(stage) -> void:
	_expect("天空层 640×480", stage.get_node("Sky").size == Vector2(640, 480))
	_expect("Fx 640×480", stage.get_node("Fx").size == Vector2(640, 480))
	_expect("雨粒子生成区沿用 940×560",
		stage.get_node("RainParticles/Particles").process_material.emission_box_extents == Vector3(470, 280, 0.5))

func _check_layers(map: Node, stage) -> void:
	var sky: ColorRect = stage.get_node("Sky")
	var veil: ColorRect = stage.get_node("Fx/Veil")
	var streak: ColorRect = stage.get_node("Fx/Streak")
	var haze: ColorRect = stage.get_node("Fx/Haze")
	var rain: Node2D = stage.get_node("RainParticles")
	var particles: GPUParticles2D = stage.get_node("RainParticles/Particles")

	map.set_ambient_weather(2)
	_expect("暴雨：远景雨幕可见", veil.visible)
	_expect("暴雨：近景 shader 雨丝关闭", not streak.visible)
	_expect("暴雨：GPU 雨粒子可见", rain.visible and particles.emitting)
	_expect("暴雨：150 颗", particles.amount == 150)
	_expect("暴雨：天空层关闭（不压暗）", not sky.visible)
	_expect("暴雨：不加热浪", not haze.visible)

	map.set_ambient_weather(6)
	_expect("雷霆：远景雨幕可见", veil.visible)
	_expect("雷霆：GPU 雨粒子可见", rain.visible and particles.emitting)
	_expect("雷霆：110 颗", particles.amount == 110)
	_expect("雷霆：雨量少于暴雨", particles.amount < 150)

	for weather in [1, 3, 4, 5]:
		map.set_ambient_weather(weather)
		_expect("天气 %d 关闭雨粒子" % weather, not rain.visible and not particles.emitting)
	map.set_ambient_weather(1)
	_expect("烈阳：热浪可见", haze.visible)
	_expect("烈阳：天空层可见", sky.visible)
	map.set_ambient_weather(4)
	_expect("天阴：天空层可见、热浪关闭", sky.visible and not haze.visible)
	map.set_ambient_weather(0)
	_expect("关闭：全部隐藏", not sky.visible and not veil.visible and not haze.visible and not rain.visible)
	_expect("关闭：停止发射", not particles.emitting)

func _check_particles(map: Node, stage) -> void:
	# 雨粒子贴图沿用 5×20，角度 0，scale 1。
	map.set_ambient_weather(2)
	var particles: GPUParticles2D = stage.get_node("RainParticles/Particles")
	var image := particles.texture.get_image()
	_expect("雨粒子贴图 5×20", image.get_size() == Vector2i(5, 20))
	var material: ParticleProcessMaterial = particles.process_material
	_expect("雨粒子 scale=1", is_equal_approx(material.scale_min, 1.0) and is_equal_approx(material.scale_max, 1.0))
	_expect("雨粒子 angle=0", is_equal_approx(material.angle_min, 0.0))
	_expect("雨粒子生成区在屏外缓冲", material.emission_box_extents.x >= 470.0 and material.emission_box_extents.y >= 280.0)
	_expect("雨粒子生命周期来自共享表", is_equal_approx(particles.lifetime, 1.9))
	_expect("雨粒子速度来自共享表",
		is_equal_approx(material.initial_velocity_min, 340.0) and is_equal_approx(material.initial_velocity_max, 520.0))
	_expect("雨粒子向下运动", material.direction.y > 0.9)
	_expect("雨粒子沿用降雨重力", material.gravity == Vector3(-95, 420, 0))
	_expect("雨粒子配置引用实际渲染材质", stage.get_node("RainParticles")._material == material)
	_expect("暴雨粒子不透明度来自共享表", is_equal_approx(material.color.a, 1.0))
	map.set_ambient_weather(0)

func _check_mouse(stage) -> void:
	for path in ["Sky", "Fx", "Fx/Veil", "Fx/Streak", "Fx/Haze"]:
		var control: Control = stage.get_node(path)
		_expect("%s 不拦鼠标" % path, control.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	_expect("粒子节点是 Node2D（不参与 Control 鼠标拦截）",
		stage.get_node("RainParticles/Particles") is Node2D)

func _check_idempotent(map: Node, stage) -> void:
	map.set_ambient_weather(2)
	var particles: GPUParticles2D = stage.get_node("RainParticles/Particles")
	var amount := particles.amount
	var forecast_before := Weather.forecast()
	map.set_ambient_weather(2)
	map.set_ambient_weather(2)
	_expect("同天气 apply 幂等（数量不变）", particles.amount == amount)
	_expect("同天气仍发射", particles.emitting)
	_expect("stage apply 不改变天气时钟", Weather.forecast() == forecast_before)
	# 非降水天气重复 apply 不能把粒子层重新显示出来。
	map.set_ambient_weather(1)
	map.set_ambient_weather(1)
	_expect("非降水天气重复 apply 仍隐藏粒子", not stage.get_node("RainParticles").visible)
	map.set_ambient_weather(0)

## 两个 host 同时存在时，材质/粒子参数互不污染。
func _check_isolation() -> void:
	var host := Node2D.new()
	add_child(host)
	var a = STAGE_SCENE.instantiate()
	var b = STAGE_SCENE.instantiate()
	host.add_child(a)
	host.add_child(b)
	await get_tree().process_frame
	_expect("天空 ShaderMaterial 实例隔离", a.get_node("Sky").material != b.get_node("Sky").material)
	_expect("雨幕 ShaderMaterial 实例隔离", a.get_node("Fx/Veil").material != b.get_node("Fx/Veil").material)
	_expect("ParticleProcessMaterial 实例隔离",
		a.get_node("RainParticles/Particles").process_material
		!= b.get_node("RainParticles/Particles").process_material)
	a.apply(1)
	b.apply(2)
	_expect("一个舞台改天色不影响另一个",
		is_equal_approx(float(a.get_node("Sky").material.get_shader_parameter("opacity")),
			0.13))
	_expect("另一个舞台仍按暴雨配置",
		b.get_node("RainParticles/Particles").amount == 150)
	host.queue_free()
	await get_tree().process_frame

func _check_lifecycle() -> void:
	var host := Node2D.new()
	add_child(host)
	var stage = STAGE_SCENE.instantiate()
	host.add_child(stage)
	stage.apply(6)
	var particles: GPUParticles2D = stage.get_node("RainParticles/Particles")
	host.hide()
	_expect("父宿主隐藏后停止发射", not particles.emitting)
	host.show()
	_expect("父宿主恢复后保留雷霆数量", particles.emitting and particles.amount == 110)
	stage._low_end = true
	stage.apply(6)
	stage.hide()
	stage.show()
	_expect("恢复显示保留低端数量", particles.emitting and particles.amount == 55)
	stage.set_host_active(false)
	stage.apply(2)
	_expect("停用宿主时切天气仍停止发射", not particles.emitting)
	stage.set_host_active(true)
	_expect("恢复宿主读取当前天气配置", particles.emitting and particles.amount == 75)
	stage.apply(99)
	stage.apply(99)
	_expect("未知天气重复应用安全关闭", stage.kind == 0 and not particles.emitting)
	host.queue_free()
	await get_tree().process_frame

## 战场：同一份 stage 场景、树序在 BackgroundLayer 之后/Hud 之前。
func _check_battle() -> void:
	var scene_before := GameState.current_scene
	var battle: Node = BATTLE_SCENE.instantiate()
	add_child(battle)
	await get_tree().process_frame
	GameState.current_scene = INDOOR_SCENE_ID
	battle._setup_weather_stage()
	_expect("室内战场关闭天气舞台", battle.weather_stage == null)
	GameState.current_scene = SCRIPT_ONLY_SCENE_ID
	battle._setup_weather_stage()
	_expect("Black 来源战场关闭天气舞台", battle.weather_stage == null)
	GameState.current_scene = OUTDOOR_SCENE_ID
	# 生产路径在 _setup_battle 末尾创建舞台；探针未打完整战斗，直接走同一入口。
	if battle.weather_stage == null:
		battle._setup_weather_stage()
	battle.show()
	_expect("战场挂载天气舞台", battle.weather_stage != null)
	if battle.weather_stage == null:
		battle.queue_free()
		return
	_expect("战场舞台挂在 WeatherStageHost", battle.weather_stage.get_parent() == battle.weather_stage_host)
	_expect("战场与地图共用同一 WeatherStage 场景",
		battle.weather_stage.scene_file_path == "res://features/world/map/weather/WeatherStage.tscn")
	var children := battle.get_children()
	var stage_index := children.find(battle.weather_stage_host)
	var background_index := children.find(battle.get_node("BackgroundLayer"))
	var hud_index := children.find(battle.get_node("Hud"))
	_expect("战场舞台在 BackgroundLayer 之后", stage_index > background_index)
	_expect("战场舞台在 Hud 之前", stage_index < hud_index)
	_expect("战场天气高于最大站位深度", battle.weather_stage_host.z_index > 640)
	_expect("战场天气低于 HUD", battle.weather_stage_host.z_index < battle.hud_root.z_index)
	Weather.set_fixed_weather(2)
	battle._refresh_weather_visual()
	_expect("战场按当前天气显示暴雨", int(battle.weather_stage.kind) == 2)
	_expect("战场雨粒子 150", battle.weather_stage.get_node("RainParticles/Particles").amount == 150)
	var map := await _open_map(OUTDOOR_SCENE_ID)
	map.battle_ui = battle
	battle.visibility_changed.connect(map._refresh_weather_host_activity)
	map._refresh_weather_host_activity()
	_expect("战斗期间地图天气层停用", not map.weather_stage_host.visible \
		and not map.weather_stage.get_node("RainParticles/Particles").emitting)
	battle.hide()
	_expect("战斗退出后地图天气恢复", map.weather_stage_host.visible \
		and map.weather_stage.get_node("RainParticles/Particles").emitting)
	_expect("战斗退出后战场雨粒子停用", not battle.weather_stage.get_node("RainParticles/Particles").emitting)
	map.queue_free()
	Weather.set_fixed_weather(0)
	GameState.current_scene = scene_before
	battle.queue_free()
	await get_tree().process_frame

func _check_indoor(scene_id: int, label: String) -> void:
	var map := await _open_map(scene_id)
	_expect("%s 不挂天气舞台" % label, map.weather_stage == null)
	map.queue_free()
	await get_tree().process_frame

func _finish() -> void:
	for error in _errors:
		push_error(error)
	print("WEATHER_STAGE ", "PASS" if _errors.is_empty() else "FAIL",
		" checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _expect(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
