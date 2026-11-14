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
@onready var hp_bar_bg: ColorRect = %HpBarBackground
@onready var hp_bar_fill: ColorRect = %HpBarFill
@onready var mp_bar_bg: ColorRect = %MpBarBackground
@onready var mp_bar_fill: ColorRect = %MpBarFill
@onready var hp_text: Label = %HpText
@onready var mp_text: Label = %MpText
@onready var level_value: Label = %LevelValue
@onready var top_label: RichTextLabel = %StatusText
@onready var hint_label: Label = %HintLabel
@onready var action_frame: Panel = %ActionFrame
@onready var action_label: Label = %ActionLabel
@onready var party_strip: Control = %PartyStrip

var _font: Font
var _portrait_texture: Callable
var _wm_texture: Callable
var intelligence_flags := 0
var _intelligence_labels: Array[Label] = []
var _intelligence_values: Array[Label] = []
var _status_icons: Array[TextureRect] = []
var _status_icon_paths: Array[String] = []
## 显示行动名时整条 Lv/Hp/Mp 信息栏收起，头像及人物名仍保留。
var _info_bar_nodes: Array[CanvasItem] = []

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
	_info_bar_nodes.clear()
	for entry: Array in [[%Sheet, 0], [%Bars, 1]]:
		var sheet: TextureRect = entry[0]
		var texture: Texture2D = wm_texture.call(int(entry[1]), 0)
		sheet.texture = texture
		sheet.visible = texture != null
		if texture != null:
			sheet.size = Vector2(texture.get_width(), texture.get_height())
			_info_bar_nodes.append(sheet)
	_info_bar_nodes.append_array([
		hp_bar_bg, hp_bar_fill, mp_bar_bg, mp_bar_fill,
		hp_text, mp_text, %LevelLabel, level_value, top_label,
	])
	_info_bar_nodes.append_array(_intelligence_labels)
	_info_bar_nodes.append_array(_intelligence_values)
	_info_bar_nodes.append_array(_status_icons)
	# 原版战场没有底部操作提示条，仅调试时显示。
	hint_label.visible = OS.get_environment("SANGUO_BATTLE_HINT") == "1"

func refresh(active: Dictionary, units: Array) -> void:
	refresh_party(active, units)
	refresh_active(active)

func show_action_name(text: String) -> void:
	if action_frame == null:
		return
	var showing := not text.is_empty()
	action_frame.visible = showing
	action_label.text = text
	# 原版：行动名框出现时，Lv/Hp/Mp 整条数值栏让位收起（bili2 移动、bili5 狂风术均如此）。
	for node in _info_bar_nodes:
		if node != null and is_instance_valid(node):
			node.visible = not showing

func refresh_party(active: Dictionary, units: Array) -> void:
	if party_strip == null:
		return
	for child in party_strip.get_children():
		party_strip.remove_child(child)
		child.queue_free()
	var y := 0
	for i in mini(units.size(), 6):
		var unit: Dictionary = units[i]
		var frame: BattlePartySlot = PARTY_SLOT_SCENE.instantiate()
		frame.position = Vector2(0, y)
		party_strip.add_child(frame)
		frame.configure(_portrait_texture.call(int(unit["portrait"])), bool(unit["ally"]), bool(unit["alive"]), unit == active, _font)
		y += 36

func refresh_active(active: Dictionary) -> void:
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
			hp_bar_fill.size.x = 0
		if mp_bar_fill != null:
			mp_bar_fill.size.x = 0
		return
	var own := int(active.get("battle_faction", 0)) == 100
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
	if level_value != null:
		level_value.text = str(int(active["level"])) if show_basic else ""
	var hp_ratio := clampf(float(active["hp"]) / maxf(1.0, float(active["max_hp"])), 0.0, 1.0)
	var mp_ratio := clampf(float(active["mp"]) / maxf(1.0, float(active["max_mp"])), 0.0, 1.0)
	if hp_bar_fill != null:
		hp_bar_fill.size = Vector2(94.0 * hp_ratio, 5)
		hp_bar_fill.color = Color(0.32, 0.86, 0.34) if hp_ratio > 0.3 else Color(0.9, 0.3, 0.28)
	if mp_bar_fill != null:
		mp_bar_fill.size = Vector2(94.0 * mp_ratio, 15)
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
	show_action_name("")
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
