class_name GameSaveRepository
extends RefCounted
## JSON 存档的文件事务。
##
## GameState 只负责把运行时字段映射为存档数据以及恢复字段；
## 文件路径、目录创建和 JSON I/O 保持在无节点生命周期的存储对象中。
## 重制版只写 JSON；旧版 sav.N 由 TKSSaveCodec 只读导入，导入后写回本类。
##
## 每次写入同时落一份 `slot_N.meta.json` 轻量摘要（队伍/等级/金钱/场景），
## 菜单读档页只解析这份小文件，不必反复解析整份存档（含数千条 runtime_raw）。

static func json_path(save_root: String, slot: int) -> String:
	return "%s/slot_%d.json" % [save_root.trim_suffix("/"), slot]

## 轻量元数据文件路径。仅在 json_path 存在时可信，供菜单摘要读取。
static func meta_path(save_root: String, slot: int) -> String:
	return "%s/slot_%d.meta.json" % [save_root.trim_suffix("/"), slot]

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
	# 紧凑 JSON：不缩进，序列化更快、文件更小、读档解析也更快。
	file.store_string(JSON.stringify(data))
	file.close()
	_write_meta(root, slot, data)
	return true

static func read_json(save_root: String, slot: int) -> Dictionary:
	return _read_dict(json_path(save_root, slot))

## 读取轻量摘要；旧存档没有 meta 文件时返回空字典，调用方回退整份解析。
static func read_meta(save_root: String, slot: int) -> Dictionary:
	return _read_dict(meta_path(save_root, slot))

static func _read_dict(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}

## 从完整存档数据里提取菜单需要的字段，避免菜单再解析整份存档。
static func _write_meta(root: String, slot: int, data: Dictionary) -> void:
	var characters: Dictionary = data.get("characters", {})
	var party: Array = []
	var levels: Array = []
	for raw_id in data.get("party", []):
		var character_id := int(raw_id)
		party.append(character_id)
		var character = characters.get(character_id, characters.get(str(character_id), {}))
		levels.append(int(character.get("level", 1)))
	var protagonist = characters.get(0, characters.get("0", {}))
	var meta := {
		"version": 1,
		"saved_at": int(Time.get_unix_time_from_system()),
		"scene_id": int(data.get("current_scene", 2)),
		"player_name": String(data.get("player_name", "天翔")),
		"play_seconds": float(data.get("play_seconds", 0.0)),
		"money": int(data.get("money", 0)),
		"level": int(protagonist.get("level", 1)),
		"party": party,
		"levels": levels,
	}
	var file := FileAccess.open(meta_path(root, slot), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(meta))
	file.close()
