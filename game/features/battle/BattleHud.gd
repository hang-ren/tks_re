class_name BattleHud
extends Control
## 原版战斗信息栏、行动名与队伍头像列。
## 节点几何来自原实现；贴图继续使用 wm.JVG / Fa.JVG 的权威映射。

const PARTY_SLOT_SCENE: PackedScene = preload("res://features/battle/components/BattlePartySlot.tscn")
## 战斗信息栏文字的原版位图字体（FONT9696 + 1px 黑投影，见 BattleBitmapFont）。
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")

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
@onready var _skin: BattleHudSkin = $HandpaintedLayer

var _font: Font
var _portrait_texture: Callable
var _wm_texture: Callable
var intelligence_flags := 0
var _intelligence_labels: Array[Label] = []
var _intelligence_values: Array[Label] = []
var _status_icons: Array[TextureRect] = []
var _status_icon_paths: Array[String] = []
var _effect_labels: Array[Label] = []
var _display_unit: Dictionary = {}
var _actor_unit: Dictionary = {}
var selection_hovered: Dictionary = {}

func configure(font: Font, wm_texture: Callable, portrait_texture: Callable) -> void:
	_font = font
	_portrait_texture = portrait_texture
	_wm_texture = wm_texture
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_action_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# 旧动态 Label 在应用字体之前缓存默认主题的最小高度。
	# 场景反序列化顺序不同，恢复该下限，避免行高随迁移改变。
	var minimum_height: float = $DefaultLabelMetrics.get_combined_minimum_size().y
	for label: Label in [name_label, active_name, active_stats, hp_text, mp_text, %LevelLabel, level_value, hint_label, action_label]:
		label.add_theme_font_override("font", font)
		if label.size.y < minimum_height:
			label.size.y = minimum_height
	# 原版信息栏的每一段文字都走 FONT9696 位图字体，字族/字号/颜色由 437664 的
	# `CALL 0x44AF7C` 参数与 `44B028` 调色板索引决定：
	#   姓名   4379A2  FTYPE2@24（>8 字节即 4 字改 4379D1 @16），投影开，颜色见 4379F1
	#   等级   437CA8  FTYPE4@24 "%02d"，调色板 24 = FCOLOR25 橙 (255,130,66)
	#   Hp/Mp  437B9E  FTYPE4@16 "%4d/%4d"，半宽步进 8，调色板 31 = 纯白（白字后画在
	#                  血条填充之上，见 4374E4/437B1E 与 437C21 的先后顺序）
	#   装备技能行 437D14 FTYPE1@24 + 调色板 16（米白），2 列 × 2 行
	#   六维   437F68  FTYPE1@24 标题 + "%3d" 数值（半宽步进 12）
	BATTLE_FONT.apply(name_label, &"text24", BATTLE_FONT.palette(21))
	BATTLE_FONT.apply(level_value, &"digit24", BATTLE_FONT.palette(24))
	BATTLE_FONT.apply(hp_text, &"digit16", BATTLE_FONT.palette(31))
	BATTLE_FONT.apply(mp_text, &"digit16", BATTLE_FONT.palette(31))
	BATTLE_FONT.apply(action_label, &"text24", BATTLE_FONT.palette(21))
	BATTLE_FONT.apply(hint_label, &"desc16", BATTLE_FONT.palette(16))
	top_label.add_theme_font_override("normal_font", BATTLE_FONT.font(&"desc16"))
	top_label.add_theme_font_size_override("normal_font_size", 16)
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
	_effect_labels.clear()
	for index in 8:
		var icon: TextureRect = $InfoPanel/Intelligence.get_node("Status%d" % index)
		_status_icons.append(icon)
	# 437D14/437D27/437D5F：装备技能行 4 条，FTYPE1@24、调色板 16，
	# 画在 (HUDx+0x118, HUDy+0xC) 与 (HUDx+0x1B5, HUDy+0x2C) 两列 × 两行（见 refresh_active）。
	for index in 4:
		_effect_labels.append($InfoPanel.get_node("EffectName%d" % index) as Label)
	for label in _effect_labels:
		BATTLE_FONT.apply(label, &"attr24", BATTLE_FONT.palette(16))
	for index in 6:
		var attribute: Control = $InfoPanel/Intelligence.get_node("Attribute%d" % index)
		var label: Label = attribute.get_node("Caption")
		var value: Label = attribute.get_node("Value")
		# 437F68：六维标题 攻擊/命中/移動/防禦/閃避/速度 是 FTYPE1@24（不是菜单的
		# FTYPE2）；数值 438100.. 走同一 ctx 的 "%3d"（ASCII 半宽步进 12）。
		BATTLE_FONT.apply(label, &"attr24", BATTLE_FONT.palette(16))
		BATTLE_FONT.apply(value, &"attr24", BATTLE_FONT.palette(16))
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
	action_frame.self_modulate = Color(1, 1, 1, 0)
	$ActionFrame/Shadow.self_modulate = Color(1, 1, 1, 0)
	$ActionPortrait/Frame.texture = wm_texture.call(6, 0)
	$ActionPortrait/Shadow.texture = wm_texture.call(6, 1)
	# 手绘层负责行动名牌与角色纸；旧头像/文字只保留节点和纹理契约，
	# 避免 70px 原版头像压住顶部行动横卷。
	for child in $ActionPortrait.get_children():
		if child is CanvasItem:
			child.visible = false
	action_label.visible = false
	$QueueBackground.texture = wm_texture.call(9, 0)
	# The original textures remain assigned for the legacy texture probes, but
	# the hand-painted layer is the visible backing now.
	$InfoPanel/Sheet.visible = false
	$InfoPanel/Bars.visible = false
	for child in $InfoPanel.get_children():
		if child is CanvasItem:
			child.visible = false
	hp_bar_fill.visible = false
	mp_bar_fill.visible = false
	$QueueBackground.visible = false
	party_strip.visible = false
	# 原版战场没有底部操作提示条，仅调试时显示。
	hint_label.visible = OS.get_environment("SANGUO_BATTLE_HINT") == "1"
	_queue_skin_redraw()

