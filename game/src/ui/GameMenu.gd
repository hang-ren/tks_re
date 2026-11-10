extends Control
class_name GameMenu

signal load_requested
signal closed
signal member_dismissed(member_id: int)

const PAGE_NAMES := ["状态", "技能", "物品", "装备", "队伍", "系统"]
const PAGE_KEYS := ["status", "skills", "items", "equip", "party", "system"]
const STAT_LABELS := [
	["攻击", 244], ["防御", 267], ["命中", 290], ["闪避", 313],
	["速度", 336], ["幸运", 359], ["悟性", 382], ["移动", 405],
]
const STAT_KEYS := ["atk", "def", "hit", "eva", "spd", "luk", "wis", "mov"]
const SKILL_SLOT_ICONS := [58, 58, 59, 59, 60, 61]
const SKILL_CATEGORY_NAMES := ["指令", "主动", "被动", "移动"]
const EQUIP_SLOT_NAMES := ["武器", "防具", "饰品一", "饰品二"]
const TEAM_TABS := ["团队", "记事", "功绩", "历史"]
const ITEM_CATEGORY_NAMES := ["药品", "道具", "武器", "防具", "饰品", "特殊"]

var _canvas: Control
var _page := 0
var _party_index := 0
var _skill_category := 0
var _skill_focus := -1
var _skill_row := 0
var _skill_scroll := 0
var _item_category := 0
var _item_row := 0
var _item_scroll := 0
var _equip_slot := 0
var _equip_row := 0
var _equip_scroll := 0
var _team_tab := 0
var _journal_page := 0
var _save_mode := 0
var _save_page := 0
var _hover := Vector2(-1, -1)
var _click_row := -1
var _detail_item := -1

var _mu_paths: Array = []
var _mu_meta: Array = []
var _bg: Texture2D
var _save_bg: Texture2D

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_sprites()
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas.draw.connect(_draw_menu)
	_canvas.gui_input.connect(_on_canvas_input)
	add_child(_canvas)
	hide()

func _load_sprites() -> void:
	var manifest = Assets.load_json("jvg/Mu/manifest.json")
	if manifest != null:
		for block in manifest.get("blocks", []):
			for frame in block.get("frames", []):
				_mu_paths.append(String(frame.get("png", "")))
				_mu_meta.append(frame)
	_bg = Assets.load_texture("gxp/mb.png")
	_save_bg = Assets.load_texture("gxp/save.png")

func open(page: String = "") -> void:
	if visible:
		return
	if not page.is_empty():
		if page == "save":
			_page = 5
			_save_mode = 2
		else:
			var index := PAGE_KEYS.find(page)
			if index >= 0:
				_page = index
	if GameState.party.is_empty():
		_party_index = 0
	else:
		_party_index = clampi(_party_index, 0, GameState.party.size() - 1)
	_skill_focus = -1
	_click_row = -1
	show()
	get_tree().paused = true
	Audio.play_bgm(0)
	_canvas.queue_redraw()

func close() -> void:
	if not visible:
		return
	if _save_mode > 0:
		_save_mode = 0
		_canvas.queue_redraw()
		return
	hide()
	get_tree().paused = false
	closed.emit()

func _member_id() -> int:
	if GameState.party.is_empty():
		return 0
	_party_index = clampi(_party_index, 0, GameState.party.size() - 1)
	return int(GameState.party[_party_index])

func _character() -> Dictionary:
	return GameState.character(_member_id())

func _mu(frame: int) -> Texture2D:
	if frame < 0 or frame >= _mu_paths.size():
		return null
	return Assets.load_texture("jvg/Mu/" + String(_mu_paths[frame]))

func _mu_offset(frame: int) -> Vector2:
	if frame < 0 or frame >= _mu_meta.size():
		return Vector2.ZERO
	return Vector2(int(_mu_meta[frame].get("x_off", 0)), int(_mu_meta[frame].get("y_off", 0)))

func _blit(frame: int, x: float, y: float, alpha: float = 1.0) -> void:
	var texture := _mu(frame)
	if texture == null:
		return
	var rect := Rect2(x + _mu_offset(frame).x, y + _mu_offset(frame).y, texture.get_width(), texture.get_height())
	_canvas.draw_texture_rect(texture, rect, false, Color(1, 1, 1, alpha))

func _panel(frame: int, x: float, y: float, alpha32: int = 32) -> void:
	_blit(frame, x, y, alpha32 / 32.0)

func _text(text_value: String, x: float, y: float, color_index: int = 16, size: int = 24, shadow := false) -> void:
	MenuFont.draw(_canvas, text_value, x, y, size, MenuFont.palette(color_index), shadow)

func _text_right(text_value: String, right_x: float, y: float, color_index: int = 16, size: int = 24) -> void:
	_text(text_value, right_x - MenuFont.text_width(text_value, size), y, color_index, size)

func _draw_menu() -> void:
	if _bg != null:
		_canvas.draw_texture_rect(_bg, Rect2(0, 0, 640, 480), false)
	if _save_mode > 0:
		_draw_save_page()
		return
	_draw_tabs()
	_draw_roster()
	match _page:
		0: _draw_status()
		1: _draw_skills()
		2: _draw_items()
		3: _draw_equip()
		4: _draw_party()
		5: _draw_system()

func _draw_tabs() -> void:
	for j in 6:
		_blit(74 + j if _page == j else 68 + j, 209 + 72 * j, 6)

func _draw_roster() -> void:
	var party := GameState.party
	for row in mini(party.size(), 6):
		var member_id := int(party[row])
		var character := GameState.character(member_id)
		var name := GameData.character_name(member_id)
		var hp := int(character.get("hp", 0))
		var max_hp := maxi(1, int(character.get("max_hp", 1)))
		var mp := int(character.get("mp", 0))
		var max_mp := maxi(1, int(character.get("max_mp", 1)))
		var hp_color := _hpmp_color(hp, max_hp)
		var mp_color := _hpmp_color(mp, max_mp)
		var y := 79 * row
		var portrait := _portrait_frame(member_id)
		if row == _party_index:
			_blit(0, 7, y + 3)
			_blit(row + 1, 208, 42)
			_text(name, 80, y + 4, 19, 24, true)
			_text("生命", 80, y + 27, 20, 24, true)
			_text("内力", 80, y + 50, 21, 24, true)
			_text(str(hp), 128, y + 27, hp_color, 24, true)
			_text(str(mp), 128, y + 50, mp_color, 24, true)
			_blit(portrait, 7, y + 4)
		else:
			_text(name, 76, y + 8, 16)
			_text("生命", 80, y + 27, 16)
			_text("内力", 80, y + 50, 16)
			_text(str(hp), 128, y + 27, hp_color)
			_text(str(mp), 128, y + 50, mp_color)
			_blit(0, 3, y + 7, 10.0 / 32.0)
			_blit(portrait, 3, y + 8, 15.0 / 32.0)

