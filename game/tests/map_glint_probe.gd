extends Node
## BUG-086：隐藏物品（type 110）的高光必须「只要实体可见就常闪」，与玩家距离无关。
##
## 原版依据（这次核对过，与任务书原来的表述不同，写入代码注释也写了同一结论）：
##   · `sub_408B30`（00408b30.c）只有掉落随机 +0xd4..+0x100、`flags|=0x100`、
##     `sub_40CE30`(GetItem)、`sub_40B1B4`(提示)——**没有任何绘制调用**；
##   · `sub_406864`（00406864.c:20）取的是 `dword_755AC0[该实体自己的 d9(anim_set)]`，
##     不是玩家 anim_set；50 条 type110 的 anim_set 恒为 0，而 00411624.asm:11
##     启动时写 `dword_755AC0[0]=0`，所以原版 type110 连精灵都不画。
## 也就是说高光是复刻端为可发现性新增的表现，没有「原版距离门限」可对齐；
## 按验收要求改成常闪（不受距离影响），呼吸节拍仍按 60ms 主循环拍。

var _checks := 0
var _errors := 0
var _rows: Array = []


func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("MAP_GLINT FAIL ", description)


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_start_watchdog(60.0)
	GameState.reset_new_game()
	_check_data()
	_check_hidden_item_data()
	await _check_five_maps()
	await _check_hidden_item_scenes()
	print("MAP_GLINT ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors, " rows=", _rows.size())
	var output := OS.get_environment("SANGUO_GLINT_OUTPUT")
	if not output.is_empty():
		var file := FileAccess.open(output, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify({"rows": _rows, "checks": _checks}, "\t") + "\n")
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)


## 数据侧：50 条 type110，anim_set 恒 0、cursor 恒 4；只有 2 条默认不可见
## （#918/#1282，脚本 Enable 后才亮），所以「有的地图没亮光」不是缺陷。
func _check_data() -> void:
	var pickups: Array = []
	for record in GameData.entities.values():
		if int(record.get("type", 0)) == 110:
			pickups.append(record)
	_check(pickups.size() == 50, "50 original type-110 pickups (got %d)" % pickups.size())
	var non_zero_anim := []
	var visible := 0
	var invisible := []
	for record in pickups:
		if int(record.get("anim_set", 0)) != 0:
			non_zero_anim.append(int(record.index))
		var flags := int(record.get("flags", 0))
		if (flags & 2) != 0:
			visible += 1
		else:
			invisible.append(int(record.index))
	_check(non_zero_anim.is_empty(),
		"every type-110 has anim_set 0 (so 755AC0[0]=0 skips drawing in the original): %s"
			% str(non_zero_anim))
	_check(visible == 48, "48 type-110 are visible by default (got %d)" % visible)
	_check(invisible.size() == 2 and invisible.has(918) and invisible.has(1282),
		"only #918/#1282 start disabled+invisible (got %s)" % str(invisible))


## 隐形脚本物品（type 5/20、anim_set=0、DEFINE 只走位 + GetItem + Disable）也属于
## 「原版什么都不画的隐藏物品」，高光必须同样覆盖：左慈住所 #1794（麒麟魂×2，
## DEFINE 117571840）、于吉住處 #1795（金鹏魂×1，DEFINE 117637376）。
## 排除项：anim_set != 0 的物件本来就有精灵（例 #1341 鍾山南峰石洞）。
func _check_hidden_item_data() -> void:
	var ids: Array = GameData.hidden_item_pickups.keys()
	ids.sort()
	_check(ids.size() == 18, "18 invisible script items carry an item (got %d)" % ids.size())
	for expected in [1794, 1795]:
		_check(GameData.is_hidden_item_pickup(int(expected)),
			"#%d is classified as an invisible script item" % int(expected))
	_check(not GameData.is_hidden_item_pickup(1341),
		"#1341 has anim_set 4 and must stay out of the invisible item set")
	for record in GameData.entities.values():
		var entity_id := int(record.get("index", -1))
		if not GameData.is_hidden_item_pickup(entity_id):
			continue
		var raw: Array = record.get("raw", [])
		_check(int(record.get("type", 0)) in [5, 20],
			"hidden item #%d is a type 5/20 script object" % entity_id)
		_check(raw.size() <= 9 or int(raw[9]) == 0,
			"hidden item #%d draws nothing (anim_set 0)" % entity_id)


## 真实地图：两间仙人屋的隐藏物品必须亮着，拾取后必须灭。
func _check_hidden_item_scenes() -> void:
	for entry in [[4, 1794], [5, 1795]]:
		var scene_id := int(entry[0])
		var entity_id := int(entry[1])
		var map := (load(MapScene.scene_path_for(scene_id)) as PackedScene).instantiate() as MapScene
		map.set_process(false)
		add_child(map)
		map.enter(Vector2i(-1, -1), 0)
		map.set_process(false)
		map._abort_scripts_and_walks()
		map.vm_scripts.clear()
		map.input_locks.clear()
		map.input_locked = false
		var entity: EntityRoot = map.entities.get(entity_id)
		_check(entity != null, "scene %d spawns hidden item #%d" % [scene_id, entity_id])
		if entity != null:
			map.player.set_map_position(entity.position + Vector2(0, 40))
			entity._process_glint(0.06)
			_check(entity.glint.visible,
				"scene %d hidden item #%d glints (visible=%s enabled=%s)"
					% [scene_id, entity_id, str(entity.visible_state), str(entity.enabled_state)])
			# 拿完走 Disable(-2)：启用位一灭，高光必须跟着灭。
			map.set_entity_visible_state(entity_id, false)
			entity.set_entity_enabled(false)
			entity._process_glint(0.06)
			_check(not entity.glint.visible,
				"scene %d hidden item #%d glint turns off once disabled/picked"
					% [scene_id, entity_id])
		if map.is_inside_tree():
			remove_child(map)
		map.free()


