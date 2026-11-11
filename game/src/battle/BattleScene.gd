extends Control
class_name BattleScene

## 战场单位场景（精灵 + HUD 容器）。
const BattleUnitScene := preload("res://src/battle/BattleUnit.tscn")

signal finished(result: int)
signal _unit_turn_done

const GOLD := Color(0.95, 0.84, 0.56)
const TEXT_COLOR := Color(0.93, 0.9, 0.83)
const DIM_TEXT := Color(0.72, 0.69, 0.62)
const RED := Color(0.9, 0.45, 0.4)
const GREEN := Color(0.52, 0.85, 0.55)
const BLUE := Color(0.55, 0.72, 0.95)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## 原版战场画布就是整屏 640×480：左上信息面板是覆盖在战场之上的 HUD，
## 角色可以走到面板底下（见 refs/screens/bili1.jpg 中敌人被面板遮住上半身）。
const BOARD_AREA := Rect2(0, 0, 640, 480)
const CMD_ROW_H := 28

static var _manifests: Dictionary = {}

class BoardOverlay extends Node2D:
	var host
	var reachable: Array = []
	var targets: Array = []
	var hover := Vector2i(-1, -1)
	var active_cell := Vector2i(-1, -1)
	var show_hover := false
	var _cell_sprites: Dictionary = {}

	func _draw() -> void:
		# 原版 sub_43A050 用 wm.JVG 精灵 15+N 画地格（N 见 战场地图坐标体系分析.md §七）：
		# +8 可达格、+10 攻击范围、+24 当前格、+1 单位/障碍格、+7 路径格。
		for cell in reachable:
			_cell_sprite(cell, 8)
		for cell in targets:
			_cell_sprite(cell, 10)
		if active_cell.x >= 0:
			_cell_sprite(active_cell, 24)
		if show_hover and hover.x >= 0 and not reachable.has(hover) and not targets.has(hover):
			_cell_sprite(hover, 7)
		for trap in host._trap_cells:
			var center: Vector2 = host.cell_center_px(trap["cell"].x, trap["cell"].y)
			draw_circle(center, 9.0, Color(0.9, 0.55, 0.3, 0.75))
		for cell in host._obstacle_cells:
			_cell_sprite(cell, 22)
		if host._treasure_revealed:
			for unit in host.units:
				if bool(unit["ally"]):
					continue
				var center2: Vector2 = host.cell_center_px(unit["cell"].x, unit["cell"].y)
				draw_circle(center2, 5.0, Color(1.0, 0.85, 0.4, 0.9))

	func _cell_sprite(cell: Vector2i, frame: int) -> bool:
		var tex: Texture2D = _cell_sprites.get(frame, null)
		if tex == null:
			tex = host._wm_texture(15, frame)
			if tex == null:
				return false
			_cell_sprites[frame] = tex
		var frame_data: Dictionary = host._wm_frame(15, frame)
		# 与角色精灵同一锚点约定（原版 sub_4544EC：绘制点 + 帧 x_off/y_off），
		# 地格帧 y_off=-55 使菱形底顶点落在格坐标上；写死居中会让地格整体下移半格。
		var offset := Vector2(float(frame_data.get("x_off", 0)), float(frame_data.get("y_off", 0)))
		draw_texture(tex, host.cell_to_px(cell.x, cell.y) + offset)
		return true

var battle_id := -1
var battle_data: Dictionary = {}
var map_id := -1
var grid: Array = []
var map_width := 1280
var map_height := 960
var turn_limit := 0

var stage: Node2D
var bg_root: Control
var background: Sprite2D
var overlay: BoardOverlay
var unit_layer: Node2D
var hud_root: Control
var black_fade: ColorRect

var top_label: RichTextLabel
var hint_label: Label
var active_name: Label
var active_stats: Label
var portrait: TextureRect
var info_panel_root: Control
var name_label: Label
var level_value: Label
var hp_bar_bg: ColorRect
var hp_bar_fill: ColorRect
var mp_bar_bg: ColorRect
var mp_bar_fill: ColorRect
var hp_text: Label
var mp_text: Label
## 显示行动名时（移動/攻擊/技能名…）原版收起 Lv/Hp/Mp 整条信息栏，只留头像与行动框。
var _info_bar_nodes: Array = []
var party_strip: Control
var cmd_root: Control
var popup_panel: Panel
var popup_box: VBoxContainer
var result_root: Control
var result_label: RichTextLabel
var result_exp: RichTextLabel
var result_items: RichTextLabel
var result_title_row: Control
var result_hint: Label
var action_frame: Panel
var action_label: Label

var units: Array = []
var allies: Array = []
var enemies: Array = []
var active: Dictionary = {}
var _occupied: Dictionary = {}

var _font: SystemFont
var _stage_scale := 1.0
var _state := "idle"
var _turn_serial := 0
var _round := 1
var _reachable: Dictionary = {}
var _targets: Array = []
var _pending_skill: Dictionary = {}
var _pending_item := -1
var _moved := false
var _fleeing := false
var _result_waiting := false
var _result_confirmed := false
var _auto_mode := false
var _debug_auto := false
var _debug_autoplay := false
var _rng := RandomNumberGenerator.new()
var _ally_anchor := Vector2.ZERO
var _enemy_anchor := Vector2.ZERO

var _exp_pool := 0
var _jp_pool := 0
var _gold_pool := 0
## 原版 dword_9D6F20[]：击杀者个人经验（按单位 id 记录）
var _personal_exp: Dictionary = {}
var _drop_lines: Array = []
## 原版 word_9D6E14/9D6E12：战后统一发放的掉落队列（item_id -> qty）
var _drop_queue: Dictionary = {}
var _level_lines: Array = []
var _battle_log: Array = []
var _battle_bgm := -1
var _weather_state := 0
## 陷阱格（skill 4-9）、障碍格（skill 197）、已揭示的宝物格（skill 240）
var _trap_cells: Array = []
var _obstacle_cells: Array = []
var _treasure_revealed := false
var _extra_move_pending := false
## 原版 Block B 0x163E 杀敌数：本场击杀累计
var _kills := 0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Heiti SC", "Hiragino Sans GB", "PingFang SC", "PingFang TC", "Heiti TC"])
	_font.font_weight = 400
	_font.allow_system_fallback = true
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
	_rng.randomize()
	_auto_mode = OS.get_environment("SANGUO_AUTO") == "1"
	_debug_auto = OS.get_environment("SANGUO_BATTLE_AUTO") == "1"
	_debug_autoplay = OS.get_environment("SANGUO_BATTLE_AUTOPLAY") == "1"
	var env_speed := OS.get_environment("SANGUO_BATTLE_SPEED")
	if env_speed.is_valid_float():
		_debug_speed = clampf(float(env_speed), 1.0, 500.0)
	_build_ui()
	hide()

func _build_info_panel() -> void:
	var panel := Control.new()
	panel.position = Vector2.ZERO
	panel.size = Vector2(565, 110)
	# 直接挂在 BattleScene 上（非 hud_root 子节点）：900 压住单位精灵(≤640)，
	# 低于命令菜单(950)/弹窗(960)；单位状态图标在 hud_root 内同层且先绘制。
	panel.z_index = 900
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	info_panel_root = panel

	var sheet_tex := _wm_texture(0, 0)
	if sheet_tex != null:
		var sheet := TextureRect.new()
		sheet.texture = sheet_tex
		sheet.position = Vector2.ZERO
		sheet.size = Vector2(sheet_tex.get_width(), sheet_tex.get_height())
		sheet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(sheet)
		_info_bar_nodes.append(sheet)
	var bars_tex := _wm_texture(1, 0)
	if bars_tex != null:
		var bars := TextureRect.new()
		bars.texture = bars_tex
		bars.position = Vector2.ZERO
		bars.size = Vector2(bars_tex.get_width(), bars_tex.get_height())
		bars.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(bars)
		_info_bar_nodes.append(bars)

	# wm 块0 的透明挖空区 (0,0)-(93,76) 用来放 70×70 头像
	var portrait_frame := Control.new()
	portrait_frame.position = Vector2(0, 0)
	portrait_frame.size = Vector2(94, 77)
	portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(portrait_frame)
	portrait = TextureRect.new()
	portrait.position = Vector2(24, 7)
	portrait.size = Vector2(70, 70)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	portrait_frame.add_child(portrait)

	name_label = _label("", 13, Color(0.62, 0.95, 0.95))
	name_label.position = Vector2(24, 78)
	name_label.size = Vector2(70, 20)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	name_label.add_theme_constant_override("outline_size", 3)
	panel.add_child(name_label)

	active_name = _label("", 20, Color(0.98, 0.95, 0.85))
	active_name.position = Vector2(216, 12)
	active_name.size = Vector2(120, 26)
	active_name.visible = false
	panel.add_child(active_name)

	active_stats = _label("", 13, Color(0.96, 0.94, 0.86))
	active_stats.position = Vector2(258, 6)
	active_stats.size = Vector2(300, 60)
	active_stats.visible = false
	panel.add_child(active_stats)

	# 血条：槽位来自 wm 块1（x144..243, y45..55 = Hp；y76..97 = Mp）
	hp_bar_bg = ColorRect.new()
	hp_bar_bg.position = Vector2(146, 47)
	hp_bar_bg.size = Vector2(96, 7)
	hp_bar_bg.color = Color(0.08, 0.06, 0.1, 0.85)
	hp_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hp_bar_bg)
	hp_bar_fill = ColorRect.new()
	hp_bar_fill.position = Vector2(147, 48)
	hp_bar_fill.size = Vector2(94, 5)
	hp_bar_fill.color = Color(0.32, 0.86, 0.34, 1.0)
	hp_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(hp_bar_fill)
	mp_bar_bg = ColorRect.new()
	mp_bar_bg.position = Vector2(146, 78)
	mp_bar_bg.size = Vector2(96, 17)
	mp_bar_bg.color = Color(0.08, 0.06, 0.1, 0.85)
	mp_bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(mp_bar_bg)
	mp_bar_fill = ColorRect.new()
	mp_bar_fill.position = Vector2(147, 79)
	mp_bar_fill.size = Vector2(94, 15)
	mp_bar_fill.color = Color(0.30, 0.42, 0.92, 1.0)
	mp_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(mp_bar_fill)
	hp_text = _label("", 11, Color(0.98, 0.97, 0.9))
	hp_text.position = Vector2(148, 46)
	hp_text.size = Vector2(94, 14)
	hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp_text.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	hp_text.add_theme_constant_override("outline_size", 3)
	panel.add_child(hp_text)
	mp_text = _label("", 11, Color(0.98, 0.97, 0.9))
	mp_text.position = Vector2(148, 78)
	mp_text.size = Vector2(94, 14)
	mp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mp_text.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	mp_text.add_theme_constant_override("outline_size", 3)
	panel.add_child(mp_text)

	var level_label := _label("Lv", 16, Color(0.98, 0.95, 0.85))
	level_label.position = Vector2(112, 20)
	level_label.size = Vector2(40, 22)
	level_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	level_label.add_theme_constant_override("outline_size", 3)
	panel.add_child(level_label)
	level_value = _label("", 18, Color(0.98, 0.95, 0.85))
	level_value.position = Vector2(170, 18)
	level_value.size = Vector2(70, 24)
	level_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	level_value.add_theme_constant_override("outline_size", 3)
	panel.add_child(level_value)

	# 原版状态/时序浮字区（内力+20% / 时序回馈2 / 聚气 …）
	top_label = RichTextLabel.new()
	top_label.bbcode_enabled = true
	top_label.scroll_active = false
	top_label.position = Vector2(276, 14)
	top_label.size = Vector2(288, 90)
	top_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_label.add_theme_font_override("normal_font", _font)
	top_label.add_theme_font_size_override("normal_font_size", 14)
	top_label.add_theme_color_override("default_color", Color(0.96, 0.94, 0.86))
	top_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	top_label.add_theme_constant_override("outline_size", 3)
	panel.add_child(top_label)
	_info_bar_nodes.append_array([
		hp_bar_bg, hp_bar_fill, mp_bar_bg, mp_bar_fill,
		hp_text, mp_text, level_label, level_value, top_label,
	])

	hint_label = _label("", 11, DIM_TEXT)
	hint_label.position = Vector2(4, 462)
	hint_label.size = Vector2(560, 20)
	add_child(hint_label)
	# 原版战场没有底部操作提示条，仅在调试时显示。
	hint_label.visible = OS.get_environment("SANGUO_BATTLE_HINT") == "1"

## 右侧竖排头像列：原版 Fa.JVG 每角色 70×70，槽距 36px 叠压显示，最多 6 人。
func _build_party_strip() -> void:
	party_strip = Control.new()
	# 右侧竖排队伍头像列：与信息条同层(900)，命令菜单(950)覆盖其左侧 4px 叠压。
	party_strip.z_index = 900
	party_strip.position = Vector2(566, 2)
	party_strip.size = Vector2(72, 220)
	party_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(party_strip)

func _wm_frame(block: int, frame: int) -> Dictionary:
	var manifest := _manifest("wm")
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return {}
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return {}
	return frames[frame]

func _wm_texture(block: int, frame: int) -> Texture2D:
	var manifest := _manifest("wm")
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	return Assets.load_texture("jvg/wm/" + String(frames[frame].get("png", "")))

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.02, 0.025, 1.0)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	bg_root = Control.new()
	bg_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_root)

	stage = Node2D.new()
	stage.name = "Stage"
	add_child(stage)

	overlay = BoardOverlay.new()
	overlay.host = self
	overlay.z_index = 0
	stage.add_child(overlay)

	unit_layer = Node2D.new()
	unit_layer.name = "Units"
	unit_layer.z_index = 0
	stage.add_child(unit_layer)

	hud_root = Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 单位节点的 z_index 最高约 640，HUD 必须更大才不会被角色压住。
	hud_root.z_index = 900
	add_child(hud_root)

	# ── 原版战场 HUD 全部取自 wm.JVG ───────────────────────────────
	# 左上信息面板 = wm 块0（565×110，左侧 94×77 挖空正好嵌 Fa 头像），
	# Lv/Hp/Mp 标签与两条血条槽 = wm 块1（435×110，条槽 x144..243、y45..55 / 76..97）。
	_build_info_panel()

	# 原版行动名框：深蓝紫底 + 亮金边，文字为青绿色带金描边（bili2「移動」/bili5「狂風術」）。
	action_frame = _panel(Rect2(84, 8, 134, 32), Color(0.17, 0.15, 0.24, 0.94), Color(0.88, 0.84, 0.26, 1.0), 2)
	action_frame.visible = false
	# 与信息条同层(900)；信息条先创建，行动框后创建即压在其上。
	# 若留在默认 0，单位精灵(z 20..640) 会盖过行动框。
	action_frame.z_index = 900
	add_child(action_frame)
	action_label = _label("", 20, Color(0.45, 0.95, 0.92))
	action_label.position = Vector2(0, 2)
	action_label.size = Vector2(134, 28)
	action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_label.add_theme_color_override("font_outline_color", Color(0.12, 0.10, 0.03, 1))
	action_label.add_theme_constant_override("outline_size", 4)
	action_frame.add_child(action_label)

	# 右侧竖排队伍头像列（原版 Fa.JVG 70×70，蓝框=我方 / 红框=敌方，当前行动者标「1」）
	_build_party_strip()

	cmd_root = Control.new()
	cmd_root.position = Vector2.ZERO
	cmd_root.z_index = 950
	cmd_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cmd_root)

	popup_panel = _panel(Rect2(168, 58, 304, 296), Color(0.055, 0.05, 0.045, 0.98), Color(0.68, 0.54, 0.3, 1.0))
	popup_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_panel.visible = false
	# 弹出列表默认 (168,58) 落在信息条(900)范围内，不抬高会被完全遮住。
	popup_panel.z_index = 960
	add_child(popup_panel)
	popup_box = VBoxContainer.new()
	popup_box.position = Vector2(10, 10)
	popup_box.size = Vector2(284, 276)
	popup_box.add_theme_constant_override("separation", 4)
	popup_panel.add_child(popup_box)

	result_root = Control.new()
	result_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_root.mouse_filter = Control.MOUSE_FILTER_STOP
	result_root.z_index = 2000
	result_root.visible = false
	add_child(result_root)
	# 原版结算页背景就是 lm.gxp（640x480 的卷轴面板），文字直接画在框内。
	var lm_tex := Assets.load_texture("gxp/lm.png")
	if lm_tex != null:
		var lm_bg := TextureRect.new()
		lm_bg.texture = lm_tex
		lm_bg.position = Vector2.ZERO
		lm_bg.size = Vector2(640, 480)
		lm_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lm_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lm_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		lm_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_root.add_child(lm_bg)
	result_title_row = Control.new()
	result_title_row.position = Vector2(0, 88)
	result_title_row.size = Vector2(640, 148)
	result_title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_root.add_child(result_title_row)
	result_exp = RichTextLabel.new()
	result_exp.bbcode_enabled = true
	result_exp.scroll_active = false
	result_exp.position = Vector2(58, 238)
	result_exp.size = Vector2(342, 130)
	result_exp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_exp.add_theme_font_override("normal_font", _font)
	result_exp.add_theme_font_size_override("normal_font_size", 15)
	result_exp.add_theme_color_override("default_color", TEXT_COLOR)
	result_root.add_child(result_exp)
	result_items = RichTextLabel.new()
	result_items.bbcode_enabled = true
	result_items.scroll_active = false
	result_items.position = Vector2(448, 238)
	result_items.size = Vector2(180, 130)
	result_items.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_items.add_theme_font_override("normal_font", _font)
	result_items.add_theme_font_size_override("normal_font_size", 14)
	result_items.add_theme_color_override("default_color", TEXT_COLOR)
	result_root.add_child(result_items)
	result_label = RichTextLabel.new()
	result_label.bbcode_enabled = true
	result_label.scroll_active = false
	result_label.position = Vector2(30, 384)
	result_label.size = Vector2(580, 88)
	result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_label.add_theme_font_override("normal_font", _font)
	result_label.add_theme_font_size_override("normal_font_size", 13)
	result_label.add_theme_color_override("default_color", TEXT_COLOR)
	result_root.add_child(result_label)
	result_hint = _label("点击继续", 10, Color(0.62, 0.6, 0.56))
	result_hint.position = Vector2(508, 442)
	result_hint.size = Vector2(90, 16)
	result_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	result_root.add_child(result_hint)
	result_root.gui_input.connect(_on_result_input)

	black_fade = ColorRect.new()
	black_fade.color = Color(0, 0, 0, 1)
	black_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black_fade.visible = false
	# 全场最高层：结局页(2000)之后的收场淡出也要盖住结算页，否则会看到画面先定格再消失。
	black_fade.z_index = 2200
	add_child(black_fade)

func open(id: int) -> int:
	if visible:
		return -1
	if not _setup_battle(id):
		print("[battle] cannot start battle ", id, " - auto win")
		_cleanup()
		return 1
	_start_speed_scale()
	black_fade.modulate.a = 1.0
	black_fade.visible = true
	show()
	_state = "busy"
	_play_battle_bgm()
	_apply_battle_camera()
	_refresh_all_ui()
	await _fade_to(0.0, 0.25)
	await _show_intro()
	var result: int = await _battle_loop()
	_record_round_flag()
	_record_battle_stats(result)
	await _show_result(result)
	await _fade_to(1.0, 0.3)
	_end_speed_scale()
	hide()
	_cleanup()
	finished.emit(result)
	return result

