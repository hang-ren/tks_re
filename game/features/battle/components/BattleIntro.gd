class_name BattleIntro
extends Control
## 原版 wm.JVG 块11 的「战斗开始」标题：4 个字，每个字都是**两层**——
## 投影帧（奇数字帧）+ 彩色帧（偶数字帧）。
## 原版把投影帧按固定偏移叠在彩色帧下面，所以只画一帧（旧实现画 f7＝「始」的
## 投影帧）时既不是完整四字，也只剩一个孤立投影。
##
## 投影偏移实测（不是猜）：对 wm 块 11/12/13 全部 8 组「彩色/投影」帧做
## alpha 质心与最小二乘拟合，把投影帧原点放在彩色帧原点 (-6,-6) 处时，
## 投影内容相对彩色字稳定落在右下：
##   块11 战 (+10.6,+6.9) 斗 (+7.4,+7.5) 开 (+7.3,+9.8) 始 (+8.8,+6.0)
##   块12 获 (+7.6,+13.4) 胜 (+6.4,+18.2)
##   块13 战 (+12.6,+17.5) 败 (+17.5,+23.6)
## 即 (-6,-6) 是三个块通用的一条规则，偏移量在 6~18px 之间随字的笔画疏密变化，
## 变化来源是原版帧本身不是等距扩边（块11 +12/+12，块12 +10/+19，块13 +14/+18）。
##
## 布局：四字横向居中，字距 0（彩色帧 bbox 相接），总宽 = 4 个彩色帧宽之和。
## 说明：docs/ref_frames 里没有现成的「战斗开始」录屏帧（intro_sheet.jpg 是菜单与
## 大地图，tail_* / result_577 是「战败」幕帘，scan/ 244 帧里也没有开战标题），
## 因此字距按彩色帧 bbox 相接取值——这是「无原版现成帧时」的明确近似，
## 不是对原版的断言。「战败」幕帘的原版实拍已用于校验**叠放规则**；结算标题
## （wm 块12/13）的最终落点已由 43BFE8 反汇编定死：x=134/372、y=159，
## 投影帧与彩色帧**同原点**（见 BattleResultPanel 顶部常量）。
##
## 节点结构：8 个 TextureRect（4 字 × 投影/彩色）在 .tscn 里预置，
## 脚本只负责赋贴图与摆位（工程守卫 tests/scene_architecture_check.gd 禁止脚本 new 节点）。

## 投影帧原点相对彩色帧原点的偏移。见上文的实测表。
const SHADOW_OFFSET := Vector2(-6, -6)
## 预置节点最多支持的字数（.tscn 里配了 4 组）。
const MAX_GLYPHS := 4


## glyphs: Array[Dictionary]，每项 {"color": Texture2D, "shadow": Texture2D}，
## 按「战、斗、开、始」的阅读顺序传入。shadow 可为 null（只画彩色帧）。
func play(glyphs: Array) -> void:
	var entries: Array = []
	for entry in glyphs:
		if entries.size() >= MAX_GLYPHS:
			break
		var color: Texture2D = entry.get("color")
		if color == null:
			continue
		entries.append({"color": color, "shadow": entry.get("shadow")})
	_clear()
	if entries.is_empty():
		hide()
		return
	var total := 0
	var max_h := 0
	for item in entries:
		var color: Texture2D = item["color"]
		total += color.get_width()
		max_h = maxi(max_h, color.get_height())
	# 横向居中：640 宽画面、字距 0（彩色帧 bbox 相接）。
	var x := roundf(320.0 - total * 0.5)
	for index in MAX_GLYPHS:
		var shadow_rect: TextureRect = get_node("Glyphs/G%dShadow" % index)
		var color_rect: TextureRect = get_node("Glyphs/G%dColor" % index)
		if index >= entries.size():
			shadow_rect.visible = false
			color_rect.visible = false
			continue
		var color: Texture2D = entries[index]["color"]
		var shadow: Texture2D = entries[index]["shadow"]
		# 底边对齐（各字彩色帧高 75~76，差 1px），保证四字落在同一条基线上。
		var base_y := max_h - color.get_height()
		if shadow != null:
			shadow_rect.texture = shadow
			shadow_rect.size = Vector2(shadow.get_width(), shadow.get_height())
			shadow_rect.position = Vector2(x + SHADOW_OFFSET.x, base_y + SHADOW_OFFSET.y)
			shadow_rect.visible = true
		else:
			shadow_rect.visible = false
		color_rect.texture = color
		color_rect.size = Vector2(color.get_width(), color.get_height())
		color_rect.position = Vector2(x, base_y)
		color_rect.visible = true
		x += color.get_width()
	modulate.a = 0.0
	show()
	var tween := create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.18)
	var remaining := 0.8
	while remaining > 0.0:
		await get_tree().process_frame
		remaining -= get_process_delta_time()
	tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.22)
	await tween.finished
	hide()

func _clear() -> void:
	for index in MAX_GLYPHS:
		var shadow_rect: TextureRect = get_node("Glyphs/G%dShadow" % index)
		var color_rect: TextureRect = get_node("Glyphs/G%dColor" % index)
		shadow_rect.visible = false
		color_rect.visible = false
		shadow_rect.texture = null
		color_rect.texture = null
