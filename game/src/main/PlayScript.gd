extends Node
class_name PlayScript
## 「像玩家一样操作」的步骤脚本执行器。
##
## 设计原则：**不直接改状态**。每个步骤只调用玩家会用到的入口——
##   walk      → MapScene.debug_walk_towards（与方向键同一套 _move_player / can_walk）
##   interact  → MapScene.debug_interact（与鼠标左键点 NPC 同一入口 _interact_with）
##   choice    → DialogueBox._choose（与点选项按钮同一入口）
##   advance   → DialogueBox.advance_now（与按确认键同一入口）
##   menu      → GameMenu.open / _on_click（与右键开菜单、鼠标点菜单同一入口）
## 这样脚本跑得通 = 玩家真的能点得通；跑不通就说明是真缺陷。
##
## 规范串格式："op:arg1,arg2;op:...;..."
## 例：walk:328,470;interact:2038@106;choice:0;advance;dump;save:3

## 单步超时（墙钟秒）。地图上反复遭遇战会把步数拖长，用 SANGUO_PLAY_TIMEOUT 覆盖。
var timeout_seconds := 240.0
const ARRIVE_EPSILON := 14.0

var main
var steps: Array = []
var index: int = 0
var step_timer: float = 0.0
var started: bool = false
var finished: bool = false
## 步骤日志，便于回放与验收。
var log_lines: Array = []
var failures: int = 0

func setup(main_node) -> void:
	main = main_node

func load_spec(spec: String) -> void:
	steps.clear()
	index = 0
	for raw in spec.split(";", false):
		var text := String(raw).strip_edges()
		if text.is_empty() or text.begins_with("#"):
			continue
		var op := text
		var args := ""
		if ":" in text:
			var head := text.split(":", true, 1)
			op = head[0].strip_edges()
			args = head[1]
		steps.append({"op": op, "args": args, "raw": text})

func has_steps() -> bool:
	return not steps.is_empty()

func finished_all() -> bool:
	return finished

## 每帧推进。返回 true 表示当前步骤刚刚完成（调用方可据此打日志）。
func tick(delta: float) -> bool:
	if finished or steps.is_empty():
		return false
	if index >= steps.size():
		finished = true
		print("[play] all steps done, failures=", failures)
		return true
	var step: Dictionary = steps[index]
	if not started:
		started = true
		step_timer = 0.0
		print("[play] step ", index + 1, "/", steps.size(), " ", step.raw,
			" scene=", -1 if _map() == null else int(_map().scene_id),
			" pos=", _player_pos())
		_begin(step)
		return false
	step_timer += delta
	var done := _poll(step, delta)
	if not done and step_timer > timeout_seconds:
		print("[play] TIMEOUT step ", index + 1, "/", steps.size(), " ", step.raw)
		failures += 1
		done = true
	if done:
		started = false
		index += 1
		if index >= steps.size():
			finished = true
			print("[play] all steps done, failures=", failures)
		return true
	return false

func _map():
	if main == null:
		return null
	var m = main.current_map
	if m == null or not is_instance_valid(m):
		return null
	return m

func _controllable() -> bool:
	if main == null:
		return false
	return bool(main._debug_controllable())

func _player_pos() -> Vector2:
	var m = _map()
	if m == null or m.player == null:
		return Vector2.ZERO
	return m.player.position