## 原版 0x43CD89..0x43CE20：战斗收尾时把「本场经过的回合数」写进 flags[354]
## （word_756344，与存档 Block A 0x82C 的 map_timer 共址）。
## 公式：回合数 = (行动计数 0x9D6C80 + 每回合行动数 0x9D6C82/2) / 每回合行动数。
## 剧情要用它：干天鼎 DEFINE 98959360 的 CheckFlag(354,10,-2/1) 决定董卓是否变身。
func _record_round_flag() -> void:
	var actions := _turn_serial
	var per_round := maxi(1, allies.size() + enemies.size())
	var rounds := int((actions + per_round / 2) / per_round)
	# 调试用：剧情分支（干天鼎「十回合内/后」）需要另一条回合数才能验证，
	# 但本作战斗十几回合就能打完，没法自然凑到 10 回合以上。
	var override := OS.get_environment("SANGUO_ROUNDS")
	if override.is_valid_int() and int(override) > 0:
		rounds = int(override)
	GameState.set_flag(354, rounds)
	print("[battle] rounds=", rounds, " actions=", actions, " per_round=", per_round, " flag354=", GameState.get_flag(354))

## 原版 Block B 战绩字段：胜场 0x163A、败场 0x163C、杀敌 0x163E。
## 菜单「团队」页按 win/loss/kill 三项显示。
func _record_battle_stats(result: int) -> void:
	if result == 1:
		GameState.add_counter(GameState.COUNTER_WINS, 1)
	else:
		GameState.add_counter(GameState.COUNTER_LOSSES, 1)
	GameState.add_counter(GameState.COUNTER_KILLS, _kills)

func _setup_battle(id: int) -> bool:
	_cleanup()
	battle_id = id
	battle_data = GameData.battle(id)
	if battle_data.is_empty():
		return false
	map_id = int(battle_data.get("map_id", -1))
	var wd: Dictionary = GameData.warway(map_id)
	grid = wd.get("grid", [])
	if grid.size() < 1024:
		grid = []
		for i in 1024:
			grid.append(0)
		for y in 32:
			for x in 32:
				if x < 2 or y < 2 or x > 29 or y > 29:
					grid[y * 32 + x] = 255
	turn_limit = int(battle_data.get("battle_turn_limit", 0))
	_exp_pool = 0
	_jp_pool = 0
	_gold_pool = 0
	_personal_exp.clear()
	_trap_cells.clear()
	_obstacle_cells.clear()
	_treasure_revealed = false
	_weather_state = 0
	_kills = 0
	_drop_lines.clear()
	_drop_queue.clear()
	_level_lines.clear()
	_battle_log.clear()
	_round = 1
	_turn_serial = 0

	_compute_auto_anchors()
	_build_background()
	_create_units()
	if enemies.is_empty():
		print("[battle] battle ", id, " has no enemies")
		return false
	if OS.get_environment("SANGUO_BATTLE_MELEE") == "1":
		_move_enemies_to_melee()
	_layout_board()
	_apply_battle_camera()
	_state = "busy"
	_refresh_party_panel()
	_refresh_active_panel()
	_refresh_unit_huds()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		for unit in units:
			print("[battle] ", "ally " if bool(unit["ally"]) else "enemy ", unit["name"], " cell=", unit["cell"])
	return true

func _build_background() -> void:
	background = null
	var info := GameData.battle_map_info(map_id)
	if info.is_empty():
		return
	map_width = int(info.get("width", 1280))
	map_height = int(info.get("height", 960))
	var image_name := String(info.get("image", ""))
	if image_name.is_empty():
		return
	var texture := Assets.load_texture("grp/wsc/" + image_name)
	if texture == null:
		return
	background = Sprite2D.new()
	background.centered = false
	background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	background.texture = texture
	var tex_size := Vector2(texture.get_width(), texture.get_height())
	var cover := maxf(640.0 / tex_size.x, 480.0 / tex_size.y)
	background.scale = Vector2(cover, cover)
	background.position = ((Vector2(640, 480) - tex_size * cover) * 0.5).round()
	background.modulate = Color(0.9, 0.9, 0.9, 1.0)
	bg_root.add_child(background)

func _create_units() -> void:
	var ally_xy: Array = battle_data.get("ally_xy", [])
	var enemy_xy: Array = battle_data.get("enemy_xy", [])
	var party: Array = GameState.party
	var party_size := mini(party.size(), 6)
	for i in party_size:
		var character_id := int(party[i])
		var unit := _make_party_unit(character_id, i)
		var cell := _resolve_place_req(ally_xy, i)
		if not _can_place(cell):
			cell = _auto_ally_cell(i)
		allies.append(unit)
		units.append(unit)
		_place_unit(unit, cell, 3)
	if allies.is_empty():
		var hero := _make_party_unit(0, 0)
		allies.append(hero)
		units.append(hero)
		_place_unit(hero, _auto_ally_cell(0), 3)

	var enemy_ids: Array = battle_data.get("enemy_ids", [])
	var enemy_levels: Array = battle_data.get("enemy_lv", [])
	var level_ranges: Array = battle_data.get("enemy_lv_range", [])
	var delays: Array = battle_data.get("enemy_delay", [])
	var valid_enemy_indices: Array = []
	for i in enemy_ids.size():
		if int(enemy_ids[i]) > 0:
			valid_enemy_indices.append(i)
	var enemy_count := mini(valid_enemy_indices.size(), 18)
	if OS.get_environment("SANGUO_BATTLE_COUNT") != "":
		enemy_count = clampi(int(OS.get_environment("SANGUO_BATTLE_COUNT")), 1, enemy_count)
	for placed in enemy_count:
		var i := int(valid_enemy_indices[placed])
		var enemy_id := int(enemy_ids[i])
		var level := 1
		if i < enemy_levels.size() and int(enemy_levels[i]) > 0:
			level = int(enemy_levels[i])
		else:
			var lo := 1
			var hi := 1
			if i * 2 + 1 < level_ranges.size():
				lo = int(level_ranges[i * 2])
				hi = int(level_ranges[i * 2 + 1])
				if hi < lo:
					var swap := lo
					lo = hi
					hi = swap
			level = _rng.randi_range(maxi(1, lo), maxi(1, hi))
		if OS.get_environment("SANGUO_BATTLE_LEVEL") != "":
			level = maxi(1, int(OS.get_environment("SANGUO_BATTLE_LEVEL")))
		var unit := _make_enemy_unit(enemy_id, level, placed, int(delays[i]) if i < delays.size() else 0)
		var cell := _resolve_place_req(enemy_xy, i)
		if not _can_place(cell):
			cell = _auto_enemy_cell(placed)
		enemies.append(unit)
		units.append(unit)
		_place_unit(unit, cell, 1)

func _move_enemies_to_melee() -> void:
	if allies.is_empty():
		return
	var origin: Vector2i = allies[0]["cell"]
	var offsets := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]
	for i in enemies.size():
		var foe: Dictionary = enemies[i]
		for offset in offsets:
			var cell: Vector2i = origin + offset
			if _can_place(cell):
				_place_unit(foe, cell, 1)
				break

func _make_party_unit(character_id: int, slot: int) -> Dictionary:
	var character: Dictionary = GameState.character(character_id)
	var record := GameData.warpc(character_id)
	var name := GameState.player_name if character_id == 0 else GameData.character_name(character_id)
	var level := int(character.get("level", 1))
	var block := int(character_id) + 6
	var attack_block := block
	if character_id == 0:
		# 主角的 WarPC[525] 恒为 0，原版回落到 word_9D6C84（按武器类型的 1~6 块）
		block = _hero_weapon_block(character)
		attack_block = block
	else:
		var anim := GameData.attack_anim(character_id)
		if not anim.is_empty():
			attack_block = int(anim.get("block", block))
	var unit := {
		"ally": true,
		"id": character_id,
		"slot": slot,
		"name": name,
		"level": level,
		"hp": maxi(1, int(character.get("hp", 1))),
		"max_hp": maxi(1, int(character.get("max_hp", 1))),
		"mp": maxi(0, int(character.get("mp", 0))),
		"max_mp": maxi(0, int(character.get("max_mp", 0))),
		"atk": maxi(1, int(character.get("atk", 1))),
		"def": maxi(1, int(character.get("def", 1))),
		"hit": maxi(1, int(character.get("hit", 1))),
		"eva": maxi(1, int(character.get("eva", 1))),
		"spd": maxi(10, int(character.get("spd", 10))),
		"luk": maxi(1, int(character.get("luk", 1))),
		"mov": clampi(int(character.get("mov", 2)), 1, 10),
		"cell": Vector2i(-1, -1),
		"facing": 3,
		"anim_group": 3,
		"anim_kind": "idle",
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": character,
		"portrait": int(record.get("portrait", 0)),
		"skills": _unit_skills(character),
		"magic_def": int(character.get("magic_def", 0)),
		"immunity": int(character.get("immunity", 0)),
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": 0,
		"jp_reward": 0,
		"gold_reward": 0,
		"drops": [],
	}
	unit["next_time"] = _action_interval(unit) * (0.9 + slot * 0.07)
	unit["node"] = _make_unit_node(unit)
	return unit

func _unit_skills(character: Dictionary) -> Array:
	var result: Array = []
	for skill_id in character.get("skills", []):
		var id := int(skill_id)
		if id == 98 or id == 99 or id == 0:
			continue
		var record := GameData.skill(id)
		if record.is_empty():
			continue
		result.append(id)
	return result

# Aa.jvg 与 Awt/Awk 的块编号体系不同，块号取自 WarPC[525] -> TKKon -> TKAct。

func _hero_weapon_block(character: Dictionary) -> int:
	var weapon_type := 0
	var equipment: Array = character.get("equipment", [])
	if not equipment.is_empty() and int(equipment[0]) > 0:
		weapon_type = int(GameData.item(int(equipment[0])).get("equip_type", 0))
	match weapon_type:
		1:
			return 1
		2:
			return 6
		4:
			return 5
		8:
			return 4
		16:
			return 3
		32:
			return 2
		_:
			return 1

func _make_enemy_unit(enemy_id: int, level: int, slot: int, delay: int) -> Dictionary:
	var warpc_id := enemy_id + 35
	var record := GameData.warpc(warpc_id)
	var stats := _scaled_enemy_stats(record, level)
	var name := GameData.character_name(warpc_id)
	if name == "？？？":
		name = "敌军"
	var block := warpc_id + 12
	var attack_block := block
	if warpc_id == 36:
		attack_block = _hero_weapon_block(GameState.character(0)) + 42
	else:
		var anim := GameData.attack_anim(warpc_id)
		if not anim.is_empty():
			attack_block = int(anim.get("block", block))
	var drops: Array = []
	for key in ["drop_item0", "drop_item1", "drop_item2"]:
		drops.append(int(record.get(key, 0)))
	var unit := {
		"ally": false,
		"id": enemy_id,
		"slot": slot,
		"name": name,
		"level": level,
		"hp": stats["hp"],
		"max_hp": stats["hp"],
		"mp": stats["mp"],
		"max_mp": stats["mp"],
		"atk": stats["atk"],
		"def": stats["def"],
		"hit": stats["hit"],
		"eva": stats["eva"],
		"spd": stats["spd"],
		"luk": stats["luk"],
		"mov": stats["mov"],
		"cell": Vector2i(-1, -1),
		"facing": 1,
		"anim_group": 1,
		"anim_kind": "idle",
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": {},
		"portrait": int(record.get("portrait", 0)),
		"skills": GameData.unit_skills(warpc_id),
		"magic_def": int(record.get("magic_def", 0)),
		"immunity": 0,
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": int(record.get("jp_reward", 0)),
		"jp_reward": int(record.get("jp_reward", 0)),
		"gold_reward": int(record.get("gold_reward", 0)),
		"drops": drops,
	}
	unit["next_time"] = _action_interval(unit) * (1.0 + slot * 0.05) + delay * 0.04
	unit["node"] = _make_unit_node(unit)
	return unit

func _scaled_enemy_stats(record: Dictionary, level: int) -> Dictionary:
	# 原版 4302D8 从 WarPC Lv1 属性起步成长。注意：敌方记录的 *_base 字段为 0，
	# 只有 *_cur 有值（raw[12]/[14]/[16]/[18]/[20]），必须优先取 cur。
	var hp := maxi(1, maxi(int(record.get("hp_max", 0)), int(record.get("cur_hp", 0))))
	var mp := maxi(0, maxi(int(record.get("mp_max", 0)), int(record.get("cur_mp", 0))))
	var atk := maxi(1, int(record.get("atk_cur", 0)))
	var defense := maxi(1, int(record.get("def_cur", 0)))
	var hit := maxi(1, int(record.get("hit_cur", 0)))
	var eva := maxi(1, int(record.get("eva_cur", 0)))
	var spd := maxi(1, int(record.get("spd_cur", 0)))
	var luk := maxi(1, int(record.get("luk_cur", 0)))
	# 原版 4302D8 的成长循环对 Lv1 单位也至少执行一次基础值还原；
	# 记录里 Lv1 的 hp_max 有时为 0（只有 cur），此时直接用 cur_hp。
	if hp <= 1:
		hp = maxi(1, int(record.get("cur_hp", 1)))
	var early := maxi(1, int(record.get("growth_early", 27)))
	var mid := maxi(1, int(record.get("growth_mid", 24)))
	var late := maxi(1, int(record.get("growth_late", 21)))
	for i in range(1, clampi(level, 1, 60)):
		var divisor := early
		if i >= 41:
			divisor = late
		elif i >= 21:
			divisor = mid
		hp += hp / divisor + 1
		mp += mp / divisor + 1
		atk += atk / divisor + 1
		defense += defense / divisor + 1
		hit += hit / divisor + 1
		eva += eva / divisor + 1
		spd += 1
	return {
		"hp": mini(hp, 20000),
		"mp": mini(mp, 20000),
		"atk": mini(atk, 9999),
		"def": mini(defense, 9999),
		"hit": mini(hit, 9999),
		"eva": mini(eva, 9999),
		"spd": mini(spd, 100),
		"luk": mini(luk, 9999),
		"mov": clampi(int(record.get("mov_base", 3)), 1, 10),
	}

## 战场上的一名单位现在是**场景**（BattleUnit.tscn）：精灵与头顶 HUD 归它自己管，
## 不再由 BattleScene 现搓 Node2D + Sprite2D 再用字典键名互指。
func _make_unit_node(unit: Dictionary) -> Node2D:
	var node := BattleUnitScene.instantiate()
	node.name = "Unit%d_%d" % [unit["slot"], randi() % 10000]
	unit_layer.add_child(node)
	unit["node"] = node
	unit["sprite"] = node.sprite if node.sprite != null else node.get_node("Sprite")
	return node

func _place_unit(unit: Dictionary, cell: Vector2i, facing: int) -> void:
	unit["cell"] = cell
	unit["facing"] = facing
	unit["anim_group"] = facing
	unit["node"].position = cell_to_px(cell.x, cell.y)
	unit["node"].z_index = (cell.x + cell.y) * 10 + 20
	_update_occupied()
	_set_unit_frame(unit, true)
	_create_unit_hud(unit)

func _can_place(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= 32 or cell.y >= 32:
		return false
	if not _cell_walkable(cell):
		return false
	return not _cell_occupied(cell)

## 原版 sub_431428：WarWay 中值为 1..5 的格是“放置区”。
## WarData 的 ally_xy/enemy_xy 用 -m 表示“投放到区域类型 m 的随机空格”，
## 正值表示固定坐标，0 表示不使用该槽。
func _place_candidates(region: int) -> Array:
	var result: Array = []
	for y in 32:
		for x in 32:
			var index := y * 32 + x
			if index >= grid.size():
				continue
			if int(grid[index]) != region:
				continue
			var cell := Vector2i(x, y)
			if _cell_occupied(cell):
				continue
			result.append(cell)
	return result

func _req_cell(values: Array, slot: int) -> Vector2i:
	if slot * 2 + 1 >= values.size():
		return Vector2i(-1, -1)
	return Vector2i(int(values[slot * 2]), int(values[slot * 2 + 1]))

func _resolve_place_req(values: Array, slot: int) -> Vector2i:
	var req := _req_cell(values, slot)
	if req.x > 0 and req.y > 0 and not _cell_occupied(req) and _cell_walkable(req):
		return req
	if req.x < 0 and req.x >= -5:
		var candidates := _place_candidates(-int(req.x))
		if not candidates.is_empty():
			return candidates[randi() % candidates.size()]
	return Vector2i(-1, -1)

func _auto_ally_cell(slot: int) -> Vector2i:
	return _auto_cell_near(_ally_anchor, slot, true)

func _auto_enemy_cell(slot: int) -> Vector2i:
	return _auto_cell_near(_enemy_anchor, slot, false)

func _auto_cell_near(anchor: Vector2, slot: int, ally: bool) -> Vector2i:
	var column := slot % 3
	var row := slot / 3
	var target := anchor + Vector2(column * 62, row * 54)
	if not ally:
		target.x = anchor.x - column * 62
	var best := Vector2i(-1, -1)
	var best_dist := INF
	for require_gap in ([true, false] if not ally else [false]):
		best = Vector2i(-1, -1)
		best_dist = INF
		for y in 32:
			for x in 32:
				var cell := Vector2i(x, y)
				if not _can_place(cell):
					continue
				if require_gap and _nearest_unit_gap(cell) < 2:
					continue
				var dist := cell_to_px(x, y).distance_squared_to(target)
				if dist < best_dist:
					best_dist = dist
					best = cell
		if best.x >= 0:
			break
	if best.x >= 0:
		return best
	return Vector2i(8, 15) if ally else Vector2i(22, 15)

func _compute_auto_anchors() -> void:
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for y in 32:
		for x in 32:
			if int(grid[y * 32 + x]) == 255:
				continue
			var p := cell_to_px(x, y)
			min_v = Vector2(minf(min_v.x, p.x), minf(min_v.y, p.y))
			max_v = Vector2(maxf(max_v.x, p.x), maxf(max_v.y, p.y))
	if min_v.x == INF:
		min_v = Vector2(359, 365)
		max_v = Vector2(700, 620)
	var center := (min_v + max_v) * 0.5
	var half_w := (max_v.x - min_v.x) * 0.5
	var drop := (max_v.y - min_v.y) * 0.08
	_ally_anchor = Vector2(center.x - half_w * 0.42, center.y + drop)
	_enemy_anchor = Vector2(center.x + half_w * 0.42, center.y + drop)

func _cell_walkable(cell: Vector2i) -> bool:
	if cell.x < 2 or cell.y < 2 or cell.x > 29 or cell.y > 29:
		return false
	if _obstacle_cells.has(cell):
		return false
	var index := cell.y * 32 + cell.x
	if index >= 0 and index < grid.size() and int(grid[index]) == 255:
		return false
	return true

func _cell_occupied(cell: Vector2i) -> bool:
	return _occupied.has(cell)

func _nearest_unit_gap(cell: Vector2i) -> int:
	var nearest := 99
	for occupied_cell in _occupied.keys():
		var other: Vector2i = occupied_cell
		nearest = mini(nearest, maxi(absi(cell.x - other.x), absi(cell.y - other.y)))
	return nearest

func _distance_field(origin: Vector2i) -> Dictionary:
	var field := {origin: 0}
	var queue: Array = [origin]
	var head := 0
	var steps := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var current: Vector2i = queue[head]
		head += 1
		for step in steps:
			var nxt: Vector2i = current + step
			if nxt.x < 0 or nxt.y < 0 or nxt.x >= 32 or nxt.y >= 32:
				continue
			if not _cell_walkable(nxt) or field.has(nxt):
				continue
			field[nxt] = int(field[current]) + 1
			queue.append(nxt)
	return field

func _update_occupied() -> void:
	_occupied.clear()
	for unit in units:
		if bool(unit["alive"]):
			_occupied[unit["cell"]] = unit

func _layout_board() -> void:
	var min_v := Vector2(INF, INF)
	var max_v := Vector2(-INF, -INF)
	for unit in units:
		var cell: Vector2i = unit["cell"]
		var p := cell_to_px(cell.x, cell.y)
		min_v = Vector2(minf(min_v.x, p.x), minf(min_v.y, p.y))
		max_v = Vector2(maxf(max_v.x, p.x), maxf(max_v.y, p.y))
	if min_v.x == INF:
		min_v = Vector2(359, 365)
		max_v = Vector2(700, 600)
	var bounds := Rect2(min_v - Vector2(130, 100), max_v - min_v + Vector2(260, 200))
	if bounds.size.x < 1.0 or bounds.size.y < 1.0:
		bounds.size = Vector2(640, 480)
	_stage_scale = minf(BOARD_AREA.size.x / bounds.size.x, BOARD_AREA.size.y / bounds.size.y)
	_stage_scale = clampf(_stage_scale, 0.34, 1.0)
	stage.scale = Vector2(_stage_scale, _stage_scale)
	stage.position = (BOARD_AREA.position + (BOARD_AREA.size - bounds.size * _stage_scale) * 0.5 - bounds.position * _stage_scale).round()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] bounds=", bounds, " scale=", _stage_scale, " map=", map_id)

