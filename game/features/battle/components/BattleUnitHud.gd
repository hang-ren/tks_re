class_name BattleUnitHud
extends Control
## 屏幕空间里的单位状态视图；状态贴图仍按原版 bit 索引选择。
##
## ── 关于「单位头顶小名牌」的原版核查（2026-11-25）──
## 结论：**原版战斗画面里没有头顶小名牌**（既没有名字，也没有头顶血条）。
##   · 反编译：把「跟随单位坐标」的文本绘制全部找出来只有两处——
##     `FUN_00433a38`（通用飘字，18 帧后消失，见 BattleFloatText.gd 文件头）
##     和 `FUN_00433d44`（伤害数字）。两者都是临时浮字，不是常驻名牌。
##     `FUN_0043844c` 虽然画单位相关文本，但落在固定屏幕坐标 (0x5a,0x0d)=
##     (90,13)、(90,434)、(508,434)，是界面固定行，不跟单位走。
##   · 录像：`Recording_2026_11_23_20_46_56.mp4` 战斗段 t≈325~580s（2fps，
##     255 帧）逐帧扫描战场区域的彩色文字带，没有任何贴近单位头顶的
##     名字/血条；单位头顶只在受到攻击时出现伤害数字与 `MISS`。
## 因此本组件是重制版的扩展元素：Name/Background/Fill 三个节点在
## BattleUnitHud.tscn 里是 `visible = false`（原版无对应绘制，默认不显示），
## 只有状态图标行 `Status` 会显示。本轮把 Name 的字体从 10px 系统字换成
## 原版位图字族（FTYPE2@24 / 超 4 字 @16，与信息栏姓名 4379A2 / 4379D1
## 同一规则），这样即便将来启用这个扩展元素，也不会再出现系统矢量字。

const STATUS_ICON_SCENE: PackedScene = preload("res://features/battle/components/BattleStatusIcon.tscn")
const GOLD := Color(0.95, 0.84, 0.56)
const RED := Color(0.9, 0.45, 0.4)
## 原版姓名 ≤4 字用 FTYPE2@24、>4 字退回 @16（4379A2 / 4379D1 的分支）。
const NAME_MAX_CHARS := 4
const NAME_FAMILY_WIDE: StringName = &"text24"
const NAME_FAMILY_NARROW: StringName = &"text16"
## 名牌宽度沿用 .tscn 的 70px（扩展元素既有布局，原版无依据可对齐）。
const NAME_WIDTH := 70.0

@onready var name_label: Label = $Name
@onready var fill: ColorRect = $Fill
@onready var background: ColorRect = $Background
@onready var status_row: HBoxContainer = $Status


func configure(unit: Dictionary, font: Font) -> void:
	# `font` 参数保留以兼容 BattleScene._create_unit_hud 的调用；实际字形走
	# BattleBitmapFont（缺字由 FontFile 的 fallbacks 回退系统字体）。
	name_label.text = String(unit["name"])
	var family := NAME_FAMILY_WIDE if name_label.text.length() <= NAME_MAX_CHARS \
		else NAME_FAMILY_NARROW
	BattleBitmapFont.apply(name_label, family, GOLD if unit["ally"] else RED)
	var line_height := int(BattleBitmapFont.FAMILIES[family]["size"])
	name_label.size = Vector2(NAME_WIDTH, float(line_height) + 2.0)


func refresh(unit: Dictionary, is_active: bool) -> void:
	var ratio := clampf(float(unit["hp"]) / maxf(1.0, float(unit["max_hp"])), 0.0, 1.0)
	fill.size = Vector2(42.0 * ratio, 3)
	fill.color = Color(0.35, 0.78, 0.4, 0.95) if ratio > 0.5 else (Color(0.9, 0.78, 0.32, 0.95) if ratio > 0.22 else Color(0.88, 0.32, 0.28, 0.95))
	name_label.add_theme_color_override("font_color", Color(1, 0.95, 0.7) if is_active else (GOLD if unit["ally"] else RED))
	_refresh_statuses(int(unit.get("status", 0)))


func _refresh_statuses(bits: int) -> void:
	var want: Array = []
	for bit in 32:
		if bits & (1 << bit) != 0:
			want.append(bit)
			if want.size() >= 8:
				break
	if status_row.get_child_count() != want.size():
		for child in status_row.get_children():
			child.queue_free()
		for bit in want:
			var icon: TextureRect = STATUS_ICON_SCENE.instantiate()
			icon.texture = GameData.status_icon_texture(int(bit))
			icon.tooltip_text = BattleRules.status_label(1 << int(bit))
			status_row.add_child(icon)
