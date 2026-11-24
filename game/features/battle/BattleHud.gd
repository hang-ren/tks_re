class_name BattleHud
extends Control
## 原版战斗信息栏、行动名与队伍头像列。
## 节点几何来自原实现；贴图继续使用 wm.JVG / Fa.JVG 的权威映射。

const PARTY_SLOT_SCENE: PackedScene = preload("res://features/battle/components/BattlePartySlot.tscn")

@onready var info_panel_root: Control = %InfoPanel
@onready var portrait: TextureRect = %Portrait
@onready var name_label: Label = %NameLabel
@onready var active_name: Label = %ActiveName
@onready var active_stats: Label = %ActiveStats
@onready var hp_bar_fill = %HpBarFill
@onready var mp_bar_fill = %MpBarFill
@onready var hp_text: Label = %HpText
@onready var mp_text: Label = %MpText
@onready var level_value: Label = %LevelValue
@onready var top_label: RichTextLabel = %StatusText
@onready var hint_label: Label = %HintLabel
@onready var action_frame: TextureRect = %ActionFrame
@onready var action_label: Label = %ActionLabel
@onready var party_strip: Control = %PartyStrip
@onready var _action_portrait_root: Control = $ActionPortrait
@onready var _action_portrait: TextureRect = $ActionPortrait/Face

var _font: Font
var _portrait_texture: Callable
var _wm_texture: Callable
var intelligence_flags := 0
var _intelligence_labels: Array[Label] = []
var _intelligence_values: Array[Label] = []
var _status_icons: Array[TextureRect] = []
var _status_icon_paths: Array[String] = []
var _display_unit: Dictionary = {}
var _small_portraits: Array = []

func configure(font: Font, wm_texture: Callable, portrait_texture: Callable) -> void:
	_font = font
	_portrait_texture = portrait_texture
	_wm_texture = wm_texture
	# 旧动态 Label 在应用字体之前缓存默认主题的最小高度。
	# 场景反序列化顺序不同，恢复该下限，避免行高随迁移改变。
	var minimum_height: float = $DefaultLabelMetrics.get_combined_minimum_size().y
	for label: Label in [name_label, active_name, active_stats, hp_text, mp_text, %LevelLabel, level_value, hint_label, action_label]:
		label.add_theme_font_override("font", font)
		if label.size.y < minimum_height:
			label.size.y = minimum_height
	top_label.add_theme_font_override("normal_font", font)
	_status_icon_paths.clear()
	var manifest: Variant = Assets.load_json("jvg/Mu2/manifest.json")
	if manifest is Dictionary:
		var blocks: Array = manifest.get("blocks", [])
		for block_index in range(44, blocks.size()):
			for frame: Dictionary in blocks[block_index].get("frames", []):
				_status_icon_paths.append(String(frame.get("png", "")))
	_status_icons.clear()
	_intelligence_labels.clear()
	_intelligence_values.clear()
	for index in 8:
		var icon: TextureRect = $InfoPanel/Intelligence.get_node("Status%d" % index)
		_status_icons.append(icon)
	for index in 6:
		var attribute: Control = $InfoPanel/Intelligence.get_node("Attribute%d" % index)
		var label: Label = attribute.get_node("Caption")
		var value: Label = attribute.get_node("Value")
		label.add_theme_font_override("font", font)
		value.add_theme_font_override("font", font)
		_intelligence_labels.append(label)
		_intelligence_values.append(value)
	for entry: Array in [[%Sheet, 0], [%Bars, 1]]:
		var sheet: TextureRect = entry[0]
		var texture: Texture2D = wm_texture.call(int(entry[1]), 0)
		sheet.texture = texture
		sheet.visible = texture != null
		if texture != null:
			sheet.size = Vector2(texture.get_width(), texture.get_height())
	hp_bar_fill.configure(wm_texture)
	mp_bar_fill.configure(wm_texture, true)
	action_frame.texture = wm_texture.call(8, 8)
	$ActionFrame/Shadow.texture = wm_texture.call(8, 9)
	$ActionPortrait/Frame.texture = wm_texture.call(6, 0)
	$ActionPortrait/Shadow.texture = wm_texture.call(6, 1)
	$QueueBackground.texture = wm_texture.call(9, 0)
	var faces: Variant = Assets.load_json("jvg/Fa/manifest.json")
	if faces is Dictionary:
		_small_portraits = faces.get("blocks", [])
	# 原版战场没有底部操作提示条，仅调试时显示。
	hint_label.visible = OS.get_environment("SANGUO_BATTLE_HINT") == "1"

func refresh(active: Dictionary, units: Array) -> void:
	refresh_party(active, units)
	refresh_active(active)

func show_action_name(text: String) -> void:
	set_selection(text, _display_unit)

func set_selection(action_name: String, actor: Dictionary, hovered: Dictionary = {}) -> void:
	refresh_active(hovered if not hovered.is_empty() else actor)
	_display_unit = actor
	if action_name.is_empty() or actor.is_empty():
		return
	var target_visible := not hovered.is_empty()
	info_panel_root.visible = target_visible
	_action_portrait_root.visible = true
	_action_portrait_root.position = Vector2(6, 392 if target_visible else 6)
	_action_portrait.texture = _portrait_texture.call(int(actor.get("portrait", -1)))
	action_frame.position = Vector2(82, 427 if target_visible else 6)
	action_frame.visible = true
	action_label.text = action_name