func _apply_battle_camera() -> void:
	pass

func cell_to_px(gx: int, gy: int) -> Vector2:
	return Vector2(359.0 + 56.0 * (gx - 10) - 56.0 * (gy - 15), 365.0 + 28.0 * (gx - 10) + 28.0 * (gy - 15))

## 格子菱形中心（供程序化标记用）：底顶点在 cell_to_px 上，菱形高 56，中心比底顶点高 28。
func cell_center_px(gx: int, gy: int) -> Vector2:
	return cell_to_px(gx, gy) + Vector2(0, -28)

func cell_from_screen(pos: Vector2) -> Vector2i:
	var local := stage.get_global_transform().affine_inverse() * pos
	var a := local.x - 359.0
	var b := local.y - 365.0
	var u := a / 56.0
	var v := b / 28.0
	var gx := roundi(10.0 + (u + v) * 0.5)
	var gy := roundi(15.0 + (v - u) * 0.5)
	if gx < 0 or gy < 0 or gx >= 32 or gy >= 32:
		return Vector2i(-1, -1)
	return Vector2i(gx, gy)

func _process(delta: float) -> void:
	if not visible:
		return
	for unit in units:
		if not bool(unit["alive"]):
			continue
		var kind := String(unit["anim_kind"])
		# 原版 43709C/Awk：待机每 2 tick 走一帧、一循环后停 3 tick；行走每 tick 一帧。
		var interval := 0.045
		if kind == "idle":
			interval = 0.12
		elif kind == "attack":
			interval = 0.065
		if float(unit.get("anim_hold", 0.0)) > 0.0:
			unit["anim_hold"] = maxf(0.0, float(unit["anim_hold"]) - delta)
			_set_unit_frame(unit, false)
			continue
		unit["anim_timer"] = float(unit["anim_timer"]) + delta
		while float(unit["anim_timer"]) >= interval:
			unit["anim_timer"] = float(unit["anim_timer"]) - interval
			unit["anim_frame"] = int(unit["anim_frame"]) + 1
			if kind == "idle":
				var idle_info := _block_info("Awt", int(unit["block_idle"]))
				var idle_per := int(idle_info.get("per_dir", 4)) if not idle_info.is_empty() else 4
				if int(unit["anim_frame"]) >= idle_per:
					unit["anim_frame"] = 0
					unit["anim_hold"] = 0.18
					break
		_set_unit_frame(unit, false)
	_refresh_unit_huds()

## Awk/Awt 每块按 4 个斜向分组：0=右上(背面) 1=右下(正面) 2=左下(正面) 3=左上(背面)。
## 依据：块内首帧与 Cha.JVG 同角色 8 方向逐像素比对（Awk0≈Cha dir2、Awk8≈dir4、
## Awk16≈dir6、Awk24≈dir8），且 f0==flip(f24)、f8==flip(f16) 证实左右互为镜像。
func _dir_group(delta: Vector2i) -> int:
	var sx := 56.0 * delta.x - 56.0 * delta.y
	var sy := 28.0 * delta.x + 28.0 * delta.y
	if sx > 0.0:
		return 1 if sy > 0.0 else 0
	if sx < 0.0:
		return 2 if sy > 0.0 else 3
	return 1 if sy > 0.0 else 0

## 面向换算：返回 -1 表示「同格/无位移」，调用方应保留原朝向而不是退化成背面。
## 等距投影下 tile 轴是屏幕斜向：delta(0,-1)→屏幕正上、delta(0,+1)→正下、
## delta(+1,0)→右下、delta(-1,0)→左上；_dir_group 的 0/3 组出背面、1/2 组出正面，
## 与 Awt/Aa 四组帧的头发占比一致（0、3 组可见头发约为 1、2 组的 2.3 倍）。
func _facing_toward(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var delta := to_cell - from_cell
	if delta == Vector2i.ZERO:
		return -1
	return _dir_group(delta)

static func _face_unit(unit: Dictionary, group: int) -> void:
	if group < 0:
		return
	unit["facing"] = group
	unit["anim_group"] = group

func _block_info(kind: String, block: int) -> Dictionary:
	var manifest := _manifest(kind)
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return {}
	var frames: Array = blocks[block].get("frames", [])
	if frames.is_empty():
		return {}
	return {"frames": frames, "per_dir": maxi(1, frames.size() / 4)}

static func _manifest(kind: String) -> Dictionary:
	if not _manifests.has(kind):
		_manifests[kind] = Assets.load_json("jvg/" + kind + "/manifest.json")
		if _manifests[kind] == null:
			_manifests[kind] = {"blocks": []}
	return _manifests[kind]

func _set_unit_frame(unit: Dictionary, force: bool) -> void:
	var sprite: Sprite2D = unit["sprite"]
	if sprite == null:
		return
	var kind := String(unit["anim_kind"])
	var block := int(unit["block_idle"])
	var jvg_kind := "Awt"
	if kind == "walk":
		block = int(unit["block_move"])
		jvg_kind = "Awk"
	elif kind == "attack":
		block = int(unit["block_attack"])
		jvg_kind = "Aa"
	var info := _block_info(jvg_kind, block)
	if info.is_empty() and kind != "idle":
		kind = "idle"
		jvg_kind = "Awt"
		info = _block_info(jvg_kind, int(unit["block_idle"]))
	if info.is_empty():
		return
	var frames: Array = info["frames"]
	var per_dir: int = int(info["per_dir"])
	var group := clampi(int(unit["anim_group"]), 0, 3)
	var local := int(unit["anim_frame"]) % per_dir
	var index := clampi(group * per_dir + local, 0, frames.size() - 1)
	if not force and index == int(unit["last_frame"]) and kind == String(unit.get("last_kind", kind)):
		return
	unit["last_frame"] = index
	unit["last_kind"] = kind
	var frame: Dictionary = frames[index]
	var png := String(frame.get("png", ""))
	if png.is_empty():
		return
	sprite.texture = Assets.load_texture("jvg/" + jvg_kind + "/" + png)
	sprite.position = Vector2(float(frame.get("x_off", 0)), float(frame.get("y_off", 0)))

func _unit_hud_root(unit: Dictionary) -> Control:
	if unit["hud"].is_empty():
		return null
	return unit["hud"]["root"]

func _create_unit_hud(unit: Dictionary) -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.position = Vector2.ZERO
	root.size = Vector2(70, 24)
	# hud_root(900) 内取 -50 → 850：高于单位精灵(≤640)，低于信息条(900)与命令菜单(950)。
	# 原版单位贴屏幕上沿时，头顶状态图标会被信息条裁掉。
	root.z_index = -50
	hud_root.add_child(root)
	var name := _label(String(unit["name"]), 10, GOLD if unit["ally"] else RED)
	name.position = Vector2(0, 0)
	name.size = Vector2(70, 13)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	name.add_theme_constant_override("outline_size", 3)
	# 原版战场单位头顶不画姓名/血条（只有状态图标），头像与数值都在左上信息面板里。
	name.visible = false
	root.add_child(name)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.05, 0.75)
	bg.position = Vector2(13, 14)
	bg.size = Vector2(44, 5)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.visible = false
	root.add_child(bg)
	var fill := ColorRect.new()
	fill.color = Color(0.4, 0.8, 0.45, 0.95)
	fill.position = Vector2(14, 15)
	fill.size = Vector2(42, 3)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.visible = false
	root.add_child(fill)
	# 原版 sub_4188D4：最多 8 个状态图标，前 4 个上排、后 4 个下排。
	var status_row := HBoxContainer.new()
	status_row.position = Vector2(1, -20)
	status_row.size = Vector2(68, 18)
	status_row.add_theme_constant_override("separation", 1)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status_row)
	unit["hud"] = {"root": root, "name": name, "fill": fill, "bg": bg, "status": status_row}

func _refresh_unit_huds() -> void:
	for unit in units:
		var root: Control = _unit_hud_root(unit)
		if root == null:
			continue
		if not bool(unit["alive"]) or not visible:
			root.visible = false
			continue
		root.visible = true
		var foot: Vector2 = unit["node"].get_global_transform().origin
		var hud_pos := foot + Vector2(-35, -112.0 * _stage_scale - 18)
		hud_pos.x = clampf(hud_pos.x, 4.0, 640.0 - 74.0)
		hud_pos.y = maxf(hud_pos.y, 34.0)
		root.position = hud_pos
		var label: Label = unit["hud"]["name"]
		var fill: ColorRect = unit["hud"]["fill"]
		var ratio := clampf(float(unit["hp"]) / maxf(1.0, float(unit["max_hp"])), 0.0, 1.0)
		fill.size = Vector2(42.0 * ratio, 3)
		fill.color = Color(0.35, 0.78, 0.4, 0.95) if ratio > 0.5 else (Color(0.9, 0.78, 0.32, 0.95) if ratio > 0.22 else Color(0.88, 0.32, 0.28, 0.95))
		if unit == active and _state != "busy":
			label.add_theme_color_override("font_color", Color(1, 0.95, 0.7))
		else:
			label.add_theme_color_override("font_color", GOLD if unit["ally"] else RED)
		_refresh_status_icons(unit)

func _refresh_status_icons(unit: Dictionary) -> void:
	var row: HBoxContainer = unit["hud"].get("status")
	if row == null:
		return
	var bits := int(unit.get("status", 0))
	var want: Array = []
	for bit in 31:
		if bits & (1 << bit) != 0:
			want.append(bit)
			if want.size() >= 8:
				break
	if row.get_child_count() != want.size():
		for child in row.get_children():
			child.queue_free()
		for bit in want:
			var icon := TextureRect.new()
			icon.texture = GameData.status_icon_texture(int(bit))
			icon.custom_minimum_size = Vector2(16, 16)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.tooltip_text = STATUS_NAMES[int(bit)]
			row.add_child(icon)

func _show_intro() -> void:
	# 原版开战标题是 wm.JVG 块11 的 8 帧「战斗开始」动画，逐字扫入后淡出。
	var banner := Control.new()
	banner.position = Vector2(196, 200)
	banner.size = Vector2(618, 88)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.z_index = 960
	add_child(banner)
	var last_tex := _wm_texture(11, 7)
	if last_tex != null:
		var sprite := TextureRect.new()
		sprite.texture = last_tex
		sprite.position = Vector2.ZERO
		sprite.size = Vector2(last_tex.get_width(), last_tex.get_height())
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.add_child(sprite)
	banner.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(banner, "modulate:a", 1.0, 0.18)
	await _delay(0.8)
	tween = create_tween()
	tween.tween_property(banner, "modulate:a", 0.0, 0.22)
	await tween.finished
	banner.queue_free()

func _battle_loop() -> int:
	while true:
		if _fleeing:
			return -1
		if _team_dead(enemies):
			return 1
		if _team_dead(allies):
			return 0
		if turn_limit > 0 and _turn_serial > turn_limit * maxi(1, allies.size() + enemies.size()):
			return 2
		var unit := _pick_next_unit()
		if unit.is_empty():
			return -1
		active = unit
		_round = 1 + int(_turn_serial / maxi(1, allies.size() + enemies.size()))
		for other in units:
			other["moved_steps"] = 0
		_turn_serial += 1
		overlay.active_cell = unit["cell"]
		overlay.queue_redraw()
		_refresh_active_panel()
		_refresh_party_panel()
		_begin_turn_effects(unit)
		if bool(unit["alive"]):
			if _skip_turn(unit):
				_popup(unit, "无法行动", DIM_TEXT)
				await _delay(0.45)
			elif bool(unit["ally"]) and not _debug_auto:
				await _player_turn(unit)
			else:
				await _ai_turn(unit)
		_tick_statuses(unit)
		_end_turn_timing(unit)
		_refresh_party_panel()
		_refresh_active_panel()
	return -1

func _pick_next_unit() -> Dictionary:
	var best: Dictionary = {}
	for unit in units:
		if not bool(unit["alive"]):
			continue
		if best.is_empty() or float(unit["next_time"]) < float(best["next_time"]):
			best = unit
	if best.is_empty():
		return {}
	var elapsed := float(best["next_time"])
	for unit in units:
		if bool(unit["alive"]):
			unit["next_time"] = float(unit["next_time"]) - elapsed
	return best

## 原版 sub_43292C:52-75：技能对下次行动时序的影响。
## 132/133 额外惩罚、79 提前、121/1/117-119 无额外惩罚、其余 +3。
func _skill_timing_penalty(skill_id: int) -> int:
	match skill_id:
		132:
			return 1          # 天下无敌（吕布）
		133:
			return 2          # 愤怒一击（典韦）
		79:
			return -2         # 快速射击：提前
		121, 1:
			return 0          # 乘时而起 / 七星阵：无惩罚
		_:
			if skill_id >= 117 and skill_id <= 119:
				return 0      # 神并天地 / 腾龙八齐 / 颠动沧溟
			return 3

func _action_interval(unit: Dictionary) -> float:
	return 100.0 / maxf(20.0, float(unit["spd"]))

func _end_turn_timing(unit: Dictionary) -> void:
	if bool(unit["alive"]):
		var penalty := 0
		if int(unit.get("last_skill", -1)) >= 0:
			penalty = _skill_timing_penalty(int(unit["last_skill"]))
			unit["last_skill"] = -1
		unit["next_time"] = _action_interval(unit) * (1.0 + float(penalty) * 0.5)
	unit["defending"] = false
	overlay.reachable = []
	overlay.targets = []
	overlay.active_cell = Vector2i(-1, -1)
	overlay.queue_redraw()
	_clear_commands()
	_close_popup_panel()
	hint_label.text = ""

func _player_turn(unit: Dictionary) -> void:
	_moved = false
	_reachable = _compute_reachable(unit)
	var cells: Array = _reachable.keys()
	overlay.reachable = cells
	overlay.targets = []
	overlay.active_cell = unit["cell"]
	overlay.queue_redraw()
	_state = "select_move"
	_build_move_commands(unit)
	hint_label.text = "点击绿色格子移动，或直接选择指令"
	_refresh_all_ui()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] turn ", unit["name"], " cell=", unit["cell"], " mov=", _stat(unit, "mov"), " reachable=", cells.size())
	if _debug_autoplay:
		_debug_play_turn(unit)
	await _unit_turn_done
	# 原版 4355C4:73-82：飘击/移动射击施放后附加一次移动；移动技能 335 飙行同样多一次移动
	if (_extra_move_pending or _has_passive(unit, "extra_move")) and bool(unit["alive"]):
		_extra_move_pending = false
		_moved = false
		_reachable = _compute_reachable(unit)
		overlay.reachable = _reachable.keys()
		overlay.targets = []
		overlay.active_cell = unit["cell"]
		overlay.queue_redraw()
		_state = "select_move"
		_build_move_commands(unit)
		hint_label.text = "可再移动一次"
		_moved = true
		await _unit_turn_done

func _debug_play_turn(unit: Dictionary) -> void:
	await _delay(0.4)
	if _state != "select_move":
		return
	var foe := _nearest_foe(unit)
	if foe.is_empty():
		_on_wait_pressed()
		return
	if _grid_dist(unit["cell"], foe["cell"]) > 1:
		var field := _distance_field(foe["cell"])
		var best_cell := Vector2i(-1, -1)
		var best_path: Array = []
		var best_dist := 99999
		var current_dist := int(field.get(unit["cell"], 99999))
		for cell in _reachable.keys():
			var path: Array = _reachable[cell]
			var dist := int(field.get(cell, 99999))
			if dist < best_dist or (dist == best_dist and path.size() < best_path.size()):
				best_cell = cell
				best_path = path
				best_dist = dist
		if best_cell != Vector2i(-1, -1):
			await _on_board_click(best_cell)
			await _delay(0.25)
	var targets := _foes_in_range(unit, 1)
	if not targets.is_empty():
		_on_attack_pressed()
		await _delay(0.15)
		await _on_board_click(targets[0]["cell"])
	elif _state == "menu" or _state == "select_move":
		_on_wait_pressed()

func _begin_player_turn(unit: Dictionary) -> void:
	pass

func _build_move_commands(unit: Dictionary) -> void:
	_clear_commands()
	_show_action_name("移 動")
	_command_panel(Rect2(434, 129, 136, 4 * CMD_ROW_H + 10))
	_add_command("攻 击", 0, _on_attack_pressed)
	_add_command("待 机", 1, _on_wait_pressed)
	_add_command("防 御", 2, _on_defend_pressed)
	_add_command("撤 退", 3, _on_flee_pressed)

func _open_action_menu(unit: Dictionary) -> void:
	_state = "menu"
	overlay.reachable = []
	overlay.targets = []
	overlay.queue_redraw()
	_clear_commands()
	_show_action_name("")
	# 原版命令菜单矩形 sub_452658(&dword_9D6DE8, 434, 129, 136, 28*n)
	_command_panel(Rect2(434, 129, 136, 6 * CMD_ROW_H + 10))
	_add_command("移 动", 0, _on_move_pressed)
	_add_command("攻 击", 1, _on_attack_pressed)
	_add_command("技 能", 2, _on_skill_pressed)
	_add_command("物 品", 3, _on_item_pressed)
	_add_command("防 御", 4, _on_defend_pressed)
	_add_command("待 机", 5, _on_wait_pressed)
	hint_label.text = "选择行动"

