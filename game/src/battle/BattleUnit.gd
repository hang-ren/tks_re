class_name BattleUnit
extends Node2D
## 战场上的一名单位：精灵 + 头顶 HUD 的容器场景。
##
## 原来单位是 BattleScene 里 `Node2D.new()` + `Sprite2D.new()` 现搓出来的，
## 数据、节点、精灵三者靠 Dictionary 键名（unit["sprite"] / unit["node"]）互相索引，
## 看不出结构。改成场景后：单位=场景，单位节点自己管自己的精灵与 HUD 位置。
##
## 注意：单位的**战斗数据**仍在 BattleScene 的 unit 字典里（回合时序、AI、技能
## 都按字典跑），本场景只负责「这具身体」——位移、朝向帧、HUD 跟随。

@onready var sprite: Sprite2D = $Sprite
@onready var hud: Node2D = $Hud

## 把精灵换成图集中的某一帧。原版战斗帧按 (block, frame) 取 Awt/Awk/Aa。
func set_frame_texture(texture: Texture2D, offset: Vector2 = Vector2.ZERO) -> void:
	if sprite == null:
		return
	sprite.texture = texture
	sprite.position = offset

func set_facing_flip(flip: bool) -> void:
	if sprite != null:
		sprite.flip_h = flip

## HUD（血条/状态图标）挂在单位节点下，随单位一起移动。
func attach_hud(node: Node) -> void:
	if hud == null:
		return
	for child in hud.get_children():
		hud.remove_child(child)
		child.queue_free()
	if node != null:
		hud.add_child(node)