func _begin(step: Dictionary) -> void:
	var op := String(step.op)
	var args := String(step.args)
	match op:
		"walk":
			var parts := args.split(",", false)
			if parts.size() < 2:
				return
			var target := Vector2(float(parts[0]), float(parts[1]))
			var m = _map()
			if m == null:
				return
			step["scene"] = int(m.scene_id)
			m.debug_walk_towards(target)
		"interact":
			pass  # 需要等走到范围内，放到 _poll 里做
		"portal":
			var m = _map()
			if m != null:
				step["scene"] = int(m.scene_id)
		"choice":
			var box = main.dialogue
			if box != null and box._choice_active:
				box._choose(int(args))
		"advance":
			if main.dialogue != null and main.dialogue.visible:
				main.dialogue.advance_now()
		"menu":
			if main.game_menu != null:
				main.game_menu.open(args)
		"menuclose":
			if main.game_menu != null:
				main.game_menu.close()
		"click":
			var parts := args.split(",", false)
			if parts.size() >= 2 and main.game_menu != null and main.game_menu.visible:
				main.game_menu._on_click(Vector2(float(parts[0]), float(parts[1])))
		"eval":
			# 验收用：在真实工程上下文里求一个表达式（能访问 map/player/GameState）。
			var m2 = _map()
			print("[play] eval <", args, "> = ", main.get_script().get_global_name() if false else _eval_expr(args, m2))
		"dump":
			_dump()
		"save":
			# 与玩家右键存档走同一个 GameState.save_game；地图每帧已经把
			# 主角坐标写回 GameState.player_pos（MapScene._process），无需额外同步。
			var ok := GameState.save_game(int(args))
			print("[play] save slot ", int(args), " ok=", ok,
				" path=", ProjectSettings.globalize_path(GameState.save_path(int(args))),
				" err=", FileAccess.get_open_error())
		"assert":
			_assert(args)
		"wait":
			pass
		_:
			print("[play] unknown op ", op)

var _delta_last := 0.0

func _poll(step: Dictionary, delta: float) -> bool:
	_delta_last = delta
	var op := String(step.op)
	var args := String(step.args)
	match op:
		"walk":
			var parts := args.split(",", false)
			if parts.size() < 2:
				return true
			var target := Vector2(float(parts[0]), float(parts[1]))
			var m = _map()
			if m == null:
				return true
			# 剧情把玩家搬到别的场景后，本段目标作废（与 SANGUO_WALKTO 同一语义）：
			# 场景一变就认为这条走路已经「走完」，交给下一步。
			if int(step.get("scene", -1)) >= 0 and int(m.scene_id) != int(step["scene"]):
				return true
			if _player_pos().distance_to(target) <= ARRIVE_EPSILON:
				return true
			if not m.walk_in_progress() and _controllable():
				# 被剧情打断或路径被清空时重走一次（最多由 TIMEOUT 兜底）。
				m.debug_walk_towards(target)
			return false
		"interact":
			return _poll_interact(step, args)
		"portal":
			return _poll_portal(step, args, _delta_last)
		"choice":
			var box = main.dialogue
			return box == null or not box._choice_active
		"advance":
			return main.dialogue == null or not main.dialogue.visible
		"menu":
			return main.game_menu != null and main.game_menu.visible
		"menuclose":
			return main.game_menu == null or not main.game_menu.visible
		"click":
			# 点完等一帧让 UI 处理完再推进。
			return step_timer > 0.15
		"dump", "save", "assert":
			return true
		"wait":
			var seconds := float(args) if args.is_valid_float() else 1.0
			return step_timer >= seconds
	return true

## interact 支持三种写法：
##   interact:<entity>            当前场景，走到它旁边再交互
##   interact:<entity>@<scene>    指定场景生效（场景不对就一直等）
##   interact:<entity>@<scene>:<dist>  自定义落点距离
func _poll_interact(step: Dictionary, args: String) -> bool:
	var body := args
	var scene_filter := -1
	if "@" in body:
		var sp := body.split("@", false)
		body = sp[0]
		var tail := sp[1]
		if ":" in tail:
			var tp := tail.split(":", false)
			scene_filter = int(tp[0])
		else:
			scene_filter = int(tail)
	var entity_id := int(body)
	var m = _map()
	if m == null:
		return false
	if scene_filter >= 0 and int(m.scene_id) != scene_filter:
		return false
	if not _controllable():
		return false
	var target = m.entities.get(entity_id)
	if target == null:
		# 实体不在当前场景（跑错场景或还没 Enable），等超时。
		return false
	if bool(step.get("clicked", false)):
		# 点完之后要等这段剧情脚本真的演完（真人也是等对话结束才继续走），
		# 否则下一步的走路会被脚本的 SetWalk/SetPos 拽回原地。
		if not _controllable():
			return false
		if bool(m.vm_scripts.has(entity_id)):
			return false
		# 脚本刚结束的同一帧里 input_locked 可能还没刷新，多等两帧更稳。
		return step_timer >= 0.2
	if m.within_interact_range(target):
		if bool(m.vm_scripts.has(entity_id)):
			return false
		print("[play] interact entity=", entity_id, " pos=", m.player.position)
		# 走 debug_interact（= _interact_with），而不是 handle_world_click：
		# handle_world_click 先用 entity_at 做精灵像素命中，站在实体下方时
		# 点它自己的坐标可能被它/别的实体挡掉，点了没反应。
		m.debug_interact(entity_id)
		step["clicked"] = true
		step_timer = 0.0
		return false
	if not m.walk_in_progress():
		# 交互判定用曼哈顿距离（MapScene.within_interact_range），而且实体本身常
		# 站在不可走的地形上（许家村的卦签就在石墙里）。所以不是「走到实体身上」，
		# 而是在它的交互半径内找一格离玩家最近的**可走格**走过去。
		var cell := _approach_cell(m, target)
		if cell.x < 0:
			return false
		m.debug_walk_towards(Vector2(cell))
	return false

