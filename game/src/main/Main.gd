extends Node

const MapSceneScript := preload("res://src/map/MapScene.gd")
const DialogueScript := preload("res://src/ui/DialogueBox.gd")
const FaderScript := preload("res://src/ui/Fader.gd")
const GameMenuScript := preload("res://src/ui/GameMenu.gd")
const ShopUIScript := preload("res://src/ui/ShopUI.gd")
const BattleSceneScript := preload("res://src/battle/BattleScene.gd")
const TitleScreenScript := preload("res://src/ui/TitleScreen.gd")
const MinigameUIScript := preload("res://src/ui/MinigameUI.gd")
const EndingScreenScript := preload("res://src/ui/EndingScreen.gd")
const OpeningCutsceneScript := preload("res://src/ui/OpeningCutscene.gd")
const FloatTextScript := preload("res://src/ui/FloatText.gd")
const PlayScriptScript := preload("res://src/main/PlayScript.gd")
const FrameSequenceScript := preload("res://src/map/FrameSequence.gd")
## 原版主循环一拍 60ms（sub_412BE8 的 0x3C）。
const ENTITY_TICK_SECONDS := 0.06
## 原版鼠标指针（Cur.JVG + sub_411BA4/sub_411D18）：全局一份，层级最高，
## 且 process_mode=ALWAYS，菜单暂停时照样跟随鼠标（原版各页面都会调 sub_411D18）。
const GameCursorScript := preload("res://src/ui/GameCursor.gd")

var map_host: Node2D
var ui_layer: CanvasLayer
var game_cursor
var dialogue
var float_text
var fader
var game_menu
var shop_ui
var battle_ui
var minigame_ui
var ending_ui
var title_screen
var opening_cutscene
var current_map
var changing := false

var auto_mode := false
var auto_timer := 0.0
var shot_path := ""
var shot_delay := 4.0
var shot_timer := 0.0
var shot_taken := false
var press_plan: Array = []
var interact_plan: Array = []
## SANGUO_PLAY="walk:..;interact:..;..." 像玩家一样分步推进主线（见 PlayScript.gd）。
var play_driver
var play_spec := ""
var elapsed := 0.0
var held_actions: Dictionary = {}
var debug_menu_at := -1.0
var debug_menu_page := ""
var debug_shop := ""
var debug_shop_timer := 0.0
var debug_shop_opened := false
var debug_battle := -1
var debug_battle_started := false
var debug_save_slot := -1
var debug_save_done := false
var debug_save_at := 1.0
var debug_save_timer := 0.0
var debug_load_slot := -1
var debug_load_done := false
var debug_minigame := -1
var debug_minigame_done := false
var debug_ending := -1
var debug_ending_done := false
var debug_weather := -1
var debug_weather_done := false
var debug_exit_at := -1.0
var debug_exit_timer := 0.0
var key_plan: Array = []
var key_plan_index := 0
var debug_click: Dictionary = {}
var debug_menu_click: Dictionary = {}
var debug_menu_click_timer := 0.0
## SANGUO_LOAD_TEST 读档后重新排队的菜单延迟（读档会重置 elapsed）。
var menu_delay_after_load := -1.0
## SANGUO_MENU_DETAIL=<row>：物品/装备页打开后，选中第 N 行并弹出详情框（等价右键）。
var debug_menu_detail_row := -1
var debug_menu_detail_done := false
var debug_menu_detail_timer := 0.0
var debug_encounter := -1
var debug_encounter_done := false
## SANGUO_TRACE=1：每 0.5s 打印一次「玩家此刻能否操作」的判据，用来排查剧情锁与卡死。
var debug_trace := false
## SANGUO_CURSOR_AT="x,y[@t];..."：把指针依次钉在世界坐标这些点（验收指针块用）。
var cursor_plan: Array = []
## SANGUO_CURSOR_DEBUG=1：指针块号变化时打印一行。
var debug_cursor_log := false
var _cursor_log_block := -999
var debug_trace_timer := 0.0
## SANGUO_WALKTO="scene:x,y;scene:x,y;..."：按顺序逐段走，每段带目标场景号。
## 只在「当前场景 == 该段场景」且玩家真的可控时才开始，避免开场剧情期间
## 就把后续目标提前消费掉。
var debug_walk_segments: Array = []
var debug_walk_seg_index := 0
var debug_walk_retry_timer := 0.0
## 当前这一段是在哪个场景里迈步的；场景一变就说明本段已经通过传送门完成。
var debug_walk_scene_started := -1
var debug_gate_check := ""
var debug_gate_done := false
var debug_selfcheck := false
var debug_selfcheck_done := false
var debug_dialog_done := false
var _walk_check_started := false
var _dress_check_done := false
var _dress_check_pending := false
var _walk_check_active := false
var _walk_check_hero
var _walk_check_start := Vector2.ZERO
var _walk_check_last_pos := Vector2.ZERO
var _walk_check_last_frame := -1
var _walk_check_changes := 0
var _walk_check_max_step := 0.0
var _walk_check_time := 0.0
var _walk_check_last_tick := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()
	_build_ui()
	_parse_debug_env()
	_setup_window()
	DisplayServer.window_set_title("三国群侠传 · 重制版")
	if _debug_boot_requested():
		# SANGUO_NEWGAME=1 走完整新游戏（含片头/三仙开场），用于截取剧情画面；
		# 其余调试钩子默认跳过片头直接进指定场景。
		_start_new_game(OS.get_environment("SANGUO_NEWGAME") != "1")
	else:
		_show_title()

func _setup_window() -> void:
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var max_height := usable.size.y - 56
	var max_width := usable.size.x - 24
	var height := mini(max_height, int(max_width * 3.0 / 4.0))
	var width := int(height * 4.0 / 3.0)
	var window_size := Vector2i(width, height)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(window_size)
	DisplayServer.window_set_position(usable.position + (usable.size - window_size) / 2)

func _toggle_fullscreen() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _parse_debug_env() -> void:
	auto_mode = OS.get_environment("SANGUO_AUTO") == "1"
	shot_path = OS.get_environment("SANGUO_SHOT")
	var env_delay := OS.get_environment("SANGUO_SHOT_DELAY")
	if env_delay.is_valid_float():
		shot_delay = float(env_delay)
	_parse_press_plan(OS.get_environment("SANGUO_PRESS"))
	_parse_interact_plan(OS.get_environment("SANGUO_INTERACT"))
	var env_click := OS.get_environment("SANGUO_CLICK")
	if not env_click.is_empty():
		var parts := env_click.split(":", false)
		if parts.size() >= 3:
			debug_click = {"x": float(parts[0]), "y": float(parts[1]), "time": float(parts[2]), "done": false}
	var env_menu := OS.get_environment("SANGUO_MENU")
	if env_menu.is_valid_float():
		debug_menu_at = float(env_menu)
		if OS.get_environment("SANGUO_LOAD_TEST").is_valid_int():
			menu_delay_after_load = float(env_menu)
	debug_menu_page = OS.get_environment("SANGUO_MENU_PAGE")
	var env_menu_click := OS.get_environment("SANGUO_MENU_CLICK")
	if not env_menu_click.is_empty():
		# 兼容 "x,y,time"（与 SANGUO_CLICK 一致）与旧写法 "x:y:time"。
		var parts := env_menu_click.replace(":", ",").split(",", false)
		if parts.size() >= 3:
			debug_menu_click = {"x": float(parts[0]), "y": float(parts[1]), "time": float(parts[2]), "done": false}
	var env_menu_detail := OS.get_environment("SANGUO_MENU_DETAIL")
	if env_menu_detail.is_valid_int():
		debug_menu_detail_row = int(env_menu_detail)
	debug_shop = OS.get_environment("SANGUO_SHOP")
	var env_battle := OS.get_environment("SANGUO_BATTLE")
	if env_battle.is_valid_int():
		debug_battle = int(env_battle)
	var env_save := OS.get_environment("SANGUO_SAVE_TEST")
	if env_save.is_valid_int():
		debug_save_slot = int(env_save)
	var env_save_at := OS.get_environment("SANGUO_SAVE_AT")
	if env_save_at.is_valid_float():
		debug_save_at = float(env_save_at)
	var env_encounter := OS.get_environment("SANGUO_ENCOUNTER")
	if env_encounter.is_valid_int():
		debug_encounter = int(env_encounter)
	debug_gate_check = OS.get_environment("SANGUO_GATE")
	debug_selfcheck = OS.get_environment("SANGUO_SELFCHECK") == "1"
	var env_load := OS.get_environment("SANGUO_LOAD_TEST")
	if env_load.is_valid_int():
		debug_load_slot = int(env_load)
	var env_minigame := OS.get_environment("SANGUO_MINIGAME")
	if env_minigame.is_valid_int():
		debug_minigame = int(env_minigame)
	var env_ending := OS.get_environment("SANGUO_ENDING")
	if env_ending.is_valid_int():
		debug_ending = int(env_ending)
	var env_weather := OS.get_environment("SANGUO_WEATHER")
	if env_weather.is_valid_int():
		debug_weather = int(env_weather)
	var env_exit := OS.get_environment("SANGUO_EXIT_AT")
	if env_exit.is_valid_float():
		debug_exit_at = float(env_exit)
	_parse_key_plan(OS.get_environment("SANGUO_KEYS"))
	# SANGUO_PLAY="walk:..;interact:..;..."：像玩家一样分步推进（PlayScript.gd）。
	play_spec = OS.get_environment("SANGUO_PLAY")
	debug_trace = OS.get_environment("SANGUO_TRACE") == "1"
	# SANGUO_CURSOR_AT="x,y[@t];x,y[@t];..."：把指针依次钉在**世界坐标**这些点，
	# 用来截图/自检 sub_412390 选出的 Cur.JVG 块号（如隐藏物品上的抓取手势）。
	# 省略 @t 表示立刻切换。
	var env_cursor_at := OS.get_environment("SANGUO_CURSOR_AT")
	if not env_cursor_at.is_empty():
		for seg in env_cursor_at.split(";", false):
			var body := seg
			var at := 0.0
			if "@" in body:
				var sp := body.split("@", false)
				body = sp[0]
				at = float(sp[1]) if sp.size() > 1 else 0.0
			var parts := body.split(",", false)
			if parts.size() < 2:
				continue
			cursor_plan.append({"pos": Vector2(float(parts[0]), float(parts[1])), "time": at})
	# SANGUO_CURSOR_DEBUG=1：每次块号变化打印一行，核对换块链路。
	debug_cursor_log = OS.get_environment("SANGUO_CURSOR_DEBUG") == "1"
	var env_walkto := OS.get_environment("SANGUO_WALKTO")
	if not env_walkto.is_empty():
		for seg in env_walkto.split(";", false):
			# 格式 "scene:x,y[@min_elapsed]"；省略 scene 表示任意场景
			var head := seg.split(":", false)
			if head.size() < 2:
				continue
			var scene_filter := -1
			var body := seg
			if head[0].is_valid_int():
				scene_filter = int(head[0])
				body = seg.substr(seg.find(":") + 1)
			var parts := body.split(",", false)
			if parts.size() < 2:
				continue
			var t := 0.0
			var y_part := String(parts[1])
			if "@" in y_part:
				var sp := y_part.split("@", false)
				y_part = sp[0]
				t = float(sp[1]) if sp.size() > 1 else 0.0
			debug_walk_segments.append({
				"scene": scene_filter, "x": int(parts[0]), "y": int(y_part), "time": t,
			})

