extends Control
## 4374E4 按百分比用 wm 第 10 块的 3/1/5/10 像素片段拼接资源条。

var percent := 0
var _has_value := false
var _frames: Array[Texture2D] = []

func configure(wm_texture: Callable, magic: bool = false) -> void:
	_frames.clear()
	for index in 5:
		_frames.append(wm_texture.call(10, index + (5 if magic else 0)))

func set_value(current: int, maximum: int) -> void:
	_has_value = current > 0 and maximum > 0
	percent = clampi(int(current * 100.0 / maxi(1, maximum)), 0, 100)
	queue_redraw()

func _draw() -> void:
	if not _has_value or _frames.size() != 5:
		return
	draw_texture(_frames[0], Vector2.ZERO)
	var x := 3
	var remaining := percent - 6
	while remaining > 0:
		var width := 10 if remaining >= 10 else (5 if remaining >= 2 else 1)
		var frame := 4 if width == 10 else (3 if width == 5 else 2)
		draw_texture(_frames[frame], Vector2(x, 0))
		x += width
		remaining -= width
	if percent > 6:
		x += remaining
	draw_texture(_frames[1], Vector2(x, 0))
