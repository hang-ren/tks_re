extends Control
class_name ShopUI

signal closed

const TAB_NAMES := {0: "药品", 1: "道具", 2: "武器", 3: "防具", 4: "饰品"}
const CATEGORY_TABS := {0: [0], 1: [1], 2: [2, 3], 3: [0, 1], 4: [4]}
const STOCK_SECONDS := 600.0

var _font: SystemFont
var _panel: Panel
var _title: Label
var _money: Label
var _mode_buttons: Array = []
var _category_buttons: Array = []
var _tab_bar: HBoxContainer
var _list_scroll: ScrollContainer
var _list_box: VBoxContainer
var _item_buttons: Array = []
var _name_label: Label
var _detail_icon: TextureRect
var _desc_label: Label
var _meta_label: Label
var _message: Label
var _qty_buttons: Array = []
var _action_button: Button
var _mode := 0
var _category := 0
var _shop_id := 0
var _tabs: Array = [0]
var _tab := 0
var _qty := 0
var _selected_index := -1
var _selected_item := -1
var _stock_items: Array = []
var _stock_cache: Dictionary = {}
var _active := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_build()
	hide()

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.03, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_panel = Panel.new()
	_panel.position = Vector2(20, 18)
	_panel.size = Vector2(600, 444)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.062, 0.052, 0.98)
	style.border_color = Color(0.72, 0.57, 0.32, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 10
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	_title = _label("商店", 20, Color(0.95, 0.84, 0.56))
	_title.position = Vector2(24, 12)
	_title.size = Vector2(220, 30)
	_panel.add_child(_title)

	_money = _label("", 14, Color(0.86, 0.76, 0.52))
	_money.position = Vector2(340, 16)
	_money.size = Vector2(236, 24)
	_money.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_panel.add_child(_money)

	var divider := ColorRect.new()
	divider.color = Color(0.55, 0.44, 0.26, 0.7)
	divider.position = Vector2(20, 48)
	divider.size = Vector2(560, 1)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(divider)

	for i in 2:
		var button := _button(["购买", "出售"][i], _set_mode.bind(i), 66)
		button.position = Vector2(24 + i * 70, 56)
		_panel.add_child(button)
		_mode_buttons.append(button)

	_tab_bar = HBoxContainer.new()
	_tab_bar.position = Vector2(178, 56)
	_tab_bar.size = Vector2(190, 28)
	_tab_bar.add_theme_constant_override("separation", 4)
	_panel.add_child(_tab_bar)

	var list_style := StyleBoxFlat.new()
	list_style.bg_color = Color(0.045, 0.045, 0.05, 0.8)
	list_style.border_color = Color(0.36, 0.31, 0.22, 0.8)
	list_style.set_border_width_all(1)
	list_style.set_corner_radius_all(4)

	var list_panel := Panel.new()
	list_panel.position = Vector2(24, 92)
	list_panel.size = Vector2(330, 292)
	list_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_panel.add_theme_stylebox_override("panel", list_style)
	_panel.add_child(list_panel)

	_list_scroll = ScrollContainer.new()
	_list_scroll.position = Vector2(8, 8)
	_list_scroll.size = Vector2(314, 276)
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(_list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.custom_minimum_size = Vector2(292, 0)
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 2)
	_list_scroll.add_child(_list_box)

	var detail_panel := Panel.new()
	detail_panel.position = Vector2(362, 92)
	detail_panel.size = Vector2(214, 292)
	detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_panel.add_theme_stylebox_override("panel", list_style)
	_panel.add_child(detail_panel)

	_detail_icon = TextureRect.new()
	_detail_icon.position = Vector2(8, 8)
	_detail_icon.size = Vector2(28, 28)
	_detail_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_detail_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_detail_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	detail_panel.add_child(_detail_icon)

	_name_label = _label("", 15, Color(0.95, 0.84, 0.56), true)
	_name_label.position = Vector2(42, 8)
	_name_label.size = Vector2(162, 24)
	detail_panel.add_child(_name_label)

	_desc_label = _label("", 12, Color(0.82, 0.79, 0.7), true)
	_desc_label.position = Vector2(10, 36)
	_desc_label.size = Vector2(194, 128)
	detail_panel.add_child(_desc_label)

	_meta_label = _label("", 13, Color(0.78, 0.8, 0.7), true)
	_meta_label.position = Vector2(10, 170)
	_meta_label.size = Vector2(194, 54)
	detail_panel.add_child(_meta_label)

	_message = _label("", 12, Color(0.95, 0.74, 0.48), true)
	_message.position = Vector2(10, 226)
	_message.size = Vector2(194, 56)
	detail_panel.add_child(_message)

	var qty_label := _label("数量", 13, Color(0.8, 0.74, 0.6))
	qty_label.position = Vector2(24, 398)
	qty_label.size = Vector2(40, 24)
	_panel.add_child(qty_label)
	for i in 3:
		var button := _button(["1", "5", "99"][i], _set_qty.bind(i), 38)
		button.position = Vector2(66 + i * 42, 396)
		_panel.add_child(button)
		_qty_buttons.append(button)

	_action_button = _button("购买", _execute_action, 100)
	_action_button.position = Vector2(250, 396)
	_panel.add_child(_action_button)

	var close_button := _button("离开", _close, 76)
	close_button.position = Vector2(500, 396)
	_panel.add_child(close_button)

	var footer := _label("↑↓ 选择　←→ 切换买卖　Enter 确认　Esc 离开", 12, Color(0.62, 0.56, 0.44))
	footer.position = Vector2(24, 424)
	footer.size = Vector2(552, 20)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_panel.add_child(footer)

func _label(text_value: String, size: int, color: Color, wrap := false) -> Label:
	var label := Label.new()
	label.text = text_value
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY if wrap else TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _button(text_value: String, callback: Callable, width: int = 0) -> Button:
	var button := Button.new()
	button.text = text_value
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.9, 0.86, 0.76))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.9, 0.6))
	if width > 0:
		button.custom_minimum_size = Vector2(width, 26)
		button.size = Vector2(width, 26)
	button.pressed.connect(callback)
	return button