func _debug_boot_requested() -> bool:
	if OS.get_environment("SANGUO_TITLE") == "1":
		return false
	for key in [
		"SANGUO_SCENE", "SANGUO_X", "SANGUO_Y", "SANGUO_MONEY",
		"SANGUO_AUTO", "SANGUO_SHOT", "SANGUO_PRESS", "SANGUO_INTERACT",
		"SANGUO_MENU", "SANGUO_SHOP", "SANGUO_BATTLE", "SANGUO_KEYS", "SANGUO_SAVE_TEST",
		"SANGUO_MINIGAME", "SANGUO_ENDING", "SANGUO_WEATHER", "SANGUO_EXIT_AT", "SANGUO_PARTY",
		"SANGUO_FLAGS", "SANGUO_ITEMS", "SANGUO_EQUIP", "SANGUO_JP", "SANGUO_SKILLS", "SANGUO_CLICK",
		"SANGUO_LOAD_TEST", "SANGUO_SAVE_AT", "SANGUO_ENCOUNTER", "SANGUO_MENU_CLICK", "SANGUO_GATE",
		"SANGUO_LV", "SANGUO_ROUNDS", "SANGUO_ALL_ITEMS", "SANGUO_MENU_DETAIL", "SANGUO_NEWGAME",
		"SANGUO_DIALOG", "SANGUO_DRESSCHECK", "SANGUO_DRESSSCRIPT", "SANGUO_CHACHECK",
		"SANGUO_CURSOR_AT", "SANGUO_CURSOR_DEBUG", "SANGUO_PLAY", "SANGUO_SEQCHECK",
	]:
		if not OS.get_environment(key).is_empty():
			return true
	return false

func _show_title() -> void:
	title_screen.open()

func _start_new_game(debug_spawn: bool) -> void:
	GameState.reset_new_game()
	var env_money := OS.get_environment("SANGUO_MONEY")
	if env_money.is_valid_int():
		GameState.money = clampi(int(env_money), 0, GameState.MONEY_CAP)
	var env_party := OS.get_environment("SANGUO_PARTY")
	if not env_party.is_empty():
		for entry in env_party.split(",", false):
			var member := int(entry)
			if member > 0:
				GameState.add_team_member(member)
	var env_flags := OS.get_environment("SANGUO_FLAGS")
	if not env_flags.is_empty():
		for entry in env_flags.split(",", false):
			var parts := entry.split(":", false)
			if parts.size() == 2:
				GameState.set_flag(int(parts[0]), int(parts[1]))
	var env_items := OS.get_environment("SANGUO_ITEMS")
	if not env_items.is_empty():
		for entry in env_items.split(",", false):
			var parts := entry.split(":", false)
			if parts.size() == 2:
				GameState.add_item(int(parts[0]), int(parts[1]))
	var env_equip := OS.get_environment("SANGUO_EQUIP")
	if not env_equip.is_empty():
		for entry in env_equip.split(",", false):
			var item_id := int(entry)
			if item_id > 0:
				GameState.add_item(item_id, 1)
				GameState.equip_item(0, item_id)
	# 调试用：背包塞满全部物品（各 1 个），用于菜单物品页逐项验收。
	if OS.get_environment("SANGUO_ALL_ITEMS") == "1":
		for record in GameData.item_by_index:
			var full_id := int(record.get("item_id", -1))
			if full_id > 0:
				GameState.add_item(full_id, 1)
		print("[debug] all items loaded count=", GameState.items.size())
	# 调试用等级：把队伍全员拉到指定等级（真实走 gain_exp 的升级公式），
	# 后期剧情战斗的敌人动辄 Lv30+，低等级队伍打不过属于难度而非缺陷。
	var env_lv := OS.get_environment("SANGUO_LV")
	if env_lv.is_valid_int():
		var want := clampi(int(env_lv), 1, 60)
		for member_id in GameState.party:
			var member: Dictionary = GameState.character(int(member_id))
			while int(member.level) < want:
				GameState.gain_exp(int(member_id), 8 * int(member.level) * int(member.level) + 92)
			GameState.character(int(member_id)).hp = int(GameState.character(int(member_id)).max_hp)
			GameState.character(int(member_id)).mp = int(GameState.character(int(member_id)).max_mp)
	var env_jp := OS.get_environment("SANGUO_JP")
	if env_jp.is_valid_int():
		GameState.character(0).jp = maxi(0, int(env_jp))
	var env_skills := OS.get_environment("SANGUO_SKILLS")
	if not env_skills.is_empty():
		for entry in env_skills.split(",", false):
			var skill_id := int(entry)
			if skill_id > 0:
				GameState.add_character_skill(GameState.character(0), skill_id)
	# 原版新游戏从场景 1「Black」开始：实体 21 触发 DEFINE 1376256「左慈Black1」，
	# 演完由脚本自身 ChangeScene(3,394,331) 进入南华老仙住所。
	var start_scene := 1
	var spawn := Vector2i(-1, -1)
	if debug_spawn:
		var env_scene := OS.get_environment("SANGUO_SCENE")
		if env_scene.is_valid_int():
			start_scene = int(env_scene)
		var env_x := OS.get_environment("SANGUO_X")
		var env_y := OS.get_environment("SANGUO_Y")
		if env_x.is_valid_int() and env_y.is_valid_int():
			spawn = Vector2i(int(env_x), int(env_y))
	title_screen.hide()
	if fader != null and fader.has_method("clear"):
		fader.clear()
	get_tree().paused = false
	changing = false
	# 原版新游戏先播片头（Logo/Title.avi），这里用同一开场叙事过场
	if not debug_spawn and GameState.intro_stage == 0:
		GameState.intro_stage = 1
		Audio.stop_bgm()
		await opening_cutscene.play()
	_mount_scene(start_scene, spawn, 0)

func _on_title_load(slot: int) -> void:
	if not GameState.load_game(slot):
		_show_title()
		return
	if fader != null and fader.has_method("clear"):
		fader.clear()
	get_tree().paused = false
	changing = false
	_mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)

func _on_title_quit() -> void:
	get_tree().quit()

func _parse_press_plan(spec: String) -> void:
	for entry in spec.split(",", false):
		var parts := entry.split(":", false)
		if parts.size() < 3:
			continue
		press_plan.append({
			"action": parts[0],
			"start": float(parts[1]),
			"end": float(parts[2]),
		})

