extends Node
## 无头验收宿主：在真实工程里挂载 Main.tscn，用与玩家同一条路径跑 `SANGUO_PLAY` 脚本。
##
## 为什么需要它：`SANGUO_*` 钩子是在 Main._ready() 里读环境变量的，而
## `godot --headless --script x.gd` 那种入口既没有 autoload 也不能传环境变量。
## 这里先用 OS.set_environment 设好同样的开关，再实例化真实 Main，
## 于是走的是完全相同的启动路径，只是把「等玩家点」换成了 PlayScript 驱动。
##
## 用法（脚本内容写在 tests/play_spec.txt，一行一步，分号分隔）：
##   godot --headless --path game tests/play_harness.tscn

const MAIN_SCENE := preload("res://app/main/Main.tscn")
const PlayScriptScript := preload("res://app/diagnostics/PlayScript.gd")

const SPEC_PATH := "res://tests/play_spec.txt"
## 整体墙钟上限：超时也退出，避免 CI 挂死。
const MAX_SECONDS := 100.0

var main
var _elapsed := 0.0
var _started := false

func _ready() -> void:
	var spec := _read_spec()
	if spec.is_empty():
		print("[harness] empty spec at ", SPEC_PATH)
		get_tree().quit(2)
		return
	# 与 AGENTS.md 记录的验收开关一致：临时存档目录 + 关掉随机遇敌。
	var save_root := _env_or("SANGUO_SAVE_ROOT", ProjectSettings.globalize_path("res://.tmp_saves"))
	OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	# Autoload 的 _init 早于本宿主 _ready；只设置环境变量无法重定向已初始化的服务。
	GameState.save_root = save_root
	DirAccess.make_dir_recursive_absolute(save_root)
	OS.set_environment("SANGUO_NO_ENCOUNTER", _env_or("SANGUO_NO_ENCOUNTER", "1"))
	# SANGUO_START_SCENE=N：跳过开场剧情直接落在指定场景（回归用，省掉 90s 片头）。
	# 必须在 add_child 之前设好：Main._ready() 读它决定起始场景，走的就是
	# 玩家启动游戏时的同一条路径。不要再手动调 _start_new_game——那会启动两次，
	# 第一次的脚本 VM 属于已释放的地图节点，却仍在改 GameState.player_act
	# （实测表现为 interact 永远等不到可控：locked=true act=false vms=[1001]）。
	var start := _read_start_scene()
	if not start.is_empty():
		var parts := start.replace(" ", "").split(",")
		if parts.size() >= 1 and parts[0].is_valid_int():
			OS.set_environment("SANGUO_SCENE", parts[0])
		if parts.size() >= 3 and parts[1].is_valid_int() and parts[2].is_valid_int():
			# 出生点必须一起给：场景 #0 实体的默认坐标可能正落在某个触发器里，
			# 会让开场脚本抢走控制权（player_act=false），后续步骤永远等不到可控。
			OS.set_environment("SANGUO_X", parts[1])
			OS.set_environment("SANGUO_Y", parts[2])
	var start_scene := OS.get_environment("SANGUO_SCENE")
	main = MAIN_SCENE.instantiate()
	add_child(main)
	# 启动后注入步骤，Main 会在下一帧初始化场景中的 PlayScript 组件。
	main.play_spec = spec
	print("[harness] spec loaded steps=", spec.split(";", false).size(),
		" start_scene=", start_scene)

func _env_or(key: String, fallback: String) -> String:
	var value := OS.get_environment(key)
	return value if not value.is_empty() else fallback

## 起始场景与出生点写在这里（headless 工具无法传环境变量）。
## 格式：`scene` 或 `scene,x,y`
func _read_start_scene() -> String:
	const PATH := "res://tests/start_scene.txt"
	if not FileAccess.file_exists(PATH):
		return ""
	return FileAccess.get_file_as_string(PATH).strip_edges()

func _read_spec() -> String:
	if not FileAccess.file_exists(SPEC_PATH):
		return ""
	var text := FileAccess.get_file_as_string(SPEC_PATH)
	# 允许用换行写步骤，内部仍按分号解析。
	return text.replace("\n", ";").strip_edges()

func _process(delta: float) -> void:
	if main == null:
		return
	_elapsed += delta
	if not main._play_started:
		if _elapsed > 30.0:
			print("[harness] TIMEOUT: play driver never started")
			get_tree().quit(3)
		return
	if not _started:
		_started = true
		print("[harness] driver started at ", _elapsed)
	if main.play_driver.finished_all():
		set_process(false)
		# 让最后一步的打印先落盘，再退出。
		await get_tree().process_frame
		print("[harness] done failures=", main.play_driver.failures,
			" elapsed=", snappedf(_elapsed, 0.1))
		await Audio.shutdown()
		get_tree().quit(0 if main.play_driver.failures == 0 else 1)
		return
	if _elapsed > MAX_SECONDS:
		print("[harness] TIMEOUT after ", MAX_SECONDS, "s at step ",
			main.play_driver.index + 1, "/", main.play_driver.steps.size())
		get_tree().quit(4)
