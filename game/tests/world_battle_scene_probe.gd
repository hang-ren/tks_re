extends Node
## 战斗/地图场景迁移的呈现契约：真实工程内实例化 PackedScene，按组比对旧版属性摘要。
## 用法：Godot --headless --path game tests/world_battle_scene_probe.tscn
## SANGUO_WORLD_EXPECT 覆盖基线，OUTPUT 导出完整属性，SHOT 在开窗模式保存物品弹窗。

const BATTLE_SCENE: PackedScene = preload("res://features/battle/BattleScene.tscn")
const MAP_SCENE: PackedScene = preload("res://features/world/map/scenes/map_006.tscn")
const DEFAULT_EXPECT := "res://tests/baseline/scene_world_battle_20261127.json"
const FIXED_SEED := 20261112
const WEATHER_PROPERTIES := [
	"position", "amount", "lifetime", "preprocess", "emitting", "local_coords", "texture", "z_index",
]
const WEATHER_MATERIAL_PROPERTIES := [
	"emission_shape", "emission_box_extents", "particle_flag_align_y", "direction", "spread",
	"initial_velocity_min", "initial_velocity_max", "gravity", "scale_min", "scale_max",
	"angle_min", "angle_max", "color",
]
const AMBIENT_PROPERTIES := [
	"position", "amount", "lifetime", "preprocess", "emission_shape", "emission_rect_extents",
	"direction", "spread", "gravity", "initial_velocity_min", "initial_velocity_max",
	"scale_amount_min", "scale_amount_max", "color", "texture",
]

var _result: Dictionary = {}
var _battle: BattleScene

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	# 天气系统是后加的环境层：这份基线的用途是核对"原版战斗行为"，
	# 必须把环境天气钉成「无」，否则时钟的随机天候会让基线时红时绿。
	if Weather != null:
		Weather.set_fixed_weather(0)
	seed(FIXED_SEED)
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	_battle.show()
	_battle._rng.reseed(FIXED_SEED)
	OS.set_environment("SANGUO_BATTLE_COUNT", "18")
	_battle._setup_battle(101)
	OS.unset_environment("SANGUO_BATTLE_COUNT")
	_battle.active = _battle.allies[0]
	_battle._state = "menu"
	_battle._refresh_all_ui()
	_battle.allies[0]["status"] = 5
	_battle._refresh_unit_huds()
	await get_tree().process_frame
	await get_tree().process_frame
	_result["background"] = _view(_battle.background)
	_result["hud"] = _leaves(_battle.battle_hud, ["DefaultLabelMetrics"])
	var command: Node = _battle.cmd_root
	var panels: Array = []
	for node in _collect(command):
		if node is Panel and node.visible:
			panels.append(_view(node))
	var buttons: Array = []
	for node in _collect(command):
		if node is Button:
			buttons.append(_view(node))
	_result["command"] = {"panels": panels, "buttons": buttons}
	var unit_huds: Array = []
	for unit in _battle.units:
		unit_huds.append(_leaves(unit["hud"]["root"]))
	_result["unit_huds"] = unit_huds
	_battle.active["skills"] = [61, 94, 99, 121, 270, 277, 315, 333]
	_battle._open_skill_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	_result["skill_popup"] = _leaves(_battle.popup_panel)
	_battle._on_item_pressed()
	await get_tree().process_frame
	await get_tree().process_frame
	_result["item_popup"] = _leaves(_battle.popup_panel)
	if not OS.get_environment("SANGUO_WORLD_SHOT").is_empty():
		_battle.set_process(false)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := OS.get_environment("SANGUO_WORLD_SHOT")
		if image == null or image.save_png(path) != OK:
			_fail("cannot capture " + path)
			return
	_battle.result_root._place_title(12)
	_result["result_title"] = _leaves(_battle.result_root.title_row)
	_result["stage"] = {
		"position": str(_battle.stage.position),
		"scale": str(_battle.stage.scale),
		"units": str(_battle.active["cell"]),
		"foot": str(_battle.active["node"].get_global_transform().origin),
	}
	_battle._popup(_battle.active, "123", Color(0.2, 0.3, 0.4))
	for child in _battle.hud_root.get_children():
		if child is Label:
			_result["float_text"] = _view(child)
	_battle._show_intro()
	for child in _battle.get_children():
		if child is Control and child.z_index == 960 and child != _battle.popup_panel:
			_result["intro"] = _leaves(child)
	var map: MapScene = MAP_SCENE.instantiate()
	add_child(map)
	map.set_process(false)
	map.enter(Vector2i(-1, -1), 0)
	map.set_weather(1, true)
	var particles: Node = map.ambient_layer.get_child(0)
	_result["ambient"] = _props(particles, AMBIENT_PROPERTIES)
	var weather: Node = map.weather_overlay.get_child(0)
	_result["weather"] = _props(weather, WEATHER_PROPERTIES)
	_result["weather_material"] = _props(weather.process_material, WEATHER_MATERIAL_PROPERTIES)
	for kind in [2, 3, 0, 1]:
		map.set_weather(kind, kind > 0)
		_result["weather_%d" % kind] = _props(weather, WEATHER_PROPERTIES)
		_result["weather_material_%d" % kind] = _props(weather.process_material, WEATHER_MATERIAL_PROPERTIES)
	map._setup_ambient()
	_result["ambient_reconfigured"] = _props(map.ambient_layer.get_child(0), [
		"amount", "lifetime", "preprocess", "emission_shape", "direction", "spread", "gravity", "color",
	])
	# 让 intro 的既有协程与补间自然收尾，避免验收宿主退出时留下函数状态。
	await get_tree().create_timer(1.1).timeout
	_finish()

