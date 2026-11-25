extends Control
## 458020 / 458130 的减色阴影层：把 wm 第 8 块的奇数帧（f1/f3/f5/f9）按原版位置
## 叠在同名底帧的**同一原点**上，逐通道做 `max(0, dst - src)`。
## 场景里由 `CanvasItemMaterial.blend_mode = 2`(Sub) 提供混合；帧本身不自带 alpha，
## 所以减色强度与 458130 的 5/6 位饱和减法一致。
##
## 原版的绘制顺序是「底帧 → 同名阴影」（4393A8/439750 每个元素之后立刻调 458020），
## 这里把整层放在 Backdrop 之前一次性画完，两者像素等价：各阴影帧的非透明区
## 只落在对应底帧的外侧（f1/f5 只占 x≥136 的右条，f3/f9 的底带从底帧下沿之后
## 才开始），帧与帧之间没有互相覆盖的区域。

## 复用底板的几何常量，避免两处偏移各写一份而漂移。
const BACKDROP := preload("res://features/battle/components/BattleMenuBackdrop.gd")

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
	# _frames = [f1 顶边阴影, f3 底边阴影, f5 行阴影, f9 标题阴影]
	if _has_title:
		draw_texture(_frames[3], Vector2(0, BACKDROP.TITLE_OFFSET))
	draw_texture(_frames[0], Vector2(0, BACKDROP.TOP_EDGE_OFFSET))
	# 439750：每一行（含悬停行）都画一次 f5 行阴影。
	for row in _rows:
		draw_texture(_frames[2], Vector2(0, row * BACKDROP.ROW_HEIGHT))
	draw_texture(_frames[1], Vector2(0, _rows * BACKDROP.ROW_HEIGHT))
