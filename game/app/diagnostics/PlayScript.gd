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
## 门内未布防时「先走出去」的候选搜索环半径（像素）。上限保持原实现的范围，
## 避免为一扇被墙包围的门把搜索扩到大半张图。
const EXIT_CELL_MIN_RADIUS := 4
const EXIT_CELL_MAX_RADIUS := 60
## 环上采样点上限；半径大时按周长提升，避免在宽门盒外漏掉通路。
const EXIT_CELL_MAX_SAMPLES_PER_RING := 128
## 每次选格最多做多少次 A* 可达查询（每次一格），防止大盒子+大半径拖慢主线程。
const EXIT_CELL_MAX_ASTAR_QUERIES := 400
## 离门格「站立合法但 A* 不可达」时最多换几次；有界才不会再出现
## BUG-053 那种每帧重新规划、日志刷屏、永不推进的空转。
const EXIT_CELL_MAX_TRIES := 4

var current_map: MapScene
var dialogue: DialogueBox
var game_menu: GameMenu
var steps: Array = []
var index: int = 0
var step_timer: float = 0.0
var started: bool = false
var finished: bool = false
## 步骤日志，便于回放与验收。
var log_lines: Array = []
var failures: int = 0
var halt_on_failure := false
var pause_timeout_during_battle := false

func configure(dialogue_box: DialogueBox, menu_node: GameMenu) -> void:
	dialogue = dialogue_box
	game_menu = menu_node

func set_current_map(map_node: MapScene) -> void:
	current_map = map_node

func load_spec(spec: String) -> void:
	steps.clear()
	index = 0
	started = false
	finished = false
	failures = 0
	step_timer = 0.0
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
		if halt_on_failure and failures > 0:
			finished = true
		return false
	var map := _map()
	var waiting_for_battle: bool = pause_timeout_during_battle \
		and String(step.op) in ["walk", "interact", "portal"] \
		and map != null and map.battle_ui != null and map.battle_ui.visible
	if not waiting_for_battle:
		step_timer += delta
	var done := _poll(step, delta)
	if not done and step_timer > timeout_seconds:
		print("[play] TIMEOUT step ", index + 1, "/", steps.size(), " ", step.raw)
		failures += 1
		done = true
	if halt_on_failure and failures > 0:
		finished = true
		print("[play] stopped after failure at step ", index + 1)
		return true
	if done:
		started = false
		index += 1
		if index >= steps.size():
			finished = true
			print("[play] all steps done, failures=", failures)
		return true
	return false

func _map() -> MapScene:
	return current_map if is_instance_valid(current_map) else null

