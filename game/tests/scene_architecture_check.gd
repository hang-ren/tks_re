extends Node
## 全工程场景结构守卫：实际编译脚本、实例化场景，并拒绝脚本直接构造 Node。
## 必须以真实工程场景启动，保留 autoload、主题和导入资源上下文。

const MAIN_PATH := "res://app/main/Main.tscn"
const SOURCE_ROOTS := ["res://app", "res://core", "res://features"]
const UI_ORDER := [
	"Dialogue", "FloatText", "GameMenu", "ShopUI", "Battle",
	"Minigame", "Title", "Fader", "Ending",
]

var _errors: Array[String] = []
var _scripts: Dictionary = {}
var _globals: Dictionary = {}
var _data_constructors := 0
var _scene_nodes := 0


func _ready() -> void:
	for entry in ProjectSettings.get_global_class_list():
		_globals[String(entry["class"])] = String(entry["path"])
	var files: Array[String] = []
	for root in SOURCE_ROOTS:
		_collect(root, files)
	files.sort()
	for path in files:
		if path.ends_with(".gd"):
			var script := load(path) as GDScript
			if script == null or not script.can_instantiate():
				_fail("cannot compile " + path)
			else:
				_scripts[path] = script
	if not _errors.is_empty():
		_finish(0)
		return
	for path in _scripts:
		_check_constructors(path, _scripts[path])
	var scenes := 0
	for path in files:
		if not path.ends_with(".tscn"):
			continue
		scenes += 1
		var packed := load(path) as PackedScene
		if packed == null or not packed.can_instantiate():
			_fail("cannot load scene " + path)
			continue
		var instance := packed.instantiate()
		if instance == null:
			_fail("cannot instantiate scene " + path)
			continue
		_check_node_scripts(instance, path)
		instance.free()
	_check_composition()
	_finish(scenes)


func _collect(directory: String, files: Array[String]) -> void:
	for name in DirAccess.get_files_at(directory):
		if name.ends_with(".gd") or name.ends_with(".tscn"):
			files.append(directory.path_join(name))
	for name in DirAccess.get_directories_at(directory):
		_collect(directory.path_join(name), files)


func _check_constructors(path: String, script: GDScript) -> void:
	var constructors := RegEx.create_from_string("\\b([A-Za-z_][A-Za-z_0-9]*)\\s*\\.\\s*new\\s*\\(")
	var script_constructor := RegEx.create_from_string("\\)\\s*\\.\\s*new\\s*\\(")
	var constants := script.get_script_constant_map()
	var lines := FileAccess.get_file_as_string(path).split("\n")
	for index in lines.size():
		# 注释中的旧实现示例不属于运行时构造。
		var code := String(lines[index]).get_slice("#", 0)
		if script_constructor.search(code) != null:
			_fail("%s:%d: chained script constructor; use a PackedScene" % [path, index + 1])
		for match_result in constructors.search_all(code):
			var symbol := match_result.get_string(1)
			var base_type := ""
			if ClassDB.class_exists(symbol):
				base_type = symbol
			elif _globals.has(symbol):
				var target: GDScript = _scripts.get(_globals[symbol])
				if target != null:
					base_type = target.get_instance_base_type()
			elif constants.get(symbol) is Script:
				base_type = (constants[symbol] as Script).get_instance_base_type()
			if base_type.is_empty():
				_fail("%s:%d: unresolved constructor %s" % [path, index + 1, symbol])
			elif ClassDB.is_parent_class(base_type, "Node"):
				_fail("%s:%d: %s.new() bypasses scene structure" % [path, index + 1, symbol])
			else:
				_data_constructors += 1


func _check_node_scripts(node: Node, path: String) -> void:
	_scene_nodes += 1
	var script := node.get_script() as GDScript
	if script != null and not script.can_instantiate():
		_fail("%s: invalid node script on %s" % [path, node.name])
	for child in node.get_children():
		_check_node_scripts(child, path)


func _check_composition() -> void:
	if ProjectSettings.get_setting("autoload/Audio") != "*res://core/audio/Audio.tscn":
		_fail("Audio must autoload its scene")
	if Audio.get_node_or_null("SFX") is not AudioStreamPlayer:
		_fail("Audio scene is missing its SFX player")
	elif (Audio.get_node("SFX") as AudioStreamPlayer).stream is not AudioStreamPolyphonic:
		_fail("SFX must preserve polyphonic playback")
	if Audio.get_node_or_null("BGM") is not AudioStreamPlayer:
		_fail("Audio scene is missing its BGM player")
	var main := (load(MAIN_PATH) as PackedScene).instantiate()
	for node_path in [
		"MapHost", "GameCursor", "UILayer", "Diagnostics/PlayScript",
		"Diagnostics/SequenceFrames", "Diagnostics/SequenceProbe",
		"Diagnostics/DataChecks/RewardVM", "Diagnostics/ScriptSessions",
	]:
		if main.get_node_or_null(node_path) == null:
			_fail("Main scene missing " + node_path)
	var layer := main.get_node_or_null("UILayer") as CanvasLayer
	if layer == null:
		main.free()
		return
	if layer.layer != 10:
		_fail("Main UI CanvasLayer changed")
	var order: Array[String] = []
	for child in layer.get_children():
		order.append(String(child.name))
	if order != UI_ORDER:
		_fail("Main UI draw order changed: " + str(order))
	var connections := [
		["GameMenu", "load_requested", "_on_menu_load_requested"],
		["GameMenu", "load_cancelled", "_on_title_load_cancelled"],
		["GameMenu", "member_dismissed", "_on_menu_member_dismissed"],
		["Title", "new_game_requested", "_start_new_game"],
		["Title", "continue_requested", "_on_title_continue"],
		["Title", "quit_requested", "_on_title_quit"],
		["Ending", "closed", "_on_ending_closed"],
	]
	for entry in connections:
		var child := layer.get_node(String(entry[0]))
		var found := false
		for connection in child.get_signal_connection_list(StringName(entry[1])):
			var callback: Callable = connection["callable"]
			if callback.get_object() == main and callback.get_method() == StringName(entry[2]):
				found = true
		if not found:
			_fail("Main scene missing connection " + str(entry))
	var diagnostics := main.get_node("Diagnostics")
	for entry in [
		["mount_requested", "_mount_scene"],
		["load_requested", "_on_menu_load_requested"],
		["unpaused_frame", "_on_unpaused_frame"],
	]:
		var found := false
		for connection in diagnostics.get_signal_connection_list(StringName(entry[0])):
			var callback: Callable = connection["callable"]
			if callback.get_object() == main and callback.get_method() == StringName(entry[1]):
				found = true
		if not found:
			_fail("Diagnostics missing upward connection " + str(entry))
	main.free()


func _fail(message: String) -> void:
	_errors.append(message)
	push_error("SCENE_ARCH " + message)


func _finish(scenes: int) -> void:
	print("SCENE_ARCH scripts=%d scenes=%d nodes=%d data_constructors=%d failures=%d" % [
		_scripts.size(), scenes, _scene_nodes, _data_constructors, _errors.size()])
	if _errors.is_empty():
		print("SCENE_ARCH PASS")
	get_tree().quit(0 if _errors.is_empty() else 1)