func _command_panel(rect: Rect2) -> void:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.17, 0.16, 0.21, 0.94)
	style.border_color = Color(0.86, 0.86, 0.30, 1.0)
	style.set_border_width_all(2)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 4
	panel.add_theme_stylebox_override("panel", style)
	cmd_root.add_child(panel)
	# 原版金框内还有一圈紫色细线
	var inner := Panel.new()
	inner.position = rect.position + Vector2(4, 4)
	inner.size = rect.size - Vector2(8, 8)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0, 0, 0, 0)
	inner_style.border_color = Color(0.42, 0.30, 0.55, 0.95)
	inner_style.set_border_width_all(1)
	inner.add_theme_stylebox_override("panel", inner_style)
	cmd_root.add_child(inner)

func _add_command(text: String, row: int, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.size = Vector2(124, CMD_ROW_H - 2)
	button.position = Vector2(440, 132 + row * CMD_ROW_H)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color(0.96, 0.95, 0.90))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.42))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.86, 0.25))
	var flat := StyleBoxEmpty.new()
	flat.content_margin_left = 6
	flat.content_margin_right = 6
	button.add_theme_stylebox_override("normal", flat)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.30, 0.26, 0.34, 0.85)
	hover.border_color = Color(0.72, 0.62, 0.30, 0.9)
	hover.set_border_width_all(1)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.pressed.connect(callback)
	cmd_root.add_child(button)

func _on_move_pressed() -> void:
	if _state != "menu":
		return
	_state = "select_move"
	_reachable = _compute_reachable(active)
	overlay.reachable = _reachable.keys()
	overlay.targets = []
	overlay.queue_redraw()
	_build_move_commands(active)
	hint_label.text = "点击绿色格子移动"

func _clear_commands() -> void:
	for child in cmd_root.get_children():
		child.queue_free()
	popup_panel.visible = false

func _show_action_name(text: String) -> void:
	if action_frame == null:
		return
	var showing := not text.is_empty()
	action_frame.visible = showing
	action_label.text = text
	# 原版：行动名框出现时，Lv/Hp/Mp 整条数值栏让位收起（bili2 移动、bili5 狂风术均如此）。
	for node in _info_bar_nodes:
		if node != null and is_instance_valid(node):
			node.visible = not showing

func _on_attack_pressed() -> void:
	if _state != "select_move" and _state != "menu":
		return
	var unit := active
	if unit.is_empty():
		return
	var targets := _foes_in_range(unit, 1)
	if targets.is_empty():
		hint_label.text = "攻击范围内没有敌人"
		return
	_targets = targets
	_pending_skill = {}
	_state = "select_target"
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	overlay.queue_redraw()
	hint_label.text = "点击敌人发动攻击"

func _on_skill_pressed() -> void:
	if _state != "menu":
		return
	# 原版 438AFC:58：禁制(18) 清空指令类技能；封印(21) 封禁仙/方/异三系法术。
	if _has_status(active, 18) and _has_status(active, 21):
		hint_label.text = "受禁制与封印影响，无法使用技能"
		return
	# 原版 4458B0:78：破咒(94) 不受诅咒的 50% 失败率影响
	if _has_status(active, 20) and not active.get("skills", []).has(94) and _rng.randi_range(1, 100) <= 50:
		hint_label.text = "诅咒发作，施展失败"
		_end_player_turn()
		return
	var skills: Array = _usable_skills(active)
	if skills.is_empty():
		hint_label.text = "尚未习得武功" if active.get("skills", []).is_empty() else "当前状态无法施展任何技能"
		return
	_open_skill_menu()
	_state = "menu"

## 禁制(18) 禁指令技(type0)；封印(21) 禁仙术/方术/异术三页。
func _usable_skills(unit: Dictionary) -> Array:
	var sealed := _has_status(unit, 21)
	var forbidden := _has_status(unit, 18)
	var result: Array = []
	for skill_id in unit.get("skills", []):
		var record := GameData.skill(int(skill_id))
		if record.is_empty() or int(skill_id) in [98, 99]:
			continue
		if forbidden and int(record.get("type", 0)) == 0:
			continue
		if sealed and GameData.skill_page(int(skill_id)) in [1, 2, 3]:
			continue
		result.append(skill_id)
	return result

## 原版 TKSkill 78-82：技能除内力外还可消耗金钱/兽元/灵魂，不足时不可施展。
func _resources_available(skill_id: int) -> bool:
	var cost := GameData.skill_cost(0, skill_id)
	if int(cost["gold"]) > GameState.money:
		return false
	if int(cost["res2"]) > GameState.get_counter(GameState.COUNTER_BEASTS):
		return false
	if int(cost["res3"]) > GameState.get_counter(GameState.COUNTER_SOULS):
		return false
	return true

func _open_skill_menu() -> void:
	_clear_commands()
	popup_panel.visible = true
	for child in popup_box.get_children():
		child.queue_free()
	var title := _label("选择武功", 15, GOLD)
	title.size = Vector2(280, 24)
	popup_box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(280, 196)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	popup_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(260, 0)
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	for skill_id in _usable_skills(active):
		var name := GameData.skill_name(int(skill_id))
		var cost := int(_skill_cost_for(int(skill_id))["mp"])
		var button := _button("%s   内力 %d" % [name, cost], _choose_skill.bind(int(skill_id)), 260, 30)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.tooltip_text = GameData.skill_description(int(skill_id))
		if int(active["mp"]) < cost:
			button.disabled = true
			button.text += "  (不足)"
		elif not _resources_available(int(skill_id)):
			# 原版 4389B0 结算技能消耗时同时检查金钱/兽元/灵魂。
			button.disabled = true
			button.text += "  (资源不足)"
		list.add_child(button)
	var back := _button("返回", _back_to_menu, 88, 28)
	popup_box.add_child(back)

func _choose_skill(skill_id: int) -> void:
	var record := GameData.skill(skill_id)
	var cost := _skill_cost_for(skill_id)
	if int(active["mp"]) < int(cost["mp"]):
		return
	if not _resources_available(skill_id):
		return
	var desc := GameData.skill_description(skill_id)
	var name := GameData.skill_name(skill_id)
	var shape := GameData.skill_kon_shape(int(active["id"]), skill_id)
	var heal := int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0
	if shape.is_empty():
		heal = _desc_has_any(desc, ["恢复", "治疗", "回复"]) and not _desc_has_any(desc, ["恢复体力", "恢复内力"])
	var aoe := int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false))
	if shape.is_empty():
		aoe = _desc_has_any(desc, ["全体", "全部", "我方全员", "敌方全体"])
	var range_value := 1
	if not shape.is_empty():
		range_value = maxi(1, int(shape.get("range", 0)))
	else:
		range_value = 1 if _desc_has_any(desc, ["近身", "邻近", "自身"]) else 3
	var damage := not heal and not _desc_has_any(desc, ["提升", "增加", "上升"])
	var status_bits := int(shape.get("inflict", 0))
	if status_bits == 0:
		status_bits = _skill_status_bits(desc)
	_pending_skill = {
		"id": skill_id,
		"name": name,
		"cost": int(cost["mp"]),
		"heal": heal,
		"damage": damage,
		"aoe": aoe,
		"range": range_value,
		"status": status_bits,
		"shape": shape,
		"atk_type": int(record.get("atk_type", 0)),
	}
	_close_popup_panel()
	var targets: Array = []
	if bool(shape.get("whole_field", false)):
		targets = _skill_effect_targets(active, active, shape, heal)
	elif heal:
		targets = _allies_in_range(active, range_value, true)
	else:
		targets = _foes_in_range(active, range_value)
	if targets.is_empty():
		hint_label.text = ("没有需要治疗的目标" if heal else "武功范围内没有目标")
		_open_action_menu(active)
		return
	_targets = targets
	_state = "select_target"
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	overlay.queue_redraw()
	hint_label.text = "选择目标施展「%s」" % name

func _skill_cost_for(skill_id: int) -> Dictionary:
	var base := GameData.skill_cost(0, skill_id)
	var reduce := 0
	if bool(active["ally"]):
		reduce = clampi(int(GameState.character(int(active["id"])).get("mp_reduce", 0)), 0, 100)
	var mp := int(base["mp"])
	if mp > 0:
		mp = maxi(1, mp * (100 - reduce) / 100)
	base["mp"] = mp
	return base

func _desc_has_any(desc: String, words: Array) -> bool:
	for word in words:
		if desc.contains(String(word)):
			return true
	return false

func _skill_status_bits(desc: String) -> int:
	var bits := 0
	if desc.contains("中毒"):
		bits |= 1 << 27
	if desc.contains("燃烧") or desc.contains("着火"):
		bits |= 1 << 22
	if desc.contains("冰冻") or desc.contains("冻结"):
		bits |= 1 << 23
	if desc.contains("沉眠") or desc.contains("睡眠"):
		bits |= 1 << 26
	if desc.contains("定身"):
		bits |= 1 << 19
	if desc.contains("麻痹"):
		bits |= 1 << 25
	if desc.contains("昏眩"):
		bits |= 1 << 2
	if desc.contains("混乱"):
		bits |= 1 << 17
	if desc.contains("封印"):
		bits |= 1 << 21
	if desc.contains("诅咒"):
		bits |= 1 << 20
	if desc.contains("禁制"):
		bits |= 1 << 18
	if desc.contains("虚弱"):
		bits |= 1 << 24
	if desc.contains("迷恋"):
		bits |= 1 << 28
	if desc.contains("明镜"):
		bits |= 1 << 29
	if desc.contains("针灸"):
		bits |= 1 << 30
	if desc.contains("死战"):
		bits |= 1 << 13
	if desc.contains("连计"):
		bits |= 1 << 14
	if desc.contains("攻击力") and _desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 5
	if desc.contains("防御力") and _desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 6
	if desc.contains("命中") and _desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 7
	if desc.contains("回避") and _desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 8
	if desc.contains("速度") and _desc_has_any(desc, ["提升", "增加"]):
		bits |= 1 << 9
	if desc.contains("减") and desc.contains("攻击力"):
		bits |= 1 << 0
	if desc.contains("减") and desc.contains("防御力"):
		bits |= 1 << 1
	return bits

func _on_item_pressed() -> void:
	if _state != "menu":
		return
	var entries: Array = []
	for item_id in GameState.items.keys():
		if GameState.item_count(int(item_id)) <= 0:
			continue
		var record := GameData.item(int(item_id))
		if record.is_empty() or not GameState.item_usable(int(item_id)):
			continue
		# 原版 41928C：道具的使用权限含“战斗/非战斗”场合位。
		if not GameState.can_use_item(int(active["id"]), int(item_id), true):
			continue
		entries.append(int(item_id))
	if entries.is_empty():
		hint_label.text = "没有可用的物品"
		return
	_clear_commands()
	popup_panel.visible = true
	for child in popup_box.get_children():
		child.queue_free()
	var title := _label("使用物品", 15, GOLD)
	title.size = Vector2(280, 24)
	popup_box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.size = Vector2(280, 210)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	popup_box.add_child(scroll)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(260, 0)
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)
	for item_id in entries:
		var item_name := GameData.item_name(item_id)
		var count := GameState.item_count(item_id)
		var button := _button("%s ×%d" % [item_name, count], _choose_battle_item.bind(item_id), 260, 30)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _item_is_offensive(item_id) and _foes_in_range(active, 3).is_empty():
			button.disabled = true
		list.add_child(button)
	var back := _button("返回", _back_to_menu, 88, 28)
	popup_box.add_child(back)

func _item_is_offensive(item_id: int) -> bool:
	var record := GameData.item(item_id)
	return (int(record.get("hp_heal", 0)) < 0 or int(record.get("hp_inc", 0)) < 0)

## 原版物品使用是 state 20→22：先选物品，再选目标（447DAC）。
func _choose_battle_item(item_id: int) -> void:
	var record := GameData.item(item_id)
	if record.is_empty():
		return
	_pending_item = item_id
	_pending_skill = {}
	var targets: Array = []
	if _item_is_offensive(item_id):
		targets = _foes_in_range(active, 3)
		_state = "select_target"
	else:
		targets = _living_allies()
		_state = "select_target"
	if targets.is_empty():
		_pending_item = -1
		hint_label.text = "没有可选目标"
		return
	_targets = targets
	_close_popup_panel()
	overlay.targets = _target_cells(targets)
	overlay.reachable = []
	overlay.queue_redraw()
	hint_label.text = "选择使用目标"

func _back_to_menu() -> void:
	popup_panel.visible = false
	_pending_item = -1
	_open_action_menu(active)

func _use_battle_item(item_id: int) -> void:
	_use_battle_item_on(item_id, active)

func _use_battle_item_on(item_id: int, unit: Dictionary) -> void:
	if GameState.item_count(item_id) <= 0:
		return
	var record := GameData.item(item_id)
	if record.is_empty():
		return
	var healed_hp := 0
	var healed_mp := 0
	var hp_heal := int(record.get("hp_heal", 0))
	var mp_heal := int(record.get("mp_heal", 0))
	if hp_heal > 1000:
		hp_heal = int(float(unit["max_hp"]) * float(hp_heal - 1000) / 100.0)
	elif hp_heal < -1000:
		hp_heal = -int(float(unit["max_hp"]) * float(-hp_heal - 1000) / 100.0)
	if mp_heal > 1000:
		mp_heal = int(float(unit["max_mp"]) * float(mp_heal - 1000) / 100.0)
	if hp_heal > 0:
		var before := int(unit["hp"])
		unit["hp"] = mini(int(unit["max_hp"]), before + hp_heal)
		healed_hp = int(unit["hp"]) - before
		if healed_hp > 0:
			_popup(unit, "+%d" % healed_hp, GREEN)
	elif hp_heal < 0:
		_apply_damage(unit, -hp_heal)
	if mp_heal > 0:
		var before_mp := int(unit["mp"])
		unit["mp"] = mini(int(unit["max_mp"]), before_mp + mp_heal)
		healed_mp = int(unit["mp"]) - before_mp
		if healed_mp > 0:
			_popup(unit, "+%d 内力" % healed_mp, BLUE)
	var cure := (int(record.get("cure_mask1", 0)) & 0xFFFF) | ((int(record.get("cure_mask2", 0)) & 0xFFFF) << 16)
	if cure != 0:
		unit["status"] = int(unit["status"]) & ~cure
	var cause := (int(record.get("cause_mask1", 0)) & 0xFFFF) | ((int(record.get("cause_mask2", 0)) & 0xFFFF) << 16)
	if cause != 0 and bool(unit["alive"]):
		_add_status(unit, cause, 3)
		_popup(unit, _status_label(cause), Color(0.78, 0.55, 0.95))
	GameState.add_item(item_id, -1)
	_close_popup_panel()
	hint_label.text = "对%s使用了%s" % [String(unit["name"]), GameData.item_name(item_id)]
	_end_player_turn()

func _on_defend_pressed() -> void:
	active["defending"] = true
	_popup(active, "防御", BLUE)
	_end_player_turn()

func _on_wait_pressed() -> void:
	_end_player_turn()

func _on_flee_pressed() -> void:
	_fleeing = true
	hint_label.text = "撤退……"
	_end_player_turn()

func _end_player_turn() -> void:
	if _state == "busy":
		return
	_state = "busy"
	_clear_commands()
	_close_popup_panel()
	overlay.reachable = []
	overlay.targets = []
	overlay.queue_redraw()
	if not active.is_empty():
		_set_anim(active, "idle")
	_unit_turn_done.emit()

func _close_popup_panel() -> void:
	popup_panel.visible = false
	if _state == "menu" or _state == "select_move":
		pass

