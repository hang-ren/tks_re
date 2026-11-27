extends Node
## 探针环境垫片：给需要环境变量的探针补上开关，再切到目标场景。
##
## 为什么不直接给 Godot 传环境变量：验证器 `tools/verify_scene_refactor.py` 是用
## subprocess 带 env 起 Godot 的，而本机不能从 shell 起 Godot（文件沙箱会拦它的
## user:// 写入并导致 signal 11），只能用 godot-bridge 的 subprocess 服务启动，
## 那条通道不透传环境变量。所以改成「场景内 OS.set_environment + 切场景」。
##
## 用法：`res://tests/probe_target.txt` 第一行写目标探针场景名（不带 .tscn），
## 之后每行可选写 `KEY=VALUE` 追加环境变量：
##   world_battle_scene_probe
##   SANGUO_WORLD_OUTPUT=/tmp/world_attributes.json
## 然后跑本场景：
##   godot --headless --path game res://tests/env_probe_shim.tscn

const TARGET_FILE := "res://tests/probe_target.txt"
const SAVE_ROOT := "/tmp/sanguo_probe_saves"


func _ready() -> void:
	OS.set_environment("SANGUO_SAVE_ROOT", SAVE_ROOT)
	DirAccess.make_dir_recursive_absolute(SAVE_ROOT)
	var lines := FileAccess.get_file_as_string(TARGET_FILE).split("\n")
	var target := ""
	var pairs: Array[String] = []
	for raw in lines:
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if target.is_empty():
			target = line
		elif line.contains("="):
			var kv := line.split("=", true, 1)
			OS.set_environment(kv[0], kv[1])
			pairs.append(line)
	if target.is_empty():
		push_error("env_probe_shim: %s 为空" % TARGET_FILE)
		get_tree().quit(2)
		return
	print("[shim] SANGUO_SAVE_ROOT=%s 目标=%s 额外=%s" % [SAVE_ROOT, target, str(pairs)])
	call_deferred("_go", target)


func _go(target: String) -> void:
	var err := get_tree().change_scene_to_file("res://tests/%s.tscn" % target)
	if err != OK:
		push_error("env_probe_shim: 无法切到 %s (%d)" % [target, err])
		get_tree().quit(2)
