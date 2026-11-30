extends Node
## 击败表现开窗取证：18 帧闪动消失（原版 43C340），并确认没有「击破」文字。
## 运行：Godot --path game tests/battle_defeat_visual_probe.tscn
## 截图：$SANGUO_DEFEAT_SHOTS（默认 /tmp/sanguo_defeat_shots）

const MAIN := preload("res://app/main/Main.tscn")

var _battle: BattleScene
var _checks := 0
var _errors := 0


func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_DEFEAT_VISUAL FAIL ", description)


func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var directory := OS.get_environment("SANGUO_DEFEAT_SHOTS")
	if directory.is_empty():
		directory = "/tmp/sanguo_defeat_shots"
	DirAccess.make_dir_recursive_absolute(directory)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(directory.path_join(name + ".png"))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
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
	await get_tree().process_frame
	var victim: Dictionary = _battle.enemies[0]
	_battle._remove_unit(victim)
	_check(bool(victim.get("dying", false)), "defeated unit enters the 18-frame animation")
	var float_labels := 0
	for child in _battle.hud_root.get_children():
		if child is BattleFloatText:
			float_labels += 1
	_check(float_labels == 0, "defeat does not spawn a 擊破 float text")
	_check(not _battle._battle_log.any(func(line): return String(line).contains("击破")),
		"battle log uses 被击败, not 击破")
	_check(victim.get("alive", true) == false, "defeated unit is logically dead at once")
	for frame in 19:
		if frame in [0, 4, 8, 12, 17]:
			await _shot("defeat_frame_%02d" % frame)
		_battle._tick_death_animations(0.06)
	_check(not bool(victim.get("dying", false)), "animation stops after 18 frames")
	_check(not (victim["node"] as Node2D).visible, "defeated unit is hidden at the end")
	print("BATTLE_DEFEAT_VISUAL ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
