extends Node
## 4379D9 → 44B028 → 451FA0 的战斗姓名颜色，使用真实 Main 验证。

const MAIN := preload("res://app/main/Main.tscn")
const CASES := [
	[-128, 0xff0000ff, 4], [-1, 0xff0000ff, 4], [0, 0xff0000ff, 4],
	[9, 0xff0000ff, 4], [10, 0xf7f3deff, 6], [19, 0xf7f3deff, 6],
	[20, 0xffff00ff, 8], [99, 0xffff00ff, 8], [100, 0x00ffffff, 2],
	[101, 0xffff00ff, 2], [127, 0xffff00ff, 2],
	[128, 0xff0000ff, 4], [255, 0xff0000ff, 4],
]

var _checks := 0
var _errors := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("battle_hud_faction_color_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main loads battle 9")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.active = battle.allies[0]
	battle._state = "menu"
	var actor: Dictionary = battle.active
	var unit: Dictionary = battle.enemies[0].duplicate()
	var hud: BattleHud = battle.battle_hud
	for entry: Array in CASES:
		unit["battle_faction"] = int(entry[0])
		hud.refresh_active(unit)
		_check(hud.name_label.get_theme_color("font_color").to_rgba32() == int(entry[1]),
			"faction %d uses original packed RGBA %08x" % [int(entry[0]), int(entry[1])])
		hud.refresh_party(unit, [unit])
		var slot: TextureRect = hud.party_strip.get_child(0)
		_check(slot.texture == battle._wm_texture(9, int(entry[2])),
			"faction %d uses original queue frame %d" % [int(entry[0]), int(entry[2])])
	for faction in [0, 10, 20, 100]:
		unit["battle_faction"] = faction
		hud.refresh_party(unit, [unit])
		hud.set_selection("攻 擊", actor, unit)
		var expected: int = {0: 0xff0000ff, 10: 0xf7f3deff,
			20: 0xffff00ff, 100: 0x00ffffff}[faction]
		_check(hud.name_label.get_theme_color("font_color").to_rgba32() == expected
			and hud.get_node("ActionPortrait/Face").texture
				== battle._portrait_texture(int(actor.portrait)),
			"selection preserves faction %d name and actor portrait" % faction)
		await _capture("faction_%d" % faction)
	print("BATTLE_HUD_FACTION_COLOR ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_HUD_FACTION_COLOR FAIL ", description)

func _capture(name: String) -> void:
	var directory := OS.get_environment("SANGUO_FACTION_COLOR_SHOTS")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(directory.path_join(name + ".png")) == OK,
		"window screenshot " + name)
