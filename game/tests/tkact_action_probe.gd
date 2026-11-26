extends Node
## C9 TKAct 多层动作数据与运行时绑定探针。
## 数据链和真实 Main 战斗动作绘制；截图不替代原版 Windows 运行对照。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
var _errors: Array[String] = []
var _checks := 0
var _main: Node

func _ready() -> void:
	_check(GameData.tkact_records.size() == 650, "TKAct record count")
	var action := GameData.tkact_action(3)
	_check(int(action.get("total_frames", 0)) == 20, "TKAct 3 total frames")
	_check(action.get("dirs", []).size() == 4, "TKAct 3 direction rows")
	var types: Array[int] = []
	for layer in action.get("layers", []):
		types.append(int(layer.get("type", 0)))
	_check(types == [1, 2, 2, 3, 3], "TKAct 3 layer types")
	_check(int(action.get("layers", [])[0].get("block", -1)) == 3, "TKAct 3 Aa block")
	_check(int(action.get("layers", [])[1].get("block", -1)) == 280, "TKAct 3 Af block")
	_check(int(action.get("layers", [])[1].get("tick_interval", 0)) == 1, "TKAct 3 Af tick interval")
	_check(int(action.get("layers", [])[1].get("direction_mode", 0)) == 4, "TKAct 3 Af direction mode")
	_check(int(action.get("layers", [])[0].get("dir_frame_offset", 0)) == 8, "TKAct 3 Aa direction stride")
	var moving := GameData.tkact_action(5)
	_check(int(moving.get("layers", [])[1].get("move_mode", 0)) == 2, "TKAct 5 directional movement")
	_check(int(moving.get("layers", [])[1].get("step_delta", 0)) == 1, "TKAct 5 movement acceleration")
	_check(GameData.action_event_frames(GameData.tkact_action(28)) == [4, 12], "TKAct 28 event frames")
	_check(GameData.action_event_frames(GameData.tkact_action(29)) == [4, 8, 12], "TKAct 29 event frames")
	_check(GameData.action_event_frames({"total_frames": 10, "event_frames": [2, 5, 5, 8]}) == [2, 5], "strict event prefix")
	_check(GameData.split_action_damage(40, 3) == [14, 13, 13], "damage split 40/3")
	_check(GameData.split_action_damage(41, 3) == [14, 14, 13], "damage split 41/3")
	_check(GameData.split_action_damage(120, 2) == [60, 60], "damage split 120/2")
	var blended := GameData.tkact_action(349)
	_check(int(blended.get("layers", [])[1].get("blend_mode", 0)) == 2, "TKAct 349 additive blend")

	var skill_action := GameData.skill_anim(36, 11)
	_check(int(skill_action.get("tkact", -1)) == 7, "WarPC skill 11 TKAct binding")
	_check(skill_action.get("layers", []).size() == 4, "skill action keeps all layers")
	_check(int(skill_action.get("layers", [])[0].get("type", 0)) == 1, "skill action Aa layer")
	_check(int(skill_action.get("layers", [])[1].get("type", 0)) == 2, "skill action Af layer")

	var multi := 0
	for tkact_id in GameData.tkact_records.size():
		if GameData.tkact_action(tkact_id).get("layers", []).size() >= 2:
			multi += 1
	_check(multi == 589, "multi-layer TKAct records remain addressable")

	await _test_paralysis()
	_main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	if _errors.is_empty():
		print("TKACT_ACTION PASS checks=", _checks)
	else:
		for error in _errors:
			push_error(error)
		print("TKACT_ACTION FAIL errors=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _test_paralysis() -> void:
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	await get_tree().process_frame
	_main.current_map.process_mode = Node.PROCESS_MODE_DISABLED
	var battle: Control = _main.battle_ui
	for mapping in [[2, 76, 11, 11], [38, 76, 11, 11], [16, 170, 47, 12], [52, 170, 47, 12]]:
		var character_id := int(mapping[0])
		var act_id := int(mapping[1])
		var block := int(mapping[2])
		var stride := int(mapping[3])
		var action := GameData.skill_anim(character_id, 27)
		_check(int(action.get("tkact", -1)) == act_id, "paralysis chain %d" % character_id)
		var original: Dictionary = GameData.tkact_records[act_id]
		_check(_slots(original.dirs[3]) == [3, 4, 5, 4, 2, 0, 0, 0],
			"original malformed row retained %d" % character_id)
		_check(_slots(action.dirs[3]) == [3, 4, 5, 1, 2, 0, 0, 0],
			"paralysis restores sole Aa layer %d" % character_id)
		for group in 4:
			var frame_matches := true
			for tick in int(action.total_frames):
				var expected := Assets.load_texture("jvg/Aa/b%03d/f%04d.png" % [
					block, group * stride + mini(tick, stride - 1)], true)
				var found := false
				for visual: Dictionary in battle._action_visuals(action, group, tick):
					if visual.texture == expected and expected != null:
						found = true
				frame_matches = frame_matches and found
			_check(frame_matches, "paralysis Aa frames char%d group%d" % [character_id, group])
		var source_dirs: Array = original.dirs.duplicate(true)
		action.dirs[3][3] = 8
		_check(GameData.skill_anim(character_id, 27).dirs[3][3] == 1,
			"action row mutations do not leak %d" % character_id)
		original.dirs = source_dirs
	# The other 648 records retain their source direction rows.
	var unchanged := true
	for act_id in GameData.tkact_records.size():
		if act_id != 76 and act_id != 170:
			unchanged = unchanged and GameData.tkact_action(act_id).dirs == GameData.tkact_records[act_id].dirs
	_check(unchanged, "unreviewed direction rows unchanged")
	var source_row: Array = GameData.tkact_records[170].dirs[3]
	GameData.tkact_records[170].dirs[3] = [1, 2, 3, 4, 5, 0, 0, 0]
	_check(_slots(GameData.tkact_action(170).dirs[3]) == [1, 2, 3, 4, 5, 0, 0, 0],
		"correction requires exact source row")
	GameData.tkact_records[170].dirs[3] = source_row

	_check(battle._setup_battle(101), "actual Main battle setup")
	if battle.allies.is_empty() or battle.enemies.is_empty():
		return
	var previous: Dictionary = battle.allies[0]
	var caster: Dictionary = battle._make_party_unit(16, int(previous.slot))
	var target: Dictionary = battle.enemies[0]
	battle.units[battle.units.find(previous)] = caster
	battle.allies[0] = caster
	previous.node.queue_free()
	battle._unit_hud_root(previous).queue_free()
	battle._place_unit(caster, previous.cell, 3)
	battle.active = caster
	battle._refresh_all_ui()
	caster["action_active"] = true
	caster["action_record"] = GameData.skill_anim(16, 27)
	caster["action_frame"] = 5
	var node: BattleUnit = caster.node
	battle.show()
	var shot_prefix := OS.get_environment("SANGUO_TKACT_SHOT")
	for group in 4:
		caster["anim_group"] = group
		battle._render_action_frame(caster)
		var expected := Assets.load_texture("jvg/Aa/b047/f%04d.png" % (group * 12 + 5), true)
		var found := false
		for sprite: Sprite2D in node.action_sprites:
			found = found or (sprite.visible and sprite.texture == expected)
		_check(found and not node.sprite.visible,
			"Main BattleUnit overlays Aa group%d and hides the Awt idle layer" % group)
		if not shot_prefix.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(get_viewport().get_texture().get_image().save_png("%s_dir%d.png" % [shot_prefix, group]) == OK,
				"Main action screenshot group%d" % group)
	target["cell"] = caster.cell + Vector2i(-1, 0)
	var started := func(_action: Dictionary) -> void:
		var found := false
		var expected := Assets.load_texture("jvg/Aa/b047/f0036.png", true)
		for sprite: Sprite2D in node.action_sprites:
			found = found or (sprite.visible and sprite.texture == expected)
		_check(found and int(caster.anim_group) == 3, "actual cast keeps Aa facing upper left")
	await battle._play_attack_anim(caster, target, 27, started)
	_check(not bool(caster.action_active) and caster.action_record.is_empty()
		and node.sprite.visible, "cast restores idle body")
	battle.hide()
	battle._cleanup()

func _slots(row: Array) -> Array[int]:
	var result: Array[int] = []
	for value in row:
		result.append(int(value))
	return result

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[tkact_action] PASS ", label)
	else:
		_errors.append(label)
		print("[tkact_action] FAIL ", label)