func _controllable() -> bool:
	var map := _map()
	if map == null:
		return false
	return not map.input_locked and map.player_act and not map.ui_modal_open() \
		and not (dialogue != null and dialogue.visible)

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
			if _controllable():
				var endpoint := m.debug_walk_towards(target)
				if endpoint.x < 0:
					_fail_walk_step(step, target, m)
		"interact":
			pass  # 需要等走到范围内，放到 _poll 里做
		"portal":
			var m = _map()
			if m != null:
				step["scene"] = int(m.scene_id)
		"choice":
			var box = dialogue
			if box != null and box._choice_active:
				box._choose(int(args))
		"advance":
			if dialogue != null and dialogue.visible:
				dialogue.advance_now()
		"menu":
			if game_menu != null and _controllable():
				game_menu.open(args)
		"menuclose":
			if game_menu != null:
				game_menu.close()
		"click":
			var parts := args.split(",", false)
			if parts.size() >= 2 and game_menu != null and game_menu.visible:
				game_menu._on_click(Vector2(float(parts[0]), float(parts[1])))
		"eval":
			# 验收用：在真实工程上下文里求一个表达式（能访问 map/player/GameState）。
			var m2 = _map()
			print("[play] eval <", args, "> = ", _eval_expr(args, m2))
		"dump":
			_dump()
		"save":
			# 与玩家右键存档走同一个 GameState.save_game；地图每帧已经把
			# 主角坐标写回 GameState.player_pos（MapScene._process），无需额外同步。
			var ok := GameState.save_game(int(args))
			print("[play] save slot ", int(args), " ok=", ok,
				" path=", ProjectSettings.globalize_path(GameState.save_path(int(args))),
				" err=", FileAccess.get_open_error())
			if not ok:
				failures += 1
		"assert":
			_assert(args)
		"wait":
			pass
		_:
			print("[play] unknown op ", op)
			failures += 1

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
			if bool(step.get("walk_failed", false)):
				return true
			if not m.walk_in_progress() and _controllable():
				# 被剧情打断或路径被清空时重走一次（最多由 TIMEOUT 兜底）。
				var endpoint := m.debug_walk_towards(target)
				if endpoint.x < 0:
					_fail_walk_step(step, target, m)
					return true
			return false
		"interact":
			return _poll_interact(step, args)
		"portal":
			return _poll_portal(step, args, _delta_last)
		"choice":
			var box = dialogue
			return box == null or not box._choice_active
		"advance":
			return dialogue == null or not dialogue.visible
		"menu":
			if game_menu != null and not game_menu.visible and _controllable():
				game_menu.open(args)
			return game_menu != null and game_menu.visible
		"menuclose":
			if game_menu != null and game_menu.visible:
				game_menu.close()
			return game_menu == null or not game_menu.visible
		"click":
			# 点完等一帧让 UI 处理完再推进。
			return step_timer > 0.15
		"dump", "save", "assert":
			return true
		"wait":
			var seconds := float(args) if args.is_valid_float() else 1.0
			return step_timer >= seconds
	return true

