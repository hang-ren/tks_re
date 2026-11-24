extends Control
## 458020 的零参数分支逐通道减去阴影图，混合方式由场景材质提供。

var _rows := 1
var _has_title := false
var _frames: Array[Texture2D] = []

func _ready() -> void:
	for index in [1, 3, 5, 9]:
		_frames.append(Assets.load_texture("jvg/wm/b008/f%04d.png" % index))

func update_layout(row_count: int, _hover_row: int, has_title: bool) -> void:
	_rows = row_count
	_has_title = has_title
	queue_redraw()

func _draw() -> void:
	if _frames.size() != 4:
		return
	if _has_title:
		draw_texture(_frames[3], Vector2(0, -50))
	draw_texture(_frames[0], Vector2(0, -10))
	for row in _rows:
		draw_texture(_frames[2], Vector2(0, row * 28))
	draw_texture(_frames[1], Vector2(0, _rows * 28))
