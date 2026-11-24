class_name GameMenuPage
extends Control
## 原版位图菜单的页面基类；页面持有数据与会话状态，不依赖父菜单。

const STAT_LABELS := [
	["攻击", 244], ["防御", 267], ["命中", 290], ["闪避", 313],
	["速度", 336], ["幸运", 359], ["悟性", 382], ["移动", 405],
]
const STAT_KEYS := ["atk", "def", "hit", "eva", "spd", "luk", "wis", "mov"]
const SKILL_SLOT_ICONS := [58, 58, 59, 59, 60, 61]

var _state: GameMenuState
var _data: GameMenuData
var _sprites: GameMenuSprites

const MENU_INK := Color("#101821")
const MENU_INK_SOFT := Color(0.06, 0.09, 0.12, 0.94)
const MENU_EDGE := Color(0.36, 0.55, 0.57, 0.92)
const MENU_EDGE_SOFT := Color(0.26, 0.39, 0.42, 0.72)
const MENU_TEXT_SCALE := 0.8

func configure(state: GameMenuState, data: GameMenuData, sprites: GameMenuSprites) -> void:
	_state = state
	_data = data
	_sprites = sprites
	queue_redraw()

func _draw_page_surface(accent: Color = Color("#4fc3bd")) -> void:
	# Shared visual shell. All existing page coordinates remain unchanged.
	var shell := StyleBoxFlat.new()
	shell.bg_color = MENU_INK_SOFT
	shell.border_color = MENU_EDGE
	shell.set_border_width_all(1)
	shell.set_corner_radius_all(8)
	shell.shadow_color = Color(0, 0, 0, 0.48)
	shell.shadow_size = 8
	shell.shadow_offset = Vector2(0, 4)
	draw_style_box(shell, Rect2(204, 43, 424, 424))
	draw_rect(Rect2(205, 44, 422, 38), Color(accent, 0.15))
	draw_line(Vector2(205, 82), Vector2(627, 82), Color(accent, 0.68), 1.0)
	draw_line(Vector2(222, 90), Vector2(222, 450), MENU_EDGE_SOFT, 1.0)
	draw_line(Vector2(222, 450), Vector2(610, 450), MENU_EDGE_SOFT, 1.0)

func _draw_sidebar_surface() -> void:
	draw_rect(Rect2(202, 4, 430, 38), Color(0.025, 0.045, 0.06, 0.84))
	draw_line(Vector2(202, 42), Vector2(632, 42), Color("#4fc3bd", 0.62), 1.0)
	var sidebar := StyleBoxFlat.new()
	sidebar.bg_color = Color(0.035, 0.055, 0.075, 0.88)
	sidebar.border_color = Color(0.33, 0.5, 0.52, 0.78)
	sidebar.set_border_width_all(1)
	sidebar.set_corner_radius_all(8)
	sidebar.shadow_color = Color(0, 0, 0, 0.4)
	sidebar.shadow_size = 7
	sidebar.shadow_offset = Vector2(0, 3)
	draw_style_box(sidebar, Rect2(6, 4, 190, 466))
	draw_rect(Rect2(7, 5, 188, 30), Color("#4fc3bd", 0.14))
	draw_line(Vector2(7, 35), Vector2(195, 35), Color("#4fc3bd", 0.7), 1.0)
	for row in 6:
		var y := 76.0 + 79.0 * row
		draw_line(Vector2(12, y), Vector2(190, y), Color(0.32, 0.45, 0.46, 0.34), 1.0)

func _member_id() -> int:
	return _data.member_id()

func _character() -> Dictionary:
	return _data.character()

func _learnable_skills(category: int, focus: int = -1) -> Array:
	return _data.learnable_skills(category, focus)

func _inventory_rows(category: int) -> Array:
	return _data.inventory_rows(category)

func _inventory_item_disabled(item_id: int) -> bool:
	return _data.inventory_item_disabled(item_id)

func _equip_candidates(category: int) -> Array:
	return _data.equip_candidates(category)

func _item_stat(item_id: int, index: int) -> int:
	return _data.item_stat(item_id, index)

func _percent(value) -> int:
	return _data.percent(value)

func _collection_percent(count: int) -> int:
	return _data.collection_percent(count)

func _team_members() -> Array:
	return _data.team_members()

func _journal_entries(kind: int) -> Array:
	return _data.journal_entries(kind)

func _save_index(slot: int) -> Dictionary:
	return _data.save_index(slot)

func _native_save_index(slot: int) -> Dictionary:
	return _data.native_save_index(slot)

func _draw_item_description(item_id: int, visible_row: int, list_top: float) -> void:
	if item_id < 0 or visible_row < 0:
		return
	var base_y := list_top + 31.0 * visible_row
	var box_y := base_y + 31.0
	if box_y > 360.0:
		box_y = base_y - 139.0
	_blit(158, 252, box_y)
	MenuFont.draw_wrapped(self, GameData.item_description(item_id), 262, box_y + 8,
		350, 16, MenuFont.palette(16), box_y + 111)

func _mu(frame: int) -> Texture2D:
	return _sprites.frame_texture(frame)

func _mu_offset(frame: int) -> Vector2:
	return _sprites.frame_offset(frame)

func _blit(frame: int, x: float, y: float, alpha: float = 1.0) -> void:
	var texture := _mu(frame)
	if texture == null:
		return
	var rect := Rect2(x + _mu_offset(frame).x, y + _mu_offset(frame).y, texture.get_width(), texture.get_height())
	self.draw_texture_rect(texture, rect, false, Color(1, 1, 1, alpha))

func _panel(frame: int, x: float, y: float, alpha32: int = 32) -> void:
	var texture := _mu(frame)
	if texture != null:
		var offset := _mu_offset(frame)
		var panel_rect := Rect2(
			x + offset.x - 3.0,
			y + offset.y - 3.0,
			texture.get_width() + 6.0,
			texture.get_height() + 6.0)
		var shadow := StyleBoxFlat.new()
		shadow.bg_color = Color(0.02, 0.035, 0.05, 0.52)
		shadow.border_color = MENU_EDGE_SOFT
		shadow.set_border_width_all(1)
		shadow.set_corner_radius_all(5)
		draw_style_box(shadow, panel_rect)
	_blit(frame, x, y, alpha32 / 32.0)

func _text(text_value: String, x: float, y: float, color_index: int = 16, size: int = 24, shadow := false) -> void:
	var scale_factor := MENU_TEXT_SCALE if size == 24 else 1.0
	draw_set_transform(Vector2(x, y + (size - size * scale_factor) * 0.5),
		0.0, Vector2.ONE * scale_factor)
	MenuFont.draw(self, text_value, 0, 0, size, MenuFont.palette(color_index), shadow)
	draw_set_transform(Vector2.ZERO)

func _text_right(text_value: String, right_x: float, y: float, color_index: int = 16, size: int = 24) -> void:
	var scale_factor := MENU_TEXT_SCALE if size == 24 else 1.0
	_text(text_value, right_x - MenuFont.text_width(text_value, size) * scale_factor,
		y, color_index, size)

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
