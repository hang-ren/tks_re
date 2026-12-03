class_name BattlePartySlot
extends TextureRect
## 439D34 的行动队列，头像使用 Fa 奇数块，框使用 wm 第 9 块。
##
## 队列序号是原版 FONT9696 位图字：439F86 `44E8A8(ctx, x=0x268, y=0x25F6+0xB, surf, "%d", rank)`，
## ctx 为 `44AF7C(ctx, 4, 0x18, 1, 0, 1, 1)`（half=0/wrap=1），所以 ASCII 步进是
## `size/2 = 12`；颜色 439D42 `44B028(0x1F=31)` = 调色板白。
##
## 落点（439D34，绝对坐标）：
##   框     `4544EC(wm, 578, 37i+6)`，当前行动者用带阴影的那一帧（52×37），
##          其余用 42×37。
##   头像   `4544EC(pface, 579, 37i+7)`，35×35。
##   序号   `44E8A8(ctx, 616, 37i+11)` → 笔位 = 框原点 +(38, 5) = 头像原点 +(37, 4)。
##          原版是**笔位直接画字**（44E49C 以 y 为字格顶），没有居中排版，所以
##          Marker 必须是左对齐、宽度正好一个半宽字格(12)，否则字形会被居中推右。
##
## 录像核对（frames_2fps/0655.jpg，t≈327.5s，当前行动者第 1 行）：
##   "1" 的 ink 落在 x_screen 1059..1064 → x_game 618.1..621.2，与
##   「笔位 616 + 字库内 ink 偏移 3」= 619 一致；槽位相对 y 也用同一个 5。

const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")

@onready var _face: TextureRect = $Face
@onready var _marker: Label = $Marker

func configure(face: Texture2D, border: Texture2D, rank: int, _font: Font) -> void:
	texture = border
	size = border.get_size() if border != null else Vector2(42, 37)
	_face.texture = face
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	# font 参数保留为旧接口（系统字体回退），实际绘制走原版位图字。
	# 步进 12 = 原版 half=1 的 ASCII 步进（44B04C 的 `size >> ctx+0x41`）。
	BATTLE_FONT.apply(_marker, &"digit24", BATTLE_FONT.palette(31), 12)
	# 原版 439F86 用 "%d"；10 以上走 439FD8 的 16px 双位排版（队列最多 6 行，
	# 单字位已覆盖，双位仍按原版保留一位字格宽度、由 Label 溢出绘制）。
	_marker.text = str(rank)
	_marker.visible = rank > 0