func refresh(active: Dictionary, units: Array) -> void:
	refresh_party(active, units)
	_actor_unit = active
	refresh_active(active)

## 右键隐藏战场界面时的滑出方向（原版是 translate 过渡，不是淡出）：
## 上排信息栏/行动名牌向上、左下行动头像向左、底部提示向下、右侧队伍栏向右。
## 每条返回 {node, offset}；BattleScene 负责补上指令菜单并做补间。
func ui_slide_parts() -> Array:
	return [
		{"node": info_panel_root, "offset": Vector2(0.0, -112.0)},
		{"node": hint_label, "offset": Vector2(0.0, 26.0)},
		{"node": action_frame, "offset": Vector2(0.0, -42.0)},
		{"node": _action_portrait_root, "offset": Vector2(-90.0, 0.0)},
		{"node": party_strip, "offset": Vector2(66.0, 0.0)},
	]

func show_action_name(text: String) -> void:
	set_selection(text, _display_unit)

func set_selection(action_name: String, actor: Dictionary, hovered: Dictionary = {}) -> void:
	selection_hovered = hovered.duplicate()
	refresh_active(hovered if not hovered.is_empty() else actor)
	_actor_unit = actor
	_display_unit = actor
	if action_name.is_empty() or actor.is_empty():
		_queue_skin_redraw()
		return
	var target_visible := not hovered.is_empty()
	info_panel_root.visible = target_visible
	_action_portrait_root.visible = true
	_action_portrait_root.position = Vector2(6, 392 if target_visible else 6)
	_action_portrait.texture = _portrait_texture.call(int(actor.get("portrait", -1)))
	action_frame.position = Vector2(82, 427 if target_visible else 6)
	action_frame.visible = true
	action_label.text = action_name
	_queue_skin_redraw()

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
	for index in mini(queue.size(), 7):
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
		var texture := GameData.portrait_texture(portrait_id, GameData.PORTRAIT_FA_SMALL)
		frame.configure(texture, _wm_texture.call(9, border + (1 if selected else 0)),
			index + 1 if selected else 0, _font)
	$QueueBackground.visible = false
	_queue_skin_redraw()

