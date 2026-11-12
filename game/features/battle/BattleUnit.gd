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
@onready var action_layers: Node2D = $ActionLayers
@onready var action_sprites: Array[Sprite2D] = [
	$ActionLayers/Layer0,
	$ActionLayers/Layer1,
	$ActionLayers/Layer2,
	$ActionLayers/Layer3,
	$ActionLayers/Layer4,
	$ActionLayers/Layer5,
	$ActionLayers/Layer6,
	$ActionLayers/Layer7,
]

var _blend_materials: Dictionary = {}

## 把精灵换成图集中的某一帧。原版战斗帧按 (block, frame) 取 Awt/Awk/Aa。
func set_frame_texture(texture: Texture2D, offset: Vector2 = Vector2.ZERO) -> void:
	if sprite == null:
		return
	sprite.texture = texture
	sprite.position = offset

func set_facing_flip(flip: bool) -> void:
	if sprite != null:
		sprite.flip_h = flip

## 设置一帧 TKAct 的多层绘制结果。BattleScene 负责读取原版数据和纹理，
## 本节点只负责把结果映射到场景中预置的 Sprite2D，避免运行时 Node.new()。
func set_action_visuals(visuals: Array, show_base: bool) -> void:
	if sprite != null:
		sprite.visible = show_base
	for i in action_sprites.size():
		var layer_sprite := action_sprites[i]
		layer_sprite.visible = false
		layer_sprite.texture = null
		layer_sprite.modulate = Color.WHITE
		layer_sprite.position = Vector2.ZERO
		if i >= visuals.size():
			continue
		var visual: Dictionary = visuals[i]
		if visual.is_empty():
			continue
		layer_sprite.texture = visual.get("texture") as Texture2D
		layer_sprite.position = visual.get("position", Vector2.ZERO)
		layer_sprite.modulate = visual.get("modulate", Color.WHITE)
		layer_sprite.flip_h = bool(visual.get("flip_h", false))
		layer_sprite.material = _blend_material(int(visual.get("blend_mode", 0)))
		layer_sprite.visible = layer_sprite.texture != null

func _blend_material(mode: int) -> Material:
	# TKAct 的 2/3 是加法、减法；4 是亮度 alpha，不能误映射为 MUL，
	# 其 alpha 由 BattleScene 按 blend_param 写入 modulate。5 是灰度写入，
	# 用轻量 CanvasItem shader 保留原版的单色特效语义。
	if mode != 2 and mode != 3 and mode != 5:
		return null
	if _blend_materials.has(mode):
		return _blend_materials[mode] as Material
	var material: Material
	match mode:
		2, 3:
			var canvas_material := CanvasItemMaterial.new()
			canvas_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD if mode == 2 else CanvasItemMaterial.BLEND_MODE_SUB
			material = canvas_material
		5:
			var shader := Shader.new()
			shader.code = "shader_type canvas_item;\nvoid fragment() {\n    vec4 tex = texture(TEXTURE, UV);\n    float luminance = dot(tex.rgb, vec3(0.299, 0.587, 0.114));\n    COLOR = vec4(vec3(luminance), tex.a);\n}"
			var shader_material := ShaderMaterial.new()
			shader_material.shader = shader
			material = shader_material
	_blend_materials[mode] = material
	return material

func clear_action_visuals() -> void:
	for layer_sprite in action_sprites:
		layer_sprite.visible = false
		layer_sprite.texture = null
	if sprite != null:
		sprite.visible = true

## HUD（血条/状态图标）挂在单位节点下，随单位一起移动。
func attach_hud(node: Node) -> void:
	if hud == null:
		return
	for child in hud.get_children():
		hud.remove_child(child)
		child.queue_free()
	if node != null:
		hud.add_child(node)