func _parse_interact_plan(spec: String) -> void:
	# 格式 "entity:time[@scene]"；场景号可选，给了就只在该场景执行
	# （实体号跨场景会重名，长链路里必须能区分）。
	for entry in spec.split(",", false):
		var parts := entry.split(":", false)
		if parts.size() < 2:
			continue
		var scene_filter := -1
		var time_part := String(parts[1])
		if "@" in time_part:
			var sp := time_part.split("@", false)
			time_part = sp[0]
			scene_filter = int(sp[1]) if sp.size() > 1 else -1
		interact_plan.append({
			"entity": int(parts[0]),
			"time": float(time_part),
			"scene": scene_filter,
			"done": false,
		})

func _parse_key_plan(spec: String) -> void:
	for entry in spec.split(",", false):
		var parts := entry.split(":", false)
		if parts.size() < 2:
			continue
		key_plan.append({"key": parts[0], "time": float(parts[1])})

func _build_ui() -> void:
	map_host = Node2D.new()
	map_host.name = "MapHost"
	add_child(map_host)

	# 原版指针必须压在所有 UI 之上（sub_411D18 是各页面绘制流程的最后一步），
	# 并且在暂停时仍要跟随鼠标，所以放在独立 CanvasLayer + PROCESS_MODE_ALWAYS。
	game_cursor = GameCursorScript.new()
	game_cursor.name = "GameCursor"
	add_child(game_cursor)

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UILayer"
	ui_layer.layer = 10
	add_child(ui_layer)

	fader = FaderScript.new()
	fader.name = "Fader"
	ui_layer.add_child(fader)

	dialogue = DialogueScript.new()
	dialogue.name = "Dialogue"
	ui_layer.add_child(dialogue)

	# 原版浮动文字队列（sub_40B1B4）：GetItem 的「得到 XXX」提示画在这里。
	float_text = FloatTextScript.new()
	float_text.name = "FloatText"
	ui_layer.add_child(float_text)

	game_menu = GameMenuScript.new()
	game_menu.name = "GameMenu"
	ui_layer.add_child(game_menu)
	game_menu.load_requested.connect(_on_menu_load_requested)
	game_menu.member_dismissed.connect(_on_menu_member_dismissed)

	shop_ui = ShopUIScript.new()
	shop_ui.name = "ShopUI"
	ui_layer.add_child(shop_ui)

	battle_ui = BattleSceneScript.new()
	battle_ui.name = "Battle"
	ui_layer.add_child(battle_ui)

	minigame_ui = MinigameUIScript.new()
	minigame_ui.name = "Minigame"
	ui_layer.add_child(minigame_ui)

	ending_ui = EndingScreenScript.new()
	ending_ui.name = "Ending"
	ui_layer.add_child(ending_ui)
	ending_ui.closed.connect(_on_ending_closed)

	opening_cutscene = OpeningCutsceneScript.new()
	opening_cutscene.name = "Opening"
	ui_layer.add_child(opening_cutscene)

	title_screen = TitleScreenScript.new()
	title_screen.name = "Title"
	ui_layer.add_child(title_screen)
	title_screen.new_game_requested.connect(_start_new_game.bind(false))
	title_screen.load_requested.connect(_on_title_load)
	title_screen.quit_requested.connect(_on_title_quit)
	# Fader 必须画在所有 UI 之上：它最早加入 UILayer，若保持原序会被对话框/菜单/战斗盖住，
	# 脚本 Fade 与切场景的黑幕就会漏出下层界面。标题页自带的 _fade 不受影响。
	# 例外：结局页要能压住 FadeOut 留下的满屏白幕（原版 TheEnd 之前就是先 FadeOut 再换画面）。
	ui_layer.move_child(fader, ui_layer.get_child_count() - 1)
	ui_layer.move_child(ending_ui, ui_layer.get_child_count() - 1)

## 物品加成自检：把每件物品的「隐藏属性」文案与 TKItem/TKSkill 原始字段逐项比对，
## 并统计有多少件物品真的会多出加成行（用于菜单描述的完整性验收）。
func _run_item_check() -> void:
	var total := 0
	var with_bonus := 0
	var mismatch := 0
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		if item_id <= 0:
			continue
		total += 1
		var lines := GameData.item_bonus_lines(item_id)
		if lines.is_empty():
			continue
		with_bonus += 1
		var text := "\n".join(lines)
		for pair in [["hp_inc", "生命上限"], ["mp_inc", "内力上限"], ["atk", "攻击"],
				["def_", "防御"], ["hit", "命中"], ["dodge", "闪避"], ["spd", "速度"]]:
			var value := int(record.get(String(pair[0]), 0))
			if value == 0:
				continue
			var want := "%s%+d" % [String(pair[1]), value]
			if not text.contains(want):
				mismatch += 1
				print("[itemcheck] MISS item=", item_id, " want=", want, " got=", text)
				break
		if with_bonus <= 8:
			print("[itemcheck] item=", item_id, " name=", GameData.item_name(item_id),
				" extra=", GameData.item_extra_description(item_id).replace("\n", " / "))
	print("[itemcheck] total=", total, " with_bonus=", with_bonus, " mismatch=", mismatch)
	_run_equip_verify()

