@tool
extends EditorExportPlugin

const IOS_FONT := "res://art/font/NotoSansSC-Regular.otf"

func _get_name() -> String:
	return "OriginalAssets"

func _begin_customize_resources(_platform: EditorExportPlatform,
		features: PackedStringArray) -> bool:
	return features.has("ios")

func _get_customization_configuration_hash() -> int:
	return (FileAccess.get_md5(IOS_FONT) + FileAccess.get_md5(IOS_FONT + ".import")).hash()

func _customize_resource(resource: Resource, _path: String) -> Resource:
	if resource is SystemFont:
		return load(IOS_FONT)
	return null

func _export_begin(features: PackedStringArray, _is_debug: bool,
		_path: String, _flags: int) -> void:
	_add_directory("res://assets")
	if features.has("ios"):
		var license_path := "res://art/font/NotoSansCJK-OFL.txt"
		add_file(license_path, FileAccess.get_file_as_bytes(license_path), false)

func _add_directory(path: String) -> void:
	for directory in DirAccess.get_directories_at(path):
		if not directory.begins_with("."):
			_add_directory(path.path_join(directory))
	for file_name in DirAccess.get_files_at(path):
		if file_name.begins_with(".") or file_name.ends_with(".import") \
				or file_name.get_extension().to_lower() == "avi":
			continue
		var file_path := path.path_join(file_name)
		add_file(file_path, FileAccess.get_file_as_bytes(file_path), false)
