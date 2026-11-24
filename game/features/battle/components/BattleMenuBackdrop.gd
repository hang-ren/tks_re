extends Control
## 4393A8/439750 使用 wm 第 8 块拼接菜单，行区域上方保留 10 像素顶边。

var rows := 1
var selected_row := -1
var title_visible := false
var draw_rows := true
var _frames: Array[Texture2D] = []
@onready var _shadow: Control = $Shadow

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in 10:
		_frames.append(Assets.load_texture("jvg/wm/b008/f%04d.png" % index))

func update_layout(row_count: int, hover_row: int = -1, has_title: bool = false) -> void:
	rows = row_count
	selected_row = hover_row
	title_visible = has_title
	if _shadow != null:
		_shadow.update_layout(row_count, hover_row, has_title)
	queue_redraw()

func _draw() -> void:
	if _frames.size() != 10:
		return
	if title_visible:
		draw_texture(_frames[8], Vector2(0, -50), Color(1, 1, 1, 22.0 / 32.0))
	draw_texture(_frames[0], Vector2(0, -10), Color(1, 1, 1, 22.0 / 32.0))
	if draw_rows:
		for row in rows:
			draw_texture(_frames[6 if row == selected_row else 4],
				Vector2(0, row * 28), Color(1, 1, 1, 22.0 / 32.0))
	draw_texture(_frames[2], Vector2(0, rows * 28), Color(1, 1, 1, 22.0 / 32.0))