## 在实体交互半径内找离玩家最近的可走格（找不到返回 (-1,-1)）。
func _approach_cell(m, target) -> Vector2i:
	var limit: int = int(m.interact_distance(target))
	if limit <= 0:
		limit = 64
	var origin := Vector2i(int(target.position.x), int(target.position.y))
	var player_cell := Vector2i(int(m.player.position.x), int(m.player.position.y))
	var best := Vector2i(-1, -1)
	var best_cost := INF
	for dy in range(-limit, limit + 1):
		for dx in range(-limit, limit + 1):
			if absi(dx) + absi(dy) > limit - 6:
				continue
			var cell := origin + Vector2i(dx, dy)
			if m.l2_at(cell.x, cell.y) == 0:
				continue
			var cost := Vector2(cell - player_cell).length()
			if cost < best_cost:
				best_cost = cost
				best = cell
	return best

## portal:<entity>[~dir]：走到指定传送盒内的可走格、把朝向转到 dirmask 允许的方向，
## 等价于玩家「走进门口、面向该方向」。~dir 省略时自动挑一个满足掩码的方向。
## 目标格只算一次并缓存（每帧重扫 5000 格会拖垮帧率）。
func _poll_portal(step: Dictionary, args: String, step_delta: float) -> bool:
	var m = _map()
	if m == null:
		return false
	# 场景变了 = 门已经把我们送走，这一步达成。
	if int(step.get("scene", -1)) >= 0 and int(m.scene_id) != int(step["scene"]):
		return true
	if not step.has("portal_cell"):
		var parsed := _resolve_portal_cell(m, args)
		print("[play] portal ", args, " cell=", parsed["cell"], " dir=", parsed["dir"],
			" cond=", parsed.get("cond", -1), " from=", _player_pos())
		if int(parsed["cell"].x) < 0:
			# 这扇门不在当前场景（脚本写错场景或还没走到）时，等超时报出来。
			# 必须把失败也记进 step，否则下一帧又会走一遍这条分支、每帧刷一行
			# （实测把日志刷成 60 万字）。这里用哨兵格标记「已确认不可达」。
			step["portal_cell"] = Vector2i(-1, -1)
			step["warned_missing"] = true
			print("[play] WARN portal ", args, " not reachable in scene ",
				int(m.scene_id), " (waiting for timeout)")
			return false
		step["portal_cell"] = parsed["cell"]
		step["portal_dir"] = parsed["dir"]
	if bool(step.get("warned_missing", false)):
		# 已经报过「这扇门不在本场景」，保持安静直到超时把这一步记成失败。
		return false
	step["since_plan"] = float(step.get("since_plan", 0.0)) + step_delta
	var cell: Vector2i = step["portal_cell"]
	var want_dir := int(step["portal_dir"])
	var player_cell := Vector2i(int(m.player.position.x), int(m.player.position.y))
	var dist := Vector2(player_cell - cell).length()
	# 传送盒只在「玩家从盒外走进来」时布防（MapScene.load_scene 初始化时若出生点
	# 已在盒内，armed=false）。真人玩家遇到这种情况会先走出去再走回来，
	# 这里照做：先离开盒外一格，再重新走进目标格。
	var portal_id := int(args.split("~")[0])
	if not bool(m.trigger_armed.get(portal_id, true)):
		if not step.has("exit_cell"):
			step["exit_cell"] = _exit_cell_for(m, portal_id, player_cell)
		var exit_cell: Vector2i = step["exit_cell"]
		if int(exit_cell.x) >= 0 and Vector2(player_cell - exit_cell).length() > 2.5:
			if _controllable() and not m.walk_in_progress():
				m.debug_walk_towards(Vector2(exit_cell))
			return false
		return false
	if dist > 2.5:
		# 大地图一次 BFS 要扫 ~220 万格，重算代价很高：只在「确实没在走路」
		# 且距上次规划超过 6 秒时才重算（原版玩家也不会每秒重新规划）。
		# 卡住时（被 SetWalk/SetPos 拽走、残留路径让 walk_in_progress() 恒真）
		# 会自然落到「6 秒后重算」这条路上。
		var elapsed_since := float(step.get("since_plan", 999.0))
		if _controllable() and not m.walk_in_progress() and elapsed_since >= 6.0:
			step["since_plan"] = 0.0
			print("[play] portal walk towards ", cell, " from ", _player_pos())
			m.debug_walk_towards(Vector2(cell))
		return false
	# 站到门里了：面向掩码允许的方向，触发由 _update_triggers 下一帧判定。
	if want_dir >= 1 and want_dir <= 8 and m.player.direction != want_dir:
		m.player.set_direction_value(want_dir)
		m.player.depth_dirty = true
	return false

