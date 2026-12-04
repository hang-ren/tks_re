class_name BattleHudSkin
extends Control
## First-stage hand-painted battle HUD layer.
##
## The old BattleHud nodes remain authoritative for data, geometry and input.
## This layer supplies paper, bars, queue backing and the hovered-target note;
## their original textures stay assigned so existing regression probes keep
## checking the same data contract.

const TEXTURES := {
	"actor_panel": preload("res://art/ui/battle_handpainted/actor_panel.png"),
	"hp_bg": preload("res://art/ui/battle_handpainted/hp_bg.png"),
	"hp_fill": preload("res://art/ui/battle_handpainted/hp_fill.png"),
	"mp_bg": preload("res://art/ui/battle_handpainted/mp_bg.png"),
	"mp_fill": preload("res://art/ui/battle_handpainted/mp_fill.png"),
	"brush_divider": preload("res://art/ui/battle_handpainted/brush_divider.png"),
	"seal_current": preload("res://art/ui/battle_handpainted/seal_current.png"),
	"seal_order": preload("res://art/ui/battle_handpainted/seal_order.png"),
	"target_note": preload("res://art/ui/battle_handpainted/target_note.png"),
	"target_portrait": preload("res://art/ui/battle_handpainted/target_portrait.png"),
	"target_hp_bg": preload("res://art/ui/battle_handpainted/target_hp_bg.png"),
	"target_hp_fill": preload("res://art/ui/battle_handpainted/target_hp_fill.png"),
	"seal_enemy": preload("res://art/ui/battle_handpainted/seal_enemy.png"),
	"command_board": preload("res://art/ui/battle_handpainted/command_board.png"),
	"order_scroll": preload("res://art/ui/battle_handpainted/order_scroll.png"),
	"brush_timeline": preload("res://art/ui/battle_handpainted/brush_timeline.png"),
	"seal_round": preload("res://art/ui/battle_handpainted/seal_round.png"),
}

var hud: Node
var _painted := HandpaintedUI.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud = get_parent()
	queue_redraw()

func _draw() -> void:
	if hud == null:
		return
	var actor: Dictionary = hud.get("_actor_unit")
	if not actor.is_empty():
		_draw_info_panel(actor)
	var party_strip: Control = hud.get("party_strip")
	if party_strip != null and party_strip.get_child_count() > 0:
		_draw_order_scroll(party_strip)
	var hovered: Dictionary = hud.get("selection_hovered")
	if not hovered.is_empty():
		_draw_target_note(hovered)
	var action_frame: TextureRect = hud.get("action_frame")
	if action_frame != null and action_frame.visible:
		_draw_action_note()

func _draw_info_panel(unit: Dictionary) -> void:
	draw_texture_rect(TEXTURES["actor_panel"], Rect2(6, 6, 156, 78),
		false, Color(1, 1, 1, 0.97))
	draw_asset("seal_current", Rect2(136, 7, 20, 20), 0.9)
	var actor_portrait: Texture2D
	var portrait_callable: Callable = hud.get("_portrait_texture")
	if portrait_callable.is_valid():
		actor_portrait = portrait_callable.call(int(unit.get("portrait", -1)))
	if actor_portrait == null:
		var portrait_node: TextureRect = hud.get("portrait")
		if portrait_node != null:
			actor_portrait = portrait_node.texture
	if actor_portrait != null:
		draw_texture_rect(actor_portrait, Rect2(12, 13, 52, 52), false)
	draw_rect(Rect2(12, 13, 52, 52), HandpaintedUI.INK_SOFT, false, 1.0)
	_painted.draw_text(self, String(unit.get("name", "")), Vector2(72, 30),
		14, HandpaintedUI.INK, "heading", true)
	_painted.draw_text(self, "等级 %d" % int(unit.get("level", 1)),
		Vector2(72, 43), 8, HandpaintedUI.INK_SOFT, "body")
	var hp_percent := clampf(float(int(unit.get("hp", 0)))
		/ float(maxi(1, int(unit.get("max_hp", 1)))), 0.0, 1.0)
	var mp_percent := clampf(float(int(unit.get("mp", 0)))
		/ float(maxi(1, int(unit.get("max_mp", 1)))), 0.0, 1.0)
	_draw_meter(Rect2(72, 49, 76, 9), hp_percent, "hp_bg", "hp_fill")
	_draw_meter(Rect2(72, 64, 76, 9), mp_percent, "mp_bg", "mp_fill")
	_painted.draw_text(self, "%d/%d" % [int(unit.get("hp", 0)),
		int(unit.get("max_hp", 1))], Vector2(73, 57), 7,
		Color("#F0E2C6"), "number")
	_painted.draw_text(self, "%d/%d" % [int(unit.get("mp", 0)),
		int(unit.get("max_mp", 1))], Vector2(73, 72), 7,
		Color("#F0E2C6"), "number")