func _hpmp_color(current: int, maximum: int) -> int:
	if current * 2 < maximum:
		return 18
	if current >= maximum:
		return 16
	return 19

func _portrait_frame(member_id: int) -> int:
	var record := GameData.warpc(member_id)
	if record.is_empty():
		return -1
	var raw: Array = record.get("_raw16", [])
	var override := int(raw[261]) if raw.size() > 261 else 0
	if override > 0:
		return override
	return int(record.get("portrait", 0)) + 211

func _draw_status() -> void:
	var character := _character()
	_panel(10, 460, 61, 15)
	_panel(8, 209, 45, 10)
	_panel(9, 214, 55, 13)
	_blit(7, 210, 50)

	var equipment: Array = character.get("equipment", [])
	for i in 4:
		_blit([62, 64, 66, 66][i], 450, 80 + 35 * i)
		var item_id := int(equipment[i]) if i < equipment.size() else -1
		if item_id > 0:
			_text(GameData.item_name(item_id), 480, 80 + 35 * i, 16)

	var slots: Array = character.get("skill_slots", [])
	for i in 6:
		_blit(SKILL_SLOT_ICONS[i], 450, 240 + 36 * i)
		var skill_id := int(slots[i]) if i < slots.size() else -1
		if skill_id >= 0:
			_text(GameData.skill_name(skill_id), 490, 36 * i + 247, 16)

	var hp := int(character.get("hp", 0))
	var max_hp := maxi(1, int(character.get("max_hp", 1)))
	var mp := int(character.get("mp", 0))
	var max_mp := maxi(1, int(character.get("max_mp", 1)))
	var rows := [
		["等级:", 60, str(int(character.get("level", 1)))],
		["生命:", 83, "%d/%d" % [hp, max_hp]],
		["内力:", 106, "%d/%d" % [mp, max_mp]],
		["经验:", 129, str(int(character.get("exp", 0)))],
		["升级:", 152, str(int(character.get("exp_next", 1)))],
	]
	for entry in rows:
		_text(String(entry[0]), 220, int(entry[1]), 21)
		_text(String(entry[2]), 280, int(entry[1]), 16)

	for i in 8:
		_text(String(STAT_LABELS[i][0]) + ":", 220, int(STAT_LABELS[i][1]), 20)
		_text(str(int(character.get(STAT_KEYS[i], 0))), 280, int(STAT_LABELS[i][1]), 16)
	_text("技能点数", 220, 428, 20)
	_text("%6d" % int(character.get("jp", 0)), 316, 428, 16)

	var raw: Array = GameData.warpc(_member_id()).get("_raw16", [])
	var shown := 0
	if raw.size() >= 51:
		for k in 8:
			var packed := int(raw[43 + k]) & 0xFFFF
			var icon_id := packed & 0xFF
			var flag := (packed >> 8) & 0xFF
			if icon_id == 0 or flag == 0:
				continue
			if shown < 4:
				_blit(icon_id + 241, 40 * shown + 280, 175)
			else:
				_blit(icon_id + 241, 40 * shown + 120, 210)
			shown += 1

func _learnable_skills(category: int) -> Array:
	var character := _character()
	var states: Dictionary = character.get("skill_states", {})
	var rows: Array = []
	for skill_id in range(0, 344):
		var state := int(states.get(skill_id, 0))
		if state <= 0:
			continue
		var record := GameData.skill(skill_id)
		if record.is_empty():
			continue
		# 指南 §4.3：四页签分类 = TKSkill.type 0/1/2/3（指令/主动/被动/移动）
		if int(record.get("type", 0)) != category:
			continue
		rows.append([skill_id, state])
	rows.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	return rows

## 原版 sub_418C90：`wvsprintfA("%-10.10s%4d")` —— 名字按字节补空格到 10 字节，
## 消耗占 4 位紧跟其后（名字全/半角不同→消耗列随字节数浮动）。这里按字符近似补齐。
func _skill_name_field(name: String) -> String:
	var used := 0
	var out := ""
	for ch in name:
		var width := 1 if ch.unicode_at(0) < 0x80 else 2
		if used + width > 10:
			break
		out += ch
		used += width
	while used < 10:
		out += " "
		used += 1
	return out + " "