func _on_board_click(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	match _state:
		"select_move":
			if _reachable.has(cell) and cell != active["cell"]:
				await _move_active_to(_reachable[cell])
				if _state == "busy":
					return
				_moved = true
				_open_action_menu(active)
			else:
				var foe := _unit_at(cell)
				if not foe.is_empty() and not bool(foe["ally"]):
					if _grid_dist(active["cell"], foe["cell"]) <= 1:
						await _execute_attack(foe)
					else:
						hint_label.text = "距离太远，请先移动"
		"select_target":
			var target := _unit_at(cell)
			if target.is_empty() or not _targets.has(target):
				return
			if _pending_item >= 0:
				var item_id := _pending_item
				_pending_item = -1
				_state = "busy"
				_clear_commands()
				overlay.targets = []
				overlay.reachable = []
				overlay.queue_redraw()
				_show_action_name(String(GameData.item_name(item_id)))
				await _delay(0.25)
				_use_battle_item_on(item_id, target)
				await _delay(0.35)
				_unit_turn_done.emit()
			elif _pending_skill.is_empty():
				await _execute_attack(target)
			else:
				await _execute_skill(target)

func _execute_attack(target: Dictionary) -> void:
	_state = "busy"
	_clear_commands()
	overlay.reachable = []
	overlay.targets = []
	overlay.queue_redraw()
	hint_label.text = ""
	await _attack(active, target)
	await _delay(0.15)
	_unit_turn_done.emit()

func _execute_skill(target: Dictionary) -> void:
	var skill := _pending_skill
	_pending_skill = {}
	_state = "busy"
	_clear_commands()
	overlay.reachable = []
	overlay.targets = []
	overlay.queue_redraw()
	# 原版 4355C4:73-82：飘击(52)/移动射击(82) 施放后仍可再移动一次
	_extra_move_pending = int(skill.get("id", -1)) in [52, 82]
	var caster := active
	var cost := int(skill.get("cost", 0))
	caster["mp"] = maxi(0, int(caster["mp"]) - cost)
	var extra_cost := GameData.skill_cost(0, int(skill.get("id", -1)))
	# 原版 4458B0:70：修罗刀额外扣 50 气血
	if int(extra_cost["hp"]) > 0:
		caster["hp"] = maxi(0, int(caster["hp"]) - int(extra_cost["hp"]))
		_popup(caster, "-%d" % int(extra_cost["hp"]), RED)
		if int(caster["hp"]) <= 0:
			_kill_unit(caster)
	# 原版 4458B0: 消耗金钱/兽元/灵魂（sub_40CE30 10000=金钱）
	if bool(caster["ally"]):
		if int(extra_cost["gold"]) > 0:
			GameState.add_item(10000, -int(extra_cost["gold"]))
		if int(extra_cost["res2"]) > 0:
			GameState.add_counter(GameState.COUNTER_BEASTS, -int(extra_cost["res2"]))
		if int(extra_cost["res3"]) > 0:
			GameState.add_counter(GameState.COUNTER_SOULS, -int(extra_cost["res3"]))
	_log_battle("%s 施展 %s" % [String(caster["name"]), String(skill.get("name", ""))])
	var skill_id_now := int(skill.get("id", -1))
	active["last_skill"] = skill_id_now
	_apply_weather_skill(skill_id_now)
	await _play_attack_anim(caster, target, skill_id_now)
	if _summon_skill_id(skill_id_now):
		_summon_units(caster, skill_id_now)
		await _delay(0.3)
		_unit_turn_done.emit()
		return
	if await _special_skill(caster, target, skill_id_now):
		await _delay(0.3)
		_unit_turn_done.emit()
		return
	var targets: Array = []
	var shape: Dictionary = skill.get("shape", {})
	if bool(skill.get("aoe", false)) and not bool(shape.get("whole_field", false)) and int(shape.get("aoe_radius", 0)) <= 0:
		# 全场群体效果同样相对施法者取阵营，否则敌方施法会打自己人。
		if bool(skill.get("heal", false)):
			targets = _side_of_caster(caster, true)
		else:
			targets = _side_of_caster(caster, false)
	else:
		targets = _skill_effect_targets(caster, target, shape, bool(skill.get("heal", false)))
	for unit in targets:
		if bool(skill.get("heal", false)):
			# TKKon hp_restore/mp_restore：1..1000 固定值；>1000 为目标上限的 (值-1000)%。
			var amount := _kon_resource_amount(int(shape.get("hp_restore", 0)), int(unit["max_hp"]))
			if amount <= 0:
				amount = 30 + int(caster["level"]) * 4 + int(caster["atk"]) / 2
			var before := int(unit["hp"])
			unit["hp"] = mini(int(unit["max_hp"]), before + amount)
			if int(unit["hp"]) > before:
				_popup(unit, "+%d" % (int(unit["hp"]) - before), GREEN)
			var mp_amount := _kon_resource_amount(int(shape.get("mp_restore", 0)), int(unit["max_mp"]))
			if mp_amount > 0:
				var before_mp := int(unit["mp"])
				unit["mp"] = mini(int(unit["max_mp"]), before_mp + mp_amount)
				if int(unit["mp"]) > before_mp:
					_popup(unit, "+%d 内力" % (int(unit["mp"]) - before_mp), BLUE)
		else:
			var skill_level := 1
			if bool(caster["ally"]):
				skill_level = GameState.skill_level(int(caster["id"]), int(skill.get("id", -1)))
			var skill_id := int(skill.get("id", -1))
			# 原版 TKKon hp_damage==0 表示「本技能不造成气血伤害」：16..20、84..88、97、160
			# 这批 faction=1 的纯增益（集中/刚体/无视/云身等）只有状态位、没有伤害值。
			# 修前 hp_damage==0 被 _kon_hp_damage_multiplier 当成 1.0 倍，于是增益技能也走
			# 通用攻击力伤害流程，表现为「NPC 攻击自己或队友」。
			var is_damaging := int(shape.get("hp_damage", 0)) != 0
			var multiplier := (1.55 + float(caster["atk"]) / 600.0) * (1.0 + 0.08 * float(skill_level - 1))
			multiplier *= _weather_skill_multiplier(skill_id)
			multiplier *= _skill_scale(skill_id)
			var flat_bonus := _skill_flat_damage(caster, unit, skill_id)
			# TKKon hp_damage：-1=取攻击力，1..1000=固定基础值，1001..2000=目标当前血百分比，
			# 2001..3000=攻击力+差值，>3000=攻击力×(1+(值-3000)%)。属于“基础值”，仍走命中/防御公式。
			var kon_multiplier := _kon_hp_damage_multiplier(int(shape.get("hp_damage", 0)), caster, unit, skill_id)
			var extra_hits := int(SKILL_EXTRA_HITS.get(skill_id, 1)) if is_damaging else 0
			if extra_hits > 1:
				_popup(caster, "%d 段" % extra_hits, Color(1.0, 0.86, 0.5))
			for hit_index in extra_hits:
				if not bool(unit["alive"]):
					break
				var damage := _roll_damage(caster, unit, multiplier * kon_multiplier)
				if damage >= 0:
					damage += flat_bonus
					if int(skill.get("atk_type", 0)) >= 10:
						damage = _reduce_magic_damage(unit, damage)
				if damage < 0:
					if hit_index == 0:
						_popup(unit, "MISS", DIM_TEXT)
				else:
					# 被动 310 法术反弹：受到法术时按几率反弹给施术者
					var reflect_chance := _passive_chance(unit, "spell_reflect")
					if reflect_chance > 0 and _rng.randi_range(1, 100) <= reflect_chance:
						_popup(unit, "反弹", Color(0.75, 0.85, 1.0))
						_log_battle("  %s 将法术反弹" % String(unit["name"]))
						_apply_damage(caster, damage, unit)
					else:
						_apply_damage(unit, damage, caster)
				if extra_hits > 1 and bool(unit["alive"]):
					await _delay(0.1)
		var bits := int(skill.get("status", 0))
		if bits != 0 and bool(unit["alive"]):
			_add_status(unit, bits, 3)
			_popup(unit, _status_label(bits), Color(0.78, 0.55, 0.95))
		var cure := int(shape.get("cure", 0))
		if cure != 0 and bool(unit["alive"]):
			unit["status"] = int(unit["status"]) & ~cure
			for bit in 31:
				if cure & (1 << bit):
					unit["status_turns"].erase(bit)
			_popup(unit, "解除", Color(0.6, 0.9, 1.0))
		hint_label.text = "施展「%s」" % String(skill.get("name", ""))
		_show_action_name(String(skill.get("name", "")))
		await _delay(0.12)
	await _delay(0.2)
	_unit_turn_done.emit()

## 原版 sub_43D8B0：效果区 = 目标格向四周按 aoe_radius 扩散的菱形，
## 并受 target_filter 的格子类型/阵营过滤；radius<0 表示全场。
func _skill_effect_targets(caster: Dictionary, center: Dictionary, shape: Dictionary, heal: bool) -> Array:
	var radius := int(shape.get("aoe_radius", 0))
	var whole := bool(shape.get("whole_field", false))
	var exclude_center := bool(shape.get("exclude_center", false))
	var faction := int(shape.get("faction", -1))
	var result: Array = []
	# 原版 sub_43D8B0 的效果区对**施法者**做阵营过滤：faction 0=对立、1=同阵营、2=任意。
	# 写死 _living_allies/_living_enemies 会让敌方施法时把自己人当成目标。
	var pool: Array = []
	if faction == 0:
		pool = _side_of_caster(caster, false)
	elif faction == 1:
		pool = _side_of_caster(caster, true)
	elif faction >= 2:
		pool = []
		for unit in units:
			if bool(unit["alive"]):
				pool.append(unit)
	else:
		pool = _side_of_caster(caster, not heal)
	if whole:
		result = pool.duplicate()
	elif radius <= 0:
		result = [center]
	else:
		for unit in pool:
			if _grid_dist(center["cell"], unit["cell"]) <= radius:
				result.append(unit)
	if exclude_center:
		result.erase(center)
	return result

func _skill_shape_for(skill_id: int) -> Dictionary:
	if not bool(active["ally"]):
		return {}
	return GameData.skill_kon_shape(int(active["id"]), skill_id)

func _play_attack_anim(attacker: Dictionary, target: Dictionary, skill_id: int = -1) -> void:
	# 原版 sub_449F84：出手前按 target-current 的 delta 定朝向；同格（治疗自己等）保持原朝向。
	_face_unit(attacker, _facing_toward(attacker["cell"], target["cell"]))
	# 被攻击者在出手瞬间就转向攻击者，而不是等受伤动画播完才转。
	_face_unit(target, _facing_toward(target["cell"], attacker["cell"]))
	_set_anim(attacker, "attack")
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] attack anim ", attacker["name"], " Aa block=", int(attacker["block_attack"]), " idle=", int(attacker["block_idle"]))
	var info := _block_info("Aa", int(attacker["block_attack"]))
	var per_dir := 4
	if not info.is_empty():
		per_dir = int(info["per_dir"])
	var duration := clampf(float(per_dir) * 0.065, 0.18, 0.65)
	_play_anim_sounds(attacker, duration, skill_id)
	_set_unit_frame(attacker, true)
	_set_unit_frame(target, true)
	await _delay(duration)
	_set_anim(attacker, "idle")

## 原版 TKAct 末尾事件队列：按触发帧播放 SWS 战斗音效（敌我皆播放）。
func _play_anim_sounds(attacker: Dictionary, duration: float, skill_id: int = -1) -> void:
	var events: Array = []
	if skill_id >= 0:
		events = GameData.skill_sound_events(int(attacker["id"]), skill_id)
	if events.is_empty():
		events = GameData.attack_sound_events(int(attacker["id"]))
	if events.is_empty():
		return
	for event in events:
		var delay_time := duration * clampf(float(event["frame"]) / 16.0, 0.0, 1.0)
		_play_sfx_delayed(int(event["sound"]), delay_time)

func _play_sfx_delayed(sound_id: int, delay_seconds: float) -> void:
	if delay_seconds <= 0.0:
		Audio.play_sfx(sound_id)
		return
	var timer := get_tree().create_timer(delay_seconds)
	timer.timeout.connect(func(): Audio.play_sfx(sound_id))

func _attack(attacker: Dictionary, target: Dictionary) -> void:
	_log_battle("%s 攻击 %s" % [String(attacker["name"]), String(target["name"])])
	_show_action_name("攻 擊")
	# 被动 314 先发制人：被近身攻击前抢攻一次（反应组 4）。
	if _has_passive(target, "first_strike") and _grid_dist(attacker["cell"], target["cell"]) <= _passive_value(target, "first_strike", "range", 6):
		var preempt := _roll_damage(target, attacker, 0.8)
		if preempt > 0:
			_popup(target, "先发制人", Color(1.0, 0.9, 0.55))
			_log_battle("  %s 先发制人" % String(target["name"]))
			_apply_damage(attacker, preempt, target)
			if not bool(attacker["alive"]):
				return
	await _play_attack_anim(attacker, target)
	var distance := _grid_dist(attacker["cell"], target["cell"])
	if distance > 1:
		# 被动 307/308 远程反击（反应组 2）
		var ranged_chance := _passive_chance(target, "ranged_counter")
		if ranged_chance > 0 and _rng.randi_range(1, 100) <= ranged_chance:
			var shot := _roll_damage(target, attacker, 0.8)
			if shot > 0:
				_popup(target, "远程反击", Color(1.0, 0.85, 0.4))
				_log_battle("  %s 远程反击" % String(target["name"]))
				_apply_damage(attacker, shot, target)
				if not bool(attacker["alive"]):
					return
	var hits := 1
	if bool(attacker["ally"]):
		hits += GameState.combo_extra(int(attacker["id"]))
	if hits > 1:
		_popup(attacker, "%d 连击" % hits, Color(1.0, 0.86, 0.5))
		_log_battle("  %d 连击" % hits)
	var landed := 0
	for hit in hits:
		if not bool(target["alive"]):
			break
		var damage := _roll_damage(attacker, target, 1.0)
		if damage < 0:
			_popup(target, "MISS", DIM_TEXT)
			_log_battle("  %s 闪避了攻击" % String(target["name"]))
			if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
				print("[battle] ", attacker["name"], " -> ", target["name"], " MISS")
			continue
		landed += 1
		_apply_damage(target, damage, attacker)
		_log_battle("  %s 受到 %d 点伤害" % [String(target["name"]), damage])
		if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
			print("[battle] ", attacker["name"], " -> ", target["name"], " -", damage, " hp=", target["hp"], "/", target["max_hp"])
		# 被动 303-305 近战反击：受近身攻击时按几率反击
		if bool(target["alive"]) and _grid_dist(attacker["cell"], target["cell"]) <= 1:
			var chance := _passive_chance(target, "melee_counter")
			if chance > 0 and _rng.randi_range(1, 100) <= chance:
				var counter := _roll_damage(target, attacker, 0.8)
				if counter > 0:
					_popup(target, "反击", Color(1.0, 0.85, 0.4))
					_log_battle("  %s 近战反击" % String(target["name"]))
					_apply_damage(attacker, counter, target)
		if hit + 1 < hits and bool(target["alive"]):
			await _delay(0.12)

func _passive_chance(unit: Dictionary, kind: String) -> int:
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return 0
	return GameData.character_passive_value(character, kind, "chance", 0)

func _passive_value(unit: Dictionary, kind: String, field: String, fallback: int = 0) -> int:
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return fallback
	return GameData.character_passive_value(character, kind, field, fallback)

func _has_passive(unit: Dictionary, kind: String) -> bool:
	var character: Dictionary = unit.get("character", {})
	if character.is_empty():
		return false
	return GameData.character_has_passive(character, kind)

## 原版 sub_42A690：四骰算点。出现一对 → 取另一对之和；两对 → 取较大的一对之和；
## 无对 → 四骰散点之和；三/四条 → 按对子规则取剩余两骰。
func _eighteen_score(dice: Array) -> int:
	var counts := {}
	for value in dice:
		var key := int(value)
		counts[key] = int(counts.get(key, 0)) + 1
	var pairs: Array = []
	for key in counts.keys():
		if int(counts[key]) >= 2:
			pairs.append(int(key))
	pairs.sort()
	if pairs.size() == 2:
		return pairs[0] * 2 + pairs[1] * 2
	if pairs.size() == 1:
		var rest := 0
		var used := 0
		for value in dice:
			if int(value) == pairs[0] and used < 2:
				used += 1
				continue
			rest += int(value)
		return rest
	var total := 0
	for value in dice:
		total += int(value)
	return total

func _roll_damage(attacker: Dictionary, target: Dictionary, multiplier: float) -> int:
	var hit_chance := clampi(50 + _stat(attacker, "hit") - _stat(target, "eva"), 10, 95)
	if _rng.randi_range(1, 100) > hit_chance:
		return -1
	var atk := float(maxi(1, _stat(attacker, "atk")))
	var defense := float(maxi(1, _stat(target, "def")))
	if bool(target.get("defending", false)):
		defense *= 1.6
	var low := atk * atk / (atk + 3.0 * defense)
	var high := atk * atk / (atk + 2.0 * defense)
	var damage := int(low) + _rng.randi_range(0, maxi(1, int(high - low) + 1))
	damage = maxi(1, int(float(damage) * multiplier))
	if _has_status(target, 22):
		damage *= 2
	return damage

## 原版 4400DC asm 1372-1567：术法类伤害按目标 magic_def 减免（type>=2 或 TKKon 非法执行标志）。
func _reduce_magic_damage(target: Dictionary, damage: int) -> int:
	var reduce := clampi(int(target.get("magic_def", 0)), 0, 100)
	if reduce <= 0:
		return damage
	return maxi(1, damage * (100 - reduce) / 100)

# 43E980 §3.3：天变状态使对应元素技能伤害翻倍
const WEATHER_BOOST := {
	1: [70, 33, 41, 136],   # 烈阳变：火箭/火焰术/熔岩术/修罗刀
	2: [42, 34],            # 暴雨变：海啸术/洪水术
	4: [37, 40],            # 冰雪/毒气
}

func _weather_skill_multiplier(skill_id: int) -> float:
	var boosted: Array = WEATHER_BOOST.get(_weather_state, [])
	return 2.0 if boosted.has(skill_id) else 1.0

func _apply_weather_skill(skill_id: int) -> void:
	var state := GameData.weather_state_for_skill(skill_id)
	if state > 0:
		_weather_state = state
		hint_label.text = "天候改变"

func _apply_damage(target: Dictionary, damage: int, attacker: Dictionary = {}) -> void:
	var hp_before := int(target["hp"])
	target["hp"] = maxi(0, int(target["hp"]) - damage)
	_popup(target, "-%d" % damage, RED)
	_flash_unit(target, Color(1, 0.4, 0.35))
	# 沈睡：受伤害即解除
	if _has_status(target, 26):
		target["status"] = int(target["status"]) & ~(1 << 26)
		target["status_turns"].erase(26)
	# 被动 316 时序回馈：受伤时按几率获得额外行动时序
	var timing_chance := _passive_chance(target, "timing_gain")
	if timing_chance > 0 and _rng.randi_range(1, 100) <= timing_chance:
		target["next_time"] = maxf(0.0, float(target["next_time"]) - _action_interval(target) * 0.5)
		_popup(target, "时序+", Color(0.75, 0.95, 0.7))
	if int(target["hp"]) <= 0:
		target["_hp_before_death"] = hp_before
		_kill_unit(target, attacker)
	elif not attacker.is_empty():
		_hit_exp(attacker, target, damage)

func _log_battle(text: String) -> void:
	_battle_log.append(text)
	if _battle_log.size() > 40:
		_battle_log.pop_front()

func _flash_unit(unit: Dictionary, color: Color) -> void:
	var sprite: Sprite2D = unit["sprite"]
	if sprite == null:
		return
	sprite.modulate = color
	var tween := create_tween()
	tween.tween_property(sprite, "modulate", Color(1, 1, 1, 1), 0.25)

func _kill_unit(unit: Dictionary, killer: Dictionary = {}) -> void:
	if not bool(unit["alive"]):
		return
	unit["alive"] = false
	unit["hp"] = 0
	_update_occupied()
	var hud: Control = _unit_hud_root(unit)
	if hud != null:
		hud.visible = false
	_popup(unit, "击破", GOLD)
	_log_battle("  %s 被击破" % String(unit["name"]))
	if not bool(unit["ally"]):
		_accumulate_enemy_reward(unit, killer)
		_kills += 1
	var tween := create_tween()
	tween.tween_property(unit["node"], "modulate:a", 0.0, 0.55)

## 原版 sub_4400DC：击杀时
##   击杀者个人经验 += 敌人剩余 HP × (等级+3) / 2
##   经验池   += 敌人剩余 HP × (等级+3)
##   JP 池    += jp_reward × (等级+3) / 3
##   金钱池   += 2 × gold_reward × (等级+3) / 3
## 非击杀伤害另计经验池 += 2 × 伤害 × (等级+3) / 3，见 _hit_exp。
## 掉落在击杀时只入队列，战后由 sub_43B7FC 统一 GetItem（数量钳 99）。
func _accumulate_enemy_reward(enemy: Dictionary, killer: Dictionary = {}) -> void:
	var hp := int(enemy.get("_hp_before_death", enemy["max_hp"]))
	var level := maxi(1, int(enemy["level"]))
	var base := hp * (level + 3)
	if not killer.is_empty() and bool(killer.get("ally", false)):
		var killer_id := int(killer.get("id", -1))
		_personal_exp[killer_id] = int(_personal_exp.get(killer_id, 0)) + base / 2
	_exp_pool += base
	var jp_base := int(enemy["jp_reward"])
	_jp_pool += jp_base * (level + 3) / 3
	var gold_base := int(enemy["gold_reward"])
	_gold_pool += 2 * gold_base * (level + 3) / 3
	var drops: Array = enemy["drops"]
	if drops.size() > 0 and int(drops[0]) > 0:
		_queue_drop(int(drops[0]), 1)
	if drops.size() > 1 and int(drops[1]) > 0 and _rng.randi_range(1, 1000) < 200:
		_queue_drop(int(drops[1]), 1)
	if drops.size() > 2 and int(drops[2]) > 0 and _rng.randi_range(1, 1000) < 50:
		_queue_drop(int(drops[2]), 1)

## 原版 4400DC：对敌人造成伤害（未击杀）时经验池 += 2 × 伤害 × (等级+3) / 3。
func _hit_exp(attacker: Dictionary, target: Dictionary, damage: int) -> void:
	if bool(attacker["ally"]) == bool(target["ally"]):
		return
	if not bool(attacker["ally"]):
		return
	var level := maxi(1, int(target["level"]))
	_exp_pool += 2 * damage * (level + 3) / 3

func _add_drop(item_id: int, count: int) -> void:
	GameState.add_item(item_id, count)
	_note_drop(item_id, count)