## 找一格「在门盒外、且离玩家最近」的可走格，用来解除已在盒内时的未布防状态。
func _exit_cell_for(m, portal_id: int, player_cell: Vector2i) -> Vector2i:
	var portal = m.entities.get(portal_id)
	if portal == null:
		return Vector2i(-1, -1)
	var raw: Array = portal.data.get("raw", [])
	var rect := Rect2(int(raw[18]), int(raw[19]), int(raw[20]), int(raw[21]))
	var best := Vector2i(-1, -1)
	var best_cost := INF
	for r in range(4, 62, 2):
		for a in 32:
			var angle := TAU * float(a) / 32.0
			var cell := Vector2i(
				int(m.player.position.x + cos(angle) * r),
				int(m.player.position.y + sin(angle) * r))
			if rect.grow(-10.0).has_point(Vector2(cell)):
				continue
			if _foot_rect(cell).intersects(rect):
				continue
			if m.l2_at(cell.x, cell.y) == 0:
				continue
			var cost := Vector2(cell - player_cell).length()
			if cost < best_cost:
				best_cost = cost
				best = cell
	if best.x >= 0:
		return best
	return Vector2i(-1, -1)

func _foot_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))

func _resolve_portal_cell(m, args: String) -> Dictionary:
	var body := args
	var want_dir := 0
	if "~" in body:
		var sp := body.split("~", false)
		body = sp[0]
		want_dir = int(sp[1]) if sp.size() > 1 else 0
	var portal = m.entities.get(int(body))
	if portal == null:
		return {"cell": Vector2i(-1, -1), "dir": 0}
	var raw: Array = portal.data.get("raw", [])
	var cond := int(raw[50]) if raw.size() > 50 else 0
	var dir_mask := int(raw[51]) if raw.size() > 51 else 0
	var rect := Rect2(int(raw[18]), int(raw[19]), int(raw[20]), int(raw[21]))
	var acceptable: Array = []
	for d in range(1, 9):
		if dir_mask == 0 or (dir_mask & (1 << (d - 1))) != 0:
			acceptable.append(d)
	if acceptable.is_empty():
		return {"cell": Vector2i(-1, -1), "dir": 0}
	if want_dir > 0 and not acceptable.has(want_dir):
		want_dir = 0
	# 落点必须**严格在门盒内**：MapScene._find_grid_path 用
	# `rect.has_point(Vector2(to))` 判断「目标就是这扇门」，贴在盒边界的格子
	# 会被算成「在门里却不是我」，BFS 直接判不可达（实测许褚家门 y=264 边界）。
	var center := rect.position + rect.size * 0.5
	var best := Vector2i(-1, -1)
	var best_cost := INF
	for dy in range(1, int(rect.size.y)):
		for dx in range(1, int(rect.size.x)):
			var cell := Vector2i(int(rect.position.x) + dx, int(rect.position.y) + dy)
			if not rect.has_point(Vector2(cell)):
				continue
			if m.l2_at(cell.x, cell.y) == 0:
				continue
			if cond > 0 and int(m.debug_depth_at(cell)) != cond:
				continue
			var cost := Vector2(cell).distance_to(center)
			if cost < best_cost:
				best_cost = cost
				best = cell
	if best.x < 0:
		return {"cell": Vector2i(-1, -1), "dir": 0}
	return {"cell": best, "dir": want_dir if want_dir > 0 else int(acceptable[0]), "cond": cond}

