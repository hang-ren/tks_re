extends Node
## C9 TKAct 多层动作数据与运行时绑定探针。
## 只验证原版数据链解析，不替代真实战斗截图验收。

var _errors: Array[String] = []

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

	if _errors.is_empty():
		print("TKACT_ACTION PASS")
	else:
		for error in _errors:
			push_error(error)
		print("TKACT_ACTION FAIL errors=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("[tkact_action] PASS ", label)
	else:
		_errors.append(label)
		print("[tkact_action] FAIL ", label)