func _finish() -> void:
	var groups: Dictionary = {}
	for key in _result:
		groups[key] = JSON.stringify(_result[key], "", true, true).sha256_text()
	var report := {
		"case": "battle_101_map_006",
		"seed": FIXED_SEED,
		"leaf_properties": _leaf_count(_result),
		"groups": groups,
	}
	var output_path := OS.get_environment("SANGUO_WORLD_OUTPUT")
	if not output_path.is_empty():
		var output := FileAccess.open(output_path, FileAccess.WRITE)
		if output == null:
			_fail("cannot write " + output_path)
			return
		var detailed := report.duplicate()
		detailed["snapshots"] = _result
		output.store_string(JSON.stringify(detailed, "\t", true, true) + "\n")
	var expected_path := OS.get_environment("SANGUO_WORLD_EXPECT")
	if expected_path.is_empty():
		expected_path = DEFAULT_EXPECT
	if not FileAccess.file_exists(expected_path):
		_fail("missing baseline " + expected_path)
		return
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(expected_path))
	if not expected is Dictionary or not expected.get("groups") is Dictionary:
		_fail("invalid baseline " + expected_path)
		return
	var differences: Array[String] = []
	var expected_groups: Dictionary = expected["groups"]
	for key in groups:
		if groups[key] != expected_groups.get(key):
			differences.append(String(key))
	for key in expected_groups:
		if not groups.has(key):
			differences.append("missing:" + String(key))
	if report["leaf_properties"] != expected.get("leaf_properties"):
		differences.append("leaf_properties")
	if not differences.is_empty():
		_fail("baseline groups differ: " + ", ".join(differences))
		return
	print("WORLD_BATTLE_SCENE groups=%d properties=%d failures=0" % [groups.size(), report["leaf_properties"]])
	print("WORLD_BATTLE_SCENE PASS")
	for child in Audio.get_children():
		if child is AudioStreamPlayer:
			child.stop()
	Audio.set("_sfx_playback", null)
	await get_tree().create_timer(0.1).timeout
	get_tree().quit()

func _leaf_count(value: Variant) -> int:
	var count := 0
	if value is Dictionary:
		for child in value.values():
			count += _leaf_count(child)
	elif value is Array:
		for child in value:
			count += _leaf_count(child)
	else:
		count = 1
	return count

func _fail(message: String) -> void:
	push_error("WORLD_BATTLE_SCENE " + message)
	get_tree().quit(1)

func _props(object: Object, names: Array) -> Dictionary:
	var values: Dictionary = {}
	for name in names:
		var value: Variant = object.get(name)
		if value is Texture2D:
			values[name] = {
				"size": str(value.get_size()),
				"hash": value.get_image().get_data().hex_encode().sha256_text(),
			}
		else:
			values[name] = str(value)
	return values

func _view(node: Node) -> Dictionary:
	var values: Dictionary = {"class": node.get_class()}
	if node is CanvasItem:
		values.merge(_props(node, ["visible", "modulate", "z_index", "texture_filter"]))
	if node is Control:
		values.merge(_props(node, [
			"position", "size", "custom_minimum_size", "mouse_filter", "size_flags_horizontal",
			"size_flags_vertical",
		]))
	elif node is Node2D:
		values.merge(_props(node, ["position", "scale"]))
	if node is Label:
		values.merge(_props(node, ["text", "horizontal_alignment", "vertical_alignment"]))
		values["font_size"] = node.get_theme_font_size("font_size")
		values["font_color"] = str(node.get_theme_color("font_color"))
		values["font_outline_color"] = str(node.get_theme_color("font_outline_color"))
		values["outline_size"] = node.get_theme_constant("outline_size")
	elif node is Button:
		values.merge(_props(node, ["text", "disabled", "tooltip_text", "focus_mode"]))
		values["font_size"] = node.get_theme_font_size("font_size")
		for prop in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
			values[prop] = str(node.get_theme_color(prop))
		for style in ["normal", "hover", "pressed", "disabled", "focus"]:
			values[style] = _style(node.get_theme_stylebox(style))
	elif node is TextureRect or node is Sprite2D:
		values.merge(_props(node, ["texture"]))
		if node is TextureRect:
			values.merge(_props(node, ["expand_mode", "stretch_mode"]))
	elif node is ColorRect:
		values.merge(_props(node, ["color"]))
	elif node is Panel:
		values["panel"] = _style(node.get_theme_stylebox("panel"))
	return values

func _style(style: StyleBox) -> Dictionary:
	var props: Array = [
		"content_margin_left", "content_margin_top", "content_margin_right", "content_margin_bottom",
	]
	if style is StyleBoxFlat:
		props.append_array([
			"bg_color", "border_width_left", "border_width_top", "border_width_right",
			"border_width_bottom", "border_color", "corner_radius_top_left", "corner_radius_top_right",
			"corner_radius_bottom_left", "corner_radius_bottom_right", "shadow_color", "shadow_size",
		])
	return _props(style, props)

func _collect(node: Node) -> Array:
	var nodes: Array = []
	for child in node.get_children():
		nodes.append(child)
		nodes.append_array(_collect(child))
	return nodes

func _leaves(node: Node, excluded: Array = []) -> Array:
	var values: Array = []
	if node is Panel:
		values.append(_view(node))
	for child in _collect(node):
		if String(child.name) in excluded:
			continue
		if child is Label and child.name == "Marker" and not child.visible:
			continue
		if child is Label or child is TextureRect or child is ColorRect or child is Button or child is Panel:
			values.append(_view(child))
	return values