func open(shop_id: int, category: int, _extra: int = 0) -> void:
	_shop_id = shop_id
	_category = category
	_mode = 0
	_tab = 0
	_tabs = CATEGORY_TABS.get(category, [0])
	_qty = 0
	_selected_index = -1
	_selected_item = -1
	_message.text = ""
	_refresh_stock()
	_build_tabs()
	_mode_buttons[0].modulate = Color(1, 1, 1)
	_mode_buttons[1].modulate = Color(0.7, 0.68, 0.62)
	_action_button.text = "购买"
	_refresh_qty_buttons()
	show()
	_active = true
	_rebuild()
	await closed

func _refresh_stock() -> void:
	var key := "%d:%d" % [_shop_id, _category]
	var now := Time.get_ticks_msec() / 1000.0
	var cached: Dictionary = _stock_cache.get(key, {})
	if not cached.is_empty() and now - float(cached.get("time", 0.0)) < STOCK_SECONDS:
		_stock_items = Array(cached.get("items", []))
		return
	var max_luck := 0
	for party_id in GameState.party:
		max_luck = maxi(max_luck, int(GameState.character(int(party_id)).get("luk", 0)))
	var always: Array = []
	var random_pool: Array = []
	var seen: Dictionary = {}
	for record in GameData.shop_records:
		if int(record.get("area_id", -1)) != _category:
			continue
		var item_record := GameData.item_at_index(int(record.get("item_ref", -1)))
		if item_record.is_empty():
			continue
		var item_id := int(item_record.get("item_id", 0))
		if item_id <= 0 or seen.has(item_id):
			continue
		if not _tabs.has(int(item_record.get("tab_code", -1))):
			continue
		var condition := int(record.get("condition", 0))
		if condition == 1:
			random_pool.append(item_id)
			seen[item_id] = true
		elif condition > 1:
			if randi_range(0, 99) < clampi(max_luck - condition, 0, 100):
				always.append(item_id)
				seen[item_id] = true
		else:
			always.append(item_id)
			seen[item_id] = true
	random_pool.shuffle()
	var picked := random_pool.slice(0, mini(5, random_pool.size()))
	_stock_items = always + picked
	_stock_cache[key] = {"time": now, "items": _stock_items.duplicate()}

