extends Node
## 鼠标贴住窗口四边 → 战场视角自动平移，一直到地图边界为止（原版行为）。
##
## 触发条件：指针逻辑坐标落在 [0,640] × [0,480] 的**闭区间**内且贴边。
## 用 Rect2.has_point 会把 x==640 / y==480 这一列/行排除（窗口缩放后贴边反算
## 正好是 640/480），表现就是「碰到边框不动」——本探针钉住这一点。
## 界面隐藏（右键看战场）时也要能滚：隐藏态下不受行动状态限制。
##
## 运行：godot --headless --path game tests/battle_edge_scroll_probe.tscn

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_EDGE_SCROLL FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_edge_scroll_probe")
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
	await _run()
	print("BATTLE_EDGE_SCROLL ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _ticks(mouse: Vector2, count: int) -> void:
	for _i in count:
		_battle._advance_battle_camera(BattleScene.ACTION_TICK_SECONDS, mouse)

func _run() -> void:
	_battle._state = "menu"
	_battle._ui_hidden = false
	_battle._camera_offset = Vector2.ZERO
	_battle.stage.position = Vector2.ZERO
	# 右边界：x==640 恰好是 Rect2 的 end（旧实现会被 has_point 排除）。
	_ticks(Vector2(640, 240), 5)
	print("[edge] right edge -> ", _battle._camera_offset)
	_check(_battle._camera_offset.x >= 64.0,
		"touching x==640 scrolls right (got %s)" % str(_battle._camera_offset))
	_check(is_equal_approx(_battle._camera_offset.y, 0.0), "right edge does not scroll vertically")

	# 下边界：y==480。
	_battle._camera_offset = Vector2.ZERO
	_ticks(Vector2(320, 480), 5)
	print("[edge] bottom edge -> ", _battle._camera_offset)
	_check(_battle._camera_offset.y >= 64.0,
		"touching y==480 scrolls down (got %s)" % str(_battle._camera_offset))

	# 平移到边界后必须停住（不再越过地图）。
	var limit := maxf(0.0, float(_battle.map_width) - 640.0)
	_battle._camera_offset = Vector2(limit - 8.0, 0.0)
	_ticks(Vector2(640, 240), 20)
	print("[edge] clamped -> ", _battle._camera_offset, " limit=", limit)
	_check(is_equal_approx(_battle._camera_offset.x, limit),
		"scrolling stops at the map boundary (got %s, limit %s)" % [str(_battle._camera_offset), str(limit)])

	# 界面隐藏 + busy（正在看动作）时仍能滚。
	_battle._ui_hidden = true
	_battle._state = "busy"
	_battle._camera_offset = Vector2.ZERO
	_ticks(Vector2(640, 240), 5)
	print("[edge] hidden+busy -> ", _battle._camera_offset)
	_check(_battle._camera_offset.x >= 64.0, "hidden UI still edge-scrolls during an action")

	# 界面可见 + busy：不滚（避免和动作镜头抢）。
	_battle._ui_hidden = false
	_battle._state = "busy"
	_battle._camera_offset = Vector2.ZERO
	_ticks(Vector2(640, 240), 5)
	_check(_battle._camera_offset == Vector2.ZERO, "visible UI does not edge-scroll during an action")

	# 指针在地图中央：不滚。
	_battle._state = "menu"
	_battle._camera_offset = Vector2.ZERO
	_ticks(Vector2(320, 240), 5)
	_check(_battle._camera_offset == Vector2.ZERO, "center mouse does not scroll")