func refresh_party(active: Dictionary, units: Array) -> void:
	if party_strip == null:
		return
	for child in party_strip.get_children():
		party_strip.remove_child(child)
		child.queue_free()
	var queue: Array = units.filter(func(unit: Dictionary) -> bool:
		return bool(unit.get("alive", false)))
	queue.sort_custom(func(candidate: Dictionary, current: Dictionary) -> bool:
		var before := BattleRules.acts_before(candidate, current)
		var after := BattleRules.acts_before(current, candidate)
		if before or after:
			return before
		return units.find(candidate) < units.find(current))
	for index in mini(queue.size(), 6):
		var unit: Dictionary = queue[index]
		var frame: BattlePartySlot = PARTY_SLOT_SCENE.instantiate()
		frame.position = Vector2(0, index * 37)
		frame.set_meta("unit_id", int(unit.get("id", -1)))
		party_strip.add_child(frame)
		var faction := int(unit.get("battle_faction", 100 if bool(unit.get("ally", false)) else 0))
		faction = ((faction + 128) & 0xff) - 128
		var border := 3 if faction < 10 else (5 if faction < 20 else (7 if faction < 100 else 1))
		var selected := unit == active
		var portrait_id := int(unit.get("portrait", -1))
		var texture: Texture2D = null
		var block := portrait_id * 2 + 1
		if portrait_id >= 0 and block < _small_portraits.size():
			var frames: Array = _small_portraits[block].get("frames", [])
			if not frames.is_empty():
				texture = Assets.load_texture("jvg/Fa/" + String(frames[0].get("png", "")))
		frame.configure(texture, _wm_texture.call(9, border + (1 if selected else 0)),
			index + 1 if selected else 0, _font)
	$QueueBackground.visible = not queue.is_empty()

func refresh_active(active: Dictionary) -> void:
	_display_unit = active
	action_frame.visible = false
	_action_portrait_root.visible = false
	action_label.text = ""
	info_panel_root.visible = not active.is_empty()
	for label in _intelligence_labels:
		label.text = ""
	for value in _intelligence_values:
		value.text = ""
	for icon in _status_icons:
		icon.texture = null
	top_label.text = ""
	if active.is_empty():
		active_name.text = ""
		active_stats.text = ""
		if name_label != null:
			name_label.text = ""
		if level_value != null:
			level_value.text = ""
		if hp_text != null:
			hp_text.text = ""
		if mp_text != null:
			mp_text.text = ""
		if portrait != null:
			portrait.texture = null
		if hp_bar_fill != null:
			hp_bar_fill.set_value(0, 1)
		if mp_bar_fill != null:
			mp_bar_fill.set_value(0, 1)
		return
	var faction := ((int(active.get("battle_faction", 0)) + 128) & 0xff) - 128
	var own := faction == 100
	var sheet: TextureRect = %Sheet
	sheet.texture = _wm_texture.call(0 if own or intelligence_flags > 1 else 3, 0)
	if sheet.texture != null:
		sheet.size = sheet.texture.get_size()
	var bars: TextureRect = %Bars
	bars.texture = _wm_texture.call(1 if own else 4, 0)
	if bars.texture != null:
		bars.size = bars.texture.get_size()
	var show_basic := own or (intelligence_flags & 1) != 0
	var show_details := not own and (intelligence_flags & 2) != 0
	var show_status := own or (intelligence_flags & 4) != 0
	active_name.text = ""
	active_stats.text = ""
	if name_label != null:
		name_label.text = String(active["name"])
		name_label.add_theme_font_size_override("font_size",
			24 if name_label.text.length() <= 4 else 16)
		name_label.position.y = 79 if name_label.text.length() <= 4 else 85
		var color_index := 18
		if own:
			color_index = 21
		elif faction >= 20:
			color_index = 19
		elif faction >= 10:
			color_index = 16
		# 4379D9/44B028 的索引从 0 开始，GameTextParser.fcolor 从 1 开始。
		name_label.add_theme_color_override("font_color",
			GameTextParser.fcolor(color_index + 1))
	if level_value != null:
		level_value.text = str(int(active["level"])) if show_basic else "??"
	if hp_bar_fill != null:
		hp_bar_fill.set_value(int(active["hp"]), int(active["max_hp"]))
	if mp_bar_fill != null:
		mp_bar_fill.set_value(int(active["mp"]), int(active["max_mp"]))
	if hp_text != null:
		hp_text.text = "%d/%d" % [int(active["hp"]), int(active["max_hp"])] if show_basic else ""
	if mp_text != null:
		mp_text.text = "%d/%d" % [int(active["mp"]), int(active["max_mp"])] if show_basic else ""
	if show_details:
		var keys := ["atk", "hit", "mov", "def", "eva", "spd"]
		var names := ["攻击", "命中", "移动", "防御", "闪避", "速度"]
		for index in 6:
			_intelligence_labels[index].text = names[index]
			_intelligence_values[index].text = str(int(active.get(keys[index], 0)))
	portrait.texture = _portrait_texture.call(int(active["portrait"]))
	if show_status:
		_refresh_status_icons(active)

func _refresh_status_icons(active: Dictionary) -> void:
	var index := 0
	for slot in BattleRules.status_slots(active):
		var bit := int(slot)
		if bit >= 0:
			if bit < _status_icon_paths.size() and not _status_icon_paths[bit].is_empty():
				_status_icons[index].texture = Assets.load_texture("jvg/Mu2/" + _status_icon_paths[bit])
			index += 1

func clear() -> void:
	refresh_active({})
	$QueueBackground.hide()
	hint_label.text = ""
	for child in party_strip.get_children():
		party_strip.remove_child(child)
		child.queue_free()
	top_label.text = ""
	for icon in _status_icons:
		icon.texture = null
	active_name.text = ""
	active_stats.text = ""
	portrait.texture = null
	name_label.text = ""
	level_value.text = ""
	hp_text.text = ""
	mp_text.text = ""