func _fail_walk_step(step: Dictionary, target: Vector2, m: MapScene) -> void:
	if bool(step.get("walk_failed", false)):
		return
	step["walk_failed"] = true
	failures += 1
	print("[play] walk planning failed target=", target,
		" scene=", int(m.scene_id), " from=", m.player.position,
		" reason=", m.debug_walk_error)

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
	if bool(step.get("clicked", false)):
		if not _controllable() or not m.pending_scene_change.is_empty():
			return false
		if int(m.scene_id) == int(step.get("interaction_scene", scene_filter)) \
				and m.vm_scripts.has(entity_id):
			return false
		return step_timer >= 0.2
	if scene_filter >= 0 and int(m.scene_id) != scene_filter:
		return false
	if not _controllable():
		return false
	var target = m.entities.get(entity_id)
	if target == null:
		# 实体不在当前场景（跑错场景或还没 Enable），等超时。
		return false
	# The direct interaction entry skips cursor picking. Keep its eligibility
	# checks here so a disabled NPC or an automatic-only event cannot be invoked.
	if not target.enabled_state or (int(target.record.flags) & 5) != 5 \
			or int(target.entity_type) not in [5, 20, 110, 200]:
		print("[play] entity is not interactive ", entity_id)
		failures += 1
		return true
	if m.within_interact_range(target):
		if bool(m.vm_scripts.has(entity_id)):
			return false
		print("[play] interact entity=", entity_id, " pos=", m.player.position)
		# 走 debug_interact（= _interact_with），而不是 handle_world_click：
		# handle_world_click 先用 entity_at 做精灵像素命中，站在实体下方时
		# 点它自己的坐标可能被它/别的实体挡掉，点了没反应。
		step["interaction_scene"] = int(m.scene_id)
		m.debug_interact(entity_id)
		step["clicked"] = true
		step_timer = 0.0
		return false
	if not m.walk_in_progress():
		# 交互判定用曼哈顿距离（MapScene.within_interact_range），而且实体本身常
		# 站在不可走的地形上（许家村的卦签就在石墙里）。所以不是「走到实体身上」，
		# 而是在它的交互半径内找一格脚底框可走的格子走过去。
		var cell := _approach_cell(m, target)
		if cell.x < 0:
			print("[play] no walkable approach cell for entity ", entity_id)
			failures += 1
			return true
		m.debug_walk_towards(Vector2(cell))
		if not m.walk_in_progress():
			print("[play] no path to entity ", entity_id, " approach=", cell,
				" from=", m.player.position)
			failures += 1
			return true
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
			if not m.can_walk(Vector2(cell), m.player):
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
	if not _controllable() or not m.pending_scene_change.is_empty():
		return false
	var portal_id := int(args.split("~")[0])
	if not m._is_valid_portal_id(portal_id) or m.is_entity_blocked(portal_id):
		print("[play] portal ", args, " unavailable in scene ", int(m.scene_id))
		failures += 1
		return true
	if not step.has("portal_cell"):
		var parsed := _resolve_portal_cell(m, args)
		print("[play] portal ", args, " cell=", parsed["cell"], " dir=", parsed["dir"],
			" cond=", parsed.get("cond", -1), " from=", _player_pos())
		if int(parsed["cell"].x) < 0:
			print("[play] portal ", args, " has no walkable entry in scene ",
				int(m.scene_id))
			failures += 1
			return true
		step["portal_cell"] = parsed["cell"]
		step["portal_dir"] = parsed["dir"]
	step["since_plan"] = float(step.get("since_plan", 0.0)) + step_delta
	var cell: Vector2i = step["portal_cell"]
	var want_dir := int(step["portal_dir"])
	var player_cell := Vector2i(int(m.player.position.x), int(m.player.position.y))
	var dist := Vector2(player_cell - cell).length()
	# 传送盒只在「玩家从盒外走进来」时布防（MapScene.load_scene 初始化时若出生点
	# 已在盒内，armed=false）。真人玩家遇到这种情况会先走出去再走回来，
	# 这里照做：先离开盒外一格，再重新走进目标格。
	if not bool(m.trigger_armed.get(portal_id, true)):
		# 门刚刚触发、Main 正在淡出切场景的这段窗口里，地图仍是旧场景、
		# 门已被清掉布防。此时绝不能当成「找不到离门格」记失败，等切换完成即可。
		if not _controllable() or not m.pending_scene_change.is_empty():
			return false
		if not step.has("exit_cell"):
			var avoid: Array = step.get("exit_rejected", [])
			step["exit_cell"] = _exit_cell_for(m, portal_id, player_cell, avoid)
			if int(step["exit_cell"].x) < 0:
				print("[play] portal ", portal_id, " has no walkable cell outside its box in scene ",
					int(m.scene_id), " from ", player_cell)
				failures += 1
				return true
		var exit_cell: Vector2i = step["exit_cell"]
		if Vector2(player_cell - exit_cell).length() > 2.5:
			if _controllable() and not m.walk_in_progress():
				var endpoint: Vector2i = m.debug_walk_towards(Vector2(exit_cell))
				if endpoint.x < 0:
					# 选中的离门格实际走不到（地形/AStar 不连通）：换下一格重试。
					# 次数有界，避免回到 BUG-053 那种「每帧重规划失败」的空转。
					var rejected: Array = step.get("exit_rejected", [])
					rejected.append(exit_cell)
					step["exit_rejected"] = rejected
					step.erase("exit_cell")
					var tries := int(step.get("exit_tries", 0)) + 1
					step["exit_tries"] = tries
					print("[play] portal ", portal_id, " exit cell ", exit_cell,
						" unreachable (", m.debug_walk_error, "), tries=", tries)
					if tries >= EXIT_CELL_MAX_TRIES:
						failures += 1
						return true
			return false
		return false
	if dist > 2.5:
		# 大地图原生求路仍可能扫描大量格子，重算代价很高：只在「确实没在走路」
		# 且距上次规划超过 6 秒时才重算（原版玩家也不会每秒重新规划）。
		# 卡住时（被 SetWalk/SetPos 拽走、残留路径让 walk_in_progress() 恒真）
		# 会自然落到「6 秒后重算」这条路上。
		var elapsed_since := float(step.get("since_plan", 999.0))
		if _controllable() and not m.walk_in_progress() and elapsed_since >= 6.0:
			step["since_plan"] = 0.0
			print("[play] portal walk towards ", cell, " from ", _player_pos())
			var endpoint: Vector2i = m.debug_walk_towards(Vector2(cell))
			if endpoint.x < 0:
				print("[play] portal planning failed: ", m.debug_walk_error)
				failures += 1
				return true
			step["portal_cell"] = endpoint
		return false
	# 站到门里了：面向掩码允许的方向，触发由 _update_triggers 下一帧判定。
	if want_dir >= 1 and want_dir <= 8 and m.player.direction != want_dir:
		m.player.set_direction_value(want_dir)
		m.player.depth_dirty = true
	return false

