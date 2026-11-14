class_name BattleUnitHud
extends Control
## 屏幕空间里的单位状态视图；状态贴图仍按原版 bit 索引选择。

const STATUS_ICON_SCENE: PackedScene = preload("res://features/battle/components/BattleStatusIcon.tscn")
const GOLD := Color(0.95, 0.84, 0.56)
const RED := Color(0.9, 0.45, 0.4)

@onready var name_label: Label = $Name
@onready var fill: ColorRect = $Fill
@onready var background: ColorRect = $Background
@onready var status_row: HBoxContainer = $Status

func configure(unit: Dictionary, font: Font) -> void:
	name_label.text = String(unit["name"])
	var initial_height := name_label.get_combined_minimum_size().y
	name_label.add_theme_font_override("font", font)
	name_label.add_theme_font_size_override("font_size", 10)
	name_label.add_theme_color_override("font_color", GOLD if unit["ally"] else RED)
	name_label.size = Vector2(70, maxf(13, initial_height))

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
