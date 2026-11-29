extends Node
## Re-enter a real War55 on the same Main/BattleScene after a title reload.

const MAIN := preload("res://app/main/Main.tscn")
const BATTLE_ID := 55

var _checks := 0
var _errors := 0
var _open_finished := false
var _open_result := -999
var _result_waits_finished := {}
var _stale_result_display_finished := false

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BUG078_BATTLE_REENTRY FAIL ", description)

func _open_battle(battle: BattleScene) -> void:
	_open_result = await battle.open(BATTLE_ID)
	_open_finished = true

func _wait_for_player_turn(battle: BattleScene) -> bool:
	for frame in 600:
		if battle._state == "menu" and battle.cmd_root.visible:
			return true
		if _open_finished:
			return false
		await get_tree().process_frame
	return false

func _wait_for_open(battle: BattleScene) -> void:
	for frame in 120:
		if _open_finished:
			return
		await get_tree().process_frame
	if battle.visible:
		battle.cancel()

func _wait_for_result_confirmation(panel: BattleResultPanel, label: String) -> void:
	await panel.wait_for_confirmation(60.0)
	_result_waits_finished[label] = true

func _show_stale_result_display(panel: BattleResultPanel) -> void:
	# 结算标题现在是独立的异步开场（43BFE8）；旧开场被新结算作废时必须自己退出。
	await panel.play_title_intro(12)
	_stale_result_display_finished = true

func _finish(main: Node) -> void:
	if main != null and is_instance_valid(main):
		main._return_to_title()
	print("BUG078_BATTLE_REENTRY ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		push_error("bug078_battle_reentry_probe requires isolated saves")
		get_tree().quit(2)
		return

	for variable in [
		"SANGUO_BATTLE", "SANGUO_BATTLE_AUTO", "SANGUO_BATTLE_AUTOPLAY",
		"SANGUO_BATTLE_SPEED", "SANGUO_AUTO", "SANGUO_EXIT_AT", "SANGUO_PLAY",
	]:
		OS.unset_environment(variable)
	OS.set_environment("SANGUO_SCENE", "82")
	OS.set_environment("SANGUO_PARTY", "5,13,16,27,29")
	OS.set_environment("SANGUO_LV", "60")
	OS.set_environment("SANGUO_STORY_RUN", save_root.path_join("pilot"))
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	if main.current_map == null or not GameState.save_game(1):
		_check(false, "the initial isolated Main scene can be saved")
		await _finish(main)
		return

	var battle: BattleScene = main.battle_ui
	_open_finished = false
	_open_result = -999
	_open_battle(battle)
	var first_turn_ready := await _wait_for_player_turn(battle)
	_check(first_turn_ready, "the first real War55 reaches a player turn")

	main._return_to_title()
	await _wait_for_open(battle)
	_check(_open_finished and _open_result == -1,
		"returning to title cancels the suspended War55 open")
	_check(not battle.visible and battle._state == "idle",
		"the persistent BattleScene is hidden and idle after cancellation")

	main._on_title_load(1)
	_check(main.current_map != null and GameState.current_scene == 82,
		"the normal title load path restores the saved map")
	var generation_before_reentry := battle._battle_generation
	_open_finished = false
	_open_result = -999
	_open_battle(battle)
	_check(battle.battle_id == BATTLE_ID and battle._round == 1
		and battle._turn_serial == 0
		and battle._battle_generation > generation_before_reentry,
		"the reopened War55 resets state before its first turn")
	var second_turn_ready := await _wait_for_player_turn(battle)
	_check(second_turn_ready and battle.battle_id == BATTLE_ID,
		"War55 starts again on the same BattleScene after loading")

	battle.cancel()
	await _wait_for_open(battle)
	_check(_open_finished and _open_result == -1 and not battle.visible,
		"cancelling the reopened War55 releases its pending player turn")

	var result_panel: BattleResultPanel = battle.result_root
	_result_waits_finished = {"cancelled": false, "current": false}
	result_panel.begin_result()
	_wait_for_result_confirmation(result_panel, "cancelled")
	await get_tree().process_frame
	result_panel.cancel_wait()
	result_panel.begin_result()
	_wait_for_result_confirmation(result_panel, "current")
	for frame in 3:
		await get_tree().process_frame
	_check(_result_waits_finished["cancelled"] and not _result_waits_finished["current"],
		"cancelling a result wait releases only its own waiter")
	_check(result_panel.visible and result_panel.waiting,
		"a cancelled result waiter leaves a newer result panel visible")
	result_panel.cancel_wait()
	for frame in 3:
		await get_tree().process_frame
	_check(_result_waits_finished["current"],
		"cancelling the current result wait releases its waiter")

	result_panel.begin_result()
	_stale_result_display_finished = false
	_show_stale_result_display(result_panel)
	await get_tree().process_frame
	result_panel.cancel_wait()
	result_panel.begin_result()
	var exp_row: Label = result_panel.rows_root.get_node("Row0/Exp")
	exp_row.modulate.a = 0.25
	for frame in 120:
		if _stale_result_display_finished:
			break
		await get_tree().process_frame
	for frame in 3:
		await get_tree().process_frame
	_check(_stale_result_display_finished,
		"cancelling an old result display releases its animation wait")
	_check(is_equal_approx(exp_row.modulate.a, 0.25),
		"cancelling an old result display does not animate the newer panel")
	_check(result_panel.visible and result_panel.waiting,
		"an old result display cannot close a newer panel")
	await _finish(main)