## 找一格「脚底完全在门盒外、能真正走过去」的格子，用来解除已在盒内时的
## 未布防状态。真人玩家做的是「往外走一步再走回来」，所以这一格必须同时满足：
##   ① 脚底框不与门盒相交（走出去才算真的出去了）；
##   ② 原版 40723C 四边碰撞为 0（L2 单点为非 0 不够——角落格子会四面顶墙）；
##   ③ 从玩家当前位置做一次真正的 A* 可达性检查（排除被墙围死的口袋）。
## 每条都由 MapScene 的原版判定提供，这里不复制、不近似地形语义。
## BUG-053 的根因就是这里只查了 ② 之前的「单点 L2 != 0」，选中 (680,530)：
## 中心 L2=12 但脚底边缘 0x1110、A* 不可达，于是每帧重规划失败、门永不布防。
func _exit_cell_for(m, portal_id: int, player_cell: Vector2i,
		rejected: Array = []) -> Vector2i:
	var portal: EntityRoot = m.entities.get(portal_id)
	if portal == null:
		return Vector2i(-1, -1)
	var rect: Rect2 = portal.record.box
	var foot_size: Vector2 = m.player.get_box_size() if m.player != null else Vector2(16, 10)
	var best := Vector2i(-1, -1)
	var best_cost := INF
	var fallback := Vector2i(-1, -1)
	var fallback_cost := INF
	# 搜索半径必须覆盖到门盒外：成都內城的 #682 门盒就是 200x150，
	# 固定 60px 根本够不到盒外。按「落点到盒子最远角」再加余量推导。
	var farthest := 0.0
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)]:
		farthest = maxf(farthest, Vector2(player_cell).distance_to(corner))
	var max_radius := maxi(EXIT_CELL_MAX_RADIUS, int(farthest) + 16)
	var queries := 0
	for r in range(EXIT_CELL_MIN_RADIUS, max_radius + 1, 2):
		# 半径越大，环上两点的间距越大；固定 32 个采样点在大半径下会漏掉
		# 通路，按周长把采样数提上去（上限 EXIT_CELL_MAX_SAMPLES_PER_RING）。
		var samples := clampi(r / 2, 16, EXIT_CELL_MAX_SAMPLES_PER_RING)
		if r == EXIT_CELL_MIN_RADIUS:
			samples = 32
		for a in samples:
			var angle := TAU * float(a) / float(samples)
			var cell := Vector2i(
				int(m.player.position.x + cos(angle) * r),
				int(m.player.position.y + sin(angle) * r))
			if rejected.has(cell):
				continue
			if _foot_rect(cell).intersects(rect):
				continue
			# 原版 40723C：按角色真实脚底尺寸扫四条边，任一边撞墙就不可站。
			if m._walk_edge_flags_at(Vector2(cell), foot_size) != 0:
				continue
			if not m.can_walk(Vector2(cell), m.player):
				continue
			var cost := Vector2(cell - player_cell).length()
			# 最近的一格可能被墙围死；记下第一个「站立合法」的作为兜底，
			# 可达性用 A* 单独判（每格一次查询，不做全图 BFS）。
			if fallback.x < 0:
				fallback = cell
				fallback_cost = cost
			# 每格一次 A* 查询，按总次数封顶，避免大盒子+大半径的组合变慢。
			queries += 1
			if queries > EXIT_CELL_MAX_ASTAR_QUERIES:
				break
			if cost < best_cost and _exit_cell_reachable(m, player_cell, cell):
				best_cost = cost
				best = cell
				# 半径从小到大扫，第一个可达的就已经是最近的可达格。
				return best
		if queries > EXIT_CELL_MAX_ASTAR_QUERIES:
			break
	if best.x >= 0:
		return best
	if fallback.x >= 0:
		return fallback
	return Vector2i(-1, -1)

