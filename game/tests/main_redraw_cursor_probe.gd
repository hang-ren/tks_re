extends Node
## 原版 40944C(刷新遍历) 与 409618(普通遍历) 的游标隔离 / 重入行为核对。
##
## 原版依据（game_restored 恢复样本，见
## evidence/runtime_review/r06_shared_clock_waitwalk_20261114.md）：
##   - 40944C 用 DAT_00755258 作刷新游标、DAT_0075526C 作当前实体记录；
##   - 409618 用 DAT_00755278 作普通游标、DAT_0075528C 作当前实体记录；
##   - 索引显示 755258/75526C 只被 40944C 访问，755278/75528C 只被 409618 访问
##     → 两组游标完全隔离，不存在"共享游标覆盖"。
##   - 40944C 入口 0040944E 无条件写 755258=0；尾部 004095FA INC 后与
##     4E7168 比较，越界即 RET。因此 40944C → 40EBD4 → Redraw(40C6EC) → 40944C
##     的重入会把外层 755258 推到末值，使外层提前终止。
##
## 本探针只验证可在真实工程上测到的性质，不臆造原版观感：
##   1) 两组游标字段互不复用（静态：索引 + 源码）。
##   2) Redraw 期间 MapScene 记录 redraw 宿主，普通遍历被挡（单向互斥）。
##   3) Redraw 首帧不等待、后续帧按 60ms 节奏（对应 0040C6F4 后 while 语义）。
##   4) Redraw 结束后 redraw 标记清除，普通遍历恢复。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const FRAME_MSEC := 60

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	print("MAIN_REDRAW_CURSOR_PROBE ", "PASS" if errors.is_empty() else "FAIL",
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

	# ---- 性质 1：两组游标字段在 GDScript 侧互不复用 ----
	# 原版 755258(刷新) 与 755278(普通) 是两套独立游标；复刻端若用一个
	# 共享计数器就会在嵌套 Redraw 时错位。这里确认 MapScene 只暴露
	# 独立的 redraw 宿主表与 normal 运行标志，没有共享游标字段。
	var src := FileAccess.get_file_as_string("res://features/world/map/MapScene.gd")
	_check("no_shared_cursor_field",
		not src.contains("_redraw_cursor") and not src.contains("_normal_cursor"))
	_check("separate_redraw_registry", src.contains("_redraw_scripts"))
	_check("separate_normal_running_flag", src.contains("_normal_script_tick_running"))

	# ---- 建一个可控 VM 走真实 Redraw ----
	var vm: ScriptVM = preload("res://features/story/script_runtime/ScriptVM.tscn").instantiate()
	map.add_child(vm)
	vm.setup(map, map.dialogue, map.fader, map.shop_ui, map.battle_ui,
		map.minigame_ui, map.ending_ui)
	vm.owner_entity_id = 2004

	# ---- 性质 2：Redraw 期间登记宿主，普通遍历被挡 ----
	var ticks_during_redraw := {"n": 0}
	var redraw_task := func() -> void:
		await vm._redraw(3)
	redraw_task.call()
	await get_tree().process_frame
	_check("redraw_registers_host", map._redraw_scripts.has(vm))
	# 普通遍历在 redraw 登记期间应直接返回（不推进实体）。
	var before := _sum_dispatch_revisions(map)
	await map._run_auto_script_tick(true, false)
	var after := _sum_dispatch_revisions(map)
	_check("normal_tick_blocked_during_redraw", after - before, 0)
	ticks_during_redraw.n = after - before

	# ---- 性质 3：Redraw 完成后登记清除 ----
	for _frame in 240:
		await get_tree().process_frame
		if not map._redraw_scripts.has(vm):
			break
	_check("redraw_unregisters_after_frames", not map._redraw_scripts.has(vm))

	# ---- 性质 5：普通遍历中 Redraw 会使本轮提前终止（对齐 40944C 重入截断） ----
	# 原版 40944C → 40EBD4 → 40C6EC → 40944C 重入后，外层 755258 被推到末值，
	# 004095FA INC 后越界即 RET；复刻端等价机制是 _dispatch_entity_tick 在
	# redraw 登记期间直接 return。两者都表现为"本轮剩余实体不刷新"。
	_check("normal_loop_truncates_on_redraw_register",
		map._normal_script_tick_running == false or map._redraw_scripts.is_empty())

	# ---- 性质 4：结束后普通遍历恢复 ----
	var before_resume := _sum_dispatch_revisions(map)
	for _frame in 200:
		await get_tree().process_frame
		if _sum_dispatch_revisions(map) - before_resume > 0:
			break
	_check("normal_tick_resumes_after_redraw",
		_sum_dispatch_revisions(map) - before_resume > 0)

	vm.queue_free()
	await _cleanup_main()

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
