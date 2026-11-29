extends Node
## 战斗中右键的优先级（用户 2026-11-26 更正）：
##   · 正在做任何选项动作（指令菜单/选目标/选移动格/弹窗）→ **取消该动作**：
##     关闭菜单、退出目标选择、撤回移动；不会隐藏界面。
##   · 只有没有任何操作（inspect/idle）时 → 隐藏**战场所有界面元素**；
##     再右键一次恢复，信息栏数值是最新的。
##   · 移动后「移動」仍在指令菜单里，但置灰禁用；右键可撤回移动。
##
## 运行：godot --headless --path game tests/battle_ui_hide_probe.tscn

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_UI_HIDE FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_ui_hide_probe")
		OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	DirAccess.make_dir_recursive_absolute(save_root)
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main := MAIN.instantiate()
	add_child(main)
	for _frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_battle = main.battle_ui
	_check(_battle._setup_battle(9), "real Main battle fixture starts")
	_battle.show()
	_battle.black_fade.hide()
	_battle._state = "inspect"
	_battle.active = _battle.allies[0]
	_battle._refresh_all_ui()
	await get_tree().process_frame
	await _run()
	print("BATTLE_UI_HIDE ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _right_click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = Vector2(320, 240)
	_battle._gui_input(event)
	await get_tree().process_frame

func _unit_hud_visible() -> int:
	var shown := 0
	for unit in _battle.units:
		var root: Control = _battle._unit_hud_root(unit)
		if root != null and root.visible:
			shown += 1
	return shown

func _run() -> void:
	_check(not _battle._ui_hidden, "battle starts with the UI shown")
	_check(_battle.battle_hud.visible and _battle.cmd_root.visible and _battle.overlay.visible,
		"info panel / command menu / board overlay visible before hiding")

	await _right_click()
	await get_tree().create_timer(_battle.UI_SLIDE_SECONDS + 0.05, true, false, true).timeout
	print("[ui-hide] after first right click: hidden=", _battle._ui_hidden,
		" hud=", _battle.battle_hud.visible, " cmd=", _battle.cmd_root.visible,
		" overlay=", _battle.overlay.visible, " unit_huds=", _unit_hud_visible())
	_check(_battle._ui_hidden, "right click sets the hidden flag")
	# 原版是 translate 过渡：信息栏与队伍栏滑出屏幕，而不是原地淡出。
	var info: Control = _battle.battle_hud.info_panel_root
	var strip: Control = _battle.battle_hud.party_strip
	print("[ui-hide] info=", info.position, " strip=", strip.position, " cmd=", _battle.cmd_root.position)
	_check(info.position.y < -80.0, "info panel slid upwards (got %s)" % str(info.position))
	_check(strip.position.x > 600.0, "party strip slid right (got %s)" % str(strip.position))
	_check(_battle.cmd_root.position.x > 180.0, "command menu slid right (got %s)" % str(_battle.cmd_root.position))
	_check(not _battle.battle_hud.visible, "info panel + party strip hidden")
	_check(not _battle.cmd_root.visible, "command menu hidden")
	_check(not _battle.overlay.visible, "board highlight hidden")
	_check(_unit_hud_visible() == 0, "unit hud bars hidden")

	await _right_click()
	await get_tree().create_timer(_battle.UI_SLIDE_SECONDS + 0.05, true, false, true).timeout
	_check(not _battle._ui_hidden, "second right click restores the hidden flag")
	_check(_battle.battle_hud.visible and _battle.cmd_root.visible and _battle.overlay.visible,
		"info panel / command menu / board overlay visible again")
	_check(info.position.is_equal_approx(Vector2(6.0, 6.0)),
		"info panel slid back to its original spot (got %s)" % str(info.position))
	_check(strip.position.is_equal_approx(Vector2(578.0, 6.0)),
		"party strip slid back to its original spot (got %s)" % str(strip.position))
	_check(_battle.cmd_root.position.is_equal_approx(Vector2.ZERO),
		"command menu slid back to origin (got %s)" % str(_battle.cmd_root.position))
	_check(_unit_hud_visible() > 0, "unit hud bars visible again")

	# 指令菜单打开时右键 = 关闭菜单（取消这一层），不进入隐藏态。
	_battle._state = "inspect"
	_battle._refresh_all_ui()
	_battle._open_action_menu(_battle.active)
	_check(_battle._state == "menu", "command menu opens")
	await _right_click()
	_check(_battle._state == "inspect", "right click cancels the command menu")
	_check(not _battle._ui_hidden and _battle.battle_hud.visible,
		"menu cancel does not hide the battle UI")

	# 选择目标时右键 = 取消，不进入隐藏态。
	_battle._state = "menu"
	_battle._on_attack_pressed()
	_check(_battle._state == "select_target", "attack opens target selection")
	await _right_click()
	_check(_battle._state == "menu", "right click cancels target selection")
	_check(not _battle._ui_hidden and _battle.battle_hud.visible,
		"cancel path does not hide the battle UI")

	# 移动后：菜单保留「移動」但置灰；右键撤回移动，不隐藏界面。
	var unit: Dictionary = _battle.active
	var origin: Vector2i = unit["cell"]
	unit["cell"] = origin + Vector2i(1, 0)
	_battle._moved = true
	_battle._movement_preview = {
		"cell": origin, "facing": int(unit.get("facing", 0)),
		"action_time": int(unit.get("action_time", 0)),
		"moved_steps": 0, "path": [origin],
	}
	_battle._open_action_menu(unit)
	var rows: Array = _battle._battle_command_rows(unit)
	var move_rows: Array = rows.filter(func(row): return StringName(row[0]) == &"move")
	_check(move_rows.size() == 1, "post-movement menu keeps the move row")
	_check(move_rows.size() == 1 and move_rows[0].size() > 2 and bool(move_rows[0][2]),
		"post-movement move row is disabled/gray, not removed")
	await _right_click()
	_check(not _battle._moved, "right click undoes the movement")
	_check(not _battle._ui_hidden and _battle.battle_hud.visible,
		"undo movement does not hide the battle UI")

	# 新一场战斗必须复位隐藏态。
	_battle._set_battle_ui_hidden(true)
	_battle._refresh_all_ui()
	_check(not _battle._ui_hidden and _battle.battle_hud.visible and _battle.overlay.visible,
		"_refresh_all_ui resets the hidden state for the next battle")
