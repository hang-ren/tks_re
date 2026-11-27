extends Node
## 开窗取证：在**真实 BattleScene** 里放几条飘字（走 `_popup` 原链路）与一个单位
## 小名牌，截两张图存进 `docs/ref_frames/battle_text/float_nameplate/`。
##
##   godot --path game res://tests/battle_float_text_shot.tscn
##
## 第一张 `battle_float_text_live.png`：真实战斗画面 + 四种原版调色板的飘字；
## 第二张 `unit_nameplate_font.png`：小名牌的位图字（原版没有这个元素，见
## BattleUnitHud.gd 文件头，这里只展示「已不再是系统矢量字」）。

const BATTLE_SCENE: PackedScene = preload("res://features/battle/BattleScene.tscn")
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")
const HUD_SCENE: PackedScene = preload("res://features/battle/components/BattleUnitHud.tscn")
const FIXED_SEED := 20261112
const OUT_DIR := "res://docs/ref_frames/battle_text/float_nameplate"

var _battle: BattleScene


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var shots := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(shots)
	seed(FIXED_SEED)
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	_battle = BATTLE_SCENE.instantiate()
	add_child(_battle)
	_battle.show()
	_battle._rng.reseed(FIXED_SEED)
	OS.set_environment("SANGUO_BATTLE_COUNT", "18")
	_battle._setup_battle(101)
	OS.unset_environment("SANGUO_BATTLE_COUNT")
	_battle.active = _battle.allies[0]
	_battle._state = "menu"
	_battle._refresh_all_ui()
	for frame in 4:
		await get_tree().process_frame
	# 走真实 `_popup` 链路；颜色取原版 32 色调色板（26 黄绿 / 18 红 / 29 天蓝 / 16 米白）。
	# 竖屏中部的那一串豆兵最适合展示：脚底 y 落在画面下半，头顶留出整块空场。
	# BattleScene 是铺满窗口的 Control（本机 1600x1200），Stage 只做相机平移，所以
	# `_popup` 的坐标也是窗口像素；按视口比例挑画面中下部的单位，保证飘字整条可见。
	# `_popup` 把飘字挂在 hud_root（铺满的 Control，逻辑尺寸 640×480）下，落点是
	# 单位脚底上方 132px。战场比屏幕大，绝大多数单位的脚底在 y>470，所以按
	# 「飘字落点仍在画面内」来挑：foot.y − 132 < hud_root 高度。
	var targets: Array = []
	var vis: Vector2 = _battle.hud_root.size
	for unit in _battle.units:
		var foot: Vector2 = unit["node"].get_global_transform().origin
		if foot.x > 60.0 and foot.x < vis.x - 60.0 and foot.y < vis.y + 132.0:
			targets.append(unit)
			print("[unit] %s foot=(%.1f, %.1f) 飘字 y=%.1f" % [
				unit["name"], foot.x, foot.y, foot.y - 132.0])
	var texts := [["法術反彈", 29], ["指令失敗", 18], ["定身", 26],
		["打點無效", 29], ["+48", 16]]
	for index in mini(targets.size(), texts.size()):
		var line: Array = texts[index]
		_battle._popup(targets[index], String(line[0]),
			BATTLE_FONT.palette(int(line[1])), float(index) * 34.0)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join("battle_float_text_live.png"))
	if image.save_png(path) != OK:
		push_error("保存失败 " + path)
	else:
		print("[shot] ", path)
	# 第二张：小名牌字体（强制打开 Name，仅为展示字体，原版没有这个元素）
	_battle.visible = false
	var canvas := Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(canvas)
	var bg := ColorRect.new()
	bg.color = Color(0.36, 0.30, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(bg)
	var names := ["天翔", "蔣浩藝", "夏侯惇元讓", "豆兵"]
	var y := 40.0
	for name in names:
		var hud: BattleUnitHud = HUD_SCENE.instantiate()
		# tscn 里 z_index=−50（避免盖住单位精灵），这里要它显示在纯色底之上
		hud.z_index = 0
		hud.position = Vector2(80, y)
		canvas.add_child(hud)
		hud.configure({"name": name, "ally": true, "hp": 30, "max_hp": 60,
			"max_mp": 10, "status": 0}, null)
		hud.name_label.visible = true
		hud.refresh({"name": name, "ally": true, "hp": 30, "max_hp": 60,
			"max_mp": 10, "status": 0}, false)
		y += 46.0
	var note := Label.new()
	note.text = "（小名牌是重制版扩展元素，原版战斗没有头顶名牌；此处只展示位图字）"
	note.position = Vector2(80, y + 10)
	BATTLE_FONT.apply(note, &"desc16", BATTLE_FONT.palette(16))
	canvas.add_child(note)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image2 := get_viewport().get_texture().get_image()
	var path2 := ProjectSettings.globalize_path(OUT_DIR.path_join("unit_nameplate_font.png"))
	if image2.save_png(path2) != OK:
		push_error("保存失败 " + path2)
	else:
		print("[shot] ", path2)
	get_tree().quit()