## 装备加成核对：把每件装备真装到角色身上，比对实际属性增量与 TKItem 字段是否一致。
## 用来验证「菜单里写的加成」与「战斗里生效的加成」是同一份数据。
func _run_equip_verify() -> void:
	var checked := 0
	var bad := 0
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		if item_id <= 0 or not GameData.item_is_equipment(item_id):
			continue
		# 带附加技能的装备会叠加百分比加成，平加字段与实际增量本来就不相等，
		# 这类交给 item_bonus_lines 的「特效」行走另一条核对。
		if int(record.get("attach_skill", 0)) > 0:
			continue
		var ch := GameState.character(0)
		GameState._apply_equipment_stats(ch)
		var before := {
			"atk": int(ch.atk), "def": int(ch.def), "hit": int(ch.hit),
			"eva": int(ch.eva), "spd": int(ch.spd), "luk": int(ch.luk),
			"wis": int(ch.wis), "mov": int(ch.mov),
			"max_hp": int(ch.max_hp), "max_mp": int(ch.max_mp),
		}
		ch.equipment = [item_id, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var after := {
			"atk": int(ch.atk), "def": int(ch.def), "hit": int(ch.hit),
			"eva": int(ch.eva), "spd": int(ch.spd), "luk": int(ch.luk),
			"wis": int(ch.wis), "mov": int(ch.mov),
			"max_hp": int(ch.max_hp), "max_mp": int(ch.max_mp),
		}
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		checked += 1
		var flat := [
			["atk", "atk"], ["def", "def_"], ["hit", "hit"], ["eva", "dodge"],
			["spd", "spd"], ["luk", "luk"], ["wis", "spi"], ["mov", "vit"],
		]
		for pair in flat:
			var want := int(record.get(String(pair[1]), 0))
			var got := int(after[String(pair[0])]) - int(before[String(pair[0])])
			if want != got:
				bad += 1
				print("[equipverify] MISMATCH item=", item_id, " stat=", pair[0],
					" field=", want, " applied=", got)
				break
	print("[equipverify] equipment=", checked, " mismatches=", bad)
	# 带附加技能的装备：核对装备后技能被动确实被计入（取第一件做样例打印）。
	for record in GameData.item_by_index:
		var item_id := int(record.get("item_id", -1))
		var skill_id := int(record.get("attach_skill", 0))
		if item_id <= 0 or skill_id <= 0 or not GameData.item_is_equipment(item_id):
			continue
		var ch := GameState.character(0)
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var base_atk := int(ch.atk)
		var base_hp := int(ch.max_hp)
		ch.equipment = [item_id, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		var bonus := GameData.skill_passive_bonus(skill_id)
		print("[equipverify] attach sample item=", item_id, " skill=", skill_id,
			" atk ", base_atk, "->", int(ch.atk), " max_hp ", base_hp, "->", int(ch.max_hp),
			" skill_bonus=", bonus)
		ch.equipment = [0, 0, 0, 0]
		GameState._apply_equipment_stats(ch)
		break

## 文本控制码自检：原版 sub_44E49C 的 FCOLOR/FRESET 分段必须还原，
## 否则三仙台词里的「太古九鼎」「董卓」等关键词不会标红。
## 同时验证 GetItem 模板 9/10 的 VARTXT/VARNUM 255 能取到 last_acquired。
func _run_text_check() -> void:
	var colored := 0
	var sample := ""
	for text_id in [1010, 1015, 1019, 1020, 25241]:
		var segments := GameData.display_segments(text_id)
		var colors: Array = []
		for seg in segments:
			colors.append(int(seg["color"]))
			if int(seg["color"]) != 17:
				colored += 1
		if text_id == 1010:
			sample = GameData.segments_to_bbcode(segments)
		print("[textcheck] id=", text_id, " segs=", segments.size(), " colors=", colors)
	print("[textcheck] red segments=", colored)
	print("[textcheck] bbcode=", sample.left(120))
	GameState.add_item(8001, 1)
	print("[textcheck] last_acquired=", GameState.last_acquired, " tmpl10=",
		GameData.segments_plain_text(GameData.display_segments(10)))
	GameState.add_item(10000, 250)
	print("[textcheck] money last_acq=", GameState.last_acquired, " tmpl9=",
		GameData.segments_plain_text(GameData.display_segments(9)))

## SANGUO_SEQCHECK=1：自检「JVG 帧 -> SpriteFrames」的组装结果。
## 核对帧数与逐帧 offset 是否与原版 manifest 完全一致，并真机播放一段。
func _run_seq_check() -> void:
	var seq = FrameSequenceScript.new()
	add_child(seq)
	var cases := [
		["Cha", 147, 8, 1], ["Cha", 147, 8, 5], ["Cha", 147, 8, 7],
		["Aa", 91, 8, 2], ["Ani", 60, 0, 1],
	]
	for c in cases:
		var lib: String = c[0]
		var block: int = c[1]
		var dir_mode: int = c[2]
		var direction: int = c[3]
		var built: Dictionary = seq.build_direction(lib, block, direction, dir_mode, "walk", true)
		if built.is_empty():
			print("[seqcheck] ", lib, " block", block, " FAILED to build")
			continue
		var sf: SpriteFrames = built["sprite_frames"]
		var offsets: Array = built["offsets"]
		var raw: Array = seq.block_frames(lib, block)
		# 用 built 自己记录的区间做权威比对（不同 dir_mode 的组号换算各不相同，
		# 自检里再算一遍容易和实现一起错；这里直接拿实现给出的 from 回查 manifest）。
		var from: int = int(built["from"])
		var mismatch := 0
		for i in offsets.size():
			var expect: Vector2 = seq.frame_offset(raw[from + i])
			if not (offsets[i] as Vector2).is_equal_approx(expect):
				mismatch += 1
		print("[seqcheck] %s block%d dir%d frames=%d offsets=%d fps=%.2f mismatch=%d range=%d..%d" % [
			lib, block, direction, sf.get_frame_count("walk"), offsets.size(),
			sf.get_animation_speed("walk"), mismatch, from, from + offsets.size() - 1])
		if mismatch > 0 and offsets.size() > 0:
			print("[seqcheck]   first: got=", offsets[0], " expect=", seq.frame_offset(raw[from]))
	if current_map == null:
		return
	var probe: Dictionary = seq.build_direction("Cha", 147, 1, 8, "walk", true)
	if probe.is_empty():
		return
	var anim := AnimatedSprite2D.new()
	anim.sprite_frames = probe["sprite_frames"]
	anim.centered = false
	anim.position = Vector2(300, 300)
	anim.z_index = 500
	current_map.add_child(anim)
	var offs: Array = probe["offsets"]
	anim.frame_changed.connect(func(): seq.apply_offset(anim, offs))
	anim.play("walk")
	var elapsed_local := 0.0
	while elapsed_local < 0.65:
		elapsed_local += get_process_delta_time()
		await get_tree().process_frame
	print("[seqcheck] playback frame=", anim.frame, " offset=", anim.offset,
		" playing=", anim.is_playing(), " expect_offset=",
		offs[clampi(anim.frame, 0, offs.size() - 1)])
	anim.queue_free()

## SANGUO_WALKCHECK=1：打印主角行走参数，并用 1 秒实测核对
## 「位移」与「换帧」是否同拍（原版一拍 60ms 走一格、换一帧）。
func _run_walk_check() -> void:
	if current_map == null or current_map.player == null:
		return
	var hero = current_map.player
	if hero.frames.is_empty():
		print("[walkcheck] hero has no frames (ani mode=", hero.use_ani, ")")
		return
	var per_dir: int = int(hero.frames.size() / 8) if hero.frames.size() >= 8 else int(hero.frames.size())
	print("[walkcheck] TICK=", ENTITY_TICK_SECONDS, " speed=", hero.speed,
		" frames=", hero.frames.size(), " per_dir=", per_dir,
		" cycle_seconds=", roundf(per_dir * ENTITY_TICK_SECONDS * 10.0) / 10.0,
		" px_per_tick=", roundf(hero.speed * ENTITY_TICK_SECONDS))
	# 采样不能 await：本函数由 _process 调用，await 会让后续永远排不到。
	_walk_check_hero = hero
	_walk_check_start = hero.position
	_walk_check_last_pos = hero.position
	_walk_check_last_frame = int(hero.frame_index)
	_walk_check_changes = 0
	_walk_check_max_step = 0.0
	_walk_check_time = 0.0
	_walk_check_active = true
	_walk_check_last_tick = 0
	print("[walkcheck] sampling 1s ...")

func _tick_walk_check(delta: float) -> void:
	if not _walk_check_active:
		return
	var hero = _walk_check_hero
	if hero == null or not is_instance_valid(hero):
		_walk_check_active = false
		Input.action_release("move_right")
		return
	_walk_check_time += delta
	# 直接按 tick 驱动，绕开输入层：本检查只关心「位移与换帧是否同拍」。
	if _walk_check_time >= ENTITY_TICK_SECONDS * float(_walk_check_last_tick + 1):
		_walk_check_last_tick += 1
		hero.position += Vector2(hero.speed * ENTITY_TICK_SECONDS, 0)
		hero.set_manual_motion(Vector2.RIGHT, ENTITY_TICK_SECONDS)
	_walk_check_max_step = maxf(_walk_check_max_step, _walk_check_last_pos.distance_to(hero.position))
	_walk_check_last_pos = hero.position
	if int(hero.frame_index) != _walk_check_last_frame:
		_walk_check_last_frame = int(hero.frame_index)
		_walk_check_changes += 1
	if _walk_check_time < 1.0:
		return
	_walk_check_active = false
	var dist := _walk_check_start.distance_to(hero.position)
	print("[walkcheck] 1s: dist=", roundf(dist), " frame_changes=", _walk_check_changes,
		" ticks=", _walk_check_last_tick,
		" px_per_frame_change=", roundf(dist / maxf(1.0, float(_walk_check_changes))),
		" max_single_step=", roundf(_walk_check_max_step))
## SANGUO_DRESSCHECK=1：模拟「南华换装 → 切场景 → 存档 → 读档」，确认造型不回落。
## SANGUO_CHACHECK=1：每次切场景打印主角造型，确认换装后不再回落现代装束。
func _log_hero_cha(tag: String) -> void:
	if OS.get_environment("SANGUO_CHACHECK") != "1":
		return
	if current_map == null or current_map.player == null:
		return
	var hero = current_map.player
	print("[cha] ", tag, " scene=", current_map.scene_id, " cha_block=", hero.cha_block,
		" override=", GameState.entity_overrides.get(0, {}), " flags302=", GameState.get_flag(302))

## SANGUO_DRESSSCRIPT=<define_id>：直接跑一段真实剧情脚本（如 19791872=南华换装），
## 用于验证换装后造型是否持久。
func _debug_run_define() -> void:
	var env := OS.get_environment("SANGUO_DRESSSCRIPT")
	if not env.is_valid_int():
		return
	var define_id := int(env)
	var vm: Node = load("res://src/script/ScriptVM.gd").new()
	add_child(vm)
	vm.setup(current_map, dialogue, fader, shop_ui, battle_ui, minigame_ui, ending_ui)
	vm.float_text = float_text
	vm.run(define_id, 302)
	_log_hero_cha("define-start")
	await vm.finished
	_log_hero_cha("define-end")

func _run_dress_check() -> void:
	var hero = current_map.player if current_map != null else null
	if hero == null:
		print("[dress] no player entity")
		return
	print("[dress] before: cha_block=", hero.cha_block, " override=", GameState.entity_overrides.get(0, {}))
	# 先留一份「换装前」的 sav.8，稍后用来验证反方向（读旧档要能退回原造型）。
	GameState.save_game(8)
	hero.set_cha_pic(1)
	GameState.set_entity_state(0, "cha_pic", 1)
	print("[dress] after SetChaPic(0,1): cha_block=", hero.cha_block,
		" override=", GameState.entity_overrides.get(0, {}))
	# 换装自检要验证「重新进入同一张地图后造型仍在」：地图是独立场景，
	# 重进 = 重新挂载场景实例（与玩家从门外再走回来等价）。
	var scene_now := int(current_map.scene_id)
	_mount_scene(scene_now, Vector2i(-1, -1), 0)
	var hero2 = current_map.player
	print("[dress] after scene reload: cha_block=", hero2.cha_block if hero2 != null else -1,
		" expected=1")
	# 存档 → 清空 → 读档
	GameState.save_game(9)
	var saved_override: Dictionary = GameState.entity_overrides.get(0, {}).duplicate()
	GameState.entity_overrides.erase(0)
	var loaded := GameState.load_game(9)
	print("[dress] save/load ok=", loaded,
		" override_before=", saved_override,
		" override_after=", GameState.entity_overrides.get(0, {}))
	if loaded:
		_mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
		await get_tree().process_frame
		var hero3 = current_map.player if current_map != null else null
		print("[dress] after load+mount: cha_block=", hero3.cha_block if hero3 != null else -1,
			" expected=1")
	# 只走原版 sav.9：删掉 JSON 让 load_game 回落到 load_native
	var json_path := GameState.save_path(9)
	if FileAccess.file_exists(json_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(json_path))
	GameState.entity_overrides.erase(0)
	var native_loaded := GameState.load_native(9)
	var segments := TKSSaveCodec.load_sav(GameState.native_save_path(9))
	var fields := {}
	if segments.has("tkmats") and int(segments["tkmats"].size()) >= TKSSaveCodec.TKMAT_SIZE:
		var mats: PackedByteArray = segments["tkmats"]
		var offsets := {
			"d13": GameState.TKMAT_D13_OFFSET, "d14": GameState.TKMAT_D14_OFFSET,
			"d16": GameState.TKMAT_D16_OFFSET, "d17": GameState.TKMAT_D17_OFFSET,
			"d51": GameState.TKMAT_D51_OFFSET, "d52": GameState.TKMAT_D52_OFFSET,
			"d53": GameState.TKMAT_D53_OFFSET,
		}
		for field in offsets:
			fields[field] = mats.decode_s32(int(offsets[field]))
	print("[dress] native-only ok=", native_loaded, " sav_fields=", fields,
		" override=", GameState.entity_overrides.get(0, {}))
	if native_loaded:
		_mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
		await get_tree().process_frame
		var hero4 = current_map.player if current_map != null else null
		print("[dress] after native load+mount: cha_block=",
			hero4.cha_block if hero4 != null else -1, " expected=1")
	# 再切三个场景，确认造型一路保持
	for scene_id in [2, 3, 12]:
		_mount_scene(scene_id, Vector2i(-1, -1), 0)
		await get_tree().process_frame
		var h = current_map.player if current_map != null else null
		print("[dress] scene ", scene_id, " cha_block=", h.cha_block if h != null else -1,
			" override=", GameState.entity_overrides.get(0, {}))
	# 反方向：读回换装前的那份 sav（TKMat 里没有 cha 变化），
	# 内存里残留的 cha_pic 覆盖必须被清掉，否则造型会赖在 Cha 1。
	if FileAccess.file_exists(GameState.native_save_path(8)):
		var reverted := GameState.load_native(8)
		print("[dress] pre-dress sav load=", reverted, " override=", GameState.entity_overrides.get(0, {}))
		if reverted:
			_mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)
			await get_tree().process_frame
			var hero5 = current_map.player if current_map != null else null
			print("[dress] after pre-dress load+mount: cha_block=",
				hero5.cha_block if hero5 != null else -1, " expected=147")

func _debug_show_dialog() -> void:
	var env := OS.get_environment("SANGUO_DIALOG")
	if not env.is_valid_int():
		return
	var text_id := int(env)
	var speaker_id := int(OS.get_environment("SANGUO_DIALOG_SPEAKER")) if OS.get_environment("SANGUO_DIALOG_SPEAKER").is_valid_int() else 34
	dialogue.show_line(GameData.speaker_name(speaker_id), GameData.display_text(text_id), speaker_id, text_id)
	var item_env := OS.get_environment("SANGUO_DIALOG_ITEM")
	if item_env.is_valid_int() and float_text != null:
		GameState.add_item(int(item_env), 1)
		float_text.push(9 if int(item_env) == 10000 else 10)
		print("[dialog] pushed toast item=", item_env, " last_acq=", GameState.last_acquired)

## 物品发放链路自检：验证「弹提示」与「真的入包/卸装」是同一次调用，
## 并覆盖脚本里真实存在的三种用法：正数入包、金钱、qty=-1 没收装备。
func _run_grant_check() -> void:
	var ch := GameState.character(0)
	# 1) 正数入包
	GameState.items.clear()
	GameState.grant_item(8001, 1)
	print("[grant] item 8001 bag=", GameState.item_count(8001),
		" tmpl=", GameData.segments_plain_text(GameData.display_segments(10)))
	# 2) 叠加 + 上限 99
	GameState.items.clear()
	GameState.grant_item(8070, 60)
	GameState.grant_item(8070, 60)
	print("[grant] stack 8070 =", GameState.item_count(8070), "(原版上限 99)")
	# 3) 金钱
	var before := GameState.money
	GameState.grant_item(10000, 250)
	print("[grant] money ", before, " -> ", GameState.money,
		" tmpl=", GameData.segments_plain_text(GameData.display_segments(9)))
	# 4) qty=-1：从队员身上没收装备（库存里本来没有）
	GameState.items.clear()
	ch.equipment = [0, 0, 0, 0]
	GameState._apply_equipment_stats(ch)
	var base_atk := int(ch.atk)
	ch.equipment = [301, 0, 0, 0]
	GameState._apply_equipment_stats(ch)
	var eq_atk := int(ch.atk)
	GameState.grant_item(301, -1)
	print("[grant] remove -1: slot=", ch.equipment[0], " bag=", GameState.item_count(301),
		" atk base=", base_atk, " equipped=", eq_atk, " after=", int(ch.atk))
	ch.equipment = [0, 0, 0, 0]
	GameState._apply_equipment_stats(ch)

func _run_selfcheck() -> void:
	if OS.get_environment("SANGUO_ITEMCHECK") == "1":
		_run_item_check()
	if OS.get_environment("SANGUO_TEXTCHECK") == "1":
		_run_text_check()
	if OS.get_environment("SANGUO_GRANTCHECK") == "1":
		_run_grant_check()
	var ch := GameState.character(0)
	print("[selfcheck] skill44 tree=", GameData.skill_tree_refs(44), " ready=", GameData.skill_tree_ready(ch, 44))
	ch.jp = 99999
	ch.skill_states[44] = 10
	print("[selfcheck] learn44=", GameState.learn_skill(0, 44), " state=", ch.skill_states.get(44))
	var before_atk := int(ch.eva)
	print("[selfcheck] passive303 effect=", GameData.skill_passive_effect(303))
	ch.passives.append(334)
	GameState._apply_equipment_stats(ch)
	print("[selfcheck] eva ", before_atk, " -> ", ch.eva, " (>0 means 飘浮 +10%)")
	for scene_id in [1, 7, 17, 103, 144, 200, 220]:
		print("[selfcheck] scene ", scene_id, " bgm=", GameData.scene_default_music(scene_id))
	var kon := GameData.skill_kon_shape(0, 44)
	print("[selfcheck] kon44=", kon)
	print("[selfcheck] kon44 hp_mult(atk24)=", battle_ui._kon_hp_damage_multiplier(int(kon["hp_damage"]), {"atk": 24}, {"hp": 100}, 44))
	print("[selfcheck] resource 1030 of 200=", battle_ui._kon_resource_amount(1030, 200), " 80=", battle_ui._kon_resource_amount(80, 200))
	print("[selfcheck] item rights: 8070(btl)=", GameState.can_use_item(0, 8070, true), " 8006(btl/non)=", GameState.can_use_item(0, 8006, true), "/", GameState.can_use_item(0, 8006, false))
	print("[selfcheck] tkact sounds(attack hero)=", GameData.attack_sound_events(0).size())
	print("[selfcheck] money cap=", GameState.MONEY_CAP, " mail patch=", GameData.define_body(94109954).contains("AddTeamJP(50)"),
		" reward doubled=", GameData.define_body(94109954).contains("GetItem(10000,600)"))
	for character_id in [1, 11, 30]:
		var member := GameState.character(character_id)
		print("[selfcheck] char", character_id, " lv=", member.level, " base_hp=", member.base_hp, " max_hp=", member.max_hp,
			" base_atk=", member.base_atk, " atk=", member.atk, " eva=", member.eva, " slots=", member.skill_slots)
	_check_mail_reward()
	_run_save_codec_check()
	get_tree().quit()

## 送信结算段（DEFINE 94109954）补丁的运行时验证：解析打完补丁的正文并真正执行奖励指令。
func _check_mail_reward() -> void:
	var vm: Node = load("res://src/script/ScriptVM.gd").new()
	add_child(vm)
	var ast: Array = vm._get_ast(94109954, GameData.define_body(94109954))
	var reward: Array = []
	_collect_commands(ast, ["GetItem", "AddTeamJP"], reward)
	GameState.reset_new_game()
	for statement in reward:
		vm._exec_cmd(String(statement["name"]), statement["args"])
	print("[selfcheck] mail reward money=", GameState.money, " jp=", int(GameState.character(0).get("jp", 0)),
		" cmds=", reward.size())
	var reachable: Array = []
	for chain in 3:
		for stage in range(0, GameData.entity_max_stage(1436, chain) + 1):
			reachable.append(GameData.entity_stage_define(1436, chain, stage))
	print("[selfcheck] mail defines reachable=", reachable, " has_reward_stage=", reachable.has(94109954))
	GameState.add_money(50000)
	var past_old_cap := GameState.money
	GameState.add_money(9999999)
	print("[selfcheck] money past 30000=", past_old_cap, " capped=", GameState.money, " cap=", GameState.MONEY_CAP)
	vm.queue_free()

func _collect_commands(nodes: Array, names: Array, out: Array) -> void:
	for statement in nodes:
		if not statement is Dictionary:
			continue
		if names.has(String(statement.get("name", ""))):
			out.append(statement)
		for key in ["body", "else_body"]:
			var branch = statement.get(key)
			if branch is Array:
				_collect_commands(branch, names, out)

func _run_save_codec_check() -> void:
	var path := "/Users/tianzuoxin/Desktop/sanguo/source/真三国群侠传/Save/sav.1"
	var seg := TKSSaveCodec.load_sav(path)
	if seg.is_empty():
		print("[selfcheck] sav.1 decode failed")
		return
	var raw: PackedByteArray = seg["warpc"]
	var rec_offset: int = 1 * TKSSaveCodec.WARPC_REC
	var words: Array = []
	for i in range(0, 12):
		words.append(TKSSaveCodec.read_i16(raw, rec_offset + i * 2))
	print("[selfcheck] sav.1 raw char1 w0..11=", words)
	print("[selfcheck] sav.1 A=", seg["block_a"].size(), " B=", seg["block_b"].size(), " C=", seg["warpc"].size())
	var state := TKSSaveCodec.to_state(seg)
	print("[selfcheck] sav.1 gold=", state["money"], " party=", state["party"], " flags=", state["flags"].size(), " items=", state["items"].size())
	var probe_id := 1
	var probe: Dictionary = state["characters"].get(str(probe_id), {})
	if not probe.is_empty():
		print("[selfcheck] sav.1 char", probe_id, " lv=", probe["level"], " hp=", probe["hp"], "/", probe["max_hp"],
			" equipment=", probe["equipment"], " slots=", probe["skill_slots"])
	var out := TKSSaveCodec.from_state(state, seg["block_a"], seg["block_b"], seg["warpc"])
	var ok := TKSSaveCodec.save_sav("/tmp/rt1.sav", out["block_a"], out["block_b"], out["warpc"])
	var seg2 := TKSSaveCodec.load_sav("/tmp/rt1.sav")
	print("[selfcheck] roundtrip ok=", ok,
		" A=", seg2["block_a"] == seg["block_a"],
		" B=", seg2["block_b"] == seg["block_b"],
		" C=", seg2["warpc"] == seg["warpc"])
	_print_diff("A", seg["block_a"], seg2["block_a"])
	_print_diff("B", seg["block_b"], seg2["block_b"])
	_print_diff("C", seg["warpc"], seg2["warpc"])
	# 原生存档接入：用 codec 直接写 /tmp，避免污染 user:// 存档槽
	var native_state := {
		"flags": {}, "variables": {}, "switches": {}, "results": {}, "notes": {},
		"items": {"8037": 2}, "money": 12345, "party": [0, 1],
		"characters": {}, "current_scene": 7, "counters": {"12": 3, "15": 9},
		# dword_755B5C：受控实体必须能过原生存档往返（SetPlayer 后切场景/存档要保住）。
		"current_char": 448,
	}
	var a := PackedByteArray()
	a.resize(TKSSaveCodec.SEG1_SIZE)
	var b2 := PackedByteArray()
	b2.resize(TKSSaveCodec.SEG2_SIZE)
	var c2 := PackedByteArray()
	c2.resize(TKSSaveCodec.WARPC_REC * TKSSaveCodec.WARPC_COUNT)
	var built2 := TKSSaveCodec.from_state(native_state, a, b2, c2)
	var wrote := TKSSaveCodec.save_sav("/tmp/native9.sav", built2["block_a"], built2["block_b"], built2["warpc"])
	var reread := TKSSaveCodec.to_state(TKSSaveCodec.load_sav("/tmp/native9.sav"))
	print("[selfcheck] native current_char=", reread.get("current_char", -1), " (expect 448)")
	print("[selfcheck] native write=", wrote, " read money=", reread["money"],
		" scene=", reread["current_scene"], " party=", reread["party"],
		" items=", reread["items"], " counters=", reread["counters"])

func _print_diff(tag: String, before: PackedByteArray, after: PackedByteArray) -> void:
	var diff := 0
	var samples: Array = []
	for i in mini(before.size(), after.size()):
		if before[i] != after[i]:
			diff += 1
			if samples.size() < 6:
				samples.append([i, before[i], after[i]])
	print("[selfcheck] diff ", tag, " count=", diff, " first=", samples)

func _on_menu_load_requested() -> void:
	if fader != null and fader.has_method("clear"):
		fader.clear()
	changing = false
	_mount_scene(GameState.current_scene, GameState.player_pos, GameState.player_dir)

func _on_menu_member_dismissed(member_id: int) -> void:
	if current_map == null or not is_instance_valid(current_map):
		return
	var linked := int(GameData.warpc(member_id).get("entity_link", 0))
	if linked > 0:
		current_map.restore_entity_at_origin(linked)

## 地图 = 独立场景（`res://src/map/scenes/map_NNN.tscn`，全部继承 MapScene.tscn）。
## 换地图就是换场景实例：不再对同一个 MapScene 反复 load_scene 改内部状态。
func _mount_scene(scene_id: int, spawn: Vector2i, direction: int) -> void:
	if current_map != null and is_instance_valid(current_map):
		map_host.remove_child(current_map)
		current_map.queue_free()
		current_map = null
	var scene_path := MapScene.scene_path_for(scene_id)
	if not ResourceLoader.exists(scene_path):
		push_error("Main: no map scene for scene %d (%s)" % [scene_id, scene_path])
		return
	var map_scene: PackedScene = load(scene_path)
	var map = map_scene.instantiate()
	map.name = "Map"
	map.setup(dialogue, fader, shop_ui, battle_ui, minigame_ui, ending_ui)
	map.float_text = float_text
	# 原版指针在 Main 里只有一份（0x8242C8 等全局），地图只负责决定块号。
	map.game_cursor = game_cursor
	if game_cursor != null:
		# 进入地图才接管指针（Cur.JVG）；标题/菜单仍用系统指针。
		game_cursor.set_active(true)
	map_host.add_child(map)
	map.scene_change_requested.connect(_on_scene_change_requested)
	map.game_over_requested.connect(_on_game_over)
	current_map = map
	map.enter(spawn, direction)
	_log_hero_cha("after-mount")
	var music := GameState.music_for_scene(scene_id)
	if music < 0:
		music = GameData.scene_default_music(scene_id)
	if music >= 0:
		Audio.play_bgm(music)
	else:
		Audio.stop_bgm()

func _on_game_over() -> void:
	if changing:
		return
	changing = true
	if fader != null and fader.has_method("fade_out"):
		await fader.fade_out(Color(0.3, 0.02, 0.02), 0.4)
	await _return_to_title()
	changing = false

func _on_scene_change_requested(scene_id: int, x: int, y: int, direction: int) -> void:
	if changing:
		return
	changing = true
	call_deferred("_apply_scene_change", scene_id, x, y, direction)

func _apply_scene_change(scene_id: int, x: int, y: int, direction: int) -> void:
	print("ChangeScene -> ", scene_id, " spawn=(", x, ",", y, ") dir=", direction)
	if fader != null and fader.has_method("fade_out"):
		await fader.fade_out(Color.BLACK, 0.16)
	_mount_scene(scene_id, Vector2i(x, y), direction)
	if fader != null and fader.has_method("fade_in"):
		await fader.fade_in(Color.BLACK, 0.2)
	changing = false

func _process(delta: float) -> void:
	# 菜单打开时 get_tree().paused = true，process 的 delta 会归零；
	# 暂停时改用真实帧间隔计时，否则调试点击永远等不到触发时刻。
	var ui_delta := get_process_delta_time() if get_tree().paused else delta
	if ui_delta <= 0.0:
		ui_delta = 1.0 / 60.0
	if not debug_menu_click.is_empty() and not bool(debug_menu_click.done):
		if game_menu == null or not game_menu.visible:
			print("[debug] menu click waiting: menu_visible=", game_menu != null and game_menu.visible,
				" paused=", get_tree().paused, " ui_delta=", ui_delta)
		if game_menu != null and game_menu.visible:
			debug_menu_click_timer += ui_delta
		if game_menu != null and game_menu.visible and debug_menu_click_timer >= float(debug_menu_click.time):
			debug_menu_click.done = true
			print("[debug] menu click ", debug_menu_click.x, ",", debug_menu_click.y,
				" page=", game_menu._page, " item_cat=", game_menu._item_category)
			game_menu._on_click(Vector2(float(debug_menu_click.x), float(debug_menu_click.y)))
			print("[debug] menu click after page=", game_menu._page, " item_cat=", game_menu._item_category)
	if debug_menu_detail_row >= 0 and not debug_menu_detail_done and game_menu != null and game_menu.visible:
		# 等分类点击（SANGUO_MENU_CLICK）先切好页，再选中行。
		debug_menu_detail_timer += ui_delta
		if debug_menu_detail_timer >= 1.2 and (game_menu._page == 2 or game_menu._page == 3):
			debug_menu_detail_done = true
			var rows: Array = game_menu._inventory_rows(game_menu._item_category)
			if debug_menu_detail_row < rows.size():
				game_menu._item_row = debug_menu_detail_row
				game_menu._detail_item = int(rows[debug_menu_detail_row])
				game_menu._canvas.queue_redraw()
				print("[debug] menu detail row=", debug_menu_detail_row,
					" item=", game_menu._detail_item,
					" desc=", GameData.item_description(game_menu._detail_item).replace("\n", " / "))
	if debug_save_slot >= 0 and not debug_save_done:
		debug_save_timer += delta
		if debug_save_timer >= debug_save_at:
			debug_save_done = true
			var saved := GameState.save_game(debug_save_slot)
			print("[debug] save slot ", debug_save_slot, " ok=", saved)
	if debug_exit_at > 0.0:
		# 用墙钟计时：Engine.time_scale（战斗倍速）会放大 delta，
		# 否则 SANGUO_EXIT_AT 会在加速战斗里被提前耗尽。
		debug_exit_timer += _wall_delta(delta)
		if debug_exit_timer >= debug_exit_at:
			get_tree().quit()
	if not get_tree().paused:
		elapsed += delta
		if title_screen == null or not title_screen.visible:
			GameState.play_seconds += delta
		_update_press_plan()
		_update_key_plan()
		if debug_menu_at >= 0.0 and elapsed >= debug_menu_at and game_menu != null and not game_menu.visible:
			debug_menu_at = -1.0
			game_menu.open(debug_menu_page)
		if debug_encounter >= 0 and not debug_encounter_done and elapsed >= 1.2 and current_map != null:
			debug_encounter_done = true
			current_map.debug_encounter(debug_encounter)
		if not debug_gate_check.is_empty() and not debug_gate_done and elapsed >= 1.0 and current_map != null:
			debug_gate_done = true
			var parts := debug_gate_check.split(",", false)
			if parts.size() >= 3:
				var gx := int(parts[0])
				var gy := int(parts[1])
				var gid := int(parts[2])
				print("[gate] before=", current_map.l2_at(gx, gy))
				current_map.set_entity_block(gid, true)
				print("[gate] blocked=", current_map.l2_at(gx, gy), " walk=", current_map.can_walk(Vector2(gx, gy), null))
				current_map.set_entity_block(gid, false)
				print("[gate] opened=", current_map.l2_at(gx, gy), " walk=", current_map.can_walk(Vector2(gx, gy), null))
		if debug_selfcheck and not debug_selfcheck_done and elapsed >= 1.0:
			debug_selfcheck_done = true
			_run_selfcheck()
		if OS.get_environment("SANGUO_DRESSSCRIPT").is_valid_int() and not _dress_check_done and elapsed >= 1.0:
			_dress_check_done = true
			_debug_run_define()
		if OS.get_environment("SANGUO_DRESSCHECK") == "1" and not _dress_check_done and elapsed >= 1.0:
			_dress_check_done = true
			_dress_check_pending = true
		if OS.get_environment("SANGUO_SEQCHECK") == "1" and not _walk_check_started and elapsed >= 1.0:
			_walk_check_started = true
			_run_seq_check()
		if OS.get_environment("SANGUO_WALKCHECK") == "1" and not _walk_check_started and elapsed >= 1.0:
			_walk_check_started = true
			# 必须独立于 selfcheck 触发：_run_selfcheck 末尾会 quit()。
			_run_walk_check()
		_tick_walk_check(delta)
		if _dress_check_pending:
			_dress_check_pending = false
			await _run_dress_check()
		if not OS.get_environment("SANGUO_DIALOG").is_empty() and not debug_dialog_done and elapsed >= 1.0:
			debug_dialog_done = true
			_debug_show_dialog()
		if not debug_click.is_empty() and not bool(debug_click.done) and elapsed >= float(debug_click.time) and current_map != null:
			debug_click.done = true
			current_map.handle_world_click(Vector2(float(debug_click.x), float(debug_click.y)))
		# 战斗全灭会走 _on_game_over → _return_to_title，此时 current_map 已被释放。
		if debug_walk_seg_index < debug_walk_segments.size() and current_map != null and is_instance_valid(current_map):
			var seg: Dictionary = debug_walk_segments[debug_walk_seg_index]
			var scene_ok: bool = int(seg.scene) < 0 or int(seg.scene) == int(current_map.scene_id)
			# 本段的走路指令是在哪个场景下达的：段目标若是跨场景传送口，
			# 场景一变就说明已经穿过去了，本段完成。
			if debug_walk_scene_started >= 0 and int(current_map.scene_id) != debug_walk_scene_started:
				debug_walk_scene_started = -1
				debug_walk_retry_timer = 0.0
				debug_walk_seg_index += 1
				print("[walkto] portal crossed, segment ", debug_walk_seg_index, "/", debug_walk_segments.size(), " done")
			elif scene_ok and elapsed >= float(seg.time) and _debug_controllable() and not current_map.walk_in_progress():
				# 上一段可能是被剧情脚本打断的（脚本把玩家挪走了），这时不能直接
				# 跳下一段，否则后面的目标会在错误位置起算、整条路线作废。
				# 只有站在目标格上、或本段目标本身就是跨场景传送口时才推进，
				# 否则原地重走这一段。
				var goal := Vector2i(int(seg.x), int(seg.y))
				var here := Vector2i(int(current_map.player.position.x), int(current_map.player.position.y))
				if here.distance_to(goal) <= 2:
					debug_walk_scene_started = -1
					debug_walk_retry_timer = 0.0
					debug_walk_seg_index += 1
					print("[walkto] segment ", debug_walk_seg_index, "/", debug_walk_segments.size(), " done")
				else:
					debug_walk_retry_timer += delta
					if debug_walk_retry_timer >= 1.0:
						debug_walk_retry_timer = 0.0
						print("[walkto] segment ", debug_walk_seg_index + 1, "/", debug_walk_segments.size(),
							" scene=", current_map.scene_id, " -> (", seg.x, ",", seg.y, ")")
						debug_walk_scene_started = int(current_map.scene_id)
						current_map.debug_walk_towards(Vector2(float(seg.x), float(seg.y)))
						# 目标不可达（落在墙里/被围死）时不重试，直接跳过这一段，
						# 否则每秒钟重规划一次、整条路线卡死在这里。
						if not current_map.walk_in_progress():
							debug_walk_seg_index += 1
							print("[walkto] segment unreachable, skip to ", debug_walk_seg_index, "/", debug_walk_segments.size())
		if not debug_shop.is_empty() and not debug_shop_opened and shop_ui != null:
			debug_shop_timer += delta
			if debug_shop_timer >= 1.0:
				debug_shop_opened = true
				var parts := debug_shop.split(",", false)
				shop_ui.open(int(parts[0]) if parts.size() > 0 else 1,
					int(parts[1]) if parts.size() > 1 else 1,
					int(parts[2]) if parts.size() > 2 else 0)
		if debug_battle >= 0 and not debug_battle_started and elapsed >= 0.6 and battle_ui != null:
			debug_battle_started = true
			_start_debug_battle(debug_battle)
		if debug_load_slot >= 0 and not debug_load_done and elapsed >= 1.0:
			debug_load_done = true
			var loaded := GameState.load_game(debug_load_slot)
			print("[debug] load slot ", debug_load_slot, " ok=", loaded, " ov=", GameState.entity_overrides.get(903, {}))
			if loaded:
				_on_menu_load_requested()
				# 读档会重建地图并重置 elapsed 语义，菜单延迟要重新起算，
				# 否则 SANGUO_MENU 的绝对时间点早已过去，菜单永远打不开。
				if menu_delay_after_load > 0.0:
					debug_menu_at = elapsed + menu_delay_after_load
					menu_delay_after_load = -1.0
		if debug_minigame >= 0 and not debug_minigame_done and elapsed >= 0.8 and minigame_ui != null:
			debug_minigame_done = true
			_start_debug_minigame(debug_minigame)
		if debug_ending >= 0 and not debug_ending_done and elapsed >= 1.6 and ending_ui != null:
			debug_ending_done = true
			ending_ui.show_ending(debug_ending)
		if debug_weather >= 0 and not debug_weather_done and elapsed >= 1.0 and current_map != null:
			debug_weather_done = true
			current_map.set_weather(debug_weather, true)
		if auto_mode and dialogue != null and dialogue.visible:
			auto_timer += delta
			if auto_timer >= 0.18:
				auto_timer = 0.0
				dialogue.advance_now()
		if debug_trace:
			debug_trace_timer += delta
			if debug_trace_timer >= 0.5:
				debug_trace_timer = 0.0
				_print_trace()
		_tick_play_script(delta)
	if not shot_path.is_empty() and not shot_taken:
		shot_timer += delta
		if shot_timer >= shot_delay:
			shot_taken = true
			_capture_screenshot()
	_update_cursor_debug()

## 像玩家一样分步推进剧情的执行器（SANGUO_PLAY）。只在拿到控制权后推进：
## 剧情锁定 / 对话 / 模态 UI 期间一律不动作，与原版「玩家点不了」一致。
## 墙钟 delta：Engine.time_scale 为战斗倍速时会放大 _process 的 delta，
## 而超时/退出这类验收计时必须按真实秒数算。
func _wall_delta(delta: float) -> float:
	var scale := Engine.time_scale
	return delta / scale if scale > 0.0 else delta

func _tick_play_script(delta: float) -> void:
	if play_spec.is_empty():
		return
	if play_driver == null:
		play_driver = PlayScriptScript.new()
		play_driver.name = "PlayScript"
		add_child(play_driver)
		play_driver.setup(self)
		play_driver.load_spec(play_spec)
		var env_timeout := OS.get_environment("SANGUO_PLAY_TIMEOUT")
		if env_timeout.is_valid_float():
			play_driver.timeout_seconds = maxf(5.0, float(env_timeout))
		print("[play] loaded ", play_driver.steps.size(), " steps")
	if play_driver.finished_all():
		return
	if current_map == null or not is_instance_valid(current_map):
		return
	play_driver.tick(_wall_delta(delta) if not get_tree().paused else 0.0)

## 验收用：把指针钉在 cursor_plan 的当前世界坐标点，并打印当前 Cur.JVG 块号。
## 世界坐标 → 屏幕坐标按当前 Camera2D 换算，这样「隐藏物品上的抓取手势」
## 可以用固定坐标复现，不必真的移动鼠标。
func _update_cursor_debug() -> void:
	if game_cursor == null:
		return
	var pinned := Vector2(-1, -1)
	for item in cursor_plan:
		if elapsed >= float(item.time):
			pinned = item.pos
	if pinned.x >= 0.0 and current_map != null and is_instance_valid(current_map):
		var cam = current_map.camera
		if cam != null:
			var center: Vector2 = cam.get_screen_center_position()
			var half: Vector2 = get_viewport().get_visible_rect().size * 0.5
			game_cursor.set_override_screen(pinned - center + half)
	if debug_cursor_log:
		var block := int(game_cursor.block)
		if block != _cursor_log_block:
			_cursor_log_block = block
			var frames := GameData.cursor_frames(block)
			var png := "" if frames.is_empty() else String(frames[0].get("png", ""))
			print("[cursor] block=", block, " frames=", frames.size(), " png=", png,
				" world=", pinned, " state=", game_cursor.current_state())

func _start_debug_battle(battle_id: int) -> void:
	var result: int = await battle_ui.open(battle_id)
	print("[debug] battle ", battle_id, " finished result=", result)

func _start_debug_minigame(type: int) -> void:
	var score: int = await minigame_ui.open(type)
	print("[debug] minigame ", type, " score=", score)

func _on_ending_closed() -> void:
	if current_map != null and is_instance_valid(current_map):
		map_host.remove_child(current_map)
		current_map.queue_free()
		current_map = null
	Audio.stop_bgm()
	if fader != null and fader.has_method("clear"):
		fader.clear()
	get_tree().paused = false
	_show_title()

func _return_to_title() -> void:
	if current_map != null and is_instance_valid(current_map):
		map_host.remove_child(current_map)
		current_map.queue_free()
		current_map = null
	# 回到标题就交还系统指针（Cur.JVG 只在有地图时接管）。
	if game_cursor != null:
		game_cursor.set_active(false)
	Audio.stop_bgm()
	if fader != null and fader.has_method("clear"):
		fader.clear()
	get_tree().paused = false
	_show_title()

## 只读诊断：把「玩家能不能动」的全部判据打出来。只看状态，不改变任何行为。
func _print_trace() -> void:
	if current_map == null:
		print("[trace] map=null")
		return
	var vm_ids: Array = current_map.vm_scripts.keys()
	var vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	print("[trace] t=%.1f scene=%d pos=%s dir=%d locked=%s player_act=%s modal=%s dlg=%s vms=%s moving=%s input=%s depth=%d" % [
		elapsed, current_map.scene_id,
		str(current_map.player.position) if current_map.player != null else "null",
		current_map.player.direction if current_map.player != null else -1,
		str(current_map.input_locked), str(current_map.player_act),
		str(current_map.ui_modal_open()),
		str(dialogue != null and dialogue.visible),
		str(vm_ids), str(current_map.player.moving if current_map.player != null else false),
		str(vec), current_map.player_priority() if current_map.player != null else -1,
	])
	if OS.get_environment("SANGUO_FLAG_TRACE") == "1":
		print("[flags] 0=%d 1=%d 2=%d 146=%d 349=%d 353=%d 360=%d" % [
			GameState.get_flag(0), GameState.get_flag(1), GameState.get_flag(2),
			GameState.get_flag(146), GameState.get_flag(349),
			GameState.get_flag(353), GameState.get_flag(360)])
		var owned: Array = []
		for ding_id in range(8053, 8062):
			if GameState.item_count(ding_id) > 0:
				owned.append(ding_id)
		print("[dings] %s" % str(owned))

func _capture_screenshot() -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(shot_path)
	print("SANGUO_SHOT saved=", shot_path, " error=", error)
	get_tree().quit()

## 调试宿主用：玩家此刻能否被真实操作（剧情锁/模态 UI/对话都排除）。
func _debug_controllable() -> bool:
	if current_map == null:
		return false
	return not current_map.input_locked and current_map.player_act \
		and not current_map.ui_modal_open() \
		and not (dialogue != null and dialogue.visible)

func _update_press_plan() -> void:
	for item in interact_plan:
		if item.done or elapsed < item.time or current_map == null:
			continue
		var want_scene := int(item.scene)
		if want_scene >= 0 and want_scene != int(current_map.scene_id):
			continue
		# 必须在玩家真的能操作、且已经走到目标身边时再交互，
		# 否则剧情锁或半路触发都点不到人。
		# 只看「是否真的锁住玩家」：有些 A 链脚本是每 tick 重跑的桩（End(0)），
		# vm_scripts 永远不空，但不能因此判定玩家不可操作。
		if current_map.input_locked or not current_map.player_act:
			continue
		if current_map.walk_in_progress():
			continue
		var target = current_map.entities.get(int(item.entity))
		if target != null and not current_map.within_interact_range(target):
			continue
		item.done = true
		print("[interact] plan fire entity=", item.entity, " scene=", current_map.scene_id)
		current_map.debug_interact(item.entity)
	for item in press_plan:
		var action: String = item.action
		var should_hold: bool = elapsed >= item.start and elapsed < item.end
		if should_hold and not held_actions.has(action):
			held_actions[action] = true
			Input.action_press(action)
		elif not should_hold and held_actions.has(action):
			held_actions.erase(action)
			Input.action_release(action)

func _update_key_plan() -> void:
	while key_plan_index < key_plan.size() and elapsed >= float(key_plan[key_plan_index].time):
		var key_name := String(key_plan[key_plan_index].key)
		key_plan_index += 1
		var code := OS.find_keycode_from_string(key_name)
		if code == KEY_NONE:
			continue
		var down := InputEventKey.new()
		down.keycode = code
		down.physical_keycode = code
		down.pressed = true
		Input.parse_input_event(down)
		var up := InputEventKey.new()
		up.keycode = code
		up.physical_keycode = code
		up.pressed = false
		Input.parse_input_event(up)

func _setup_input() -> void:
	_add_action("move_up", [KEY_W, KEY_UP])
	_add_action("move_down", [KEY_S, KEY_DOWN])
	_add_action("move_left", [KEY_A, KEY_LEFT])
	_add_action("move_right", [KEY_D, KEY_RIGHT])
	_add_action("skip_cutscene", [KEY_ESCAPE])
	_add_action("open_menu", [KEY_TAB])

func _add_action(action: StringName, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if key_event.keycode == KEY_F11:
			get_viewport().set_input_as_handled()
			_toggle_fullscreen()
			return
	if title_screen != null and title_screen.visible:
		return
	if ending_ui != null and ending_ui.visible:
		return
	if minigame_ui != null and minigame_ui.visible:
		return
	if game_menu == null or game_menu.visible or changing:
		return
	if battle_ui != null and battle_ui.visible:
		return
	if dialogue != null and dialogue.visible:
		return
	if current_map == null or not is_instance_valid(current_map):
		return
	if not current_map.vm_scripts.is_empty():
		return
	var wants_menu := false
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		wants_menu = mouse.pressed and mouse.button_index == MOUSE_BUTTON_RIGHT
	elif event.is_action_pressed("open_menu"):
		wants_menu = true
	if wants_menu:
		get_viewport().set_input_as_handled()
		game_menu.open()