## 用 MapScene 自己的 AStarGrid2D 判一格是否可从当前位置走到。
## 只做一次 from->to 查询，与 debug_walk_towards 用的是同一张网格和同一份
## 脚底掩码，因此「这里判可达」与「随后真能走过去」一致。
func _exit_cell_reachable(m, from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if from_cell == to_cell:
		return true
	var path: Array = m._find_grid_path(from_cell, to_cell, false)
	return not path.is_empty()

func _foot_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) - Vector2(10, 8), Vector2(20, 16))

func _resolve_portal_cell(m, args: String) -> Dictionary:
	var body := args
	var want_dir := 0
	if "~" in body:
		var sp := body.split("~", false)
		body = sp[0]
		want_dir = int(sp[1]) if sp.size() > 1 else 0
	var portal: EntityRoot = m.entities.get(int(body))
	if portal == null:
		return {"cell": Vector2i(-1, -1), "dir": 0}
	var cond: int = portal.record.depth_condition
	var dir_mask: int = portal.record.direction_mask
	var rect: Rect2 = portal.record.box
	var acceptable: Array = []
	for d in range(1, 9):
		if dir_mask == 0 or (dir_mask & (1 << (d - 1))) != 0:
			acceptable.append(d)
	if acceptable.is_empty():
		return {"cell": Vector2i(-1, -1), "dir": 0}
	if want_dir > 0 and not acceptable.has(want_dir):
		want_dir = 0
	# 目标必须同时满足传送盒命中、原版脚底四边碰撞和 d50 深度条件。
	# 盒中心经常压在墙内，不能直接把中心交给 AStar。
	var center := rect.position + rect.size * 0.5
	var entries: Array = m.portal_entry_candidates(int(body), center)
	if entries.is_empty():
		return {"cell": Vector2i(-1, -1), "dir": 0}
	var best: Vector2i = entries[0][1]
	return {"cell": best, "dir": want_dir if want_dir > 0 else int(acceptable[0]), "cond": cond}

func _eval_expr(expr: String, m):
	match expr:
		"speed": return -1.0 if m == null or m.player == null else float(m.player.speed)
		"frames": return [] if m == null or m.player == null else m.player.sequence_block_frames()
		"entity_count": return -1 if m == null else m.entities.size()
		"e305": return _probe_entity(m, 305)
		"e34": return _probe_entity(m, 34)
		"e0": return _probe_entity(m, 0)
		"overrides": return _override_probe()
		"priority": return {
			"player_priority": -1 if m == null else m.player_priority(),
			"player_pos": null if m == null or m.player == null else [m.player.position.x, m.player.position.y],
			"player_dir": -1 if m == null or m.player == null else m.player.direction,
			"live_box": null if m == null or m.player == null else _rect_of(m.player.record.box),
			"record_box": null if m == null or m.player == null else _rect_of(m.player.record.box),
			"l2_size": [-1, -1] if m == null else [m.l2_width, m.l2_height],
			"portals": [] if m == null else _portal_probe(m),
		}
	return null

