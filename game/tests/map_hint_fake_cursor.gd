extends Node
## 悬停提示探针用的假指针：只实现 MapScene 需要的 mouse_position()/set_block()/set_shown()。
## MapScene 只读 game_cursor.mouse_position() 与 .block/.shown，不依赖真实 GameCursor。

var screen := Vector2.ZERO
var block := 1
var shown := true

func mouse_position() -> Vector2:
	return screen

func set_block(new_block: int, _interval: int = 3) -> void:
	if new_block >= 0:
		block = new_block

func set_shown(on: bool) -> void:
	shown = on