func _build_tabs() -> void:
	for child in _tab_bar.get_children():
		_tab_bar.remove_child(child)
		child.queue_free()
	_category_buttons.clear()
	for i in _tabs.size():
		var tab_code := int(_tabs[i])
		var button := _button(TAB_NAMES.get(tab_code, "物品"), _select_tab.bind(i), 82)
		_tab_bar.add_child(button)
		_category_buttons.append(button)

func _set_mode(mode: int) -> void:
	if _mode == mode:
		return
	_mode = mode
	_tab = 0
	_selected_index = -1
	_selected_item = -1
	_message.text = ""
	_mode_buttons[0].modulate = Color(1, 1, 1) if mode == 0 else Color(0.7, 0.68, 0.62)
	_mode_buttons[1].modulate = Color(1, 1, 1) if mode == 1 else Color(0.7, 0.68, 0.62)
	_action_button.text = "购买" if mode == 0 else "出售"
	_rebuild()

func _select_tab(index: int) -> void:
	_tab = index
	_selected_index = -1
	_selected_item = -1
	_message.text = ""
	_rebuild()

func _set_qty(index: int) -> void:
	_qty = clampi(index, 0, 2)
	_refresh_qty_buttons()

func _refresh_qty_buttons() -> void:
	for i in _qty_buttons.size():
		_qty_buttons[i].modulate = Color(1, 1, 1) if i == _qty else Color(0.66, 0.64, 0.58)

func _current_items() -> Array:
	var tab_code := int(_tabs[_tab]) if _tab >= 0 and _tab < _tabs.size() else 0
	var result: Array = []
	if _mode == 0:
		for item_id in _stock_items:
			var record := GameData.item(int(item_id))
			if int(record.get("tab_code", -1)) == tab_code:
				result.append(int(item_id))
	else:
		for item_id in GameState.items.keys():
			var id := int(item_id)
			if id <= 0 or int(GameState.items[item_id]) <= 0:
				continue
			var record := GameData.item(id)
			if int(record.get("tab_code", -1)) == tab_code:
				result.append(id)
	return result

func _item_icon(item_id: int, size: int = 24) -> Control:
	var icon_id := int(GameData.item(item_id).get("icon", -1))
	var frame := Panel.new()
	frame.custom_minimum_size = Vector2(size, size)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.085, 0.07, 0.9)
	style.border_color = Color(0.36, 0.31, 0.22, 0.7)
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	frame.add_theme_stylebox_override("panel", style)
	if icon_id >= 0:
		var texture := GameData.item_icon_texture(icon_id)
		if texture != null:
			var icon := TextureRect.new()
			icon.texture = texture
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			icon.offset_left = 1
			icon.offset_top = 1
			icon.offset_right = -1
			icon.offset_bottom = -1
			frame.add_child(icon)
	return frame

func _rebuild() -> void:
	_money.text = "银两 %d" % GameState.money
	for i in _category_buttons.size():
		_category_buttons[i].modulate = Color(1, 1, 1) if i == _tab else Color(0.7, 0.68, 0.62)
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()
	_item_buttons.clear()
	var items := _current_items()
	if items.is_empty():
		_list_box.add_child(_label("没有可买卖的物品。", 13, Color(0.65, 0.62, 0.55)))
		_selected_index = -1
		_selected_item = -1
		_update_detail()
		return
	_selected_index = clampi(_selected_index, 0, items.size() - 1)
	for i in items.size():
		var item_id := int(items[i])
		var record := GameData.item(item_id)
		var price := int(record.get("price", 0))
		var text := "%s" % GameData.item_name(item_id)
		if _mode == 0:
			text += "　%d 两" % price
		else:
			text += "　持有 %d　售价 %d" % [GameState.item_count(item_id), maxi(1, price / 2)]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.add_child(_item_icon(item_id, 24))
		var button := _button(text, _select_index.bind(i), 260)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(260, 26)
		row.add_child(button)
		_list_box.add_child(row)
		_item_buttons.append(button)
	_selected_item = int(items[_selected_index])
	_update_detail()
	_highlight_selection()
	if _item_buttons.size() > _selected_index:
		_list_scroll.ensure_control_visible(_item_buttons[_selected_index])

