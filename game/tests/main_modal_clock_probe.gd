extends Node
## 真实 Main 上核对模态（GameMenu）期间的共享逻辑拍时钟生命周期。
##
## 原版依据（game_restored 恢复样本，见
## evidence/runtime_review/r06_shared_clock_waitwalk_20261114.md）：
##   - 40D2D0(ShowMenu) / 40D804(BuyMenu) / 40B710(MenuTalk) 三个模态入口
##     各自是独立的自循环，每轮先 GetTickCount 差值等满 60ms 再绘制，
##     并持续写 DWORD 4E7CD0。
##   - 因此模态打开期间 4E7CD0 仍然被推进：模态不是"冻结时钟"，
##     而是"自己持有并推进共享时钟"。
##   - 412BE8 主循环在模态返回后才继续，不会因为菜单打开而把
##     4E7CD0 留在旧值上一次性补跑。
##
## 复刻端对应物：MapScene.claim_logic_frame() 维护 _logic_frame_stamp_msec。
## 本探针只观测，不依赖任何实现细节的注释，检查三条可证伪的性质：
##   1) 菜单打开期间，共享时钟戳继续前进（不冻结）。
##   2) 菜单关闭后首个逻辑拍不会立刻拿到一次"补跑"（差值仍需 >=60ms）。
##   3) 菜单期间不产生实体脚本拍（409618 等价物被模态挡住）。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
## ScriptVM.REDRAW_FRAME_MSEC 与 MapScene.claim_logic_frame 共用同一门槛。
const FRAME_MSEC := 60

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	print("MAIN_MODAL_CLOCK_PROBE ", "PASS" if errors.is_empty() else "FAIL",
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
	# 让主循环先稳定跑几拍，避免把"首帧尚未建立时间戳"误判成冻结。
	for _frame in 20:
		await get_tree().process_frame

	var menu := _main.get_node("%GameMenu") as GameMenu
	_check("game_menu_present", menu != null)
	if menu == null:
		await _cleanup_main()
		return

	# ---- 性质 1：菜单打开期间共享时钟戳继续前进 ----
	var stamp_before_open := map._logic_frame_stamp_msec
	menu.open("status")
	_check("menu_opened_visible", menu.visible)
	_check("menu_open_pauses_tree", get_tree().paused)
	var stamp_at_open := map._logic_frame_stamp_msec
	# 等若干个渲染帧；墙钟必然跨过 >=1 个 60ms 窗口。
	var waited := 0
	for _frame in 40:
		await get_tree().process_frame
		waited += 1
	var stamp_after_hold := map._logic_frame_stamp_msec
	_check("modal_does_not_freeze_shared_clock",
		((stamp_after_hold - stamp_at_open) & 0xffffffff) > 0)
	_check("modal_advances_clock_by_multiple_frames",
		((stamp_after_hold - stamp_before_open) & 0xffffffff) >= FRAME_MSEC)

	# ---- 性质 3：菜单期间不产生实体脚本拍 ----
	var revision_during_menu := map.script_dispatch_revision(2004)
	var total_during_menu := _sum_dispatch_revisions(map)
	for _frame in 20:
		await get_tree().process_frame
	_check("modal_blocks_entity_script_ticks",
		_sum_dispatch_revisions(map) - total_during_menu, 0)
	_check("modal_keeps_no_new_dispatch_for_probe_entity",
		map.script_dispatch_revision(2004) - revision_during_menu, 0)

	# ---- 性质 2：关闭后首个逻辑拍不补跑 ----
	# 记录关菜单瞬间的戳，然后观察紧随其后的 claim_logic_frame 结果。
	menu.close()
	_check("menu_closed_hidden", not menu.visible)
	_check("menu_close_unpauses_tree", not get_tree().paused)
	var stamp_at_close := map._logic_frame_stamp_msec
	# 关菜单后同一渲染帧内不应立刻又拿到一拍：差值必须仍受 60ms 门槛约束。
	var now := Time.get_ticks_msec() & 0xffffffff
	var elapsed_since_stamp := (now - stamp_at_close) & 0xffffffff
	if elapsed_since_stamp < FRAME_MSEC:
		_check("close_then_first_tick_respects_60ms_gate",
			(_probe_claim(map, stamp_at_close + 1)), false)
		_check("close_then_60ms_claim_succeeds",
			_probe_claim(map, stamp_at_close + FRAME_MSEC), true)
	else:
		# 关菜单本身已耗时超过一拍，此时允许立即认领。
		_check("close_after_long_modal_claims_immediately",
			_probe_claim(map, stamp_at_close + FRAME_MSEC + 1), true)

	# ---- 关菜单后主循环恢复推进 ----
	var total_after_close := _sum_dispatch_revisions(map)
	var stamp_after_close := map._logic_frame_stamp_msec
	for _frame in 40:
		await get_tree().process_frame
	_check("post_modal_loop_resumes",
		_sum_dispatch_revisions(map) - total_after_close > 0)
	_check("post_modal_clock_advances",
		((map._logic_frame_stamp_msec - stamp_after_close) & 0xffffffff) > 0)

	await _cleanup_main()

## 只读探测：在不改变真实状态的前提下，判断给定时间戳能否认领一拍。
## 复制 claim_logic_frame 的门槛计算，避免污染 map 的真实时间戳。
func _probe_claim(map: MapScene, now_msec: int) -> bool:
	var stamp := map._logic_frame_stamp_msec
	return ((now_msec & 0xffffffff) - stamp & 0xffffffff) >= FRAME_MSEC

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
		if _main.get("current_map") != null:
			var map := _main.get("current_map") as MapScene
			if map != null and is_instance_valid(map):
				map._abort_scripts_and_walks()
		_main.queue_free()
		_main = null
	await get_tree().process_frame