func refresh_active(active: Dictionary) -> void:
	_display_unit = active
	if active.is_empty():
		selection_hovered.clear()
		_actor_unit.clear()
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
	for label in _effect_labels:
		label.text = ""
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
		_queue_skin_redraw()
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
		# 4379A2 / 4379D1：原版比较的是姓名长度字节数（Big5 每字 2 字节，阈值 8），
		# 等价于 4 个汉字；≤4 字用 FTYPE2@24，超过改 @16，y 由 79 移到 85。
		var long_name := name_label.text.length() > 4
		name_label.position.y = 85 if long_name else 79
		var color_index := 18
		if own:
			color_index = 21
		elif faction >= 20:
			color_index = 19
		elif faction >= 10:
			color_index = 16
		# 4379F1..437A48 的 `44B028(ctx, index)` 是 0 基调色板索引。
		BATTLE_FONT.apply(name_label, &"text16" if long_name else &"text24",
			BATTLE_FONT.palette(color_index))
	if level_value != null:
		# 437CE4 `"%02d"`（FTYPE4@24，调色板 24 = 橙）；情报未解锁时 437F40 画 "??"
		# （同 ctx 但调色板 31 = 白）。
		if show_basic:
			level_value.text = "%02d" % int(active["level"])
			BATTLE_FONT.apply(level_value, &"digit24", BATTLE_FONT.palette(24))
		else:
			level_value.text = "??"
			BATTLE_FONT.apply(level_value, &"digit24", BATTLE_FONT.palette(31))
	if hp_bar_fill != null:
		hp_bar_fill.set_value(int(active["hp"]), int(active["max_hp"]))
	if mp_bar_fill != null:
		mp_bar_fill.set_value(int(active["mp"]), int(active["max_mp"]))
	if hp_text != null:
		# 437BF9 `"%4d/%4d"`：每段右对齐到 4 位（空格也是半宽步进），与原版血条上的
		# 数字位置逐像素对齐。
		hp_text.text = "%4d/%4d" % [int(active["hp"]), int(active["max_hp"])] \
			if show_basic else ""
	if mp_text != null:
		mp_text.text = "%4d/%4d" % [int(active["mp"]), int(active["max_mp"])] \
			if show_basic else ""
	if show_details:
		var keys := ["atk", "hit", "mov", "def", "eva", "spd"]
		# 原版字符串 0x4EBABD.. = 攻擊/命中/移動/防禦/閃避/速度（Big5 繁体字形）。
		var names := ["攻擊", "命中", "移動", "防禦", "閃避", "速度"]
		for index in 6:
			_intelligence_labels[index].text = names[index]
			# 438100.. `"%3d"`：同 ctx（FTYPE1@24）的数值。
			_intelligence_values[index].text = "%3d" % int(active.get(keys[index], 0))
	portrait.texture = _portrait_texture.call(int(active["portrait"]))
	if show_status:
		_refresh_status_icons(active)
	# 437D3C：这 4 条只在 `(&DAT_009df761)[unit] == 'd'`（己方单位，重制版 = 阵营 100）
	# 的分支里画；情报位 DAT_0095294e 不参与。
	if own:
		_refresh_effect_names(active)
	_queue_skin_redraw()

func _refresh_status_icons(active: Dictionary) -> void:
	var index := 0
	for slot in BattleRules.status_slots(active):
		var bit := int(slot)
		if bit >= 0:
			if bit < _status_icon_paths.size() and not _status_icon_paths[bit].is_empty():
				_status_icons[index].texture = Assets.load_texture("jvg/Mu2/" + _status_icon_paths[bit])
			index += 1

## 437D3C–437DF1：装备技能行。
##
## 数据源是单位记录 +0xA8..+0xAE 的 4 个 WORD（-1 = 空槽），也就是 `0042234C`
## 逐个交给 `00422BBC` 结算百分比加成的那 4 个「装备技能槽」
## （重制版 = `character.skill_slots[2..5]`，见 `BattleRules.effect_skills`）。
## 文本是 `TKSkill.skill_text_id` 指向的**原文**（不是格式串）：`004067E8` 取字符串后
## 直接 `0044E49C`，所以「內力＋20％」「 回氣  ２」的前导/中间空格与全角符号都要原样保留
## （`display_text_raw` 只去控制符，正好对应 44E49C 对 <0x20 控制码的处理）。
## 几何：`x = HUDx + 0x118 + 157*(i/4)`、`y = HUDy + 0xC + 32*(i&1)`，
## 即**先向下再向右**的 2 列 × 2 行；条目不换行也不截断（原版直接画整串）。
func _refresh_effect_names(active: Dictionary) -> void:
	var slots := BattleRules.effect_skills(active)
	for index in _effect_labels.size():
		var skill_id := int(slots[index]) if index < slots.size() else -1
		var text := ""
		if skill_id >= 0:
			var record := GameData.skill(skill_id)
			if not record.is_empty():
				text = GameData.display_text_raw(int(record.get("skill_text_id", 0)))
				# 44E49C 的 0x1E 是「回到行首」；原版名字里没有换行，真遇到只画第一行。
				if text.contains("\n"):
					text = text.split("\n")[0]
		_effect_labels[index].text = text

func clear() -> void:
	refresh_active({})
	_actor_unit.clear()
	$QueueBackground.hide()
	selection_hovered.clear()
	hint_label.text = ""
	for child in party_strip.get_children():
		party_strip.remove_child(child)
		child.queue_free()
	top_label.text = ""
	for icon in _status_icons:
		icon.texture = null
	for label in _effect_labels:
		label.text = ""
	active_name.text = ""
	active_stats.text = ""
	portrait.texture = null
	name_label.text = ""
	level_value.text = ""
	hp_text.text = ""
	mp_text.text = ""
	_queue_skin_redraw()

func _queue_skin_redraw() -> void:
	if is_instance_valid(_skin):
		_skin.queue_redraw()