func _draw_skills() -> void:
	var character := _character()
	var rows := _learnable_skills(_skill_category)
	_skill_row = clampi(_skill_row, 0, maxi(0, rows.size() - 1))
	_skill_scroll = clampi(_skill_scroll, 0, maxi(0, rows.size() - 10))
	_skill_scroll = mini(_skill_scroll, _skill_row)
	if _skill_row >= _skill_scroll + 10:
		_skill_scroll = _skill_row - 9

	_panel(16, 247, 67, 15)
	_panel(8, 209, 45, 10)
	_blit(7, 210, 50)
	_panel(11, 214, 55, 13)
	_panel(12, 220, 139, 15)
	_panel(13, 452, 303, 15)
	_panel(14, 335, 59, 15)

	for i in 4:
		if _skill_focus == i:
			_blit(20, 42 * i + 219, 98)
			_blit(58 + i, 42 * i + 220, 99)
		else:
			_blit(58 + i, 42 * i + 220, 99)
			_blit(17, 42 * i + 220, 99, 15.0 / 32.0)

	var slots: Array = character.get("skill_slots", [])
	for i in 6:
		if _skill_focus == i + 4:
			_blit(20, 443, 35 * i + 65)
		_blit(SKILL_SLOT_ICONS[i], 445, 35 * i + 65)
		var skill_id := int(slots[i]) if i < slots.size() else -1
		if skill_id >= 0:
			var slot_skill_type := int(GameData.skill(skill_id).get("type", 0))
			var color := 1 if slot_skill_type != GameState.skill_slot_type(i) else 16
			_panel(15, 485, 35 * i + 69, 10)
			_text(GameData.skill_name(skill_id), 486, 35 * i + 70, color)

	_text("技能点数", 235, 60, 16)
	_text("%6d" % int(character.get("jp", 0)), 331, 60, 16)

	var visible_rows := mini(10, maxi(0, rows.size() - _skill_scroll))
	for row in visible_rows:
		var entry: Array = rows[_skill_scroll + row]
		var skill_id := int(entry[0])
		var state := int(entry[1])
		var selected := _skill_scroll + row == _skill_row
		if selected:
			_blit(80, 228, 31 * row + 143, 15.0 / 32.0)
		var color := 1 if state >= 20 else (2 if selected else 16)
		# 组头（sub_count>0，如「武术技能」）在原版列表里固定用红色标题行
		if int(GameData.skill(skill_id).get("sub_count", -1)) > 0:
			color = 2
		var name := GameData.skill_display_name(skill_id)
		if _skill_focus < 4:
			var cost := GameState.learn_skill_cost(_member_id(), skill_id)
			_text(_skill_name_field(name), 240, 31 * row + 145, color)
			_text_right(str(cost), 408, 31 * row + 145, color)
		else:
			_text(name, 240, 31 * row + 145, color)

	if _skill_scroll > 0:
		_blit(21, 390, 98)
	if _skill_scroll + 10 < rows.size():
		_blit(22, 410, 103)

	var desc_id := -1
	if _skill_focus >= 4:
		desc_id = int(slots[_skill_focus - 4]) if _skill_focus - 4 < slots.size() else -1
	elif _skill_row >= 0 and _skill_row < rows.size():
		desc_id = int(rows[_skill_row][0])
	if desc_id >= 0:
		var record := GameData.skill(desc_id)
		if not record.is_empty():
			MenuFont.draw_wrapped(_canvas, GameData.skill_description(desc_id), 453, 305, 150, 16, MenuFont.palette(16), 452)

func _inventory_rows(category: int) -> Array:
	var rows: Array = []
	for item_id in GameState.items.keys():
		var id := int(item_id)
		if int(GameState.items[item_id]) <= 0:
			continue
		var record := GameData.item(id)
		if record.is_empty():
			continue
		if int(record.get("tab_code", 0)) != category:
			continue
		rows.append(id)
	rows.sort()
	return rows

func _draw_items() -> void:
	_blit(25, 221, 48)
	_blit(33, 216, 85)
	_panel(26, 246, 428, 10)
	_blit(206, 450, 430)
	for i in 6:
		_blit(i + 27, 61 * i + 229, 54)

	var rows := _inventory_rows(_item_category)
	_item_row = clampi(_item_row, 0, maxi(0, rows.size() - 1))
	_item_scroll = clampi(_item_scroll, 0, maxi(0, rows.size() - 10))
	if _item_row < _item_scroll:
		_item_scroll = _item_row
	if _item_row >= _item_scroll + 10:
		_item_scroll = _item_row - 9

	for row in mini(10, maxi(0, rows.size() - _item_scroll)):
		var item_id := int(rows[_item_scroll + row])
		var selected := _item_scroll + row == _item_row
		var icon := int(GameData.item(item_id).get("icon", -1))
		if icon >= 0:
			_blit(icon + 130, 235, 31 * row + 105)
		if selected:
			_blit(81, 281, 31 * row + 103, 15.0 / 32.0)
		var color := 2 if selected else 16
		_text(GameData.item_name(item_id), 285, 31 * row + 105, color)
		_text("x%d" % int(GameState.item_count(item_id)), 405, 31 * row + 105, color)

	if _item_scroll > 0:
		_blit(21, 598, 48)
	if _item_scroll + 10 < rows.size():
		_blit(22, 618, 53)

	_text(str(GameState.money), 528, 440, 19)
	if _detail_item >= 0 and rows.has(_detail_item):
		var row_index := rows.find(_detail_item) - _item_scroll
		var base_y := 31 * row_index + 103
		var box_y := base_y + 31
		if box_y > 360:
			box_y = base_y - 139
		_blit(158, 252, box_y)
		# 原版详情框 372×113、行高 16，约 6 行；超出的文字按原版行为裁切。
		MenuFont.draw_wrapped(_canvas, GameData.item_description(_detail_item), 262, box_y + 8, 350, 16, MenuFont.palette(16), box_y + 111)
		_draw_item_extra(box_y)

## 独立的「附加属性」格：放在原版描述框正下方，不与原版文本混排。
## 内容来自 GameData.item_extra_description（只列原版描述没写到的加成）。
func _draw_item_extra(box_y: float) -> void:
	var extra := GameData.item_extra_description(_detail_item)
	if extra.strip_edges().is_empty():
		return
	var lines := extra.split("\n", false)
	var text_h := lines.size() * 16
	# 与原版描述框同一张图（Mu 158），只取上部 16+text_h+16 高，
	# 保证边框、底色与原版完全一致；不足一个完整框高时不拉伸。
	var panel_h := mini(113.0, 16.0 + text_h + 16.0)
	var panel_y := box_y + 113
	if panel_y + panel_h > 452:
		panel_y = maxf(38.0, box_y - panel_h)
	var texture := _mu(158)
	if texture != null:
		var region := Rect2(0, 0, texture.get_width(), panel_h)
		_canvas.draw_texture_rect_region(texture, Rect2(252 + _mu_offset(158).x, panel_y + _mu_offset(158).y, texture.get_width(), panel_h), region)
	MenuFont.draw(_canvas, "附加属性", 262, panel_y + 3, 16, MenuFont.palette(19))
	MenuFont.draw_wrapped(_canvas, extra, 262, panel_y + 19, 350, 16, MenuFont.palette(16), panel_y + 19 + text_h + 4)

