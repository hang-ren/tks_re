class_name GameSaveRepository
extends RefCounted
## JSON 存档的文件事务。
##
## GameState 只负责把运行时字段映射为存档数据以及恢复字段；
## 文件路径、目录创建和 JSON I/O 保持在无节点生命周期的存储对象中。
## 原版 sav.N 仍由 TKSSaveCodec 处理，这个类只承载重制版的 JSON 伴随存档。

static func json_path(save_root: String, slot: int) -> String:
	return "%s/slot_%d.json" % [save_root.trim_suffix("/"), slot]

static func exists(save_root: String, slot: int) -> bool:
	return FileAccess.file_exists(json_path(save_root, slot))

static func write_json(save_root: String, slot: int, data: Dictionary) -> bool:
	var root := save_root.trim_suffix("/")
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(root))
	if err != OK and err != ERR_ALREADY_EXISTS:
		print("[save] mkdir failed err=", err, " dir=", root)
		return false
	var path := json_path(root, slot)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("[save] open failed slot=", slot, " err=", FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true

static func read_json(save_root: String, slot: int) -> Dictionary:
	var file := FileAccess.open(json_path(save_root, slot), FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}
