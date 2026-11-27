extends Node
## 本轮战斗保真修复的定点探针：
##   1) TKAct type2（Af 主段）锚施术者、type3（Af 延迟/受击段）锚目标；
##   2) 伤害分段同批入队，挂在同一个命中帧；
##   3) 击败动画 18 帧后隐藏，且不再有「击破」飘字；
##   4) 状态/被动图标沿用 18 帧 Y 曲线。
##
## 运行：godot --headless --path game --script tests/battle_fidelity_round2_probe.gd

const BATTLE_SCENE := preload("res://features/battle/BattleScene.tscn")
const UNIT_SCENE := preload("res://features/battle/BattleUnit.tscn")
const STATUS_FLOAT := preload("res://features/battle/BattleStatusFloat.gd")

var checks := 0
var errors: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _has_visual_type(visuals: Array, layer_type: int) -> bool:
	for visual: Dictionary in visuals:
		if int(visual.get("type", 0)) == layer_type:
			return true
	return false


func _check(good: bool, message: String) -> void:
	checks += 1
	if not good:
		errors.append(message)


func _run() -> void:
	var battle: BattleScene = BATTLE_SCENE.instantiate()
	add_child(battle)
	await get_tree().process_frame
	battle.set_process(false)

	# ---- 1. type2/type3 锚点 ----
	var action: Dictionary = GameData.tkact_action(1)
	var base_visuals: Array = battle._action_visuals(action, 0, 4)
	var anchored := action.duplicate(true)
	anchored["effect_anchor_delta"] = Vector2(56, 0)
	var anchored_visuals: Array = battle._action_visuals(anchored, 0, 4)
	var base_type2: Dictionary = {}
	var base_type3: Dictionary = {}
	var anchored_type2: Dictionary = {}
	var anchored_type3: Dictionary = {}
	for visual: Dictionary in base_visuals:
		if int(visual.get("type", 0)) == 2 and int(visual.get("slot", 0)) == 2:
			base_type2 = visual
		elif int(visual.get("type", 0)) == 3:
			base_type3 = visual
	for visual: Dictionary in anchored_visuals:
		if int(visual.get("type", 0)) == 2 and int(visual.get("slot", 0)) == 2:
			anchored_type2 = visual
		elif int(visual.get("type", 0)) == 3:
			anchored_type3 = visual
	_check(not base_type2.is_empty(), "TKAct1 frame4 has the type2 sword arc")
	_check(not base_type3.is_empty(), "TKAct1 frame4 has the type3 hit burst")
	if not base_type2.is_empty() and not anchored_type2.is_empty():
		_check(is_equal_approx(anchored_type2["position"].x, base_type2["position"].x),
			"type2 ignores the target anchor (got %s vs %s)"
			% [anchored_type2["position"], base_type2["position"]])
	if not base_type3.is_empty() and not anchored_type3.is_empty():
		_check(is_equal_approx(anchored_type3["position"].x, base_type3["position"].x + 56.0),
			"type3 shifts by the target anchor (got %s vs %s)"
			% [anchored_type3["position"], base_type3["position"]])

	# ---- 1b. start_delay 期间整层跳过：type2/type3 可以有时间差 ----
	var at_three: Array = battle._action_visuals(action, 0, 3)
	_check(not _has_visual_type(at_three, 2) and not _has_visual_type(at_three, 3),
		"TKAct1 frame 3 still shows only the body swing (no sword arc / hit burst)")
	var a6: Dictionary = GameData.tkact_action(6)
	var at_four: Array = battle._action_visuals(a6, 0, 4)
	var at_five: Array = battle._action_visuals(a6, 0, 5)
	_check(_has_visual_type(at_four, 2), "TKAct6 type2 starts at delay 4")
	_check(not _has_visual_type(at_four, 3), "TKAct6 type3 is hidden at frame 4 (delay 5)")
	_check(_has_visual_type(at_five, 3), "TKAct6 type3 appears one tick later at frame 5")
	# 视频 t≈3.53 黄色剑弧、t≈3.73 红色受击爆点：对应 type2 先播、type3 后到的
	# 长兵器类动作（如 TKAct7/8/9：type2 delay=1，type3 delay=4/6/8）。
	var a7: Dictionary = GameData.tkact_action(7)
	_check(_has_visual_type(battle._action_visuals(a7, 0, 1), 2),
		"TKAct7 type2 arc starts at frame 1")
	_check(not _has_visual_type(battle._action_visuals(a7, 0, 3), 3),
		"TKAct7 type3 hit effect is still absent at frame 3")
	_check(_has_visual_type(battle._action_visuals(a7, 0, 4), 3),
		"TKAct7 type3 hit effect arrives at frame 4, after the arc")

	# ---- 2. 分段伤害同批、同命中帧 ----
	var skill_action: Dictionary = GameData.tkact_action(24)
	var events: Array = []
	battle._queue_damage_events(events, skill_action, {"name": "t"}, 100)
	_check(events.size() == 3, "100 damage splits into three queued segments")
	if events.size() == 3:
		_check(int(events[0]["trigger_frame"]) == 4, "first segment lands on hit frame 4")
		_check(int(events[1]["trigger_frame"]) == 4, "second segment lands on the same hit frame")
		_check(int(events[2]["trigger_frame"]) == 4, "third segment lands on the same hit frame")
		_check(String(events[0]["text"]) != String(events[1]["text"]),
			"segments keep their own split values")

	# ---- 3. 击败动画 ----
	var node: BattleUnit = UNIT_SCENE.instantiate()
	add_child(node)
	node.position = Vector2(50, 60)
	var dead := {
		"name": "甲", "dying": true, "node": node, "death_accum": 0.0,
		"death_frame": 0, "_death_base_position": node.position,
	}
	battle.units = [dead]
	var saw_alpha := false
	for _frame in 18:
		battle._tick_death_animations(0.06)
		if node.visible and node.modulate.a < 0.99:
			saw_alpha = true
	_check(saw_alpha, "defeat animation fades the sprite over its frames")
	_check(not bool(dead.get("dying", false)), "defeat animation finishes after 18 frames")
	_check(not node.visible, "defeated unit is hidden when the animation ends")
	battle.units = []

	# ---- 4. 状态图标沿 Y 曲线 ----
	var hud := Control.new()
	hud.size = Vector2(640, 480)
	add_child(hud)
	var unit_node := Node2D.new()
	unit_node.position = Vector2(100, 200)
	hud.add_child(unit_node)
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.position = Vector2(0, -100)
	unit_node.add_child(sprite)
	var image := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 0, 0, 1))
	var texture := ImageTexture.create_from_image(image)
	STATUS_FLOAT.popup(hud, unit_node, sprite, texture)
	var layer := STATUS_FLOAT.ensure(hud)
	layer.set_process(false)
	var list: Array = layer.draw_list()
	_check(list.size() == 1, "status icon popup creates one record")
	if list.size() == 1:
		var base_y := unit_node.position.y - 100.0 - STATUS_FLOAT.BASE_Y
		_check(is_equal_approx(list[0]["dst"].position.y, base_y + STATUS_FLOAT.Y_CURVE[0]),
			"status icon frame0 uses the damage Y curve")
		for _step in 3:
			layer._process(0.06)
		list = layer.draw_list()
		_check(list.size() == 1 and is_equal_approx(
			list[0]["dst"].position.y, base_y + STATUS_FLOAT.Y_CURVE[3]),
			"status icon frame3 reaches the -55 curve point")
		for _step in 15:
			layer._process(0.06)
		_check(layer.draw_list().is_empty(), "status icon disappears after 18 frames")

	# ---- 5. status 位新增时自动生成一次图标飘层 ----
	STATUS_FLOAT.clear(hud)
	var status_unit := {
		"status": 1 << 22, "node": unit_node, "sprite": sprite, "_status_seen": 0,
	}
	battle.units = [status_unit]
	battle._tick_status_icon_popups()
	var auto_layer := STATUS_FLOAT.ensure(battle.hud_root)
	_check(auto_layer.active_count() == 1, "new status bit spawns one floating status icon")
	battle._tick_status_icon_popups()
	_check(auto_layer.active_count() == 1, "same status bit does not spawn again")
	battle.units = []

	print("BATTLE_FIDELITY_ROUND2 ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	get_tree().quit(0 if errors.is_empty() else 1)
