extends Control
## 小游戏场景公共契约。棋盘只向外发状态与完成信号，不访问宿主 UI。

signal status_changed(text: String)
signal finishing
signal completed(result: int)

var title_text := "小 游 戏"
var hint_text := "原版此处为一处小游戏。"
var status_text := "":
	set(value):
		status_text = value
		status_changed.emit(value)
var _failed := false

func initialize() -> void:
	status_text = "按「离开」继续剧情。"

func succeed(result: int = 1) -> void:
	if _failed:
		return
	_failed = true
	finishing.emit()
	status_text = "挑战成功！"
	for child in get_children():
		if child is Button:
			child.disabled = true
	await get_tree().create_timer(0.75).timeout
	completed.emit(result)

func finish(result: int) -> void:
	if _failed:
		return
	_failed = true
	finishing.emit()
	completed.emit(result)

func _mg_texture(lib: String, block: int, frame: int = 0) -> Texture2D:
	var manifest = Assets.load_json("jvg/%s/manifest.json" % lib)
	if manifest == null:
		return null
	var blocks: Array = manifest.get("blocks", [])
	if block < 0 or block >= blocks.size():
		return null
	var frames: Array = blocks[block].get("frames", [])
	if frame < 0 or frame >= frames.size():
		return null
	return Assets.load_texture("jvg/%s/%s" % [lib, String(frames[frame].get("png", ""))])

func _tile_label(tile: Control) -> Label:
	return tile.get_node("Label") as Label

func _tile_hit(tile: Control) -> Button:
	return tile.get_node("Hit") as Button
