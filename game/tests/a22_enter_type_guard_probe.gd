extends Node
## A22 核对：ENTER 键在物品/装备界面的类型隔离。
##
## 原版依据（TKSSuite 逆向报告，见
## tools/TKSSuite/docs/item_editor/ENTER键导致武器道具使用错误BUG分析报告.md）：
##   - `4039B4` ENTER(0x0D) 落入 default → `411C1C(11, 0x0D, ...)`，不设状态 flag；
##   - `411C1C` 写 `78E24E=11`、`78E26E=按键码`；`411CE0` 只有显式调用才清消息
##     → 同一条消息可被多个处理函数重复处理；
##   - `41F318`（0x41F318）在子面板<4 时对未装备物品直接 `sub_41DFDC(...,1)`（使用），
##     `(v3-4)<2` 时对非主角直接 `v9=1` 装备——**均无物品类型校验**。
##     这是「ENTER 吃武器 / 骗 JP」的原版缺陷。
##
## 复刻端用 `tab_code` 分类筛选（GameMenuData.gd:49 / :62）从源头隔离，
## 因此不会重现该缺陷。本探针固化这一"已修复"性质，防止未来回退。
##
## 注意：本探针验证的是复刻端与有缺陷原版之间的**已知合理差异**，
## 不是行为对齐。按 AGENTS.md 保真原则，不把候选差分写入游戏数据。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")

var checks := 0
var errors: Array[String] = []
var _main: Node

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	await _run()
	print("A22_ENTER_TYPE_GUARD ", "PASS" if errors.is_empty() else "FAIL",
		" checks=", checks, " errors=", errors.size())
	for error in errors:
		push_error(error)
	await Audio.shutdown()
	get_tree().quit(0 if errors.is_empty() else 1)

func _run() -> void:
	# ---- 静态：分类筛选用 tab_code，不是单一列表 ----
	var data_src := FileAccess.get_file_as_string("res://features/ui/menu/GameMenuData.gd")
	_check("inventory_rows_filters_by_tab_code",
		data_src.contains("tab_code") and data_src.contains("!= category"))
	var menu_src := FileAccess.get_file_as_string("res://features/ui/GameMenu.gd")
	_check("enter_routes_to_page_handlers",
		menu_src.contains("KEY_ENTER") and menu_src.contains("_on_item_click")
		and menu_src.contains("_on_equip_click"))

	# ---- 真实数据：每个 tab_code 的候选列表互不混入 ----
	# 本项只验证菜单数据层的分类隔离，不需要地图；菜单是独立场景。
	GameState.reset_new_game()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	for _frame in 60:
		await get_tree().process_frame
		if _main.get_node_or_null("%GameMenu") != null:
			break

	var menu := _main.get_node_or_null("%GameMenu") as GameMenu
	_check("game_menu_present", menu != null)
	if menu == null:
		await _cleanup_main()
		return
	var data = menu._data
	GameState.add_character(1)
	GameState.party.assign([0, 1])
	GameState.items[6001] = 1
	GameState.items[8013] = 1
	GameState.items[8012] = 1
	GameState.items[329] = 1

	# The item page marks character restrictions from equip_type and the
	# character's use_right_item mask. It does not fold in scene availability.
	data._state.party_index = 0
	_check("protagonist_can_select_item_mask_3",
		not data.inventory_item_disabled(6001))
	_check("protagonist_can_select_item_mask_4",
		not data.inventory_item_disabled(8013))
	data._state.party_index = 1
	_check("party_member_can_select_overlapping_item_mask",
		not data.inventory_item_disabled(6001))
	_check("party_member_cannot_select_unmatched_item_mask",
		data.inventory_item_disabled(8013))

	# 41928C / 42485C both compare the complete permission masks directly.
	for member_id in [0, 1]:
		data._state.party_index = member_id
		var allowed := int(GameData.warpc(member_id).get("use_right_item", 0))
		for item_id in GameData.item_records:
			var record := GameData.item(int(item_id))
			if int(record.get("tab_code", -1)) != 1:
				continue
			var permitted := (allowed & int(record.get("equip_type", 0))) != 0
			for in_battle in [false, true]:
				_check("item_mask_%d_%d_%s" % [member_id, item_id, in_battle],
					GameState.can_use_item(member_id, int(item_id), in_battle), permitted)
			_check("item_list_mask_%d_%d" % [member_id, item_id],
				not data.inventory_item_disabled(int(item_id)), permitted)

	var protagonist := GameState.character(0)
	var hp_before := int(protagonist.base_hp)
	var mp_before := int(protagonist.base_mp)
	protagonist.skill_states[58] = 1
	_check("other_member_cannot_use_yulinglong", not GameState.use_item_on(1, 8013))
	_check("rejected_use_keeps_yulinglong", GameState.item_count(8013), 1)
	_check("protagonist_uses_yulinglong", GameState.use_item_on(0, 8013))
	_check("successful_use_consumes_yulinglong", GameState.item_count(8013), 0)
	_check("yulinglong_increases_base_hp", int(protagonist.base_hp), hp_before + 5)
	_check("yulinglong_increases_base_mp", int(protagonist.base_mp), mp_before + 5)
	_check("yulinglong_unlocks_waiting_skill", int(protagonist.skill_states[58]), 10)
	_check("consumed_yulinglong_cannot_be_reused", not GameState.use_item_on(0, 8013))

	# Equipment candidates require every equipment-type bit to be permitted.
	data._state.party_index = 1
	var weapon_rows: Array = data.equip_candidates(2)
	_check("weapon_mask_2_is_eligible", weapon_rows.has(8012))
	_check("weapon_mask_4_is_filtered", not weapon_rows.has(329))

	# 给背包塞入覆盖各 tab 的物品，验证过滤不串类。
	GameState.items[101] = 1
	GameState.items[201] = 1
	GameState.items[301] = 1
	var seen_categories := {}
	for category in 6:
		var rows: Array = data.inventory_rows(category)
		var extra := 0
		for item_id in rows:
			var code := int(GameData.item(int(item_id)).get("tab_code", 0))
			if code != category:
				extra += 1
		_check("inventory_tab_%d_has_no_foreign_items" % category, extra, 0)
		seen_categories[category] = rows.size()

	# 装备候选同样必须按类别过滤（原版 41F318 非主角可装备任意物品）。
	for category in [2, 3, 4]:
		var rows: Array = data.equip_candidates(category)
		var foreign := 0
		for item_id in rows:
			var code := int(GameData.item(int(item_id)).get("tab_code", 0))
			# 已装备的那一件允许出现在列表里（GameMenuData.gd:66-72 的例外）。
			var equipped: Array = data.character().get("equipment", [])
			if code != category and not equipped.has(int(item_id)):
				foreign += 1
		_check("equip_candidates_%d_has_no_foreign_items" % category, foreign, 0)

	await _cleanup_main()

func _check(label: String, actual: Variant, expected: Variant = true) -> void:
	checks += 1
	if actual != expected:
		errors.append("%s actual=%s expected=%s" % [label, str(actual), str(expected)])

func _cleanup_main() -> void:
	if _main != null and is_instance_valid(_main):
		var map := _main.get("current_map") as MapScene
		if map != null and is_instance_valid(map):
			map._abort_scripts_and_walks()
		_main.queue_free()
		_main = null
	await get_tree().process_frame
