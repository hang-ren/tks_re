extends Node
## 战斗信息栏右上「装备技能行」+ Hp/Mp 数字颜色的原版还原探针。
##
## 原版依据（`game_restored.exe` 反编译，缓存见
## `game/docs/evidence/original_tks_rea/corpus/game_restored/functions/`）：
##
## * `00437664` 是 HUD 主绘制。`&DAT_009df761[unit] == 'd'`（己方）分支在
##   `0x437D14` 设 FTYPE1@24 + `44B028(0x10)` 米白，然后在 `0x437D3C..0x437DF1`
##   循环 4 次（`local_6 = 2..5`）：
##       `x = DAT_009e0914 + 0x118 + 157*(i/4)`、`y = DAT_009e0916 + 0xC + 32*(i&1)`，
##   槽值 `&DAT_009d7122 + 2*k`（= 单位基址 +0xA8..+0xAE）为 -1 就跳过，
##   否则取 `TKSkill[id].skill_text_id` → `004067E8` 拿原文 → `0044E49C` 直画。
##   `DAT_009e0914/0916` 稳态是 (6,6)，即 4 条落点 (286,18)/(286,50)/(443,18)/(443,50)。
## * 这 4 个槽就是 `0042234C` 逐条交给 `00422BBC` 结算百分比加成的「装备技能槽」。
## * Hp/Mp 数字：`0x437B1E`/`0x437B77` 先用 `004374E4` 画血条填充，
##   `0x437C21`/`0x437C84` 才 `44E8A8("%4d/%4d")` 画数字，调色板 `0x1F` = 纯白
##   （`00451FA0` 的表：31 = (255,255,255)）。数字后画 → 白字压在填充之上。
##
## 运行（无头）：
##   godot --headless --path game tests/battle_hud_effects_probe.tscn
## 开窗并留截图：
##   SANGUO_EFFECT_SHOTS=<dir> godot --path game tests/battle_hud_effects_probe.tscn

const MAIN := preload("res://app/main/Main.tscn")
const BITMAP_FONT := preload("res://features/ui/BattleBitmapFont.gd")

## 录像 `Recording_2026_11_23_20_46_56.mp4` t≈330s 那一帧的 4 条：
## 內力＋20％ / 內力＋40％ / 速度＋20％ / 回氣２（TKSkill 255 / 256 / 271 / 342）。
const VIDEO_EFFECT_SKILLS := [255, 256, 271, 342]
## 原版 4 条的落点：信息栏内偏移（= 绝对坐标 − (6,6)）。
const EXPECTED_OFFSETS := [
	Vector2(280, 12), Vector2(280, 44), Vector2(437, 12), Vector2(437, 44),
]
## 原版 Hp 143/143、Mp 136/136、Lv22（与对照图同态）。
const VIDEO_STATS := {"hp": 143, "max_hp": 143, "mp": 136, "max_mp": 136, "level": 22}