func _equip_candidates(category: int) -> Array:
	var character := _character()
	var rows: Array = []
	for item_id in GameState.items.keys():
		var id := int(item_id)
		if int(GameState.items[item_id]) <= 0:
			continue
		if int(GameData.item(id).get("tab_code", 0)) != category:
			continue
		rows.append(id)
	# 已装备的物品已从背包扣除，但换装列表里仍要能看到当前穿着的这一件。
	var equipment: Array = character.get("equipment", [])
	for slot in 4:
		if int([2, 3, 4, 4][slot]) != category:
			continue
		var equipped := int(equipment[slot]) if slot < equipment.size() else -1
		if equipped > 0 and not rows.has(equipped):
			rows.append(equipped)
	rows.sort()
	return rows

func _draw_equip() -> void:
	var character := _character()
	_panel(38, 465, 64, 15)
	_blit(34, 215, 48)
	_panel(35, 478, 55, 12)

	var equipment: Array = character.get("equipment", [])
	for i in 4:
		var frame: int = 2 * [0, 1, 2, 2][i] + 62
		if _equip_slot == i:
			_blit(83, 480, 39 * i + 58, 15.0 / 32.0)
		_blit(frame, 483, 39 * i + 60)
		var item_id := int(equipment[i]) if i < equipment.size() else -1
		_text("空" if item_id <= 0 else GameData.item_name(item_id), 512, 39 * i + 60, 1 if item_id <= 0 else 16)

	var category: int = [2, 3, 4, 4][clampi(_equip_slot, 0, 3)]
	var slot_index: int = _equip_slot if _equip_slot != 3 else 2
	_blit(slot_index + 29, 61 * slot_index + 230, 52)

	var rows := _equip_candidates(category)
	_equip_row = clampi(_equip_row, 0, maxi(0, rows.size() - 1))
	_equip_scroll = clampi(_equip_scroll, 0, maxi(0, rows.size() - 12))
	if _equip_row < _equip_scroll:
		_equip_scroll = _equip_row
	if _equip_row >= _equip_scroll + 12:
		_equip_scroll = _equip_row - 11

	for row in mini(12, maxi(0, rows.size() - _equip_scroll)):
		var item_id := int(rows[_equip_scroll + row])
		var selected := _equip_scroll + row == _equip_row
		var icon := int(GameData.item(item_id).get("icon", -1))
		if icon >= 0:
			_blit(icon + 130, 225, 31 * row + 85)
		if selected:
			_blit(82, 261, 31 * row + 83, 15.0 / 32.0)
		_text(GameData.item_name(item_id), 265, 31 * row + 85, 2 if selected else 16)

	if _equip_scroll > 0:
		_blit(21, 426, 42)
	if _equip_scroll + 12 < rows.size():
		_blit(22, 446, 47)

	for i in 8:
		var delta := 0
		if _equip_row >= 0 and _equip_row < rows.size():
			var candidate := int(rows[_equip_row])
			var current_id := int(equipment[clampi(_equip_slot, 0, 3)])
			# 选中当前已装备的那一件时，对比对象是“卸下它”（即空），显示该项的全部加成。
			delta = _item_stat(candidate, i) - (_item_stat(current_id, i) if current_id > 0 and candidate != current_id else 0)
		_text(String(STAT_LABELS[i][0]) + ":", 486, 240 + 28 * i, 16)
		_text("%+d" % delta if delta != 0 else "0", 556, 240 + 28 * i, 16)
		if delta > 0:
			_blit(36, 610, 28 * i + 246)
		elif delta < 0:
			_blit(37, 610, 28 * i + 246)

## 装备页八项对比：物品字段名与角色属性名不同（def_/dodge/spi/vit）。
const ITEM_STAT_KEYS := ["atk", "def_", "hit", "dodge", "spd", "luk", "spi", "vit"]

func _item_stat(item_id: int, index: int) -> int:
	if item_id <= 0:
		return 0
	return int(GameData.item(item_id).get(ITEM_STAT_KEYS[clampi(index, 0, 7)], 0))

func _draw_party() -> void:
	if _team_tab == 0:
		_panel(42, 365, 210, 15)
		_panel(39, 210, 55, 15)
		_panel(40, 220, 94, 15)
		_panel(41, 430, 97, 15)
		_blit(49, 215, 56, 10.0 / 32.0)
		for i in 4:
			_blit(50 + i, 60 * i + 215, 56)

		var members := _team_members()
		for i in 5:
			_blit(43, 420, 35 * i + 270, 15.0 / 32.0)
			if i < members.size():
				var member_id := int(members[i])
				_text(GameData.character_name(member_id), 425, 35 * i + 273, 16)
				_text("%3d" % int(GameState.character(member_id).get("level", 1)), 522, 35 * i + 273, 16)
			_blit(44, 560, 35 * i + 270, 15.0 / 32.0)
			_blit(54, 560, 35 * i + 270)

		var wins := GameState.get_counter(GameState.COUNTER_WINS)
		var losses := GameState.get_counter(GameState.COUNTER_LOSSES)
		var kills := GameState.get_counter(GameState.COUNTER_KILLS)
		var left_stats := [["胜场数", 100, wins], ["败场数", 130, losses], ["杀敌数", 160, kills]]
		for entry in left_stats:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 230, int(entry[1]), 16)
		var tasks := [
			["完成任务", 250, _collection_percent(GameState.get_counter(GameState.COUNTER_QUEST))],
			["特殊物品", 280, _collection_percent(GameState.get_counter(GameState.COUNTER_SPECIAL))],
			["收纳灵魂", 400, GameState.get_counter(GameState.COUNTER_SOULS)],
			["收纳兽元", 430, GameState.get_counter(GameState.COUNTER_BEASTS)],
		]
		for entry in tasks:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 230, int(entry[1]), 16)

		var totals := [0, 0, 0, 0]
		for member_id in members:
			var character := GameState.character(int(member_id))
			totals[0] += int(character.get("wisdom", 0))
			totals[1] += int(character.get("benevolence", 0))
			totals[2] += int(character.get("courage", 0))
			totals[3] += int(character.get("medicine", 0))
		totals[0] = maxi(0, totals[0])
		totals[1] = maxi(0, totals[1])
		totals[2] = maxi(0, totals[2])
		totals[3] = mini(100, totals[3])
		var attrs := [["智慧", 110, totals[0]], ["仁德", 145, totals[1]], ["勇气", 180, totals[2]], ["医术", 215, totals[3]]]
		for entry in attrs:
			_text("%s%5d" % [String(entry[0]), int(entry[2])], 440, int(entry[1]), 16)
		return

	_panel(55, 290, 140, 15)
	_panel(39, 210, 55, 15)
	_panel(56, 217, 92, 15)
	for i in 4:
		if _team_tab == i:
			_blit(49, 60 * i + 215, 56, 10.0 / 32.0)
		_blit(50 + i, 60 * i + 215, 56)

	if _team_tab == 3:
		var record := GameData.warpc(_member_id())
		var raw: Array = record.get("_raw16", [])
		var history_id := int(raw[262]) if raw.size() > 262 else 0
		if history_id == 0:
			history_id = 9050 + _member_id()
		MenuFont.draw_wrapped_segments(_canvas, GameData.display_segments(history_id, 16), 237, 108, 340, 16, MenuFont.palette(16), 452)
		return

	var entries := _journal_entries(_team_tab)
	var pages := maxi(1, (entries.size() + 2) / 3)
	_journal_page = clampi(_journal_page, 0, pages - 1)
	for slot in 3:
		var index := _journal_page * 3 + slot
		if index >= entries.size():
			break
		var record: Dictionary = entries[index]
		var text_id := int(record.get("text_id", 0))
		MenuFont.draw_wrapped_segments(_canvas, GameData.display_segments(text_id, 16), 237, [108, 225, 339][slot], 340, 16, MenuFont.palette(16), [210, 325, 452][slot])
	_blit(57, 250, 210)
	_blit(57, 250, 325)
	if _journal_page > 0:
		_blit(21, 460, 50)
	if _journal_page < pages - 1:
		_blit(22, 480, 55)
	if not entries.is_empty():
		_text("%3d/%3d" % [_journal_page + 1, pages], 525, 60, 16)

