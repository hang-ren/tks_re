class_name BattleChoicePopup
extends Panel
## 武功/物品列表的固定视图。上层负责可用性规则；视图仅发送条目编号。

signal entry_selected(entry_id: int)
signal back_requested

const CHOICE_BUTTON_SCENE: PackedScene = preload("res://features/battle/components/BattleChoiceButton.tscn")
## 列表文字的原版位图字体（FONT9696 + 1px 黑投影）。
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")
## 439601 `44B028(31)` 白 / 439939 `44B028(21)` 青（悬停行）。
const COLOR_NORMAL := Color(1, 1, 1, 1)
const COLOR_HOVER := Color(0, 1, 1, 1)
const MENU_POSITION := Vector2(434, 169)
const MENU_WIDTH := 136.0
const ROW_HEIGHT := 28.0
const MAX_VISIBLE_ROWS := 10
## 439A3F 的数量是 `"%2d"`（FTYPE4@16，half=0 → ASCII 步进 16，调色板 20 绿），
## 原版落点 (8,430) 是**两字位字段**：一位数的字格起点在 x=8+16=24，两位数在 x=8。
## 录像 frames_2fps/0673.jpg（t≈336.5s，选中「九韮黃」×1）的绿「1」ink 起于
## x_game≈27 = 24 + 字库 ink 偏移 3，正是 %2d 的右对齐结果；重制版原先左对齐画在
## x=8，比原版偏左 16px。
const COUNT_ORIGIN := Vector2(8, 430)
const COUNT_ADVANCE := 16.0
## ItemCount 在 tscn 里用「相对 popup 左上角的负偏移」表达绝对坐标 (8,430)，
## 这里保持同一约定，只按位数补 x。
const COUNT_OFFSET := Vector2(-426.0, 261.0)

var _font: Font

@onready var _scroll: ScrollContainer = %Scroll
@onready var _list: VBoxContainer = %List
@onready var _backdrop: Control = $Backdrop
@onready var _title: Label = $Title
@onready var _description: Label = $Description
@onready var _icon: TextureRect = $ItemIcon
@onready var _count: Label = $ItemCount

func configure(font: Font) -> void:
	_font = font
	# 标题：FTYPE2@24，颜色 439837 `44B028(19)` = FCOLOR20 纯黄（录像 336.5s 的
	# 「使用物品」标题就是黄字，见 docs/ref_frames/battle_text/item_list_vs_original.png）；
	# 说明 439AB7：FTYPE0@16（desc16），`44B028(16)` = FCOLOR17 米白；
	# 数量 439A3F：FTYPE4@16（half=0/wrap=0 → ASCII 步进 16），`44B028(20)` = FCOLOR21 绿。
	BATTLE_FONT.apply(_title, &"text24", BATTLE_FONT.palette(19))
	BATTLE_FONT.apply(_description, &"desc16", BATTLE_FONT.palette(16))
	BATTLE_FONT.apply(_count, &"digit16", BATTLE_FONT.palette(20), 16)

func begin(title: String = "") -> void:
	clear()
	_title.text = title
	_title.visible = not title.is_empty()
	position = MENU_POSITION
	size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0
	_resize_to_rows()
	visible = true

func add_entry(entry_id: int, text: String, disabled: bool = false,
		description: String = "", icon: Texture2D = null, count: int = -1) -> void:
	var button: Button = CHOICE_BUTTON_SCENE.instantiate()
	button.set_meta("entry_id", entry_id)
	button.text = text
	# 439826：列表条目 FTYPE2@24；正常白、悬停青（439601 / 439939）。
	BATTLE_FONT.apply(button, &"text24", COLOR_NORMAL)
	button.custom_minimum_size = Vector2(MENU_WIDTH, ROW_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.disabled = disabled
	button.focus_mode = Control.FOCUS_NONE if disabled else Control.FOCUS_ALL
	if disabled:
		# 439750 未选中行：439B69/439B85 的 `44B028(0x01)` = 0 基调色板 1 →
		# FCOLOR2 0x8410 = (132,130,132) 灰；tscn 里的近似色比原版偏暖偏暗。
		button.add_theme_color_override("font_disabled_color", BATTLE_FONT.palette(1))
	button.set_meta("description", description)
	button.set_meta("icon", icon)
	button.set_meta("count", count)
	button.get_node("RowBackground").texture = Assets.load_texture("jvg/wm/b008/f0004.png")
	button.mouse_entered.connect(_on_entry_hovered.bind(button, true))
	button.mouse_exited.connect(_on_entry_hovered.bind(button, false))
	button.focus_entered.connect(_on_entry_hovered.bind(button, true))
	button.focus_exited.connect(_on_entry_hovered.bind(button, false))
	button.focus_entered.connect(_scroll.ensure_control_visible.bind(button))
	button.pressed.connect(_on_entry_pressed.bind(entry_id))
	_list.add_child(button)
	_resize_to_rows()
	_wire_focus_neighbors()
	if not disabled and get_viewport().gui_get_focus_owner() == null:
		button.grab_focus()

func clear() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_description.text = ""
	_icon.texture = null
	_place_count(-1)

func _wire_focus_neighbors() -> void:
	var enabled: Array[Button] = []
	for child in _list.get_children():
		var button := child as Button
		if button != null and not button.disabled:
			enabled.append(button)
	if enabled.is_empty():
		return
	for i in enabled.size():
		var previous := enabled[(i - 1 + enabled.size()) % enabled.size()]
		var next := enabled[(i + 1) % enabled.size()]
		enabled[i].focus_neighbor_top = previous.get_path()
		enabled[i].focus_neighbor_bottom = next.get_path()

func _resize_to_rows() -> void:
	var visible_rows := clampi(_list.get_child_count(), 1, MAX_VISIBLE_ROWS)
	size = Vector2(MENU_WIDTH, ROW_HEIGHT * visible_rows)
	_scroll.custom_minimum_size = size
	_backdrop.draw_rows = false
	_backdrop.update_layout(visible_rows, -1, not _title.text.is_empty())

func _on_entry_hovered(button: Button, hovered: bool) -> void:
	if not hovered and button.has_focus():
		return
	var background: TextureRect = button.get_node("RowBackground")
	background.texture = Assets.load_texture(
		"jvg/wm/b008/f0006.png" if hovered else "jvg/wm/b008/f0004.png")
	button.add_theme_color_override("font_color", COLOR_HOVER if hovered else COLOR_NORMAL)
	if not hovered:
		_description.text = ""
		_icon.texture = null
		_place_count(-1)
		return
	_description.text = String(button.get_meta("description", ""))
	var count := int(button.get_meta("count", -1))
	var item := count >= 0
	_description.position = Vector2(-398, 231) if item else Vector2(-418, -33)
	_description.size = Vector2(380, 72 if item else 132)
	_icon.texture = button.get_meta("icon") if button.has_meta("icon") else null
	_place_count(count if item else -1)

## 按原版 `"%2d"` 的两字位右对齐摆放数量：一位数补 16px 到 x=8+16=24，
## 两位数/更多不补（原版 %2d 不截断，超宽也是从 x=8 起画）。
func _place_count(count: int) -> void:
	if count < 0:
		_count.text = ""
		_count.position = COUNT_OFFSET
		return
	var text := str(count)
	_count.text = text
	var pad := clampi(2 - text.length(), 0, 2)
	_count.position = COUNT_OFFSET + Vector2(COUNT_ADVANCE * float(pad), 0.0)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT:
			back_requested.emit()
			accept_event()

func _on_entry_pressed(entry_id: int) -> void:
	entry_selected.emit(entry_id)
