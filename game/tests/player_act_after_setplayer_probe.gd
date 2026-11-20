extends Node
## Regression: SetPlayer 交出控制权后必须恢复 player_act。
##
## 场景来源：T50 出海。define 115147008 先 Disable(0) 再 SetPlayer(1758) 交出楼船，
## 脚本里没有 PlayerAct(1)。修复前 player_act 会一直保持 Disable(0) 留下的 false，
## _update_encounters() 在入口 `not player_act` 处提前 return，船能移动却永远
## 触发不了 type16 遇敌，北溟巨鲲流程卡死在海面。
##
## 本探针要求：SetPlayer 之后 GameState.player_act 与 map.player_act 都为 true，
## 且 _update_encounters 能进入（冷却会随移动衰减）。

const MAIN := preload("res://app/main/Main.tscn")
var _checks := 0
var _errors := 0

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("PLAYER_ACT_SETPLAYER FAIL ", description)

func _ready() -> void:
	# 探针自建隔离存档目录，避免继承剧情运行的 saves，也便于无 runner 直接运行。
	if OS.get_environment("SANGUO_SAVE_ROOT").is_empty():
		var isolated := "user://probe_player_act_saves"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(isolated))
		OS.set_environment("SANGUO_SAVE_ROOT", isolated)
	OS.set_environment("SANGUO_SCENE", "0")
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 5:
		await get_tree().process_frame
	var map: MapScene = main.current_map
	map.set_process(false)
	_check(map.scene_id == 0 and map.player != null, "real Main world mounted")

	# 复现脚本序列：先 Disable(0) 等价地把行动权关掉，再 SetPlayer 交出载具。
	var actor: EntityRoot = map.player
	GameState.player_act = false
	map.player_act = false
	_check(not map.player_act, "player_act cleared before SetPlayer")

	# 找一个 type200 实体作为接管目标（无则用玩家自身 id，语义一致）。
	var target_id: int = actor.entity_id
	for entity in map.entities.values():
		if entity.entity_type == 200 and entity != actor:
			target_id = entity.entity_id
			break

	map.set_player_entity(target_id)
	_check(GameState.player_act, "GameState.player_act restored after SetPlayer")
	_check(map.player_act, "map.player_act restored after SetPlayer")
	_check(GameState.controlled_entity == target_id, "controlled_entity follows SetPlayer")

	# 行为层：_update_encounters 不再因 player_act 提前返回。
	var zone: EntityRoot = null
	for entity in map.entities.values():
		if entity.entity_type == 16:
			zone = entity
			break
	if zone == null:
		print("PLAYER_ACT_SETPLAYER SKIP no type16 zone in scene 0")
	else:
		for entity in map.entities.values():
			if entity.entity_type == 16:
				entity.set_entity_enabled(entity == zone)
		zone.set_entity_enabled(true)
		zone.record.raw[61] = 3
		zone.record.raw[52] = 0
		zone.record.raw[53] = 0
		zone.record.raw[54] = 0
		map.player.set_map_position(Vector2(zone.position.x, zone.position.y))
		map.player.stop_walk()
		map._player_moved_this_tick = true
		map.encounter_cooldowns[zone.entity_id] = 3
		var before: int = int(zone.record.raw[61])
		map._update_encounters(0.1)
		var after: int = int(zone.record.raw[61])
		_check(after < before, "encounter cooldown ticks once player_act is true")

	print("PLAYER_ACT_SETPLAYER checks=%d errors=%d" % [_checks, _errors])
	get_tree().quit(0 if _errors == 0 else 1)