func _percent(value) -> int:
	return clampi(int(value), 0, 100)

## 原版 sub_41A080:65：特殊物品收集度 = 100 × 计数 / 84；任务完成度按 100 项口径。
func _collection_percent(count: int) -> int:
	return clampi(int(float(count) * 100.0 / 84.0), 0, 100)

func _team_members() -> Array:
	var result: Array = []
	var party := GameState.party
	if party.is_empty():
		return result
	var center := clampi(_party_index, 0, party.size() - 1)
	var start := clampi(center - 2, 0, maxi(0, party.size() - 1))
	var end := mini(party.size(), start + 5)
	start = maxi(0, end - 5)
	for i in range(start, end):
		result.append(int(party[i]))
	return result

## 原版 sub_41A7A8：Note 数组 1000 项，值 1=记事、2=功绩；
## 列表序号 i 直接对应 TKT 段首 11201 / 11401 + i（见 text_and_save_system.md 分段）。
func _journal_entries(kind: int) -> Array:
	var records: Array = []
	var mapping: Dictionary = GameState.notes
	for key in mapping.keys():
		if int(mapping[key]) != kind:
			continue
		records.append({"id": int(key), "text_id": (11201 if kind == 1 else 11401) + int(key)})
	records.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))
	return records

func _draw_system() -> void:
	_blit(42, 550, 200)
	_panel(84, 215, 57, 10)
	var bgm_on := GameState.get_switch(1) != 0
	var bgm_volume := clampi(GameState.get_var(1), 1, 5)
	var sfx_on := GameState.get_switch(2) != 0
	var sfx_volume := clampi(GameState.get_var(2), 1, 5)
	var audio_rows := [[100, bgm_volume, bgm_on], [165, sfx_volume, sfx_on]]

	# 原版顺序: 先画旋钮/滑块/按钮(不透明), 最后画半透明选项行覆盖其上
	for i in 2:
		var y := int(audio_rows[i][0])
		_blit(88 + int(audio_rows[i][1]), 340, y - 5)
		_blit(99, 440, y)
		_blit(100, 540, y)
	for i in 5:
		var y: int = 100 + 65 * i
		_panel(85, 240, y, 10)
		_panel(87, 240, y, 15)
		_blit(94 + i, 240, y)
	for i in 2:
		var y := int(audio_rows[i][0])
		var enabled := bool(audio_rows[i][2])
		_panel(86, 440 if enabled else 540, y + 3, 10)

func _draw_save_page() -> void:
	if _save_bg != null:
		_canvas.draw_texture_rect(_save_bg, Rect2(0, 0, 640, 480), false)
	_text("第%d页 共3页" % (_save_page + 1), 450, 10, 16)
	for row in 3:
		var slot := 3 * _save_page + row + 1
		var y := 150 * row
		_blit(273, 9, y + 40, 10.0 / 32.0)
		if GameState.has_save(slot):
			var summary := GameState.save_summary(slot)
			var data := _save_index(slot)
			var party: Array = data.get("party", [])
			for v in mini(6, party.size()):
				var member_id := int(party[v])
				if member_id < 0:
					break
				var frame := _portrait_frame(member_id)
				if frame >= 0:
					_blit(frame, 71 * v + 16, y + 46)
				var levels: Array = data.get("levels", [])
				var level := int(levels[v]) if v < levels.size() else 1
				_text("Lv%2d" % level, 71 * v + 16, y + 110, 20)
			var stamp := int(data.get("time", 0))
			var datetime := Time.get_datetime_dict_from_unix_time(stamp)
			_text("%02d年%02d月%02d日" % [datetime.get("year", 0) % 100, datetime.get("month", 1), datetime.get("day", 1)], 450, y + 50, 16)
			_text("%02d:%02d:%02d" % [datetime.get("hour", 0), datetime.get("minute", 0), datetime.get("second", 0)], 450, y + 80, 16)
			_blit(206, 300, y + 125)
			_text(str(int(data.get("gold", 0))), 390, y + 135, 16)
			_text(String(summary.get("scene", "")), 20, y + 135, 16)
		else:
			_text("0", 390, y + 135, 16)
		_text("存档", 460, y + 130, 16)
		_text("取消", 528, y + 130, 16)
	_blit(21, 613, 190)
	_blit(22, 613, 240)