func _select_index(index: int) -> void:
	var items := _current_items()
	if items.is_empty():
		return
	_selected_index = clampi(index, 0, items.size() - 1)
	_selected_item = int(items[_selected_index])
	_message.text = ""
	_update_detail()
	_highlight_selection()
	if _item_buttons.size() > _selected_index:
		_list_scroll.ensure_control_visible(_item_buttons[_selected_index])

func _highlight_selection() -> void:
	for i in _item_buttons.size():
		var button: Button = _item_buttons[i]
		button.modulate = Color(1.0, 0.9, 0.62) if i == _selected_index else Color(1, 1, 1)

func _update_detail() -> void:
	if _selected_item <= 0:
		_name_label.text = ""
		_desc_label.text = ""
		_meta_label.text = ""
		_detail_icon.texture = null
		_action_button.disabled = true
		return
	_action_button.disabled = false
	var record := GameData.item(_selected_item)
	var icon_id := int(record.get("icon", -1))
	_detail_icon.texture = GameData.item_icon_texture(icon_id) if icon_id >= 0 else null
	var price := int(record.get("price", 0))
	_name_label.text = GameData.item_name(_selected_item)
	_desc_label.text = GameData.item_description(_selected_item)
	if _mode == 0:
		_meta_label.text = "价格：%d 两\n持有：%d" % [price, GameState.item_count(_selected_item)]
	else:
		_meta_label.text = "售价：%d 两\n持有：%d" % [maxi(1, price / 2), GameState.item_count(_selected_item)]

func _execute_action() -> void:
	if _selected_item <= 0:
		return
	var quantities := [1, 5, 99]
	var wanted := int(quantities[_qty])
	if _mode == 0:
		_buy(wanted)
	else:
		_sell(wanted)
	_rebuild()
	_money.text = "银两 %d" % GameState.money

func _buy(wanted: int) -> void:
	var record := GameData.item(_selected_item)
	var price := int(record.get("price", 0))
	if price <= 0:
		_message.text = "此物不出售。"
		return
	var affordable := GameState.money / price
	var space := 99 - GameState.item_count(_selected_item)
	var amount := mini(wanted, mini(affordable, space))
	if amount <= 0:
		if affordable <= 0:
			_message.text = "银两不足。"
		else:
			_message.text = "行囊已满。"
		return
	GameState.add_item(_selected_item, amount)
	GameState.add_item(10000, -price * amount)
	_message.text = "购得%s ×%d，花费 %d 两。" % [GameData.item_name(_selected_item), amount, price * amount]

func _sell(wanted: int) -> void:
	var have := GameState.item_count(_selected_item)
	if have <= 0:
		_message.text = "身上没有此物。"
		return
	var record := GameData.item(_selected_item)
	var price := maxi(1, int(record.get("price", 0)) / 2)
	var amount := mini(wanted, have)
	GameState.add_item(_selected_item, -amount)
	GameState.add_item(10000, price * amount)
	if _selected_item == 0 or GameState.item_count(_selected_item) <= 0:
		_selected_index = maxi(0, _selected_index - 1)
	_message.text = "售出%s ×%d，得到 %d 两。" % [GameData.item_name(_selected_item), amount, price * amount]

func _close() -> void:
	if not _active:
		return
	_active = false
	hide()
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			_close()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_ESCAPE, KEY_TAB:
			_close()
		KEY_UP, KEY_W:
			_select_index(_selected_index - 1)
		KEY_DOWN, KEY_S:
			_select_index(_selected_index + 1)
		KEY_LEFT, KEY_A:
			_set_mode(0)
		KEY_RIGHT, KEY_D:
			_set_mode(1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			_execute_action()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			_select_index(key.keycode - KEY_1)
		_:
			return
	get_viewport().set_input_as_handled()