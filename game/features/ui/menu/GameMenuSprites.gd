class_name GameMenuSprites
extends RefCounted
## 原版 Mu 图集索引；页面共享资源缓存，不改变帧选择和偏移。

var _mu_paths: Array = []
var _mu_meta: Array = []
var background: Texture2D
var save_background: Texture2D

const PAINTED_FRAME_PATHS := {
	130: "ui/icons/mu_frame_130_painted.png",
}

func load_sprites() -> void:
	var manifest = Assets.load_json("jvg/Mu/manifest.json")
	if manifest != null:
		for block in manifest.get("blocks", []):
			for frame in block.get("frames", []):
				_mu_paths.append(String(frame.get("png", "")))
				_mu_meta.append(frame)
	background = Assets.load_texture("gxp/mb_painted.png")
	save_background = Assets.load_texture("gxp/save.png")

func frame_texture(frame: int) -> Texture2D:
	if frame < 0 or frame >= _mu_paths.size():
		return null
	if PAINTED_FRAME_PATHS.has(frame):
		return Assets.load_texture(PAINTED_FRAME_PATHS[frame])
	return Assets.load_texture("jvg/Mu/" + String(_mu_paths[frame]))

func frame_offset(frame: int) -> Vector2:
	if frame < 0 or frame >= _mu_meta.size():
		return Vector2.ZERO
	return Vector2(int(_mu_meta[frame].get("x_off", 0)), int(_mu_meta[frame].get("y_off", 0)))
