class_name GameMenuPortraitLayer
extends Control
## 菜单头像单独一层绘制，避免为了 4× 头像把整张像素菜单切到线性过滤。

var _entries: Array[Dictionary] = []

func clear_entries() -> void:
	_entries.clear()
	queue_redraw()

func add_entry(texture: Texture2D, rect: Rect2,
		modulate: Color = Color.WHITE) -> void:
	if texture == null:
		return
	_entries.append({"texture": texture, "rect": rect, "modulate": modulate})
	queue_redraw()

func _draw() -> void:
	for entry in _entries:
		draw_texture_rect(entry["texture"], entry["rect"], false, entry["modulate"])
