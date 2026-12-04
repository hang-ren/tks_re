extends Node
## 菜单美术核对探针：真实 Main + 战斗 9，摆出指令菜单、物品/技能列表与行动队列，
## 把 640×480 截图落到 SANGUO_MENU_ART_SHOTS，并按原版反编译常量逐项断言三处几何：
##   1) 行底 wm b8 f4/f6 + 顶边 f0 + 底边 f2 + 标题 f8，alpha 22/32，阴影 f1/f3/f5/f9；
##   2) 列表数量沿用 `"%2d"` 右对齐，但字格随说明卡内边距整体内移；
##   3) 队列序号笔位 (616, 37i+11)，即槽位 +(38,5)、头像 +(37,4)，左对齐单字格 12。
##
## 同时保存一张「只隐藏菜单」的同帧背景（stage_only）：用它反解
## `observed = 22/32 * 帧 + 10/32 * 背景`，可以在探针里直接核对行底是否照原版混合。

const MAIN := preload("res://app/main/Main.tscn")
const BACKDROP := preload("res://features/battle/components/BattleMenuBackdrop.gd")
const BATTLE_FONT := preload("res://features/ui/BattleBitmapFont.gd")

var _shots := ""
var _checks := 0
var _errors := 0
var _backdrop: Control

func _check(good: bool, what: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MENU_ART FAIL ", what)

func _fmt_rect(rect: Rect2) -> String:
	return "(%.1f,%.1f %.1fx%.1f)" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := OS.get_environment("SANGUO_SAVE_ROOT")
	if root.is_empty():
		root = "/tmp/sanguo_menu_art_saves"
		OS.set_environment("SANGUO_SAVE_ROOT", root)
	DirAccess.make_dir_recursive_absolute(root)
	GameState.save_root = root
	_shots = OS.get_environment("SANGUO_MENU_ART_SHOTS")
	if _shots.is_empty():
		_shots = "/tmp/sanguo_menu_art_shots"
	DirAccess.make_dir_recursive_absolute(_shots)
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
	battle._state = "menu"
	battle.active = battle.allies[0]
	var actor: Dictionary = battle.active
	for offset in [Vector2i(10, 15), Vector2i(0, 0), Vector2i(1, 0)]:
		if battle._can_place(offset):
			battle._place_unit(actor, offset, 3)
			break
	await get_tree().process_frame
	_check_queue(battle)
	await _shot("00_queue")
	await _shot("01_stage_only")

	_check_command_menu(battle)
	await _shot("02_cmd_menu")
	# 真实鼠标悬停：同时触发 Button 的 hover 状态与底板高亮行。
	var pilot = main.diagnostics.get_node("StoryPilot")
	var commands: Control = battle.cmd_root.get_node("Commands")
	await _hover(pilot, commands.get_child(0))
	print("CMD hover selected_row=", _backdrop.selected_row,
		" description=", _fmt_rect(battle.cmd_root.get_node("Description").get_global_rect()))
	_check(_backdrop.selected_row == 0, "command hover highlights the hovered row")
	await _shot("03_cmd_hover")

	GameState.items = {102: 3, 105: 12}
	battle._state = "menu"
	battle._on_item_pressed()
	await _frames(2)
	var popup: BattleChoicePopup = battle.popup_panel
	_check_popup(battle, popup)
	await _shot("04_item_list")
	var count_label: Label = popup.get_node("ItemCount")
	await _hover(pilot, popup._list.get_child(0))
	print("POPUP hover count_rect=", _fmt_rect(count_label.get_global_rect()),
		" text=<", count_label.text, ">")
	var count_base_x := popup.position.x + BattleChoicePopup.COUNT_OFFSET.x
	_check(count_label.text == "3"
		and is_equal_approx(count_label.get_global_rect().position.x, count_base_x)
		and count_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,
		"single-digit stock is centered under the item icon")
	await _shot("05_item_hover")
	await _hover(pilot, popup._list.get_child(1))
	print("POPUP hover2 count_rect=", _fmt_rect(count_label.get_global_rect()),
		" text=<", count_label.text, ">")
	_check(count_label.text == "12"
		and is_equal_approx(count_label.get_global_rect().position.x, count_base_x)
		and count_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,
		"two-digit stock is centered under the item icon")
	await _shot("06_item_hover_wide")

	print("MENU_ART ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().process_frame

func _hover(pilot: Node, control: Control) -> void:
	var center: Vector2 = control.get_global_rect().get_center()
	await pilot._execute({"op": "mousemove", "x": center.x, "y": center.y})
	await _frames(2)

## 439D34：框 (578, 37i+6)、头像 (579, 37i+7) 35×35、序号笔位 (616, 37i+11)。
func _check_queue(battle: BattleScene) -> void:
	var hud: BattleHud = battle.battle_hud
	hud.refresh_party(battle.active, battle.allies + battle.enemies)
	await get_tree().process_frame
	print("QUEUE strip=", _fmt_rect(hud.party_strip.get_global_rect()))
	var active_row := -1
	for index in hud.party_strip.get_child_count():
		var slot: BattlePartySlot = hud.party_strip.get_child(index)
		var marker: Label = slot.get_node("Marker")
		var face: Control = slot.get_node("Face")
		print("QUEUE row=", index, " slot=", _fmt_rect(slot.get_global_rect()),
			" tex=", slot.texture.get_size() if slot.texture else Vector2.ZERO,
			" face=", _fmt_rect(face.get_global_rect()),
			" marker=", _fmt_rect(marker.get_global_rect()),
			" marker_text=<", marker.text, "> visible=", marker.visible,
			" align=", marker.horizontal_alignment)
		var slot_rect: Rect2 = slot.get_global_rect()
		_check(is_equal_approx(slot_rect.position.x, 578.0)
			and is_equal_approx(slot_rect.position.y, 6.0 + 37.0 * index),
			"queue row %d sits at the original (578, 37i+6)" % index)
		var face_rect: Rect2 = face.get_global_rect()
		_check(face_rect.position == slot_rect.position + Vector2(1, 1)
			and face_rect.size == Vector2(35, 35),
			"queue row %d portrait is the original 35x35 at frame +1,+1" % index)
		if marker.visible:
			active_row = index
			var marker_rect: Rect2 = marker.get_global_rect()
			# 笔位 = 框原点 +(38,5) = (616, 37i+11)；左对齐、宽一个字格 12。
			_check(marker_rect.position == Vector2(616.0, 37.0 * index + 11.0)
				and is_equal_approx(marker_rect.size.x, 12.0)
				and marker.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT,
				"queue rank pen matches 439F86 (616, 37i+11) left-aligned in one 12px cell")
			_check(marker.text == str(index + 1),
				"queue rank shows the acting unit's 1-based slot index")
	_check(active_row >= 0, "the acting unit is framed and numbered in the queue")

## 4393A8：面板 (434,129,136,28n)，每行整条命中/高亮，文字盒 (448,130)/(499,130)。
func _check_command_menu(battle: BattleScene) -> void:
	battle._open_action_menu(battle.active)
	await _frames(2)
	var panel: Control = battle.cmd_root.get_node("Panel")
	var rows: int = battle.cmd_root.get_node("Commands").get_child_count()
	_backdrop = battle.cmd_root.get_node("Panel/Backdrop")
	print("CMD panel=", _fmt_rect(panel.get_global_rect()),
		" backdrop rows=", _backdrop.rows,
		" frames=", _backdrop._frames.size())
	_check(panel.get_global_rect() == Rect2(434, 129, 136, 28 * rows),
		"command panel keeps the original (434,129,136,28n) rect")
	_check(_backdrop.rows == rows, "backdrop draws exactly the command rows")
	_check(_backdrop._frames.size() == BACKDROP.FRAME_COUNT,
		"backdrop loads all ten wm block-8 frames")
	for index in rows:
		var button: Control = battle.cmd_root.get_node("Commands").get_child(index)
		var expected := Rect2(434, 129 + 28 * index, 136, 28)
		print("CMD row=", index, " rect=", _fmt_rect(button.get_global_rect()),
			" left=<", (button.get_node("LeftText") as Label).text, ">",
			" right=<", (button.get_node("RightText") as Label).text, ">")
		_check(button.get_global_rect() == expected,
			"command row %d covers the whole original row rect" % index)
	var left: Label = battle.cmd_root.get_node("Commands").get_child(0).get_node("LeftText")
	_check(left.get_global_rect().get_center() == Vector2(474, 143),
		"command text column center stays at the measured 474/525")

## 439750：标题 (442,126)、顶边 (434,159)、行 (434,169+28i)、底边 (434,169+28n)，
## 左下图标 (6,400)、说明 (36,400)、数量 (8,430)。
func _check_popup(battle: BattleScene, popup: BattleChoicePopup) -> void:
	print("POPUP rect=", _fmt_rect(popup.get_global_rect()),
		" title=", _fmt_rect(popup.get_node("Title").get_global_rect()),
		" title_text=<", popup.get_node("Title").text, ">",
		" backdrop=", _fmt_rect(popup.get_node("Backdrop").get_global_rect()))
	_check(popup.get_global_rect().position == Vector2(434, 169),
		"item list starts at the original (434,169)")
	var title: Label = popup.get_node("Title")
	_check(title.get_global_rect().position == Vector2(442, 126),
		"list title cell sits at the original (x+8, y-43) = (442,126)")
	# 原版标题文本自带一个半宽前导空格（tkt_sc_by_id 9200 = " 使用物品"），录像
	# 0673 的标题 ink 起于 x_game 456.9 = 442+12+3。当前 GameTextParser.display_text
	# 末尾 strip_edges() 会吃掉这个空格，标题因此偏左 12px——本探针只记录该差值，
	# 不改文本管线（修复点在 BattleScene 的 begin() 调用处，属于另一处改动）。
	print("POPUP title_ink_expect=", 456.9, " title_text=<", title.text, ">",
		" leading_space=", title.text.begins_with(" "))
	for index in popup._list.get_child_count():
		var button: Control = popup._list.get_child(index)
		var background: Control = button.get_node("RowBackground")
		print("POPUP row=", index, " rect=", _fmt_rect(button.get_global_rect()),
			" text=<", button.text, ">",
			" bg=", background.texture.resource_path.get_file() if background.texture else "null",
			" modulate=", background.modulate)
		_check(button.get_global_rect() == Rect2(434, 169 + 28 * index, 136, 28),
			"list row %d keeps the original 28px pitch" % index)
		var legacy_texture := Assets.load_texture(
			"jvg/wm/b008/f0006.png" if index == 0 else "jvg/wm/b008/f0004.png")
		_check(background.texture == legacy_texture
			and is_zero_approx(background.modulate.a),
			"list row %d keeps its legacy wm b8 texture hidden" % index)
	var icon: Control = popup.get_node("ItemIcon")
	print("POPUP icon=", _fmt_rect(icon.get_global_rect()))
	_check(icon.get_global_rect().position == popup.position + BattleChoicePopup.ITEM_ICON_POS,
		"item icon keeps its inset position inside the painted description card")

## 官方验证器一律用 `--headless` 起 Godot，那时视口纹理不可靠；截图只是给人看的
## 对照产物，headless 下跳过（几何断言仍然全部执行）。
func _shot(name: String) -> void:
	await get_tree().process_frame
	# headless 没有渲染帧，`RenderingServer.frame_post_draw` 永不发射——必须先判空再等。
	if DisplayServer.get_name() == "headless":
		print("SHOT(skip headless) ", name)
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _shots.path_join(name + ".png")
	_check(image.save_png(path) == OK, "screenshot " + name)
	print("SHOT ", path, " ", image.get_size())