## 原版 43B7FC 第五节：掉落先进队列，战后统一 GetItem，数量钳 99。
func _queue_drop(item_id: int, count: int) -> void:
	var current := int(_drop_queue.get(item_id, 0))
	_drop_queue[item_id] = mini(99, current + count)

func _flush_drops() -> void:
	for item_id in _drop_queue.keys():
		var count := mini(99, int(_drop_queue[item_id]))
		if count <= 0:
			continue
		GameState.add_item(int(item_id), count)
		_note_drop(int(item_id), count)
	_drop_queue.clear()

func _note_drop(item_id: int, count: int) -> void:
	var line := "获得 %s ×%d" % [GameData.item_name(item_id), count]
	if not _drop_lines.has(line):
		_drop_lines.append(line)

func _ai_turn(unit: Dictionary) -> void:
	_state = "busy"
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] AI turn ", unit["name"], " cell=", unit["cell"])
	await _delay(0.25)
	if not bool(unit["alive"]):
		_unit_turn_done.emit()
		return
	var target := _nearest_foe(unit)
	if target.is_empty():
		_end_ai_turn()
		return
	# 已进入技能射程则先施法（原版 sub_4359A4 行动价值评估的简化版）
	if await _ai_try_skill(unit, target):
		return
	if _grid_dist(unit["cell"], target["cell"]) <= 1:
		await _attack(unit, target)
		_end_ai_turn()
		return
	var reachable := _compute_reachable(unit)
	var field := _distance_field(target["cell"])
	var best_cell := Vector2i(-1, -1)
	var best_path: Array = []
	var best_dist := 99999
	var current_dist := int(field.get(unit["cell"], 99999))
	# 施法型单位优先进到技能射程内，其次才是最近距离
	var skill_reach := _ai_skill_reach(unit)
	for cell in reachable.keys():
		var path: Array = reachable[cell]
		var dist := int(field.get(cell, 99999))
		var in_reach := dist <= skill_reach
		if in_reach:
			dist = -1
		if dist < best_dist or (dist == best_dist and path.size() < best_path.size()):
			best_cell = cell
			best_path = path
			best_dist = dist
	if best_cell != Vector2i(-1, -1) and best_path.size() > 1:
		if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
			print("[battle] ", unit["name"], " target=", target["cell"], " move to=", best_cell, " steps=", best_path.size() - 1)
		await _move_unit_along(unit, best_path)
		await _delay(0.12)
		# 移动后再判定一次：此时可能已进入技能射程
		if await _ai_try_skill(unit, target):
			return
		if _grid_dist(unit["cell"], target["cell"]) <= 1 and bool(target["alive"]):
			await _attack(unit, target)
	_end_ai_turn()

## sub_4458B0 / 43E980 中按技能索引硬编码的独特机制。
## 返回 true 表示该技能已完全处理，不再走通用伤害流程。
func _special_skill(caster: Dictionary, target: Dictionary, skill_id: int) -> bool:
	match skill_id:
		196:
			# 异位：交换两个单位的位置
			if not bool(target["alive"]):
				return false
			var a_cell: Vector2i = caster["cell"]
			var b_cell: Vector2i = target["cell"]
			_move_unit_to_cell(caster, b_cell)
			_move_unit_to_cell(target, a_cell)
			_popup(caster, "异位", Color(0.8, 0.75, 1.0))
			_log_battle("  与%s交换了位置" % String(target["name"]))
			return true
		167:
			# 陌上桑：秒杀全场最低血量单位
			var lowest: Dictionary = {}
			for unit in _living_enemies() if bool(caster["ally"]) else _living_allies():
				if lowest.is_empty() or int(unit["hp"]) < int(lowest["hp"]):
					lowest = unit
			if lowest.is_empty():
				return false
			_popup(lowest, "陌上桑", Color(0.95, 0.62, 0.9))
			_log_battle("  陌上桑抹去了 %s" % String(lowest["name"]))
			_apply_damage(lowest, int(lowest["hp"]))
			return true
		140:
			# 泼风刀：破坏敌方武器
			_add_status(target, 1 << 0, 5)
			_popup(target, "破兵", Color(0.85, 0.6, 0.95))
			_log_battle("  %s 的武器被破坏" % String(target["name"]))
			return false
		194:
			_add_status(target, 1 << 4, 5)
			_popup(target, "锁足", Color(0.85, 0.7, 0.9))
			return false
		195:
			_add_status(caster, 1 << 9, 5)
			_popup(caster, "缩地", Color(0.7, 0.9, 1.0))
			return false
		200, 219:
			# 必杀一击 / 刺客豫让：伤害 = 目标当前 HP + 1
			if not bool(target["alive"]):
				return false
			_popup(target, "必杀", Color(1.0, 0.3, 0.25))
			_log_battle("  必杀一击命中 %s" % String(target["name"]))
			_apply_damage(target, int(target["hp"]) + 1)
			return true
		44:
			# 合击：联合相邻队友，每人一次
			await _joint_attack(caster, target, true)
			return true
		75:
			# 引导射击：联合全场弓手齐射
			await _joint_attack(caster, target, false)
			return true
		130:
			# 浴血奋战：殊死战，循环攻击直到一方倒下
			await _death_match(caster, target)
			return true
		238:
			# 打点：收买全部敌人（转为中立撤离）
			var bought := 0
			for unit in _living_enemies() if bool(caster["ally"]) else _living_allies():
				if _rng.randi_range(1, 100) <= 60:
					unit["alive"] = false
					unit["hp"] = 0
					_update_occupied()
					var hud: Control = _unit_hud_root(unit)
					if hud != null:
						hud.visible = false
					var tween := create_tween()
					tween.tween_property(unit["node"], "modulate:a", 0.0, 0.5)
					bought += 1
			_popup(caster, "收买 %d 人" % bought, GOLD)
			_log_battle("  打点收买了 %d 名敌人" % bought)
			if bought == 0:
				return false
			return true
		239:
			# 探宝：摸取战利品，80/15/5 级联
			await _treasure_dig(caster)
			return true
		4, 5, 6, 7, 8, 9:
			# 陷阱：陷阱类型 = skill - 3，落在目标格
			_trap_cells.append({"cell": target["cell"], "kind": skill_id - 3, "ally": bool(caster["ally"])})
			_popup(target, "设伏", Color(0.8, 0.78, 0.5))
			_log_battle("  在 (%d,%d) 布下陷阱" % [target["cell"].x, target["cell"].y])
			return true
		146:
			# 间谍：显示全场陷阱
			_reveal_traps()
			_popup(caster, "谍报", Color(0.7, 0.85, 1.0))
			return true
		240:
			# 直觉：显示全场宝物
			_reveal_treasures()
			_popup(caster, "寻宝", GOLD)
			return true
		234, 235, 236:
			# 估价/审视/评量：显示敌人情报
			var lines: Array = []
			for unit in _living_enemies() if bool(caster["ally"]) else _living_allies():
				lines.append("%s HP %d/%d 攻%d 防%d" % [String(unit["name"]), int(unit["hp"]), int(unit["max_hp"]), int(unit["atk"]), int(unit["def"])])
			hint_label.text = " | ".join(lines).left(120)
			_popup(caster, "情报", Color(0.8, 0.9, 0.85))
			_log_battle("  " + "；".join(lines))
			return true
		125:
			# 逆势而行：当前单位行动时序取反（提前/延后）
			var interval := _action_interval(caster)
			caster["next_time"] = maxf(0.0, interval - float(caster["next_time"]))
			_popup(caster, "逆势", Color(0.7, 0.9, 1.0))
			return true
		197:
			# 设置障碍：在目标格生成阻挡
			_obstacle_cells.append(target["cell"])
			_update_occupied()
			_popup(target, "落石", Color(0.7, 0.7, 0.62))
			_log_battle("  在 (%d,%d) 设置了障碍" % [target["cell"].x, target["cell"].y])
			return true
		243:
			# 十八啦：四骰按原版 sub_42A690 算点（成对取另一对/散点，两对取大），点数即伤害倍率基数
			var dice: Array = []
			for i in 4:
				dice.append(_rng.randi_range(1, 6))
			var pip := _eighteen_score(dice)
			var multiplier := float(pip) / 14.0
			var damage_roll := _roll_damage(caster, target, multiplier)
			_popup(caster, "%d %d %d %d" % dice, GOLD)
			if damage_roll > 0:
				_apply_damage(target, damage_roll)
			_log_battle("  十八啦 %d 点，伤害 %d" % [pip, maxi(0, damage_roll)])
			return true
		172, 173, 174, 175:
			# 辩才：说服/劝诱/和解/囔嚷，按勇气 + 医术计算成功率
			var member := GameState.character(int(caster["id"])) if bool(caster["ally"]) else {}
			var base := 40 + int(member.get("courage", 50)) / 2 + int(member.get("wisdom", 50)) / 4
			var chance := clampi(base, 10, 90)
			_popup(caster, "%d%%" % chance, Color(0.85, 0.85, 0.6))
			if _rng.randi_range(1, 100) <= chance:
				_add_status(target, 1 << 16, 2)
				_log_battle("  辩才奏效，%s 动摇" % String(target["name"]))
			else:
				_log_battle("  辩才被识破")
			return true
	return false

## 合击(44) / 引导射击(75)：联合队友对同一目标出手。
func _joint_attack(caster: Dictionary, target: Dictionary, adjacent_only: bool) -> void:
	var partners: Array = [caster]
	for unit in _living_allies() if bool(caster["ally"]) else _living_enemies():
		if unit == caster:
			continue
		if adjacent_only and _grid_dist(caster["cell"], unit["cell"]) > 1:
			continue
		partners.append(unit)
	_popup(caster, "%d 人合击" % partners.size(), GOLD)
	for partner in partners:
		if not bool(target["alive"]):
			break
		var damage := _roll_damage(partner, target, 1.0)
		if damage > 0:
			_apply_damage(target, damage)
			_log_battle("  %s 合击 %d" % [String(partner["name"]), damage])
		await _delay(0.12)

## 浴血奋战(130)：双方轮流攻击直到一方倒下。
func _death_match(caster: Dictionary, target: Dictionary) -> void:
	_popup(caster, "殊死战", Color(1.0, 0.5, 0.4))
	_add_status(caster, 1 << 13, 3)
	_add_status(target, 1 << 13, 3)
	for round_index in 6:
		if not bool(caster["alive"]) or not bool(target["alive"]):
			break
		var damage := _roll_damage(caster, target, 1.2)
		if damage > 0:
			_apply_damage(target, damage)
		await _delay(0.15)
		if not bool(target["alive"]):
			break
		var back := _roll_damage(target, caster, 1.2)
		if back > 0:
			_apply_damage(caster, back)
		await _delay(0.15)
	_log_battle("  殊死战结束")

## 探宝(239)：80/15/5 级联摸取战利品。
func _treasure_dig(caster: Dictionary) -> void:
	var roll := _rng.randi_range(1, 100)
	var count := 1
	if roll > 95:
		count = 3
	elif roll > 80:
		count = 2
	var pool: Array = []
	for enemy in enemies:
		for item_id in enemy.get("drops", []):
			if int(item_id) > 0:
				pool.append(int(item_id))
	if pool.is_empty():
		pool = [8037, 8038]
	for i in count:
		var item_id := int(pool[_rng.randi_range(0, pool.size() - 1)])
		_add_drop(item_id, 1)
		_popup(caster, "得 " + GameData.item_name(item_id), GOLD)
		await _delay(0.2)
	_log_battle("  探宝获得 %d 件" % count)

func _reveal_traps() -> void:
	overlay.queue_redraw()

func _reveal_treasures() -> void:
	_treasure_revealed = true
	overlay.queue_redraw()

## 单位走到陷阱格时触发：伤害 = 陷阱类型 × 固定基数。
## 移动技能 334 飘浮免疫陷阱，337 解除陷阱会直接拆除。
func _check_trap(unit: Dictionary) -> void:
	for i in range(_trap_cells.size() - 1, -1, -1):
		var trap: Dictionary = _trap_cells[i]
		if trap["cell"] != unit["cell"]:
			continue
		if bool(trap["ally"]) == bool(unit["ally"]):
			continue
		if _has_passive(unit, "float_move"):
			_log_battle("  %s 飘浮避开陷阱" % String(unit["name"]))
			continue
		if _has_passive(unit, "disarm_trap"):
			_trap_cells.remove_at(i)
			_popup(unit, "解陷", Color(0.7, 0.95, 0.75))
			_log_battle("  %s 解除了陷阱" % String(unit["name"]))
			overlay.queue_redraw()
			continue
		if _has_status(unit, 12):
			_log_battle("  %s 御风避开陷阱" % String(unit["name"]))
			_trap_cells.remove_at(i)
			continue
		var damage := maxi(1, 30 * int(trap["kind"]))
		_apply_damage(unit, damage)
		_popup(unit, "陷阱 %d" % damage, Color(0.9, 0.5, 0.4))
		_trap_cells.remove_at(i)
		overlay.queue_redraw()
		return

## 移动技能 338-340 自愈 / 341-342 回气：每移动 1 格恢复上限的百分比。
func _apply_move_regen(unit: Dictionary) -> void:
	if bool(unit["ally"]):
		var heal_pct := _passive_value(unit, "move_heal", "pct", 0)
		if heal_pct > 0 and int(unit["hp"]) < int(unit["max_hp"]):
			var amount := maxi(1, int(int(unit["max_hp"]) * heal_pct / 100.0))
			unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + amount)
		var mp_pct := _passive_value(unit, "move_mp", "pct", 0)
		if mp_pct > 0 and int(unit["mp"]) < int(unit["max_mp"]):
			var mp_amount := maxi(1, int(int(unit["max_mp"]) * mp_pct / 100.0))
			unit["mp"] = mini(int(unit["max_mp"]), int(unit["mp"]) + mp_amount)

func _move_unit_to_cell(unit: Dictionary, cell: Vector2i) -> void:
	unit["cell"] = cell
	unit["node"].position = cell_to_px(cell.x, cell.y)
	unit["node"].z_index = (cell.x + cell.y) * 10 + 20
	_update_occupied()

# 43E980 / 4458B0：按技能索引硬编码的连击基数与专属伤害倍率
const SKILL_EXTRA_HITS := {50: 2, 81: 3, 126: 4}   # 连击 / 连续射击 / 龙战于野
const SKILL_DAMAGE_SCALE := {
	101: 1.0, 102: 4.0, 103: 7.0, 104: 10.0, 105: 13.0, 106: 16.0,
	113: 3.0, 114: 10.0, 56: 3.0,
	136: 1.5,             # 修罗刀：43E980:277 "额外 50% 伤害"
}
# 43E980 §3.1：固定/等级型附加伤害（在通用公式结果上叠加）
const SKILL_FLAT_DAMAGE := {118: 3000}

func _skill_scale(skill_id: int) -> float:
	return float(SKILL_DAMAGE_SCALE.get(skill_id, 1.0))

## TKKon hp_damage 参数（kon_editor KON_FIELDS[4]）换算成对“攻击力基础值”的倍率。
func _kon_hp_damage_multiplier(value: int, caster: Dictionary, target: Dictionary, skill_id: int) -> float:
	if value == 0:
		return 1.0
	var atk := maxf(1.0, float(caster.get("atk", 1)))
	if value == -1:
		return 1.0
	if value <= 1000:
		return maxf(0.05, float(value) / atk)
	if value <= 2000:
		return maxf(0.05, float(int(target["hp"]) * (value - 1000) / 100) / atk)
	if value <= 3000:
		return maxf(0.05, (atk + float(value - 2000)) / atk)
	return 1.0 + float(value - 3000) / 100.0

## TKKon hp_restore/mp_restore：1..1000 固定值；>1000 为目标上限的 (值-1000)%。
func _kon_resource_amount(value: int, maximum: int) -> int:
	if value <= 0:
		return 0
	if value > 1000:
		return maxi(1, maximum * (value - 1000) / 100)
	return value

## 43E980 §3.1：固定值与等级相关特判。返回叠加在通用伤害上的固定值。
func _skill_flat_damage(caster: Dictionary, target: Dictionary, skill_id: int) -> int:
	var flat := int(SKILL_FLAT_DAMAGE.get(skill_id, 0))
	var level := int(caster.get("level", 1))
	match skill_id:
		128:
			# 断头斩：(等级+1)/2 × 攻击
			flat += (level + 1) / 2 * int(caster.get("atk", 0))
		58:
			# 五禽功：等级 + 等级²/10
			flat += level + level * level / 10
		45:
			# 逆袭：按施法者已损失生命比例追加 2×基础值×损失比（43E980 §3.2）
			var lost := int(caster["max_hp"]) - int(caster["hp"])
			flat += 2 * int(caster.get("atk", 0)) * lost / maxi(1, int(caster["max_hp"]))
		70, 137:
			# 枭雄刀/掌：目标 HP 未满时追加 2×基础值×(maxHP-HP)/maxHP，烈阳变再翻倍（43E980）
			if int(target["hp"]) < int(target["max_hp"]):
				var target_lost := int(target["max_hp"]) - int(target["hp"])
				var extra := 2 * int(caster.get("atk", 0)) * target_lost / maxi(1, int(target["max_hp"]))
				if _weather_state == 1:
					extra *= 2
				flat += extra
		49:
			# 背击：从背后命中 +100（facing 相差 2 视为背向）
			if absi(int(caster.get("facing", 0)) - int(target.get("facing", 0))) == 2:
				flat += 100
		53:
			# 冲锋：按本次移动距离增加（_moved_this_turn 记录）
			flat += 40 * int(caster.get("moved_steps", 0))
		50:
			flat += 10
	return flat

func _end_ai_turn() -> void:
	_state = "busy"
	_set_anim(active, "idle")
	_unit_turn_done.emit()

# 原版 sub_444BB0 的召唤映射（硬编码在 exe）：224-231 查表，222/251 特例
const SUMMON_BY_SKILL := {
	222: [58],           # 虎威震南天 → 祝融夫人
	251: [96, 98],       # 闪闪生光 → 大鹏金翅鸟 / 五爪金龙
	224: [104], 225: [100], 226: [93], 227: [99],
	228: [102], 229: [101], 230: [98], 231: [96],
}

func _summon_skill_id(skill_id: int) -> bool:
	return SUMMON_BY_SKILL.has(skill_id)

func _summon_units(caster: Dictionary, skill_id: int) -> void:
	var picks: Array = SUMMON_BY_SKILL.get(skill_id, [])
	if picks.is_empty():
		return
	var summon_index := int(picks[0])
	if picks.size() > 1:
		summon_index = int(picks[_rng.randi_range(0, picks.size() - 1)])
	var level := int(caster["level"])
	if skill_id != 222:
		level = maxi(1, level + _rng.randi_range(0, 3) - 4)
	var cell := _summon_cell(caster["cell"])
	if cell.x < 0:
		hint_label.text = "战场已满，召唤失败"
		return
	var warpc_id := summon_index + 36
	var unit := _make_summon_unit(warpc_id, level)
	allies.append(unit)
	units.append(unit)
	_place_unit(unit, cell, 3)
	unit["next_time"] = float(caster["next_time"])
	_popup(unit, "召唤", Color(0.72, 0.86, 1.0))
	_log_battle("  召唤出 %s" % String(unit["name"]))

