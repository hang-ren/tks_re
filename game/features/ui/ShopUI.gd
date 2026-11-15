extends Control
class_name ShopUI

signal closed

const TAB_NAMES := {0: "药品", 1: "道具", 2: "武器", 3: "防具", 4: "饰品"}
const CATEGORY_TABS := {0: [0], 1: [1], 2: [2, 3], 3: [0, 1], 4: [4]}
const STOCK_SECONDS := 600.0

const ITEM_ROW_SCENE: PackedScene = preload("res://features/ui/shop/ShopItemRow.tscn")
const CATEGORY_BUTTON_SCENE: PackedScene = preload("res://features/ui/shop/ShopCategoryButton.tscn")

@onready var _panel: Panel = %Panel
@onready var _title: Label = %Title
@onready var _money: Label = %Money
@onready var _mode_buttons: Array[Button] = [%BuyMode, %SellMode]
@onready var _tab_bar: HBoxContainer = %TabBar
@onready var _list_scroll: ScrollContainer = %ListScroll
@onready var _list_box: VBoxContainer = %ListBox
@onready var _empty_label: Label = %EmptyLabel
@onready var _name_label: Label = %ItemName
@onready var _detail_icon: TextureRect = %DetailIcon
@onready var _desc_label: Label = %Description
@onready var _meta_label: Label = %Metadata
@onready var _message: Label = %Message
@onready var _qty_buttons: Array[Button] = [%QuantityOne, %QuantityFive, %QuantityAll]
@onready var _action_button: Button = %Action
@onready var _close_button: Button = %Close

var _category_buttons: Array[Button] = []
var _item_buttons: Array[Button] = []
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
	for i in _mode_buttons.size():
		_mode_buttons[i].pressed.connect(_set_mode.bind(i))
	for i in _qty_buttons.size():
		_qty_buttons[i].pressed.connect(_set_qty.bind(i))
	_action_button.pressed.connect(_execute_action)
	_close_button.pressed.connect(_close)
	hide()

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
			if GameState.rng.range_int(0, 99) < clampi(max_luck - condition, 0, 100):
				always.append(item_id)
				seen[item_id] = true
		else:
			always.append(item_id)
			seen[item_id] = true
	GameState.rng.shuffle_array(random_pool)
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
		var button: Button = CATEGORY_BUTTON_SCENE.instantiate()
		button.text = TAB_NAMES.get(tab_code, "物品")
		button.pressed.connect(_select_tab.bind(i))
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

func _rebuild() -> void:
	_money.text = "银两 %d" % GameState.money
	for i in _category_buttons.size():
		_category_buttons[i].modulate = Color(1, 1, 1) if i == _tab else Color(0.7, 0.68, 0.62)
	for child in _list_box.get_children():
		if child == _empty_label:
			continue
		_list_box.remove_child(child)
		child.queue_free()
	_item_buttons.clear()
	var items := _current_items()
	_empty_label.visible = items.is_empty()
	if items.is_empty():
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
		var row: ShopItemRow = ITEM_ROW_SCENE.instantiate()
		_list_box.add_child(row)
		row.configure(item_id, text, i)
		row.selected.connect(_select_index)
		_item_buttons.append(row.button)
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
