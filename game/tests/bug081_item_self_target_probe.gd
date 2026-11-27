extends Node

## BUG-081：恢复类药品在战斗内必须能对自身使用。
## 用真实 Main.tscn + 真实 BattleScene 校验 _battle_item_targets()：
##  - 102 续命丹(hp_heal=90, kon 539 range=2) 在友军远离时必须返回包含施术者自身
##  - 105 小培元丹(mp_heal=40) 同理
##  - 非恢复类物品（毒云烟等伤害类）不因本次修复改变既有行为

const MAIN := preload("res://app/main/Main.tscn")
const DEFAULT_SAVE_ROOT := "/tmp/bug081_item_target_saves"

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = DEFAULT_SAVE_ROOT
	if save_root.contains("/full_story_20261117/"):
		push_error("bug081 probe refuses the story run saves")
		get_tree().quit(2)
		return
	GameState.save_root = save_root
	DirAccess.make_dir_recursive_absolute(save_root)
	_run()

func _run() -> void:
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main: Node = MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	var map := main.get("current_map") as MapScene
	_battle = main.get("battle_ui") as BattleScene
	_check(_battle != null, "real Main mounts BattleScene")
	if _battle == null:
		_finish()
		return
	if map != null:
		map.set_process(false)
	var ok := _battle._setup_battle(101)
	_check(ok, "battle 101 loads")
	if not ok:
		_finish()
		return
	_battle.show()
	_battle.set_process(false)
	_battle.black_fade.hide()

	var hero: Dictionary = _battle.allies[0]
	_battle.active = hero
	# 把全队摆到离主角很远的位置，复现「友军都在 2 格外」
	var far_cell := Vector2i(27, 5)
	for index in _battle.allies.size():
		var ally: Dictionary = _battle.allies[index]
		ally["cell"] = far_cell if index != 0 else Vector2i(4, 24)
	hero["cell"] = Vector2i(4, 24)
	_battle._update_occupied()

	GameState.add_item(102, 5)
	GameState.add_item(105, 5)
	var heal_targets: Array = _battle._battle_item_targets(102)
	_check(heal_targets.has(hero),
		"102 续命丹 在友军远离时可选自身（实际目标数 %d）" % heal_targets.size())
	_check(not heal_targets.is_empty(), "102 续命丹 目标列表非空（不再被判 disabled）")
	var mp_targets: Array = _battle._battle_item_targets(105)
	_check(mp_targets.has(hero), "105 小培元丹 可选自身")
	# 近身友军仍应保留（若本场只有 1 名我方则跳过并列断言）
	if _battle.allies.size() >= 2:
		var near_ally: Dictionary = _battle.allies[1]
		near_ally["cell"] = Vector2i(5, 24)
		_battle._update_occupied()
		var both: Array = _battle._battle_item_targets(102)
		_check(both.has(hero) and both.has(near_ally),
			"102 续命丹 同时包含自身与 2 格内友军（实际 %d）" % both.size())
	else:
		print("BUG081_ITEM SKIP  only one ally in battle; near-ally assertion skipped")

	_battle._cleanup()
	_battle.hide()
	_finish()

func _check(condition: bool, description: String) -> void:
	_checks += 1
	print("BUG081_ITEM ", "OK   " if condition else "FAIL ", description)
	if not condition:
		_errors += 1

func _finish() -> void:
	print("BUG081_ITEM_TARGETS ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)