func _save_index(slot: int) -> Dictionary:
	var file := FileAccess.open(GameState.save_path(slot), FileAccess.READ)
	if file == null:
		return _native_save_index(slot)
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return {}
	var party: Array = []
	for character_id in parsed.get("party", []):
		party.append(int(character_id))
	var levels: Array = []
	var characters: Dictionary = parsed.get("characters", {})
	for character_id in party:
		var character: Dictionary = characters.get(str(character_id), {})
		levels.append(int(character.get("level", 1)))
	var path := GameState.save_path(slot)
	var modified := int(FileAccess.get_modified_time(path))
	return {
		"party": party,
		"levels": levels,
		"gold": int(parsed.get("money", 0)),
		"time": modified,
		"scene_id": int(parsed.get("current_scene", 2)),
	}

## 仅存在原版 sav.N 时的槽位摘要（存档页头像/等级/金钱/时间）。
func _native_save_index(slot: int) -> Dictionary:
	var segments := TKSSaveCodec.load_sav(GameState.native_save_path(slot))
	if segments.is_empty():
		return {}
	var block_b: PackedByteArray = segments["block_b"]
	var warpc: PackedByteArray = segments["warpc"]
	var party: Array = []
	var levels: Array = []
	for i in 6:
		var member := TKSSaveCodec.read_i16(block_b, TKSSaveCodec.B_TEAM + i * 2)
		if member < 0:
			continue
		party.append(member)
		levels.append(maxi(1, TKSSaveCodec.read_i16(warpc, member * TKSSaveCodec.WARPC_REC + 4)))
	return {
		"party": party,
		"levels": levels,
		"gold": TKSSaveCodec.read_u16(block_b, TKSSaveCodec.B_GOLD),
		"time": int(FileAccess.get_modified_time(GameState.native_save_path(slot))),
		"scene_id": TKSSaveCodec.read_u32(segments["block_a"], TKSSaveCodec.A_MAP_ID),
	}

func _on_canvas_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = (event as InputEventMouseMotion).position
		_update_hover()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			if _page == 2 or _page == 3:
				var row := _row_at(mouse.position)
				_detail_item = _row_item(row) if row >= 0 else -1
				_canvas.queue_redraw()
			else:
				close()
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_UP and mouse.pressed:
			_scroll(-1)
		elif mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN and mouse.pressed:
			_scroll(1)
		elif mouse.button_index == MOUSE_BUTTON_LEFT and mouse.pressed:
			_on_click(mouse.position)
		elif mouse.button_index == MOUSE_BUTTON_RIGHT and not mouse.pressed:
			_detail_item = -1
			_canvas.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		match key.keycode:
			KEY_ESCAPE, KEY_TAB:
				close()
			KEY_LEFT:
				_move_horizontal(-1)
			KEY_RIGHT:
				_move_horizontal(1)
			KEY_UP:
				_move_vertical(-1)
			KEY_DOWN:
				_move_vertical(1)
			KEY_ENTER, KEY_KP_ENTER:
				_activate()
			_:
				return
		get_viewport().set_input_as_handled()

func _tab_at(pos: Vector2) -> int:
	if pos.y < 6 or pos.y > 40:
		return -1
	for j in 6:
		if pos.x >= 209 + 72 * j and pos.x <= 209 + 72 * j + 70:
			return j
	return -1

func _roster_at(pos: Vector2) -> int:
	if pos.x > 205:
		return -1
	var row := int((pos.y - 3) / 79)
	if row < 0 or row >= mini(6, GameState.party.size()):
		return -1
	return row

func _skill_slot_at(pos: Vector2) -> int:
	if pos.x < 440 or pos.x > 620:
		return -1
	var slot := int((pos.y - 65) / 35)
	if slot < 0 or slot >= 6:
		return -1
	return slot

func _skill_category_at(pos: Vector2) -> int:
	if pos.y < 96 or pos.y > 138:
		return -1
	var index := int((pos.x - 218) / 42)
	if index >= 0 and index <= 3:
		return index
	return -1

func _skill_list_row_at(pos: Vector2) -> int:
	if pos.x < 228 or pos.x > 420:
		return -1
	if pos.y < 142 or pos.y > 142 + 31 * 10:
		return -1
	return int((pos.y - 142) / 31)

func _row_at(pos: Vector2) -> int:
	if _page == 2:
		if pos.x < 230 or pos.x > 630 or pos.y < 103 or pos.y > 103 + 31 * 10:
			return -1
		return int((pos.y - 103) / 31)
	if _page == 3:
		if pos.x < 220 or pos.x > 620 or pos.y < 83 or pos.y > 83 + 31 * 12:
			return -1
		return int((pos.y - 83) / 31)
	return -1

func _row_item(row: int) -> int:
	if row < 0:
		return -1
	if _page == 2:
		var rows := _inventory_rows(_item_category)
		var index := row + _item_scroll
		return int(rows[index]) if index < rows.size() else -1
	if _page == 3:
		var rows := _equip_candidates([2, 3, 4, 4][clampi(_equip_slot, 0, 3)])
		var index := row + _equip_scroll
		return int(rows[index]) if index < rows.size() else -1
	return -1

func _update_hover() -> void:
	var tab := _tab_at(_hover)
	var row := _roster_at(_hover)
	if tab >= 0 or row >= 0:
		_canvas.queue_redraw()
		return
	if _page == 1:
		var slot := _skill_slot_at(_hover)
		if slot >= 0:
			_skill_focus = slot + 4
		var category := _skill_category_at(_hover)
		if category >= 0:
			_skill_focus = category
		var list_row := _skill_list_row_at(_hover)
		if list_row >= 0:
			_skill_row = clampi(list_row + _skill_scroll, 0, maxi(0, _learnable_skills(_skill_category).size() - 1))
	elif _page == 2 or _page == 3:
		var item_row := _row_at(_hover)
		if item_row >= 0:
			if _page == 2:
				_item_row = clampi(item_row + _item_scroll, 0, maxi(0, _inventory_rows(_item_category).size() - 1))
			else:
				_equip_row = clampi(item_row + _equip_scroll, 0, maxi(0, _equip_candidates([2, 3, 4, 4][clampi(_equip_slot, 0, 3)]).size() - 1))
	_canvas.queue_redraw()

