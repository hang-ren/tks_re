extends Node
## 真实 Main 上核对小游戏（MinigameUI）期间的共享时钟与实体派发生命周期。
##
## 原版依据（game_restored 恢复样本，证据见
## evidence/runtime_review/r06_shared_clock_waitwalk_20261114.md）：
##   - 7 个小游戏入口 428DAC/429C20/42AC40/42D3A4/42DD88/42E414/42ED40 结构同构：
##     循环头先 CALL 单帧函数(428F40 等)，再 GetTickCount 与 DWORD 4E7CD0 差值
##     比对 4EAC6C(由 429BBC 在循环前写成 0x1E=30ms)，未满则 JC 回循环头。
##   - 428F40 内部无 4E7CD0/4E4FFE、无回跳自身，尾部 CALL 44F5EC 后 RET。
##     44F5EC 按 param+0xC9C 分流：==1 走 COM vtable +0x2C(Flip)，否则走 +0x14(Blt)，
##     两者都对 HRESULT -0x7789FDE4(DDERR_WASSTILLDRAWING) 自旋重试。
##     corpus 全部 6 处 +0xC9C 访问中只有 2 处写：44E9D8 写 -1(构造)，
##     44EC0C 写 0(DirectDrawCreate 之后)，没有任何代码写 1，故实际走 Blt 分支。
##     原版实际渲染节奏(是否受垂直同步/表面忙限制)在无实机与无 Flip 配置证据下【未知】，
##     本探针不对此下结论；30ms 仅证明是 4E7CD0 的提交节拍。
##   - 这些循环体内不含 CALL 0x409618，故小游戏期间实体脚本拍停止。
##
## 本探针只验证可证伪的复刻端性质，不把静态 30ms 阈值推成玩法快慢结论：
##   1) 小游戏可见时 MapScene 仍认领共享时间戳（不冻结时钟）。
##   2) 小游戏可见时实体脚本派发 revision 不增长（409618 等价物停摆）。
##   3) 小游戏关闭后共享时钟与实体派发恢复。
##   4) 小游戏板（Type1-7）不含逐帧回调，玩法状态不由 tick 频率驱动。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	print("MAIN_MINIGAME_CLOCK_PROBE ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	GameState.reset_new_game()
	OS.set_environment("SANGUO_SCENE", "6")
	OS.set_environment("SANGUO_X", "270")
	OS.set_environment("SANGUO_Y", "602")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var map: MapScene = await _wait_for_map()
	_check("main_map_loaded", map != null and map.player != null)
	if map == null or map.player == null:
		await _cleanup_main()
		return
	for _frame in 20:
		await get_tree().process_frame

	# 静态性质 4：Type1-7 及其基类 MinigameBoard 全链路都无逐帧回调。
	# 只查子脚本本体不够——基类可能定义 _process/_physics_process 或改用
	# Notification-based 驱动，因此这里沿 extends 链逐个文件检查。
	_check("minigame_board_types_have_no_process",
		_board_types_without_process() == 7)
	_check("minigame_board_base_has_no_process",
		_script_and_base_without_process("res://features/ui/minigames/MinigameBoard.gd"))

	var mg := _main.get_node("%Minigame")
	_check("minigame_ui_present", mg != null)
	if mg == null:
		await _cleanup_main()
		return

	# 异步打开小游戏 type=2；期间观察地图侧行为。
	var opened := {"done": false, "score": 0}
	var open_task := func() -> void:
		opened.score = await mg.open(2)
		opened.done = true
	open_task.call()
	for _frame in 60:
		await get_tree().process_frame
		if mg.visible:
			break
	_check("minigame_opened_visible", mg.visible)
	_check("minigame_is_modal", map.ui_modal_open())

	# 性质 1：共享时间戳在小游戏期间继续推进。
	var stamp_a := map._logic_frame_stamp_msec
	var rev_a := _sum_dispatch_revisions(map)
	for _frame in 40:
		await get_tree().process_frame
	var stamp_b := map._logic_frame_stamp_msec
	var rev_b := _sum_dispatch_revisions(map)
	_check("minigame_advances_shared_stamp",
		((stamp_b - stamp_a) & 0xffffffff) > 0)

	# 性质 2：实体脚本派发在小游戏期间不增长。
	_check("minigame_blocks_entity_dispatch", rev_b - rev_a, 0)

	# 关闭小游戏，复核 3：时钟与派发恢复。
	# 走真实完成路径：板子 finish → _on_board_completed → closed 信号 → open() 返回。
	var board = mg.get_active_board()
	_check("minigame_has_active_board", board != null)
	if board != null:
		board.finish(1)
	for _frame in 20:
		await get_tree().process_frame
	_check("minigame_closed", not mg.visible)
	_check("minigame_no_longer_modal", not map.ui_modal_open())
	var rev_c := _sum_dispatch_revisions(map)
	var stamp_c := map._logic_frame_stamp_msec
	for _frame in 60:
		await get_tree().process_frame
	_check("post_minigame_dispatch_resumes",
		_sum_dispatch_revisions(map) - rev_c > 0)
	_check("post_minigame_clock_advances",
		((map._logic_frame_stamp_msec - stamp_c) & 0xffffffff) > 0)

	await _cleanup_main()

## 统计 Type1..Type7 中（含继承链）都不定义逐帧回调的类型数。
## 逐层解析 extends 直到非本地脚本（Godot 内建类），任一环节出现
## _process/_physics_process/_input/_unhandled_input 之外的每帧钩子即判否。
func _board_types_without_process() -> int:
	var n := 0
	for i in range(1, 8):
		var path := "res://features/ui/minigames/Type%d.gd" % i
		if _script_and_base_without_process(path):
			n += 1
	return n

## 沿 extends 链检查是否有逐帧回调。返回 true 表示全链均无。
func _script_and_base_without_process(path: String) -> bool:
	var seen := {}
	var current := path
	while not current.is_empty() and not seen.has(current):
		seen[current] = true
		var src := FileAccess.get_file_as_string(current)
		if src.is_empty():
			return false
		if src.contains("func _process(") or src.contains("func _physics_process("):
			return false
		if src.contains("NOTIFICATION_PROCESS") or src.contains("set_process("):
			return false
		# 解析 extends：本地 .gd 继续向上，内建类（Control/Node/...）终止。
		var next := ""
		for line in src.split("\n"):
			var trimmed := line.strip_edges()
			if not trimmed.begins_with("extends "):
				continue
			var target := trimmed.substr(8).strip_edges()
			target = target.trim_prefix("\"").trim_suffix("\"")
			if target.begins_with("res://"):
				next = target
			break
		current = next
	return true

func _sum_dispatch_revisions(map: MapScene) -> int:
	var total := 0
	for key in map._script_dispatch_revisions.keys():
		total += int(map._script_dispatch_revisions[key])
	return total

func _wait_for_map() -> MapScene:
	for _frame in 180:
		var map := _main.get("current_map") as MapScene
		if map != null and map.player != null:
			return map
		await get_tree().process_frame
	return null

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _cleanup_main() -> void:
	if _main != null and is_instance_valid(_main):
		var map := _main.get("current_map") as MapScene
		if map != null and is_instance_valid(map):
			map._abort_scripts_and_walks()
		_main.queue_free()
		_main = null
	await get_tree().process_frame
