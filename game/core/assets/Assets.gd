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

func load_texture(rel: String, hd: bool = false) -> Texture2D:
	var cache_key := rel + ("#2x" if hd else "#1x")
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key]
	# 非精灵调用（UI/阴影/菜单）优先用原版 1x PNG：布局与像素都和原来一致。
	# 精灵调用（地图/战斗/光标）显式传 hd=true，拿 2x WebP。
	if not hd and rel.ends_with(".webp") and rel.begins_with("jvg/"):
		var png_rel := rel.substr(0, rel.length() - 5) + ".png"
		if FileAccess.file_exists(file_path(png_rel)):
			var png_texture := load_texture(png_rel)
			_texture_cache[cache_key] = png_texture
			return png_texture
	if hd and rel.ends_with(".png") and rel.begins_with("jvg/"):
		var webp_rel := rel.substr(0, rel.length() - 4) + ".webp"
		if FileAccess.file_exists(file_path(webp_rel)):
			var webp_texture := load_texture(webp_rel, true)
			_texture_cache[cache_key] = webp_texture
			return webp_texture
	var image := load_image(rel)
	if image == null:
		return null
	if not hd and rel.ends_with(".webp") and rel.begins_with("jvg/"):
		var half := image.duplicate()
		half.resize(maxi(1, image.get_width() / 2), maxi(1, image.get_height() / 2),
			Image.INTERPOLATE_LANCZOS)
		image = half
	var texture := ImageTexture.create_from_image(image)
	_texture_cache[cache_key] = texture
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