func _draw_order_scroll(party_strip: Control) -> void:
	draw_texture_rect(TEXTURES["order_scroll"], Rect2(162, 6, 471, 52),
		false, Color(1, 1, 1, 0.97))
	draw_texture_rect(TEXTURES["brush_timeline"], Rect2(270, 27, 330, 5),
		false, Color(1, 1, 1, 0.55))
	_painted.draw_text(self, "行 动", Vector2(188, 25), 9,
		HandpaintedUI.INK, "title")
	_painted.draw_text(self, "次 序", Vector2(188, 39), 9,
		HandpaintedUI.INK, "title")
	draw_asset("seal_order", Rect2(232, 13, 20, 20), 0.9)
	draw_asset("seal_round", Rect2(608, 12, 20, 20), 0.8)
	var slots := party_strip.get_children()
	for index in mini(slots.size(), 6):
		var slot: Node = slots[index]
		var face_node: TextureRect = slot.get_node_or_null("Face")
		var marker: Label = slot.get_node_or_null("Marker")
		var selected := marker != null and marker.visible
		var center := Vector2(278.0 + 55.0 * index, 28.0)
		var radius := 17.0 if selected else 13.5
		draw_circle(center, radius + 2.5, Color("#EAD9B5"))
		if face_node != null and face_node.texture != null:
			draw_texture_rect(face_node.texture,
				Rect2(center - Vector2.ONE * radius,
					Vector2.ONE * radius * 2.0), false)
		draw_arc(center, radius + 1.0, 0.0, TAU, 24,
			Color("#9D3D2F") if selected else Color("#4A3928"), 1.5)
		_painted.draw_text(self, "%02d" % (index + 1),
			Vector2(center.x - 6, 54), 7,
			HandpaintedUI.CINNABAR if selected
				else HandpaintedUI.INK_SOFT, "number")

func _draw_action_note() -> void:
	var label: Label = hud.get("action_label")
	if label == null or label.text.strip_edges().is_empty():
		return
	var rect := Rect2(8, 424, 152, 42)
	draw_texture_rect(TEXTURES["command_board"], rect, false,
		Color(1, 1, 1, 0.97))
	draw_asset("seal_current", Rect2(14, 433, 18, 18), 0.9)
	_draw_painted_centered(label.text, rect.position + Vector2(82, 20),
		15, HandpaintedUI.GOLD_BRIGHT, "heading")
	draw_asset("brush_divider", Rect2(24, 456, 120, 3), 0.52)

func _draw_target_note(unit: Dictionary) -> void:
	var note := Rect2(470, 250, 124, 70)
	draw_texture_rect(TEXTURES["target_note"], note, false)
	var portrait_id := int(unit.get("portrait", -1))
	var portrait := GameData.portrait_texture(portrait_id,
		GameData.PORTRAIT_FA_SMALL)
	if portrait != null:
		draw_texture_rect(portrait, Rect2(478, 258, 24, 24), false)
	else:
		draw_texture_rect(TEXTURES["target_portrait"],
			Rect2(478, 258, 24, 24), false)
	draw_asset("seal_enemy", Rect2(599, 249, 18, 18), 0.9)
	_painted.draw_text(self, String(unit.get("name", "敌")), Vector2(508, 270),
		11, HandpaintedUI.INK, "heading")
	_painted.draw_text(self, "等级 %d" % int(unit.get("level", 1)),
		Vector2(508, 282), 8, HandpaintedUI.INK_SOFT, "body")
	var hp := int(unit.get("hp", 0))
	var max_hp := maxi(1, int(unit.get("max_hp", 1)))
	_painted.draw_text(self, "%d/%d" % [hp, max_hp], Vector2(508, 294), 8,
		HandpaintedUI.CINNABAR, "number")
	draw_asset("target_hp_bg", Rect2(508, 299, 76, 5), 0.92)
	var ratio := clampf(float(hp) / float(max_hp), 0.0, 1.0)
	draw_texture_rect_region(TEXTURES["target_hp_fill"],
		Rect2(508, 299, 76.0 * ratio, 5),
		Rect2(0, 0, 154.0 * ratio, 12))
	if unit.has("status"):
		var status_names: Array[String] = []
		for slot in unit.get("status_slots", []):
			var bit := int(slot)
			if bit >= 0 and bit < BattleRules.STATUS_NAMES.size():
				status_names.append(BattleRules.STATUS_NAMES[bit])
			if status_names.size() >= 3:
				break
		if not status_names.is_empty():
			_painted.draw_text(self, " · ".join(status_names),
				Vector2(508, 313), 7, HandpaintedUI.CINNABAR, "body")
		else:
			_painted.draw_text(self, "物抗 %d%% · 法防 %d" % [
				int(unit.get("physical_resist", 0)),
				int(unit.get("magic_def", 0))],
				Vector2(508, 313), 7, HandpaintedUI.INK_SOFT, "body")

func _draw_meter(rect: Rect2, ratio: float,
		bg_name: String, fill_name: String) -> void:
	draw_texture_rect(TEXTURES[bg_name], rect, false, Color(1, 1, 1, 0.9))
	if ratio > 0.0:
		var fill_width := rect.size.x * ratio
		draw_texture_rect_region(TEXTURES[fill_name],
			Rect2(rect.position, Vector2(fill_width, rect.size.y)),
			Rect2(0, 0, TEXTURES[fill_name].get_width() * ratio,
				TEXTURES[fill_name].get_height()))

func _percent(node: Node) -> float:
	if node == null:
		return 0.0
	return clampf(float(node.get("percent")) / 100.0, 0.0, 1.0)

func draw_asset(asset_name: String, rect: Rect2, alpha: float = 1.0) -> void:
	draw_texture_rect(TEXTURES[asset_name], rect, false,
		Color(1, 1, 1, alpha))

func _draw_painted_centered(text_value: String, center: Vector2,
		size: int, color: Color, role: String) -> void:
	var font := _painted.font(role)
	if font == null:
		return
	var width := font.get_string_size(text_value, HORIZONTAL_ALIGNMENT_LEFT,
		-1, size).x
	_painted.draw_text(self, text_value,
		Vector2(center.x - width * 0.5, center.y + size * 0.35),
		size, color, role)
