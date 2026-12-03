class_name GameMenuPage
extends Control
## 原版位图菜单的页面基类；页面持有数据与会话状态，不依赖父菜单。

const STAT_LABELS := [
	["攻击", 244], ["防御", 267], ["命中", 290], ["闪避", 313],
	["速度", 336], ["幸运", 359], ["悟性", 382], ["移动", 405],
]
const STAT_KEYS := ["atk", "def", "hit", "eva", "spd", "luk", "wis", "mov"]
const SKILL_SLOT_ICONS := [58, 58, 59, 59, 60, 61]
const PORTRAIT_LAYER_SCENE := preload("res://features/ui/menu/GameMenuPortraitLayer.tscn")

var _state: GameMenuState
var _data: GameMenuData
var _sprites: GameMenuSprites
var _portrait_layer: Variant

const MENU_TEXT_SCALE := 0.8

func _ready() -> void:
	_ensure_portrait_layer()

func configure(state: GameMenuState, data: GameMenuData, sprites: GameMenuSprites) -> void:
	_state = state
	_data = data
	_sprites = sprites
	_ensure_portrait_layer()
	queue_redraw()

## 分类页签几何：每格 56x24、水平间距 61（x 起点由调用方给）。
## `hovered` 只改描边颜色，不改几何：原版页签是「选中=深底亮框」，
## hover 没有独立帧，这里用更亮的描边表示指针所在格。
func _draw_category_tabs(labels: Array, selected: int, x: float, y: float,
		hovered: int = -1) -> void:
	for index in labels.size():
		var rect := Rect2(x + 61 * index, y, 56, 24)
		var active := index == selected
		draw_rect(rect, Color("#868b72") if active else Color("#ae9e7f"))
		var border := Color("#e1d0a4") if active else Color("#cdbb96")
		if not active and index == hovered:
			border = Color("#f4e9d0")
		draw_rect(rect, border, false, 1.0)
		var label: String = labels[index]
		var width := MenuFont.text_width(label, 24) * MENU_TEXT_SCALE
		draw_set_transform(Vector2(rect.position.x + (rect.size.x - width) * 0.5,
			rect.position.y + 2.5), 0.0, Vector2.ONE * MENU_TEXT_SCALE)
		MenuFont.draw(self, label, 0, 0, 24,
			Color("#adf4dc") if active else Color("#f4e9d0"))
		draw_set_transform(Vector2.ZERO)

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
	_draw_item_extra(item_id, box_y)

func _draw_item_extra(item_id: int, box_y: float) -> void:
	var extra := GameData.item_extra_description(item_id)
	if extra.strip_edges().is_empty():
		return
	var text_h := MenuFont.wrapped_line_count([{"text": extra}], 350, 16) * 16
	var panel_h := mini(113.0, 16.0 + text_h + 16.0)
	var panel_y := box_y + 113.0
	if panel_y + panel_h > 452.0:
		panel_y = maxf(38.0, box_y - panel_h)
	var texture := _mu(158)
	if texture != null:
		var offset := _mu_offset(158)
		var style := StyleBoxTexture.new()
		style.texture = texture
		style.texture_margin_left = 10
		style.texture_margin_right = 10
		style.texture_margin_top = 20
		style.texture_margin_bottom = 16
		draw_style_box(style,
			Rect2(252 + offset.x, panel_y + offset.y, texture.get_width(), panel_h))
	MenuFont.draw(self, "附加属性", 262, panel_y + 3, 16, MenuFont.palette(19))
	MenuFont.draw_wrapped(self, extra, 262, panel_y + 19, 350, 16,
		MenuFont.palette(16), panel_y + 19 + text_h + 4)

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

func _ensure_portrait_layer():
	if _portrait_layer == null:
		_portrait_layer = PORTRAIT_LAYER_SCENE.instantiate()
		_portrait_layer.name = "PortraitLayer"
		add_child(_portrait_layer)
	return _portrait_layer

func _portrait_begin() -> void:
	_ensure_portrait_layer().clear_entries()

## 原版位图文字的高清字模同样走独立线性过滤层，按 manifest 的逻辑矩形绘制。
func _text_frame_blit(frame: int, x: float, y: float, alpha: float = 1.0) -> void:
	var texture := _sprites.text_frame_texture(frame)
	if texture == null:
		return
	var size := _sprites.frame_size(frame)
	if size == Vector2.ZERO:
		size = texture.get_size()
	var offset := _mu_offset(frame)
	_ensure_portrait_layer().add_entry(texture,
		Rect2(x + offset.x, y + offset.y, size.x, size.y),
		Color(1, 1, 1, alpha))

## 头像走独立 CanvasItem：纹理保持 4×，但按原版 70×70 逻辑矩形绘制，
## 并单独启用线性过滤；其余菜单像素图仍使用原来的最近邻过滤。
func _portrait_blit(frame: int, x: float, y: float, alpha: float = 1.0) -> void:
	var texture := _mu(frame)
	if texture == null:
		return
	var size := _sprites.frame_size(frame)
	if size == Vector2.ZERO:
		size = texture.get_size()
	var offset := _mu_offset(frame)
	_ensure_portrait_layer().add_entry(texture,
		Rect2(x + offset.x, y + offset.y, size.x, size.y),
		Color(1, 1, 1, alpha))

## 存档页头像与等级文字有局部重叠，必须留在父 CanvasItem 的原绘制顺序里。
func _portrait_blit_inline(frame: int, x: float, y: float,
		alpha: float = 1.0) -> void:
	var texture := _mu(frame)
	if texture == null:
		return
	var size := _sprites.frame_size(frame)
	if size == Vector2.ZERO:
		size = texture.get_size()
	var offset := _mu_offset(frame)
	draw_texture_rect(texture, Rect2(x + offset.x, y + offset.y, size.x, size.y),
		false, Color(1, 1, 1, alpha))

func _panel(frame: int, x: float, y: float, alpha32: int = 32) -> void:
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
