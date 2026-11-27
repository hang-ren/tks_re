extends Node

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	print("MAIN_SHOP_MODAL_CLOCK_PROBE ", "PASS" if errors.is_empty() else "FAIL",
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

	var shop := _main.get_node("%ShopUI") as ShopUI
	_check("shop_ui_present", shop != null)
	if shop == null:
		await _cleanup_main()
		return

	var stamp_before_open := map._logic_frame_stamp_msec
	shop.open(0, 0)
	_check("shop_opened_visible", shop.visible)
	_check("shop_does_not_pause_tree", not get_tree().paused)
	var stamp_at_open := map._logic_frame_stamp_msec
	var revisions_at_open := _sum_dispatch_revisions(map)
	for _frame in 40:
		await get_tree().process_frame
	var stamp_after_hold := map._logic_frame_stamp_msec
	_check("shop_modal_advances_shared_clock",
		((stamp_after_hold - stamp_at_open) & 0xffffffff) > 0)
	_check("shop_modal_advances_at_least_one_shared_period",
		((stamp_after_hold - stamp_before_open) & 0xffffffff) >= 60)

	var revisions_during_shop := _sum_dispatch_revisions(map)
	for _frame in 20:
		await get_tree().process_frame
	_check("shop_modal_blocks_entity_script_ticks",
		_sum_dispatch_revisions(map) - revisions_during_shop, 0)
	_check("shop_modal_had_no_dispatch_since_open",
		_sum_dispatch_revisions(map) - revisions_at_open, 0)

	shop.call("_close")
	_check("shop_closed_hidden", not shop.visible)
	_check("shop_close_keeps_tree_unpaused", not get_tree().paused)
	var revisions_after_close := _sum_dispatch_revisions(map)
	var stamp_after_close := map._logic_frame_stamp_msec
	for _frame in 40:
		await get_tree().process_frame
	_check("post_shop_entity_dispatch_resumes",
		_sum_dispatch_revisions(map) - revisions_after_close > 0)
	_check("post_shop_shared_clock_advances",
		((map._logic_frame_stamp_msec - stamp_after_close) & 0xffffffff) > 0)
	await _cleanup_main()

func _sum_dispatch_revisions(map: MapScene) -> int:
	var total := 0
	for value in map._script_dispatch_revisions.values():
		total += int(value)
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
