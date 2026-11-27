extends Node
## Locates the extracted original-game assets and loads them lazily.
## The extracted tree lives next to the Godot project during development;
## a shipped build can drop the same folders into game/assets/.

var base_dir: String = ""

var _json_cache: Dictionary = {}
var _image_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _audio_cache: Dictionary = {}

func _ready() -> void:
	var project_dir := ProjectSettings.globalize_path("res://")
	var executable_dir := OS.get_executable_path().get_base_dir()
	var candidates: Array[String] = [
		project_dir.path_join("assets"),
		executable_dir.path_join("assets"),
		project_dir.path_join("../extracted").simplify_path(),
		"/Users/tianzuoxin/Desktop/sanguo/extracted",
	]
	for candidate in candidates:
		if DirAccess.dir_exists_absolute(candidate):
			base_dir = candidate
			break
	if base_dir.is_empty():
		push_error("Assets: could not locate the extracted asset directory.")
	else:
		print("Assets: ", base_dir)

func file_path(rel: String) -> String:
	return base_dir.path_join(rel)

func exists(rel: String) -> bool:
	return FileAccess.file_exists(file_path(rel))

func load_text(rel: String) -> String:
	var path := file_path(rel)
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Assets: missing text file " + path)
		return ""
	return file.get_as_text()

func load_json(rel: String) -> Variant:
	if _json_cache.has(rel):
		return _json_cache[rel]
	var text := load_text(rel)
	if text.is_empty():
		return null
	var parsed := JSON.parse_string(text)
	if parsed == null:
		push_error("Assets: invalid JSON " + rel)
		return null
	_json_cache[rel] = parsed
	return parsed

func load_image(rel: String) -> Image:
	if _image_cache.has(rel):
		return _image_cache[rel]
	var path := file_path(rel)
	if not FileAccess.file_exists(path):
		push_error("Assets: missing image " + path)
		return null
	var image := Image.load_from_file(path)
	if image == null:
		push_error("Assets: failed to load " + path)
		return null
	_image_cache[rel] = image
	return image

func load_texture(rel: String) -> Texture2D:
	if _texture_cache.has(rel):
		return _texture_cache[rel]
	var image := load_image(rel)
	if image == null:
		return null
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[rel] = texture
	return texture

func load_wav(rel: String) -> AudioStream:
	if _audio_cache.has(rel):
		return _audio_cache[rel]
	var path := file_path(rel)
	if not FileAccess.file_exists(path):
		return null
	var stream := AudioStreamWAV.load_from_file(path)
	_audio_cache[rel] = stream
	return stream

func clear_audio_cache() -> void:
	_audio_cache.clear()