var _checks := 0
var _errors := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		# 允许 `godot_run_headless` 直接起本探针（它不传环境变量）：
		# 默认落到临时目录，绝不碰真实存档。
		save_root = "/tmp/sanguo_hud_effects_probe/%d" % Time.get_ticks_usec()
		OS.set_environment("SANGUO_SAVE_ROOT", save_root)
		GameState.save_root = save_root
		DirAccess.make_dir_recursive_absolute(save_root)
	if save_root.contains("/full_story_20261117/"):
		push_error("battle_hud_effects_probe requires isolated saves")
		get_tree().quit(2)
		return
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	var main := MAIN.instantiate()
	add_child(main)
	for frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	var battle: BattleScene = main.battle_ui
	_check(battle._setup_battle(9), "real Main loads battle 9")
	battle.show()
	battle.set_process(false)
	battle.black_fade.hide()
	battle.active = battle.allies[0]
	battle._state = "menu"
	var hud: BattleHud = battle.battle_hud

	# ---- 1. 数据源：装备技能槽 = skill_slots[2..5]（WarPC[84..87]）----
	var character: Dictionary = battle.allies[0]["character"]
	var slots: Array = character.get("skill_slots", [])
	var derived := BattleRules.effect_skills(battle.allies[0])
	_check(derived.size() == 4, "effect_skills always reports the original 4 slots")
	var matches := true
	for index in 4:
		var want := -1
		if index + 2 < slots.size():
			want = int(slots[index + 2])
		if int(derived[index]) != want:
			matches = false
	_check(matches, "effect_skills reads WarPC[84..87] = skill_slots[2..5]")
	var padded := BattleRules.effect_skills({"effect_skills": [255, 256, 271, 342, 999]})
	_check(padded.size() == 4 and int(padded[3]) == 342,
		"effect_skills truncates to the original 4 slots")
	_check(BattleRules.effect_skills({}) == [-1, -1, -1, -1],
		"unit without data reports four empty slots")

	# ---- 2. 几何 / 字族 / 颜色：与 437D3C..437DF1 的常量逐项对齐 ----
	var unit: Dictionary = battle.allies[0].duplicate(true)
	unit["battle_faction"] = 100
	unit["name"] = "蒋浩艺"
	unit.merge(VIDEO_STATS, true)
	unit["effect_skills"] = VIDEO_EFFECT_SKILLS.duplicate()
	hud.refresh_active(unit)
	var panel: Control = hud.get_node("InfoPanel")
	_check(panel.position == Vector2(6, 6), "info panel origin is (6,6) like DAT_009E0914/0916")
	var expected_text := ["内力＋20％", "内力＋40％", "速度＋20％", " 回气  ２"]
	for index in 4:
		var label: Label = hud._effect_labels[index]
		_check(label.get_parent() == panel, "effect label %d pre-placed inside InfoPanel" % index)
		_check(label.position == EXPECTED_OFFSETS[index],
			"effect %d offset (%d,%d) = 0x118/0x1B5 + 157*(i/4), 0xC + 32*(i&1)" % [
				index, int(EXPECTED_OFFSETS[index].x), int(EXPECTED_OFFSETS[index].y)])
		_check(label.text == expected_text[index],
			"effect %d keeps raw original text '%s'" % [index, label.text])
		_check(label.get_theme_font("font") == BITMAP_FONT.font(&"attr24"),
			"effect %d uses FONT9696 FTYPE1@24 (437D14)" % index)
		_check(label.get_theme_font_size("font_size") == 24, "effect %d font size 24" % index)
		_check(label.get_theme_color("font_color").to_rgba32() == 0xf7f3deff,
			"effect %d palette 16 = (247,243,222)" % index)

	# ---- 3. 字集：简体文本必须落到繁体字形（原版 TKT 原文是 Big5 繁体）----
	var metrics: Dictionary = BITMAP_FONT.metrics(&"attr24")
	var glyphs: Dictionary = metrics.get("glyphs", {})
	var atlas_path := String(BITMAP_FONT.FAMILIES[&"attr24"]["base"]) + ".png"
	var atlas_image := Image.load_from_file(ProjectSettings.globalize_path(atlas_path))
	for pair: Array in [["内", "內"], ["气", "氣"], ["回", "回"], ["＋", "＋"], ["％", "％"], ["２", "２"]]:
		var simple := String(pair[0])
		var traditional := String(pair[1])
		if not glyphs.has(traditional) or not glyphs.has(simple):
			_check(false, "atlas has glyph for %s/%s" % [simple, traditional])
		elif simple == traditional:
			_check(true, "atlas has original glyph %s" % traditional)
		else:
			# 图集为每个字单独一格，所以要按像素比：简体字必须与繁体字同形。
			_check(_same_glyph_pixels(atlas_image, glyphs[simple], glyphs[traditional]),
				"simplified %s renders the traditional %s glyph" % [simple, traditional])

	# ---- 4. 隐藏条件：只有己方单位画、空槽不画 ----
	unit["effect_skills"] = [255, -1, 271, -1]
	hud.refresh_active(unit)
	_check(hud._effect_labels[0].text == "内力＋20％" and hud._effect_labels[1].text == ""
		and hud._effect_labels[2].text == "速度＋20％" and hud._effect_labels[3].text == "",
		"empty slots draw nothing (437D62 CMP WORD,-1)")
	var enemy: Dictionary = unit.duplicate(true)
	enemy["battle_faction"] = 0
	hud.refresh_active(enemy)
	_check(hud._effect_labels.all(func(label: Label) -> bool: return label.text == ""),
		"enemy units never draw the effect row (only the 'd' branch)")
	hud.intelligence_flags = 7
	hud.refresh_active(enemy.duplicate(true))
	_check(hud._effect_labels.all(func(label: Label) -> bool: return label.text == ""),
		"intelligence flags do not reveal it (DAT_0095294E not read in that branch)")
	hud.intelligence_flags = 0
	hud.clear()
	_check(hud._effect_labels.all(func(label: Label) -> bool: return label.text == ""),
		"clear() empties the effect row")

	# ---- 5. Hp/Mp 数字：调色板 31 纯白（血条先填、数字后画）----
	_check(hud.hp_text.get_theme_color("font_color").to_rgba32() == 0xffffffff
		and hud.mp_text.get_theme_color("font_color").to_rgba32() == 0xffffffff,
		"Hp/Mp digits use palette 31 white (437B9E, drawn after the 4374E4 fill)")
	_check(hud.hp_text.get_theme_font("font") == BITMAP_FONT.font(&"digit16"),
		"Hp/Mp digits still FTYPE4@16 half width")

	# ---- 6. 截图 ----
	var shots := OS.get_environment("SANGUO_EFFECT_SHOTS")
	if shots.is_empty() and DisplayServer.get_name() != "headless":
		# 单独开窗跑本探针时（godot_run_project 不传环境变量）也要留图。
		shots = ProjectSettings.globalize_path("res://docs/runs").path_join(
			"battle_hud_effects_20261125")
	if not shots.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(shots)
		unit["effect_skills"] = VIDEO_EFFECT_SKILLS.duplicate()
		hud.refresh_active(unit)
		battle.active = battle.allies[0]
		await _capture(shots.path_join("hud_effects.png"))
		unit["effect_skills"] = [271, -1, -1, -1]
		hud.refresh_active(unit)
		await _capture(shots.path_join("hud_effects_single.png"))
		# A/B 用：把 Hp/Mp 换成黑字再拍一张，方便与原版录像比对取舍（正式行为是
		# 调色板 31 白，见 8-2 的判据；本张只为肉眼对照，不改任何默认值）。
		unit["effect_skills"] = VIDEO_EFFECT_SKILLS.duplicate()
		hud.refresh_active(unit)
		for label: Label in [hud.hp_text, hud.mp_text]:
			label.add_theme_color_override("font_color", Color(0, 0, 0))
		await _capture(shots.path_join("hud_effects_hp_black_ab.png"))
		for label: Label in [hud.hp_text, hud.mp_text]:
			label.add_theme_color_override("font_color", BITMAP_FONT.palette(31))
	print("BATTLE_HUD_EFFECTS ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_HUD_EFFECTS FAIL ", description)


## 图集条目 = [x, y, w, h, advance]；比较两格像素是否逐字节相同。
func _same_glyph_pixels(atlas: Image, first: Array, second: Array) -> bool:
	if atlas == null or first.size() < 4 or second.size() < 4:
		return false
	if int(first[2]) != int(second[2]) or int(first[3]) != int(second[3]):
		return false
	var left := Rect2i(int(first[0]), int(first[1]), int(first[2]), int(first[3]))
	var right := Rect2i(int(second[0]), int(second[1]), int(second[2]), int(second[3]))
	return atlas.get_region(left).get_data() == atlas.get_region(right).get_data()

func _capture(path: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	_check(image.save_png(path) == OK, "screenshot saved " + path)
	print("[截图] ", path)