func _eval_expr(expr: String, m):
	match expr:
		"speed": return -1.0 if m == null or m.player == null else float(m.player.speed)
		"frames": return [] if m == null or m.player == null else m.player.sequence_block_frames()
		"entity_count": return -1 if m == null else m.entities.size()
		"e305": return _probe_entity(m, 305)
		"e34": return _probe_entity(m, 34)
		"e0": return _probe_entity(m, 0)
	return null

func _probe_entity(m, id: int):
	if m == null:
		return "no map"
	var e = m.entities.get(id)
	if e == null:
		return "entity %d not in scene" % id
	return {
		"pos": e.position, "moving": e.moving, "target": e.move_target,
		"has_anim": e.animator != null, "visible": e.visible,
		"enabled": e.enabled_state, "dir": e.direction,
		"anim_name": "" if e.animator == null else str(e.animator._anim_name),
		"frames": e.sequence_block_frames().size(),
	}

func _dump() -> void:
	var m = _map()
	var party := []
	for cid in GameState.party:
		var c: Dictionary = GameState.character(int(cid))
		party.append("%d:%s Lv%d HP%d/%d MP%d/%d" % [
			int(cid), GameData.character_name(int(cid)),
			int(c.get("level", 1)), int(c.get("hp", 0)), int(c.get("max_hp", 0)),
			int(c.get("mp", 0)), int(c.get("max_mp", 0))])
	print("[play] scene=", -1 if m == null else int(m.scene_id),
		" pos=", _player_pos(), " money=", GameState.money,
		" quest=", GameState.get_counter(GameState.COUNTER_QUEST),
		" special=", GameState.get_counter(GameState.COUNTER_SPECIAL),
		" wins=", GameState.get_counter(GameState.COUNTER_WINS))
	print("[play] party=", party)
	var flags := {}
	for key in [7, 8, 9, 10, 11, 12, 13, 100, 101, 102, 103, 104, 105, 106, 110, 111, 112, 113,
			130, 146, 500, 501, 502, 503, 504, 505, 506, 507,
			1011, 1001, 1002, 1003, 1004, 1005, 1006,
			309, 310, 1013, 1016, 1022, 1023]:
		flags[key] = GameState.get_flag(key)
	print("[play] flags=", flags)
	var dings: Array = []
	for ding_id in range(8053, 8062):
		if GameState.item_count(ding_id) > 0:
			dings.append(ding_id)
	print("[play] dings=", dings, " vms=", [] if m == null else m.vm_scripts.keys(),
		" locked=", false if m == null else bool(m.input_locked))

func _assert(spec: String) -> void:
	# 写法：assert:flag:<id>:<value>   /   assert:item:<id>:<count>  /  assert:party:<id>
	var parts := spec.split(":", false)
	if parts.size() < 3:
		return
	var kind := String(parts[0])
	var good := false
	var actual := 0
	match kind:
		"flag":
			actual = GameState.get_flag(int(parts[1]))
			good = actual == int(parts[2])
		"item":
			actual = GameState.item_count(int(parts[1]))
			good = actual >= int(parts[2])
		"party":
			actual = 1 if GameState.party.has(int(parts[1])) else 0
			good = actual == 1
	print("[play] assert ", spec, " ", "PASS" if good else "FAIL", " actual=", actual)
	if not good:
		failures += 1