func _scroll(delta: int) -> void:
	if _save_mode > 0:
		_save_page = clampi(_save_page + delta, 0, 2)
		_canvas.queue_redraw()
		return
	match _page:
		1:
			_skill_row = clampi(_skill_row + delta, 0, maxi(0, _learnable_skills(_skill_category).size() - 1))
		2:
			_item_row = clampi(_item_row + delta, 0, maxi(0, _inventory_rows(_item_category).size() - 1))
		3:
			_equip_row = clampi(_equip_row + delta, 0, maxi(0, _equip_candidates([2, 3, 4, 4][clampi(_equip_slot, 0, 3)]).size() - 1))
		4:
			if _team_tab != 0:
				_journal_page += delta
	_canvas.queue_redraw()

func _move_horizontal(delta: int) -> void:
	if _save_mode > 0:
		return
	if _page == 1 and _skill_focus >= 4:
		_skill_focus = clampi(_skill_focus + delta, 4, 9)
	elif _page == 1 and _skill_focus >= 0:
		_skill_focus = clampi(_skill_focus + delta, 0, 3)
	elif _page == 4 and _team_tab == 0:
		_party_index = clampi(_party_index + delta, 0, maxi(0, GameState.party.size() - 1))
	_canvas.queue_redraw()

func _move_vertical(delta: int) -> void:
	if _save_mode > 0:
		return
	match _page:
		0:
			_party_index = clampi(_party_index + delta, 0, maxi(0, GameState.party.size() - 1))
		1:
			if _skill_focus >= 4:
				_skill_focus = clampi(_skill_focus + delta, 4, 9)
			else:
				_skill_row = clampi(_skill_row + delta, 0, maxi(0, _learnable_skills(_skill_category).size() - 1))
		2:
			_item_row = clampi(_item_row + delta, 0, maxi(0, _inventory_rows(_item_category).size() - 1))
		3:
			_equip_row = clampi(_equip_row + delta, 0, maxi(0, _equip_candidates([2, 3, 4, 4][clampi(_equip_slot, 0, 3)]).size() - 1))
		4:
			_party_index = clampi(_party_index + delta, 0, maxi(0, GameState.party.size() - 1))
	_canvas.queue_redraw()

func _on_click(pos: Vector2) -> void:
	var tab := _tab_at(pos)
	if tab >= 0:
		_page = tab
		_skill_focus = -1
		Audio.play_menu_sfx()
		_canvas.queue_redraw()
		return
	if _save_mode > 0:
		_on_save_click(pos)
		return
	var row := _roster_at(pos)
	if row >= 0:
		_party_index = row
		_skill_row = 0
		_item_row = 0
		_equip_row = 0
		Audio.play_menu_sfx()
		_canvas.queue_redraw()
		return
	match _page:
		0:
			pass
		1:
			_on_skill_click(pos)
		2:
			_on_item_click(pos)
		3:
			_on_equip_click(pos)
		4:
			_on_party_click(pos)
		5:
			_on_system_click(pos)
	_canvas.queue_redraw()

func _on_skill_click(pos: Vector2) -> void:
	var category := _skill_category_at(pos)
	if category >= 0:
		_skill_category = category
		_skill_focus = category
		_skill_row = 0
		_skill_scroll = 0
		Audio.play_menu_sfx()
		return
	var slot := _skill_slot_at(pos)
	if slot >= 0:
		_skill_focus = slot + 4
		Audio.play_menu_sfx()
		return
	var list_row := _skill_list_row_at(pos)
	if list_row >= 0:
		var rows := _learnable_skills(_skill_category)
		var index := list_row + _skill_scroll
		if index >= rows.size():
			return
		_skill_row = index
		_skill_focus = _skill_category if _skill_focus >= 4 else _skill_focus
		var entry: Array = rows[index]
		var skill_id := int(entry[0])
		var state := int(entry[1])
		if state >= 20 and _skill_focus >= 4 and GameState.user_skill_slot(_skill_focus - 4):
			var slot_skill := int(_character().skill_slots[_skill_focus - 4])
			if slot_skill == skill_id:
				# 点右侧技能槽里已装备的技能 = 卸下（原版 422EF4 的装备技能栏清除）。
				GameState.clear_skill_slot(_member_id(), _skill_focus - 4)
				Audio.play_menu_sfx()
				return
		if state < 20:
			if GameState.learn_skill(_member_id(), skill_id):
				Audio.play_menu_sfx()
			else:
				Audio.play_menu_sfx()
		elif state < 40:
			# 焦点在右侧槽位时直接装入该槽，否则装入第一个同类型空槽（原版 420844 case 3）。
			var target := _assign_slot_for(skill_id, _skill_focus - 4 if _skill_focus >= 4 else -1)
			if target >= 0 and GameState.assign_skill_slot(_member_id(), target, skill_id):
				Audio.play_menu_sfx()
			else:
				Audio.play_menu_sfx()
		else:
			# 状态 40 = 关联技能随装备卸下而失效，只能重新装备对应物品恢复（422EF4）。
			Audio.play_menu_sfx()

func _first_free_slot(skill_id: int) -> int:
	var slots: Array = _character().get("skill_slots", [])
	for i in 6:
		if int(slots[i]) >= 0:
			continue
		if GameState.skill_slot_type(i) == int(GameData.skill(skill_id).get("type", 0)):
			return i
	return -1

## 原版 [84..87] 装备技能槽在技能页可装卸；[82..83] 指令槽只由剧情/装备决定。
func _assign_slot_for(skill_id: int, prefer_slot: int) -> int:
	if prefer_slot >= 0 and GameState.user_skill_slot(prefer_slot):
		if GameState.skill_slot_type(prefer_slot) == int(GameData.skill(skill_id).get("type", 0)):
			return prefer_slot
		return -1
	for i in range(2, 6):
		if int(_character().skill_slots[i]) >= 0:
			continue
		if GameState.skill_slot_type(i) == int(GameData.skill(skill_id).get("type", 0)):
			return i
	return -1