func _summon_cell(origin: Vector2i) -> Vector2i:
	for radius in range(1, 5):
		for offset in DIRS:
			var cell: Vector2i = origin + offset * radius
			if _can_place(cell):
				return cell
	return Vector2i(-1, -1)

func _make_summon_unit(warpc_id: int, level: int) -> Dictionary:
	var record := GameData.warpc(warpc_id)
	var stats := _scaled_enemy_stats(record, level)
	var name := GameData.character_name(warpc_id)
	if name == "？？？":
		name = "召唤兽"
	var block := warpc_id + 12
	var attack_block := block
	var anim := GameData.attack_anim(warpc_id)
	if not anim.is_empty():
		attack_block = int(anim.get("block", block))
	var unit := {
		"ally": true,
		"id": -100 - warpc_id,
		"slot": allies.size(),
		"name": name,
		"level": level,
		"hp": stats["hp"],
		"max_hp": stats["hp"],
		"mp": stats["mp"],
		"max_mp": stats["mp"],
		"atk": stats["atk"],
		"def": stats["def"],
		"hit": stats["hit"],
		"eva": stats["eva"],
		"spd": stats["spd"],
		"luk": stats["luk"],
		"mov": stats["mov"],
		"cell": Vector2i(-1, -1),
		"facing": 3,
		"anim_group": 3,
		"anim_kind": "idle",
		"anim_frame": 0,
		"anim_timer": 0.0,
		"block_idle": block,
		"block_move": block,
		"block_attack": attack_block,
		"alive": true,
		"defending": false,
		"status": 0,
		"status_turns": {},
		"character": {},
		"portrait": int(record.get("portrait", 0)),
		"skills": GameData.unit_skills(warpc_id),
		"magic_def": int(record.get("magic_def", 0)),
		"immunity": 0,
		"next_time": 0.0,
		"node": null,
		"sprite": null,
		"hud": {},
		"last_frame": -1,
		"exp_reward": 0,
		"jp_reward": 0,
		"gold_reward": 0,
		"drops": [],
		"summon": true,
	}
	unit["node"] = _make_unit_node(unit)
	return unit

## AI 能用的最远技能射程，用于移动寻路时优先靠近到可施法位置。
func _ai_skill_reach(unit: Dictionary) -> int:
	var reach := 0
	for skill_id in unit.get("skills", []):
		var record := GameData.skill(int(skill_id))
		if record.is_empty():
			continue
		if int(record.get("mp_cost", 0)) <= 0 or int(unit["mp"]) < int(record.get("mp_cost", 0)):
			continue
		var desc := GameData.skill_description(int(skill_id))
		if _desc_has_any(desc, ["恢复", "治疗", "回复"]):
			continue
		var r := 1 if _desc_has_any(desc, ["近身", "邻近"]) else 3
		reach = maxi(reach, r)
	return reach

## AI 治疗目标：原版 sub_43E980 对同阵营目标给正值，选最需要治疗的同阵营单位
## （含自己）。写死治疗自己会让会治疗的单位只顾自保，与 43D8B0 faction=1 的范围不符。
func _ai_heal_target(unit: Dictionary) -> Dictionary:
	var best: Dictionary = unit
	var best_ratio := 1.0
	for other in _side_of_caster(unit, true):
		var max_hp := maxi(1, int(other["max_hp"]))
		var ratio := float(int(other["hp"])) / float(max_hp)
		if ratio < best_ratio:
			best_ratio = ratio
			best = other
	return best

## AI 施法：优先使用消耗得起、且在射程内的技能。
func _ai_try_skill(unit: Dictionary, target: Dictionary) -> bool:
	if _has_status(unit, 19) or _has_status(unit, 23) or _has_status(unit, 26):
		return false
	if _has_status(unit, 20) and _rng.randi_range(1, 100) <= 50:
		return false
	var candidates: Array = []
	for skill_id in _usable_skills(unit):
		var record := GameData.skill(int(skill_id))
		var cost := int(record.get("mp_cost", 0))
		if cost <= 0 or int(unit["mp"]) < cost:
			continue
		var desc := GameData.skill_description(int(skill_id))
		var shape := GameData.skill_kon_shape(int(unit["id"]), int(skill_id))
		var heal := int(shape.get("hp_restore", 0)) > 0
		if shape.is_empty():
			heal = _desc_has_any(desc, ["恢复", "治疗", "回复"]) and not _desc_has_any(desc, ["恢复体力", "恢复内力"])
		var range_value := 1
		if not shape.is_empty():
			range_value = maxi(1, int(shape.get("range", 0)))
		else:
			range_value = 1 if _desc_has_any(desc, ["近身", "邻近", "自身"]) else 3
		if heal:
			# 原版 43D8B0 faction=1：治疗作用域是施法者的同阵营，目标为其中伤势最重者。
			# 只看施法者自身 HP 会让会治疗的单位永远不去救残血队友。
			var wounded := _ai_heal_target(unit)
			if wounded.is_empty():
				continue
			if int(wounded["hp"]) * 10 >= int(wounded["max_hp"]) * 6:
				continue
			candidates.append([int(skill_id), 100 - int(wounded["hp"]) * 100 / maxi(1, int(wounded["max_hp"]))])
		else:
			# 原版 TKKon：hp_damage==0 且 faction==1 的纯增益（集中/刚体/云身…）不是攻击，
			# 不能拿敌方距离做射程判定，也不能当敌对目标去选。修前它们与普通攻击同样处理。
			var is_buff := int(shape.get("hp_damage", -1)) == 0 and int(shape.get("faction", -1)) == 1
			if is_buff:
				candidates.append([int(skill_id), 40])
				continue
			if _grid_dist(unit["cell"], target["cell"]) > range_value:
				continue
			candidates.append([int(skill_id), int(record.get("atk_pct", 0)) + 50])
	if candidates.is_empty():
		return false
	candidates.sort_custom(func(a, b): return int(a[1]) > int(b[1]))
	var pick := int(candidates[0][0])
	var record := GameData.skill(pick)
	var desc := GameData.skill_description(pick)
	var shape := GameData.skill_kon_shape(int(unit["id"]), pick)
	var heal_pick := int(shape.get("hp_restore", 0)) > 0 or int(shape.get("mp_restore", 0)) > 0
	if shape.is_empty():
		heal_pick = _desc_has_any(desc, ["恢复", "治疗", "回复"]) and not _desc_has_any(desc, ["恢复体力", "恢复内力"])
	var aoe_pick := int(shape.get("aoe_radius", 0)) > 0 or bool(shape.get("whole_field", false))
	if shape.is_empty():
		aoe_pick = _desc_has_any(desc, ["全体", "全部", "我方全员", "敌方全体"])
	var buff_pick := int(shape.get("hp_damage", -1)) == 0 and int(shape.get("faction", -1)) == 1
	if shape.is_empty():
		buff_pick = false
	_pending_skill = {
		"id": pick,
		"name": GameData.skill_name(pick),
		"cost": int(record.get("mp_cost", 0)),
		"heal": heal_pick,
		"damage": not heal_pick,
		"aoe": aoe_pick,
		"range": maxi(1, int(shape.get("range", 0))) if not shape.is_empty() else (1 if _desc_has_any(desc, ["近身", "邻近", "自身"]) else 3),
		"status": int(shape.get("inflict", 0)) if int(shape.get("inflict", 0)) != 0 else _skill_status_bits(desc),
		"shape": shape,
		"atk_type": int(record.get("atk_type", 0)),
	}
	var victim := unit
	if heal_pick or buff_pick:
		# 治疗/增益的作用域都是施法者同阵营（TKKon faction=1），绝不能指向敌方。
		victim = _ai_heal_target(unit) if heal_pick else unit
	else:
		# 原版 43E980 §5.3：对自身/同阵营目标评分为负（-命中-伤害），AI 绝不会打自己或队友。
		# 修复前这里无条件 victim = unit，导致敌方施法时把自己当成施法目标。
		var hostile := target
		if hostile.is_empty() or not bool(hostile.get("alive", false)) or bool(hostile["ally"]) == bool(unit["ally"]):
			hostile = _nearest_foe(unit)
		if hostile.is_empty():
			return false
		victim = hostile
	_pending_skill["caster"] = unit
	var old_active := active
	active = unit
	await _execute_skill(victim)
	active = old_active
	return true

func _nearest_foe(unit: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_dist := 99999
	for other in units:
		if not bool(other["alive"]):
			continue
		if bool(other["ally"]) == bool(unit["ally"]):
			continue
		var dist := _grid_dist(unit["cell"], other["cell"])
		if dist < best_dist:
			best_dist = dist
			best = other
	return best

func _compute_reachable(unit: Dictionary) -> Dictionary:
	var start: Vector2i = unit["cell"]
	var move_points := _stat(unit, "mov")
	var paths := {start: [start]}
	var costs := {start: 0}
	var frontier: Array = [start]
	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var cost := int(costs[current])
		if cost >= move_points:
			continue
		for direction in DIRS:
			var next: Vector2i = current + direction
			if not _cell_walkable(next):
				continue
			if _cell_occupied(next) and next != start:
				continue
			var next_cost := cost + 1
			if costs.has(next) and int(costs[next]) <= next_cost:
				continue
			costs[next] = next_cost
			var path: Array = paths[current].duplicate()
			path.append(next)
			paths[next] = path
			frontier.append(next)
	paths.erase(start)
	return paths

func _move_active_to(path: Array) -> void:
	_state = "busy"
	_clear_commands()
	_close_popup_panel()
	overlay.reachable = []
	overlay.targets = []
	overlay.queue_redraw()
	hint_label.text = ""
	await _move_unit_along(active, path)
	_state = "menu"

func _move_unit_along(unit: Dictionary, path: Array) -> void:
	if path.size() <= 1:
		return
	_set_anim(unit, "walk")
	unit["moved_steps"] = path.size() - 1
	for i in range(1, path.size()):
		var next: Vector2i = path[i]
		unit["anim_group"] = _dir_group(next - unit["cell"])
		unit["facing"] = unit["anim_group"]
		var target_pos := cell_to_px(next.x, next.y)
		var tween := create_tween()
		tween.tween_property(unit["node"], "position", target_pos, 0.26)
		await tween.finished
		unit["cell"] = next
		unit["node"].z_index = (next.x + next.y) * 10 + 20
		_update_occupied()
		if unit == active:
			overlay.active_cell = next
			overlay.queue_redraw()
		_check_trap(unit)
		if not bool(unit["alive"]):
			break
		_apply_move_regen(unit)
	_set_anim(unit, "idle")

func _set_anim(unit: Dictionary, kind: String) -> void:
	if String(unit["anim_kind"]) != kind:
		unit["anim_kind"] = kind
		unit["anim_frame"] = 0
		unit["anim_timer"] = 0.0
		_set_unit_frame(unit, true)

func _unit_at(cell: Vector2i) -> Dictionary:
	for unit in units:
		if bool(unit["alive"]) and unit["cell"] == cell:
			return unit
	return {}

func _foes_in_range(unit: Dictionary, range_value: int) -> Array:
	var result: Array = []
	for other in units:
		if not bool(other["alive"]):
			continue
		if bool(other["ally"]) == bool(unit["ally"]):
			continue
		if _grid_dist(unit["cell"], other["cell"]) <= range_value:
			result.append(other)
	return result

func _allies_in_range(unit: Dictionary, range_value: int, include_self: bool) -> Array:
	var result: Array = []
	for other in units:
		if not bool(other["alive"]) or not bool(other["ally"]):
			continue
		if other == unit and not include_self:
			continue
		if _grid_dist(unit["cell"], other["cell"]) <= range_value:
			result.append(other)
	return result

func _living_allies() -> Array:
	var result: Array = []
	for unit in units:
		if bool(unit["alive"]) and bool(unit["ally"]):
			result.append(unit)
	return result

func _living_enemies() -> Array:
	var result: Array = []
	for unit in units:
		if bool(unit["alive"]) and not bool(unit["ally"]):
			result.append(unit)
	return result

## 原版 sub_43D53C:134-158 / sub_43D8B0:162-195 的阵营判定以**施法者**为基准
## （byte_9DF761 按 10 分组比较），不是以玩家视角。敌方施法时其“同阵营”是其它敌人，
## “对立阵营”才是我方；因此所有效果区池都必须相对施法者求，不能写死 _living_allies。
func _side_of_caster(caster: Dictionary, same: bool) -> Array:
	var result: Array = []
	for unit in units:
		if not bool(unit["alive"]):
			continue
		if (bool(unit["ally"]) == bool(caster["ally"])) != same:
			continue
		result.append(unit)
	return result

func _target_cells(targets: Array) -> Array:
	var cells: Array = []
	for unit in targets:
		cells.append(unit["cell"])
	return cells

func _grid_dist(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)

func _stat(unit: Dictionary, key: String) -> int:
	var value := int(unit.get(key, 1))
	var status := int(unit.get("status", 0))
	# 状态效果表见 状态系统逆向分析与效果说明.md §2.2
	match key:
		"atk":
			if status & (1 << 0):
				value = int(value * 0.7)     # 破兵 -30%
			if status & (1 << 5):
				value = int(value * 1.3)     # 蓄力 +30%
			if status & (1 << 24):
				value = int(value * 0.7)     # 虚弱 -30%
			if status & (1 << 28):
				value = int(value * 1.3)     # 迷恋解除后 +30%
		"def":
			if status & (1 << 1):
				value = int(value * 0.7)     # 碎甲 -30%
			if status & (1 << 6):
				value = int(value * 1.3)     # 刚体 +30%
			if status & (1 << 24):
				value = int(value * 0.7)     # 虚弱 -30%
			if status & (1 << 28):
				value = int(value * 1.4)     # 迷恋 +40%
		"hit":
			if status & (1 << 2):
				value = int(value * 0.5)     # 昏眩 -50%
			if status & (1 << 7):
				value = int(value * 1.5)     # 集中 +50%
			if status & (1 << 25):
				value = int(value * 0.7)     # 麻痹 -30%
		"eva":
			if status & (1 << 3):
				value = int(value * 0.5)     # 封锁 -50%
			if status & (1 << 8):
				value = int(value * 1.5)     # 云身 +50%
			if status & (1 << 12):
				value = int(value * 1.1)     # 御风 +10%
			if status & (1 << 25):
				value = int(value * 0.7)     # 麻痹 -30%
		"mov":
			if status & (1 << 4):
				value -= 2                    # 羁绊 -2
			if status & (1 << 9):
				value += 2                    # 神行 +2
	return maxi(1, value)

func _has_status(unit: Dictionary, bit: int) -> bool:
	return (int(unit["status"]) & (1 << bit)) != 0

func _add_status(unit: Dictionary, bits: int, turns: int) -> void:
	if _has_status(unit, 29):
		return
	# TKSkill [34]/[35] 状态抗性掩码：对应 bit 的角色免疫该状态（422BBC）。
	var immunity := int(unit.get("immunity", 0))
	if immunity != 0:
		bits &= ~immunity
		if bits == 0:
			return
	unit["status"] = int(unit["status"]) | bits
	for bit in 31:
		if bits & (1 << bit):
			unit["status_turns"][bit] = turns

# 原版 31 种状态（索引=bit）: 状态系统逆向分析与效果说明.md §2.1
const STATUS_NAMES := [
	"破兵", "碎甲", "昏眩", "封锁", "羁绊", "蓄力", "刚体", "集中",
	"云身", "神行", "无视", "伪装", "御风", "死战", "连计", "连计",
	"误导", "混乱", "禁制", "定身", "诅咒", "封印", "燃烧", "冰冻",
	"虚弱", "麻痹", "沈睡", "中毒", "迷恋", "明镜", "针灸",
]

func _status_label(bits: int) -> String:
	for bit in 31:
		if bits & (1 << bit) != 0:
			return STATUS_NAMES[bit]
	return "状态"

func _begin_turn_effects(unit: Dictionary) -> void:
	if not bool(unit["alive"]):
		return
	# 中毒：生命与内力各 -15%
	if _has_status(unit, 27):
		var poison_hp := maxi(1, int(int(unit["max_hp"]) * 0.15))
		var poison_mp := maxi(1, int(int(unit["max_mp"]) * 0.15))
		unit["hp"] = maxi(0, int(unit["hp"]) - poison_hp)
		unit["mp"] = maxi(0, int(unit["mp"]) - poison_mp)
		_popup(unit, "毒 -%d" % poison_hp, Color(0.6, 0.5, 0.9))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	# 燃烧：生命 -15%（期间受到伤害加倍在 _roll_damage 中处理）
	if _has_status(unit, 22):
		var burn := maxi(1, int(int(unit["max_hp"]) * 0.15))
		unit["hp"] = maxi(0, int(unit["hp"]) - burn)
		_popup(unit, "燃 -%d" % burn, Color(0.95, 0.55, 0.3))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	# 封印 / 冰冻：流失内力与生命
	if _has_status(unit, 21):
		var seal_hp := maxi(1, int(int(unit["max_hp"]) * 0.10))
		var seal_mp := maxi(1, int(int(unit["max_mp"]) * 0.10))
		unit["hp"] = maxi(0, int(unit["hp"]) - seal_hp)
		unit["mp"] = maxi(0, int(unit["mp"]) - seal_mp)
		_popup(unit, "封 -%d" % seal_hp, Color(0.7, 0.6, 0.95))
		if int(unit["hp"]) <= 0:
			_kill_unit(unit)
			return
	if _has_status(unit, 23):
		var ice_mp := maxi(1, int(int(unit["max_mp"]) * 0.25))
		unit["mp"] = maxi(0, int(unit["mp"]) - ice_mp)
		_popup(unit, "冰 -%d" % ice_mp, Color(0.6, 0.8, 1.0))
	# 针灸：每次行动回复已失去生命/内力的 50%
	if _has_status(unit, 30):
		var lost_hp := int(unit["max_hp"]) - int(unit["hp"])
		var lost_mp := int(unit["max_mp"]) - int(unit["mp"])
		if lost_hp > 0:
			unit["hp"] = mini(int(unit["max_hp"]), int(unit["hp"]) + int(lost_hp * 0.5))
			_popup(unit, "+%d" % int(lost_hp * 0.5), GREEN)
		if lost_mp > 0:
			unit["mp"] = mini(int(unit["max_mp"]), int(unit["mp"]) + int(lost_mp * 0.5))

func _skip_turn(unit: Dictionary) -> bool:
	# 定身 19 / 冰冻 23 / 沈睡 26 完全无法行动
	return _has_status(unit, 19) or _has_status(unit, 23) or _has_status(unit, 26)

func _tick_statuses(unit: Dictionary) -> void:
	if not bool(unit["alive"]):
		return
	var turns: Dictionary = unit["status_turns"]
	var expired: Array = []
	for bit in turns.keys():
		turns[bit] = int(turns[bit]) - 1
		if int(turns[bit]) <= 0:
			expired.append(bit)
	for bit in expired:
		turns.erase(bit)
		unit["status"] = int(unit["status"]) & ~(1 << int(bit))

func _team_dead(team: Array) -> bool:
	for unit in team:
		if bool(unit["alive"]):
			return false
	return true

func _refresh_all_ui() -> void:
	_refresh_party_panel()
	_refresh_active_panel()
	_refresh_unit_huds()

func _turn_preview(count: int) -> Array:
	var pool: Array = []
	for unit in units:
		if bool(unit["alive"]):
			pool.append({"unit": unit, "time": float(unit["next_time"])})
	var result: Array = []
	for i in count:
		if pool.is_empty():
			break
		pool.sort_custom(func(a, b): return float(a["time"]) < float(b["time"]))
		var entry: Dictionary = pool[0]
		result.append(entry["unit"])
		entry["time"] = float(entry["time"]) + _action_interval(entry["unit"])
	return result

## 右侧头像列：原版按行动顺序竖排，蓝框为我方、红框为敌方，当前行动者叠「1」标记。
func _refresh_party_panel() -> void:
	if party_strip == null:
		return
	for child in party_strip.get_children():
		party_strip.remove_child(child)
		child.queue_free()
	var layout := [
		{"block": 12, "color": Color(0.10, 0.16, 0.85, 1.0)},
		{"block": 13, "color": Color(0.72, 0.08, 0.10, 1.0)},
	]
	var y := 0
	for i in mini(units.size(), 6):
		var unit: Dictionary = units[i]
		var frame := Panel.new()
		frame.position = Vector2(0, y)
		frame.size = Vector2(64, 34)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.05, 0.12, 0.95)
		style.border_color = Color(0.10, 0.16, 0.85, 1.0) if bool(unit["ally"]) else Color(0.72, 0.08, 0.10, 1.0)
		style.set_border_width_all(2)
		frame.add_theme_stylebox_override("panel", style)
		party_strip.add_child(frame)
		var face := TextureRect.new()
		face.position = Vector2(2, 2)
		face.size = Vector2(60, 30)
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		face.texture = _portrait_texture(int(unit["portrait"]))
		frame.add_child(face)
		if not bool(unit["alive"]):
			frame.modulate = Color(0.35, 0.3, 0.3, 0.9)
		if unit == active:
			var marker := _label("1", 14, Color(1.0, 0.95, 0.6))
			marker.position = Vector2(46, 6)
			marker.size = Vector2(18, 22)
			marker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			marker.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
			marker.add_theme_constant_override("outline_size", 3)
			frame.add_child(marker)
		y += 36

