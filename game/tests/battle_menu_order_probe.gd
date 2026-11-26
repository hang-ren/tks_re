extends Node
## 战斗指令菜单的顺序（用户实机确认）：
##   移動 → 攻擊 → 指令技能1 → 指令技能2 → 防禦 → 休息
## 且「脫離战场」排在「防禦」前面。
##
## 槽位语义（CharacterSkills.skill_slot_type）：0/1=指令技能(type 0)、
## 2/3=主动技能(type 1)、4/5=被动。**主动/被动都不进菜单**（用户更正）：
## 菜单只读两个指令槽，顺序 = 槽位顺序，不做「类别归并/独立技能后置」重排。
##
## 运行：godot --headless --path game tests/battle_menu_order_probe.tscn

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_MENU_ORDER FAIL ", description)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = OS.get_temp_dir().path_join("sanguo_menu_order_probe")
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
	print("BATTLE_MENU_ORDER ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _rows(unit: Dictionary) -> Array:
	var labels: Array = []
	for row in _battle._battle_command_rows(unit):
		labels.append(String(row[1]))
	return labels

func _run() -> void:
	var unit: Dictionary = _battle.allies[0]
	# 组头 43(武术技能)/83(辅助技能) + 主动技能 252/253（type 1）。
	unit["skills"] = [44, 65, 66, 84, 85, 252, 253]
	unit["character"].skill_slots = [43, 83, 252, 253, -1, -1]
	unit["moved"] = false
	var rows := _rows(unit)
	print("[menu-order] ", str(rows))
	_check(rows.size() == 6, "six rows (move/attack/2 commands/defend/wait), got %d" % rows.size())
	_check(rows[0] == "移 動", "row0 = 移動 (got %s)" % rows[0])
	_check(rows[1] == "攻 擊", "row1 = 攻擊 (got %s)" % rows[1])
	_check(rows[2] == GameData.skill_display_name(43), "row2 = 指令技能1 (got %s)" % rows[2])
	_check(rows[3] == GameData.skill_display_name(83), "row3 = 指令技能2 (got %s)" % rows[3])
	_check(rows[4] == "防 禦", "row4 = 防禦 (got %s)" % rows[4])
	_check(rows[5] == "休 息", "row5 = 休息 (got %s)" % rows[5])
	# 主动技能槽 2/3 不进菜单：装了主动技能也不多出行。
	_check(not rows.has(GameData.skill_display_name(252)) \
		and not rows.has(GameData.skill_display_name(253)),
		"type-1 active skills are not listed in the command menu")

	# 两个指令槽交换：菜单顺序跟着槽位走，不按类别重排。
	unit["character"].skill_slots = [83, 43, 252, 253, -1, -1]
	rows = _rows(unit)
	_check(rows[2] == GameData.skill_display_name(83) and rows[3] == GameData.skill_display_name(43),
		"command slots keep their own order (got %s / %s)" % [rows[2], rows[3]])
	_check(rows.size() == 6, "swapped command slots still produce six rows (got %d)" % rows.size())

	# 脫離(98)/使用物品(99) 是指令槽里的独立技能：按槽位出现，且脫離在防禦之前。
	unit["character"].skill_slots = [98, 99, -1, -1, -1, -1]
	rows = _rows(unit)
	print("[menu-order] escape case ", str(rows))
	_check(rows.size() == 6, "escape case has six rows (got %d)" % rows.size())
	_check(rows[2] == GameData.skill_name(98), "escape row is slot 0 (got %s)" % rows[2])
	_check(rows[3] == GameData.skill_name(99), "item row is slot 1 (got %s)" % rows[3])
	_check(rows[4] == "防 禦" and rows[5] == "休 息", "escape/item stay before 防禦/休息")

	# 槽 0=使用物品、槽 1=武术技能：使用物品必须排在武术技能之前（槽位顺序）。
	unit["character"].skill_slots = [99, 43, -1, -1, -1, -1]
	rows = _rows(unit)
	_check(rows[2] == GameData.skill_name(99) and rows[3] == GameData.skill_display_name(43),
		"slot order beats item/category grouping (got %s / %s)" % [rows[2], rows[3]])

	# 空槽不产生行；只有防禦/休息。
	unit["character"].skill_slots = [-1, -1, -1, -1, -1, -1]
	rows = _rows(unit)
	_check(rows.size() == 4 and rows[2] == "防 禦" and rows[3] == "休 息",
		"empty slots collapse to move/attack/defend/wait, got %s" % str(rows))