## 诊断：逐门/逐事件区列出 inside/armed/cond_ok/depth/dir，复现 4081F8 的判定链。
func _portal_probe(m) -> Array:
	var out: Array = []
	if m.player == null:
		return out
	var foot: Rect2 = m._player_foot_rect()
	for entity in m.entities.values():
		if entity == null or not is_instance_valid(entity):
			continue
		if entity.entity_type != 10 and entity.entity_type != 5 and entity.entity_type != 16:
			continue
		var rect: Rect2 = m._trigger_rect(entity)
		out.append({
			"id": entity.entity_id,
			"type": entity.entity_type,
			"enabled": entity.enabled_state,
			"visible": entity.visible_state,
			"dest": entity.record.portal_scene if entity.record.has_portal_destination else -1,
			"rect": _rect_of(rect),
			"foot": _rect_of(foot),
			"inside": rect.intersects(foot),
			"armed": bool(m.trigger_armed.get(entity.entity_id, false)),
			"cond": entity.record.depth_condition if entity.record.has_trigger_conditions else 0,
			"dir_mask": entity.record.direction_mask if entity.record.has_trigger_conditions else 0,
			"cond_ok": m._portal_condition_ok(entity),
			"blocked": m.is_entity_blocked(entity.entity_id),
			"gate_mode": entity.record.gate_block_mode,
			"flags_rt": int(entity.record.flags),
			"raw2_rt": int(entity.record.raw[2]) if entity.record.raw.size() > 2 else -1,
			"stage": m._current_stage(entity.entity_id, 0),
			"define": m._current_define_for_chain(entity.entity_id, 0),
			"b_stage": m._current_stage(entity.entity_id, 1),
			"b_define": m._current_define_for_chain(entity.entity_id, 1),
			"tick_frames": entity.record.tick_frames,
			"wait_ticks": entity.record.script_wait_ticks,
			"has_vm": m.vm_scripts.has(entity.entity_id),
			"player_act": bool(m.player_act),
			"input_locked": bool(m.input_locked),
		})
	return out

func _rect_of(r: Rect2) -> Array:
	return [r.position.x, r.position.y, r.size.x, r.size.y]

## 诊断：对照覆盖层与静态记录的 A/B 阶段，避免把自动链与交互链混淆。
func _override_probe() -> Dictionary:
	var ids := [1335, 1338, 1344, 1345, 1346, 1347, 1349, 1350, 1351, 1949,
		604, 613, 614, 615, 616, 617, 618, 623, 842]
	var out := {}
	for id in ids:
		var ov: Dictionary = GameState.entity_overrides.get(id, {})
		var keys: Array = ov.keys()
		keys.sort()
		var a_stage := GameState.get_entity_stage(id, 0, GameData.entity_raw_value(id, 33))
		var b_stage := GameState.get_entity_stage(id, 1, GameData.entity_raw_value(id, 34))
		out[str(id)] = {
			"keys": keys,
			"cur_a": ov.get("cur_a", null),
			"cur_b": ov.get("cur_b", null),
			"enabled": ov.get("enabled", null),
			"stage_from_state": a_stage,
			"raw33": GameData.entity_raw_value(id, 33),
			"b_stage": b_stage,
			"raw34": GameData.entity_raw_value(id, 34),
			"max_a": GameData.entity_max_stage(id, 0),
			"max_b": GameData.entity_max_stage(id, 1),
			"define_a": GameData.entity_stage_define(id, 0, a_stage) if a_stage > 0 else -1,
			"define_b": GameData.entity_stage_define(id, 1, b_stage) if b_stage > 0 else -1,
			"flags_static": GameData.entity_raw_value(id, 2),
		}
	return out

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
		failures += 1
		print("[play] malformed assert ", spec)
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