func _on_item_click(pos: Vector2) -> void:
	if pos.y >= 48 and pos.y <= 88:
		var category := int((pos.x - 229) / 61)
		if category >= 0 and category < 6:
			_item_category = category
			_item_row = 0
			_item_scroll = 0
			Audio.play_menu_sfx()
		return
	var row := _row_at(pos)
	if row < 0:
		return
	var rows := _inventory_rows(_item_category)
	var index := row + _item_scroll
	if index >= rows.size():
		return
	_item_row = index
	var item_id := int(rows[index])
	Audio.play_menu_sfx()
	var target := _member_id()
	if GameState.item_usable(item_id) and GameState.use_item_on(target, item_id):
		Audio.play_menu_sfx()
		_detail_item = item_id
	elif GameData.item_is_equipment(item_id) and GameState.equip_item(target, item_id):
		Audio.play_menu_sfx()
		_detail_item = item_id

func _on_equip_click(pos: Vector2) -> void:
	if pos.x >= 478 and pos.x <= 630 and pos.y >= 58:
		var slot := int((pos.y - 58) / 39)
		if slot >= 0 and slot < 4:
			_equip_slot = slot
			_equip_row = 0
			_equip_scroll = 0
			Audio.play_menu_sfx()
			return
	var row := _row_at(pos)
	if row < 0:
		return
	var rows := _equip_candidates([2, 3, 4, 4][clampi(_equip_slot, 0, 3)])
	var index := row + _equip_scroll
	if index >= rows.size():
		return
	_equip_row = index
	var item_id := int(rows[index])
	var slot := clampi(_equip_slot, 0, 3)
	var equipped := int(_character().equipment[slot]) if slot < _character().equipment.size() else -1
	if item_id == equipped:
		# 原版同一件装备再点一次即卸下（422EF4）。
		if GameState.unequip_item(_member_id(), slot):
			Audio.play_menu_sfx()
			_canvas.queue_redraw()
		return
	if GameState.equip_item(_member_id(), item_id, slot):
		Audio.play_menu_sfx()
		_canvas.queue_redraw()

func _on_party_click(pos: Vector2) -> void:
	if pos.y >= 56 and pos.y <= 88:
		var tab := int((pos.x - 215) / 60)
		if tab >= 0 and tab < 4:
			_team_tab = tab
			_journal_page = 0
			Audio.play_menu_sfx()
		return
	if _team_tab != 0:
		return
	if pos.x >= 560 and pos.x <= 620:
		var row := int((pos.y - 270) / 35)
		var members := _team_members()
		if row >= 0 and row < members.size():
			var member_id := int(members[row])
			if member_id != 0:
				GameState.remove_team_member(member_id)
				member_dismissed.emit(member_id)
				_party_index = clampi(_party_index, 0, maxi(0, GameState.party.size() - 1))
				Audio.play_menu_sfx()
			return
	if pos.x >= 420 and pos.x <= 560 and pos.y >= 270:
		var row := int((pos.y - 270) / 35)
		var members := _team_members()
		if row >= 0 and row < members.size():
			_party_index = GameState.party.find(int(members[row]))
			Audio.play_menu_sfx()

func _on_system_click(pos: Vector2) -> void:
	for i in 2:
		var y := 100 + 65 * i
		if pos.y < y or pos.y > y + 39:
			continue
		if pos.x >= 440 and pos.x <= 505:
			GameState.set_switch(i + 1, 1)
			_apply_volume(i)
			Audio.play_menu_sfx()
		elif pos.x >= 540 and pos.x <= 605:
			GameState.set_switch(i + 1, 0)
			_apply_volume(i)
			Audio.play_menu_sfx()
		elif pos.x >= 332 and pos.x <= 410 and GameState.get_switch(i + 1) != 0:
			var volume := clampi(int((pos.x - 332) / 13) + 1, 1, 5)
			GameState.set_var(i + 1, volume)
			_apply_volume(i)
			Audio.play_menu_sfx()
		return
	if pos.y >= 229 and pos.y <= 263 and pos.x >= 240 and pos.x <= 305:
		_save_mode = 2
		_save_page = 0
		Audio.play_menu_sfx()
	elif pos.y >= 294 and pos.y <= 328 and pos.x >= 240 and pos.x <= 305:
		_save_mode = 1
		_save_page = 0
		Audio.play_menu_sfx()
	elif pos.y >= 359 and pos.y <= 393 and pos.x >= 240 and pos.x <= 305:
		close()
		closed.emit()

func _apply_volume(index: int) -> void:
	if index == 0:
		Audio.set_bgm_volume(clampi(GameState.get_var(1), 1, 5))
	else:
		Audio.set_sfx_volume(clampi(GameState.get_var(2), 1, 5))
		Audio.set_sfx_muted(GameState.get_switch(2) == 0)

func _on_save_click(pos: Vector2) -> void:
	if pos.x >= 613:
		if pos.y >= 190 and pos.y <= 216:
			_save_page = maxi(0, _save_page - 1)
		elif pos.y >= 240 and pos.y <= 266:
			_save_page = mini(2, _save_page + 1)
		_canvas.queue_redraw()
		return
	if pos.x >= 516:
		_save_mode = 0
		_canvas.queue_redraw()
		return
	if pos.x < 452 or pos.x > 515:
		return
	var row := int((pos.y - 128) / 150)
	if row < 0 or row > 2:
		return
	var slot := 3 * _save_page + row + 1
	if _save_mode == 2:
		GameState.save_game(slot)
		Audio.play_menu_sfx()
	else:
		if GameState.load_game(slot):
			Audio.play_menu_sfx()
			get_tree().paused = false
			hide()
			load_requested.emit()
	_canvas.queue_redraw()

func _activate() -> void:
	if _save_mode > 0:
		return
	if _page == 2:
		_on_item_click(Vector2(285, 31 * (_item_row - _item_scroll) + 105))
	elif _page == 3:
		_on_equip_click(Vector2(265, 31 * (_equip_row - _equip_scroll) + 85))
	_canvas.queue_redraw()