func _refresh_active_panel() -> void:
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
	active_name.text = ""
	active_stats.text = ""
	if name_label != null:
		name_label.text = String(active["name"])
	if level_value != null:
		level_value.text = str(int(active["level"]))
	var hp_ratio := clampf(float(active["hp"]) / maxf(1.0, float(active["max_hp"])), 0.0, 1.0)
	var mp_ratio := clampf(float(active["mp"]) / maxf(1.0, float(active["max_mp"])), 0.0, 1.0)
	if hp_bar_fill != null:
		hp_bar_fill.size = Vector2(94.0 * hp_ratio, 5)
		hp_bar_fill.color = Color(0.32, 0.86, 0.34) if hp_ratio > 0.3 else Color(0.9, 0.3, 0.28)
	if mp_bar_fill != null:
		mp_bar_fill.size = Vector2(94.0 * mp_ratio, 15)
	if hp_text != null:
		hp_text.text = "%d/%d" % [int(active["hp"]), int(active["max_hp"])]
	if mp_text != null:
		mp_text.text = "%d/%d" % [int(active["mp"]), int(active["max_mp"])]
	portrait.texture = _portrait_texture(int(active["portrait"]))
	_refresh_status_floats()

## 原版面板右半区：状态/时序浮字（内力+20%、时序回馈2、聚气 …）。
func _refresh_status_floats() -> void:
	if top_label == null or active.is_empty():
		return
	var lines: Array = []
	var bits := int(active.get("status", 0))
	for bit in 31:
		if bits & (1 << bit):
			lines.append(String(STATUS_NAMES[bit]))
	var text := ""
	for line in lines:
		text += line + "\n"
	top_label.text = text

## 原版胜负标题是 wm.JVG 块12「获得胜利」/ 块13「战败」逐字 4 帧，
## 每帧一个字，按基线对齐横排居中（不是一张整图）。
func _place_result_title(block: int) -> void:
	for child in result_title_row.get_children():
		result_title_row.remove_child(child)
		child.queue_free()
	var glyphs: Array = []
	var max_h := 0
	for i in 4:
		var tex := _wm_texture(block, i)
		if tex == null:
			continue
		glyphs.append(tex)
		max_h = maxi(max_h, tex.get_height())
	var total := 0
	for tex in glyphs:
		total += tex.get_width()
	var x := roundf(320.0 - total * 0.5)
	for tex in glyphs:
		var sprite := TextureRect.new()
		sprite.texture = tex
		sprite.position = Vector2(x, max_h - tex.get_height())
		sprite.size = Vector2(tex.get_width(), tex.get_height())
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
		result_title_row.add_child(sprite)
		x += tex.get_width()
	result_title_row.position = Vector2(0, 88)

func _portrait_texture(portrait_id: int) -> Texture2D:
	# 原版 Fa.JVG 每角色两块：2*id = 70×70 大头像、2*id+1 = 35×35 小头像。
	# portrait_id=0 是主角，对应 Fa 块0，不能当作「无头像」跳过。
	if portrait_id < 0:
		return null
	var manifest := _manifest("Fa")
	var blocks: Array = manifest.get("blocks", [])
	var block := portrait_id * 2
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frames.is_empty():
		return null
	var png := String(frames[0].get("png", ""))
	if png.is_empty():
		return null
	return Assets.load_texture("jvg/Fa/" + png)

func _popup(unit: Dictionary, text: String, color: Color) -> void:
	if unit.is_empty() or not bool(unit["alive"]):
		return
	var label := _label(text, 14, color)
	label.position = Vector2(-40, -16)
	label.size = Vector2(80, 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	label.add_theme_constant_override("outline_size", 4)
	hud_root.add_child(label)
	var foot: Vector2 = unit["node"].get_global_transform().origin
	label.position = foot + Vector2(-40, -108.0 * _stage_scale - 24)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", label.position.y - 26.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tween.chain().tween_callback(label.queue_free)

func _show_result(result: int) -> void:
	result_root.visible = true
	_result_confirmed = false
	_result_waiting = true
	for child in result_title_row.get_children():
		result_title_row.remove_child(child)
		child.queue_free()
	result_exp.text = ""
	result_items.text = ""
	result_exp.modulate.a = 1.0
	result_items.modulate.a = 1.0
	result_label.modulate.a = 1.0
	var banner_line := ""
	var result_sprite := -1
	var log_lines: Array = []
	if result == 1:
		result_sprite = 12      # wm 块12「获得胜利」
		var living := _living_allies()
		var share := maxi(1, living.size())
		var exp_share := int(ceil(float(_exp_pool) / float(share)))
		var jp_share := maxi(0, int(_jp_pool / share))
		var exp_lines: Array = []
		exp_lines.append("[color=#8ff0f0]获得 Exp[/color]  [color=#ffe066]%d[/color]" % exp_share)
		exp_lines.append("[color=#8ff0f0]获得 JP [/color]  [color=#ffe066]%d[/color]" % jp_share)
		if _gold_pool > 0:
			exp_lines.append("[color=#8ff0f0]获得金钱[/color]  [color=#ffe066]%d[/color]" % _gold_pool)
		_grant_rewards()
		for line in _level_lines:
			exp_lines.append("[color=#9fd6ff]%s[/color]" % String(line))
		result_exp.text = "\n".join(exp_lines)
		var item_lines: Array = []
		for drop in _drop_lines:
			item_lines.append("[color=#dfe6c0]%s[/color]" % String(drop))
		result_items.text = "\n".join(item_lines)
		# 原版下半栏是战斗记录（動作/伤害/经验逐行滚出），这里按同序回放战斗日志。
		log_lines = _battle_log.duplicate()
		if log_lines.is_empty():
			log_lines.append("敌军已被击退。")
	elif result == 2:
		result_sprite = 13      # wm 块13「战败」
		log_lines.append("超过回合限制，被迫撤退。")
	elif result == -1:
		result_sprite = 13
		log_lines.append("队伍脱离了战斗。")
	else:
		result_sprite = 13
		log_lines.append("队伍败下阵来……")
	if log_lines.size() > 3:
		log_lines = log_lines.slice(log_lines.size() - 3)
	var body: Array = []
	if result_sprite >= 0:
		_place_result_title(result_sprite)
		banner_line = ""
	body.append_array(log_lines)
	result_label.text = "\n".join(body)
	# 原版先让胜负标题入场，再逐行滚出经验/物品/战况；这里按同序分阶段显示。
	if result_sprite >= 0:
		result_exp.modulate.a = 0.0
		result_items.modulate.a = 0.0
		result_label.modulate.a = 0.0
		await _delay(1.0)
		if not _result_confirmed:
			var t1 := create_tween()
			t1.tween_property(result_exp, "modulate:a", 1.0, 0.25)
			t1.tween_property(result_items, "modulate:a", 1.0, 0.25)
			t1.tween_property(result_label, "modulate:a", 1.0, 0.25)
	_write_back_party()
	hint_label.text = ""
	_clear_commands()
	refresh_unit_huds_after_result()
	if OS.get_environment("SANGUO_BATTLE_DEBUG") == "1":
		print("[battle] result=", result, " exp=", _exp_pool, " jp=", _jp_pool, " gold=", _gold_pool, " drops=", _drop_lines)
	# 结算页取证：等文字淡入结束后抓一张，再把窗口截图落盘。
	var result_shot := OS.get_environment("SANGUO_RESULT_SHOT")
	if not result_shot.is_empty():
		await _delay(1.4)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var shot_err := image.save_png(result_shot)
		print("[battle] result shot=", result_shot, " err=", shot_err)
	var wait_limit := 1.2 if (_auto_mode or _debug_auto) else 3.0
	if OS.get_environment("SANGUO_BATTLE_HOLD_RESULT") == "1":
		wait_limit = 60.0
	var waited := 0.0
	while not _result_confirmed and waited < wait_limit:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_result_waiting = false
	result_root.visible = false

func _on_result_input(event: InputEvent) -> void:
	if not _result_waiting:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_result_confirmed = true
		accept_event()

func refresh_unit_huds_after_result() -> void:
	_refresh_unit_huds()

func _grant_rewards() -> void:
	var living := _living_allies()
	if living.is_empty():
		return
	# 原版 43B7FC 第一阶段：special_flag 特判
	var full_restore := false
	var exp_double := -1
	var exp_solo := -1
	for unit in living:
		var character: Dictionary = unit["character"]
		var flags := int(character.get("special_flags", 0))
		if flags & 0x02:
			full_restore = true
		if flags & 0x04:
			exp_double = int(unit["id"])
		if flags & 0x08:
			exp_solo = int(unit["id"])
	# 第二阶段：经验池重分配
	var share := maxi(1, living.size())
	var pool := _exp_pool
	if exp_double >= 0 and share > 1:
		var share_exp := int(ceil(float(pool) / float(share)))
		pool -= share_exp
		var boosted := int(_personal_exp.get(exp_double, 0)) + share_exp
		boosted = 30000 if boosted > 15000 else boosted * 2
		pool += boosted
		_personal_exp[exp_double] = 0
		pool = int(ceil(float(pool) / float(share - 1)))
	elif exp_solo < 0:
		pool = int(ceil(float(pool) / float(share)))
	else:
		pool = 0
	var jp_share := maxi(0, int(_jp_pool / share))
	for unit in living:
		var character: Dictionary = unit["character"]
		var character_id := int(unit["id"])
		var gain := pool + int(_personal_exp.get(character_id, 0))
		if exp_solo >= 0 and exp_solo != character_id:
			gain = 0
		# 鬼才：战后经验增加% （43B7FC:103）
		var exp_bonus := int(character.get("exp_bonus", 0))
		if exp_bonus > 0:
			gain += int(ceil(float(gain) * float(exp_bonus) / 100.0))
		gain = mini(gain, 30000)
		var jp_gain := jp_share
		# 天才：战后技点增加% （43B7FC:106）
		var jp_bonus := int(character.get("jp_bonus", 0))
		if jp_bonus > 0:
			jp_gain += int(ceil(float(jp_gain) * float(jp_bonus) / 100.0))
		# 無方戒：JP ×2~3（43B7FC 第五阶段）
		if int(character.get("special_flags", 0)) & 0x01:
			jp_gain *= _rng.randi_range(2, 3)
		var levels := GameState.gain_exp(character_id, gain)
		character.jp = mini(30000, int(character.get("jp", 0)) + jp_gain)
		if full_restore or levels > 0:
			character.hp = int(character.max_hp)
			character.mp = int(character.max_mp)
			if full_restore:
				character.status = 0
		if levels > 0:
			unit["level"] = int(character.level)
			unit["max_hp"] = int(character.max_hp)
			unit["max_mp"] = int(character.max_mp)
			unit["hp"] = int(character.max_hp)
			unit["mp"] = int(character.max_mp)
			unit["atk"] = int(character.atk)
			unit["def"] = int(character.def)
			unit["hit"] = int(character.hit)
			unit["eva"] = int(character.eva)
			unit["spd"] = int(character.spd)
			_level_lines.append("%s 升到了 Lv%d！" % [String(unit["name"]), int(character.level)])
	if _gold_pool > 0:
		GameState.add_money(_gold_pool)
	_flush_drops()

func _write_back_party() -> void:
	for unit in allies:
		var character: Dictionary = unit["character"]
		if character.is_empty():
			continue
		character.hp = 1 if int(unit["hp"]) <= 0 else int(unit["hp"])
		character.mp = maxi(0, int(unit["mp"]))

func _button(text: String, callback: Callable, width := 84, height := 32) -> Button:
	var button := Button.new()
	button.text = text
	button.size = Vector2(width, height)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_override("font", _font)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.78))
	button.add_theme_color_override("font_pressed_color", GOLD)
	button.add_theme_color_override("font_disabled_color", Color(0.45, 0.43, 0.4))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.1, 0.09, 0.075, 0.95)
	normal.border_color = Color(0.48, 0.4, 0.26, 1.0)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(3)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.2, 0.17, 0.1, 0.98)
	hover.border_color = GOLD
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.3, 0.24, 0.12, 1.0)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", normal)
	button.pressed.connect(callback)
	return button

func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _panel(rect: Rect2, color: Color, border := Color(0.45, 0.38, 0.24, 0.85), border_width := 1) -> Panel:
	var panel := Panel.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(4)
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 6
	panel.add_theme_stylebox_override("panel", style)
	return panel

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if _result_waiting:
		if event is InputEventMouseButton and event.pressed:
			_result_confirmed = true
			accept_event()
		return
	if event is InputEventMouseMotion:
		var cell := cell_from_screen(event.position)
		overlay.hover = cell
		overlay.show_hover = _state == "select_move" or _state == "select_target"
		overlay.queue_redraw()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			_on_cancel()
			accept_event()
			return
		if mouse.button_index != MOUSE_BUTTON_LEFT or not mouse.pressed:
			return
		if _state == "select_move" or _state == "select_target":
			var cell := cell_from_screen(mouse.position)
			if cell.x >= 0:
				await _on_board_click(cell)
				accept_event()
		return

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _result_waiting:
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_SPACE or event.keycode == KEY_ESCAPE):
			_result_confirmed = true
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE):
		_on_cancel()
		get_viewport().set_input_as_handled()

func _on_cancel() -> void:
	if _state == "select_target":
		_state = "menu"
		_targets = []
		_pending_skill = {}
		overlay.targets = []
		overlay.reachable = _compute_reachable(active).keys()
		overlay.queue_redraw()
		_open_action_menu(active)
	elif popup_panel.visible:
		_close_popup_panel()
		_open_action_menu(active)
	elif _state == "menu" and not _moved:
		_state = "select_move"
		_reachable = _compute_reachable(active)
		overlay.reachable = _reachable.keys()
		overlay.queue_redraw()
		_build_move_commands(active)

func _fade_to(alpha: float, duration: float) -> void:
	black_fade.visible = true
	var tween := create_tween()
	tween.tween_property(black_fade, "modulate:a", alpha, maxf(0.01, duration))
	await tween.finished
	if alpha <= 0.01:
		black_fade.visible = false

## 调试用时间倍速：战斗期间把 Engine.time_scale 抬到 N（默认 1 = 原速）。
## 只压缩播放时长，不改变回合顺序、伤害、命中与奖励。一局 5 回合的普通战斗原速
## 约 2 分钟，整条主线几十场战斗无法在验收里跑完。
var _debug_speed := 1.0

func _start_speed_scale() -> void:
	if _debug_speed > 1.0:
		Engine.time_scale = _debug_speed

func _end_speed_scale() -> void:
	Engine.time_scale = 1.0

func _delay(seconds: float) -> void:
	var remaining := maxf(0.0, seconds)
	while remaining > 0.0:
		await get_tree().process_frame
		remaining -= get_process_delta_time()

func _play_battle_bgm() -> void:
	# 原版 sub_43CA64 按玩家平均等级挑 23/24/25 号曲目。
	var total := 0
	var count := 0
	for unit in allies:
		total += int(unit.get("level", 1))
		count += 1
	var avg := 1 if count == 0 else int(float(total) / float(count))
	var track := 23
	if avg >= 30:
		track = 25
	elif avg >= 15:
		track = 24
	_battle_bgm = track
	Audio.play_bgm(track, true)

func _restore_scene_bgm() -> void:
	if _battle_bgm < 0:
		return
	_battle_bgm = -1
	var scene_id := GameState.current_scene
	if scene_id >= 0:
		var music := GameState.music_for_scene(scene_id)
		if music >= 0:
			Audio.play_bgm(music, true)
			return
	var fallback := GameData.scene_default_music(scene_id)
	if fallback >= 0:
		Audio.play_bgm(fallback, true)
	else:
		Audio.stop_bgm()

func _cleanup() -> void:
	for unit in units:
		var node: Node = unit.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
	units.clear()
	allies.clear()
	enemies.clear()
	active = {}
	_occupied.clear()
	_reachable.clear()
	_targets.clear()
	_pending_skill = {}
	_pending_item = -1
	if background != null and is_instance_valid(background):
		background.queue_free()
		background = null
	if overlay != null:
		overlay.reachable = []
		overlay.targets = []
		overlay.active_cell = Vector2i(-1, -1)
		overlay.queue_redraw()
	if hud_root != null:
		for child in hud_root.get_children():
			child.queue_free()
	if cmd_root != null:
		for child in cmd_root.get_children():
			child.queue_free()
	if popup_box != null:
		for child in popup_box.get_children():
			child.queue_free()
	popup_panel.visible = false
	result_root.visible = false
	black_fade.visible = false
	# 行动名框在战斗结束路径上不会回到 _open_action_menu，必须显式复位，
	# 否则下一场开局会带着上一场的「移 動」框且信息栏保持收起。
	_show_action_name("")
	_restore_scene_bgm()
	_state = "idle"
	_fleeing = false
	_result_waiting = false
	hint_label.text = ""
	if party_strip != null:
		for child in party_strip.get_children():
			party_strip.remove_child(child)
			child.queue_free()
	if top_label != null:
		top_label.text = ""
	active_name.text = ""
	active_stats.text = ""
	if portrait != null:
		portrait.texture = null
	if name_label != null:
		name_label.text = ""
	if level_value != null:
		level_value.text = ""
	if hp_text != null:
		hp_text.text = ""
	if mp_text != null:
		mp_text.text = ""