var _watchdog_fired := false


func _start_watchdog(seconds: float) -> void:
	var timer := Timer.new()
	timer.wait_time = seconds
	timer.one_shot = true
	add_child(timer)
	timer.timeout.connect(func() -> void:
		_watchdog_fired = true
		print("MAP_GLINT FAIL watchdog fired after ", seconds, "s checks=", _checks)
		get_tree().quit(1))


func _check_five_maps() -> void:
	# 固定选 5 张含 type110 的地图（覆盖不同区域与不同物品），可复现。
	var scenes: Array = []
	var by_scene: Dictionary = {}
	for record in GameData.entities.values():
		if int(record.get("type", 0)) != 110:
			continue
		var scene_id := int(record.get("scene", -1))
		if scene_id < 0:
			continue
		if not by_scene.has(scene_id):
			by_scene[scene_id] = []
		by_scene[scene_id].append(int(record.index))
	var scene_ids: Array = []
	for scene_id in by_scene.keys():
		# 只抽「默认可见」的图：#918(场景 74)/#1282(场景 88) 默认 flags=0
		# （禁用+不可见），要脚本 Enable 后才出现，不适合当默认可见性样本。
		var visible_pickup := false
		for pickup_id in by_scene[scene_id]:
			var record: Dictionary = GameData.entity(int(pickup_id))
			if (int(record.get("flags", 0)) & 2) != 0:
				visible_pickup = true
				break
		if visible_pickup:
			scene_ids.append(scene_id)
	scene_ids.sort()
	# 取 5 张（等距抽样），保证每次跑同一批图；场景编号与任务书里的区域一一对应。
	var picks: Array = []
	for i in 5:
		var index := int(floor(float(i) * float(scene_ids.size()) / 5.0))
		picks.append(scene_ids[clampi(index, 0, scene_ids.size() - 1)])
	_check(picks.size() == 5, "sampled 5 maps containing visible type-110 pickups")
	print("[glint] sampled scenes=", picks)
	for scene_id in picks:
		print("[glint] scene ", scene_id)
		_check_scene(int(scene_id), by_scene[scene_id])


func _check_scene(scene_id: int, pickup_ids: Array) -> void:
	var map := (load(MapScene.scene_path_for(scene_id)) as PackedScene).instantiate() as MapScene
	map.set_process(false)
	add_child(map)
	map.enter(Vector2i(-1, -1), 0)
	map.set_process(false)
	map._abort_scripts_and_walks()
	map.vm_scripts.clear()
	map.input_locks.clear()
	map.input_locked = false
	var checked := 0
	for pickup_id in pickup_ids:
		var entity: EntityRoot = map.entities.get(int(pickup_id))
		if entity == null or not is_instance_valid(entity):
			continue
		if not entity.visible_state or entity.pickup_taken:
			continue
		if entity.glint == null or entity.glint.texture == null:
			_check(false, "scene %d pickup %d has a glint sprite with a texture"
				% [scene_id, pickup_id])
			continue
		# 靠近：把玩家放到实体脚下 8px。
		map.player.set_map_position(entity.position + Vector2(0, 8))
		entity._process_glint(0.06)
		var near_visible := entity.glint.visible
		var near_alpha := entity.glint.modulate.a
		# 远离：把玩家挪到地图另一端（远超旧的 96px 门限）。
		map.player.set_map_position(Vector2(8, 8))
		entity._process_glint(0.06)
		var far_visible := entity.glint.visible
		var far_alpha := entity.glint.modulate.a
		var distance := entity.position.distance_to(map.player.position)
		_check(near_visible, "scene %d pickup %d glint visible when near"
			% [scene_id, pickup_id])
		_check(far_visible, "scene %d pickup %d glint visible when far (%.0f px, old 96px gate)"
			% [scene_id, pickup_id, distance])
		# 呼吸节拍：连推 8 拍后 alpha 必须变化（不是静态贴图）。
		var alphas: Array = []
		for _tick in 8:
			entity._process_glint(0.06)
			alphas.append(snappedf(entity.glint.modulate.a, 0.001))
		var varied: bool = alphas.min() != alphas.max()
		_check(varied, "scene %d pickup %d glint breathes over 60ms ticks" % [scene_id, pickup_id])
		# 显隐同步：set_entity_visible(false) 后 glint 必须灭，再开启要回来。
		map.set_entity_visible_state(int(pickup_id), false)
		entity._process_glint(0.06)
		var hidden := not entity.glint.visible
		map.set_entity_visible_state(int(pickup_id), true)
		var shown_again := entity.glint.visible
		entity._process_glint(0.06)
		shown_again = shown_again and entity.glint.visible
		_check(hidden, "scene %d pickup %d glint hides with set_entity_visible(false)"
			% [scene_id, pickup_id])
		_check(shown_again, "scene %d pickup %d glint returns with set_entity_visible(true)"
			% [scene_id, pickup_id])
		_rows.append({
			"scene": scene_id, "pickup": int(pickup_id),
			"near": near_visible, "far": far_visible, "distance": distance,
			"alpha_near": near_alpha, "alpha_far": far_alpha, "breathes": varied,
		})
		checked += 1
	_check(checked > 0, "scene %d has at least one visible type-110 to check" % scene_id)
	if map.is_inside_tree():
		remove_child(map)
	map.free()
