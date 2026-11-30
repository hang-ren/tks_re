extends Node

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty() or save_root.contains("/full_story_20261117/"):
		push_error("bug061_cast_sprite_probe requires isolated saves")
		get_tree().quit(2)
		return

	var main := MAIN.instantiate()
	add_child(main)
	for _frame in 8:
		await get_tree().process_frame
	main.title_screen.hide()
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)

	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(101), "real Main battle fixture starts")
	if battle.allies.is_empty():
		_finish(main, battle)
		return
	var caster: Dictionary = {}
	for unit: Dictionary in battle.allies:
		if int(unit.get("id", -1)) == 0:
			caster = unit
			break
	_check(not caster.is_empty(), "battle fixture includes the protagonist")
	if caster.is_empty():
		_finish(main, battle)
		return

	var action := GameData.skill_anim(0, 11)
	_check(int(action.get("tkact", -1)) == 7,
		"skill 11 follows the protagonist's WarPC-to-TKKon-to-TKAct mapping")
	var action_types: Array[int] = []
	for layer: Dictionary in action.get("layers", []):
		action_types.append(int(layer.get("type", 0)))
	_check(action_types.has(1) and action_types.has(2) and action_types.has(3),
		"TKAct 7 contains a character layer and separate effect layers")

	battle.show()
	battle.black_fade.hide()
	caster["action_record"] = action
	caster["action_frame"] = 3
	battle._render_action_frame(caster)
	await get_tree().process_frame
	var unit_node: BattleUnit = caster.get("node") as BattleUnit
	_check(unit_node != null and unit_node.sprite.visible,
		"base character sprite remains visible during TKAct rendering")
	_check(unit_node != null and unit_node.sprite.texture != null,
		"base character sprite retains its character texture during TKAct rendering")
	var character_layer_visible := false
	var effect_layer_visible := false
	if unit_node != null:
		for index in unit_node.action_sprites.size():
			var layer := unit_node.action_sprites[index]
			if not layer.visible or layer.texture == null:
				continue
			var layer_type := int(action.get("layers", [])[index].get("type", 0)) \
				if index < action.get("layers", []).size() else 0
			character_layer_visible = character_layer_visible or layer_type == 1
			effect_layer_visible = effect_layer_visible or layer_type in [2, 3]
	_check(character_layer_visible,
		"TKAct character layer is rendered with the base character sprite")
	_check(effect_layer_visible, "TKAct effect layer is rendered with the character")

	var screenshot_path := save_root.path_join("bug061_cast_sprite.png")
	if DisplayServer.get_name() != "headless":
		var viewport_texture := get_viewport().get_texture()
		var image := viewport_texture.get_image()
		_check(image != null and image.save_png(screenshot_path) == OK,
			"cast frame screenshot is saved to the isolated run directory")
	else:
		_check(true, "headless cast frame has no drawable viewport texture")
	caster["action_record"] = {}
	caster["action_frame"] = 0
	unit_node.clear_action_visuals()
	_check(unit_node != null and unit_node.sprite.visible,
		"base character sprite remains visible after TKAct rendering")
	_finish(main, battle)

func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_errors.append(description)

func _finish(main: Node, battle: BattleScene) -> void:
	battle.cancel()
	main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	print("BUG061_CAST_SPRITE %s checks=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "FAIL", _checks, _errors.size()])
	for error in _errors:
		push_error(error)
	get_tree().quit(0 if _errors.is_empty() else 1)
