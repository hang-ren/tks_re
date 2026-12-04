class_name GameMenuSprites
extends RefCounted
## 原版 Mu 图集索引；页面共享资源缓存，不改变帧选择和偏移。

var _mu_meta: Array = []
var background: Texture2D
var save_background: Texture2D
var handpainted: HandpaintedUI

const PAINTED_FRAME_PATHS := {
	130: "ui/icons/mu_frame_130_painted.png",
}
## 装备栏四格：62=武、64=防、66=飾（第三/第四格共用飾品）。
const HD_FRAME_PATHS := {
	58: "hd/skills/type0_silver.webp",
	59: "hd/skills/type1_blue.webp",
	60: "hd/skills/type2_gold.webp",
	61: "hd/skills/type3_green.webp",
	62: "hd/equipment/weapon.webp",
	64: "hd/equipment/armor.webp",
	66: "hd/equipment/accessory.webp",
}
## 队伍子页签与解散按钮的 8× 重建文字；逻辑尺寸仍由原版 manifest 决定。
const HD_TEXT_FRAME_PATHS := {
	50: "hd/menu_text/party_team.webp",
	51: "hd/menu_text/party_notes.webp",
	52: "hd/menu_text/party_feats.webp",
	53: "hd/menu_text/party_history.webp",
	54: "hd/menu_text/dismiss.webp",
}

func load_sprites() -> void:
	handpainted = HandpaintedUI.new()
	var manifest = Assets.load_json("jvg/Mu/manifest.json")
	if manifest != null:
		for block in manifest.get("blocks", []):
			for frame in block.get("frames", []):
				_mu_meta.append(frame)
	background = Assets.load_texture("gxp/mb_painted.png")
	save_background = Assets.load_texture("gxp/save.png")

func frame_texture(frame: int) -> Texture2D:
	if frame < 0 or frame >= _mu_meta.size():
		return null
	if HD_FRAME_PATHS.has(frame):
		return Assets.load_texture(HD_FRAME_PATHS[frame])
	if PAINTED_FRAME_PATHS.has(frame):
		return Assets.load_texture(PAINTED_FRAME_PATHS[frame])
	return GameData.mu_frame_texture(frame)

func text_frame_texture(frame: int) -> Texture2D:
	if not HD_TEXT_FRAME_PATHS.has(frame):
		return null
	return Assets.load_texture(HD_TEXT_FRAME_PATHS[frame])

func frame_size(frame: int) -> Vector2:
	if frame < 0 or frame >= _mu_meta.size():
		return Vector2.ZERO
	var meta: Dictionary = _mu_meta[frame]
	return Vector2(int(meta.get("w", 0)), int(meta.get("h", 0)))

func frame_offset(frame: int) -> Vector2:
	if frame < 0 or frame >= _mu_meta.size():
		return Vector2.ZERO
	return Vector2(int(_mu_meta[frame].get("x_off", 0)), int(_mu_meta[frame].get("y_off", 0)))
