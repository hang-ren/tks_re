class_name MapAmbient
extends CanvasLayer
## 地图常驻的环境微粒；结构与固定参数由 MapAmbient.tscn 持有。

@onready var particles: CPUParticles2D = $Particles
var _configured := false

func configure(outdoor: bool) -> void:
	particles.emitting = false
	particles.amount = 30 if outdoor else 12
	particles.color = Color(1.0, 0.88, 0.6, 0.4 if outdoor else 0.18)
	particles.texture = _dot_texture()
	# 首次挂载已由粒子构造取得随机种子；重入才重启，保持旧重建粒子的消费次数。
	if _configured:
		particles.restart()
	particles.emitting = true
	_configured = true

func _dot_texture() -> Texture2D:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var dx := float(x) - 3.5
			var dy := float(y) - 3.5
			var alpha := clampf(1.0 - sqrt(dx * dx + dy * dy) / 4.0, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, alpha * alpha))
	return ImageTexture.create_from_image(image)
