extends Node
## 攻击/施法/受击动态取证探针（录像对照用）。
##
## 核对三点（原版依据全在 `004434bc.asm`）：
##   ① 动作播放期间隐藏 Awt 站立帧
##      0x444136 `CMP [EBP-0xa],[EBP+0x8]`（是不是出招单位）→
##      0x444140 `TEST byte[0x9d6c4e],0x1` → `JZ 0x44420f`（exec_flags 位0=0 就跳过本体/Awt 绘制）。
##      注意这里的 `0x9d6c4e` 是**当前动作的 TKKon exec_flags 低字节**，不是单位的。
##   ② 受击反馈：0x443e6b..0x443e9f 取所有受击单位里最小的 h（`9d7048[]` 每帧 +1、上限 15），
##      0x443fe9 `PUSH 0x14`（32 级混合度 20/32 画本体帧）、
##      0x44401c `PUSH 0xc` + 0x44403f `(8-h)>>2` + 0x44405b `(8-h)>>1`
##      → 偏移 (−(8−h)/2, +(8−h)/4) 再画一帧；0x444069 还有一次 4559D0 的第三层。
##   ③ 动作结束回到待机：`action_active` 归零、action 视觉层清空、站立帧重新可见。
##
## 运行（开窗，才能出截图）：
##   Godot --path game tests/battle_action_visual_probe.tscn
## 截图写到 `$SANGUO_ACTION_SHOTS`（默认 /tmp/sanguo_action_shots）。

const MAIN := preload("res://app/main/Main.tscn")

var _checks := 0
var _errors := 0
var _battle: BattleScene

func _check(good: bool, description: String) -> void:
	_checks += 1
	if not good:
		_errors += 1
		print("BATTLE_ACTION_VISUAL FAIL ", description)

func _shot(name: String) -> void:
	var directory := OS.get_environment("SANGUO_ACTION_SHOTS")
	if directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(directory)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := directory.path_join(name + ".png")
	_check(get_viewport().get_texture().get_image().save_png(path) == OK,
		"window screenshot " + name)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = "/tmp/sanguo_action_probe_saves"
		OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	DirAccess.make_dir_recursive_absolute(save_root)
	if OS.get_environment("SANGUO_ACTION_SHOTS").is_empty():
		OS.set_environment("SANGUO_ACTION_SHOTS", "/tmp/sanguo_action_shots")
	OS.set_environment("SANGUO_SCENE", "82")
	GameState.reset_new_game()
	GameState.add_team_member(1)
	GameState.add_team_member(11)
	var main := MAIN.instantiate()
	add_child(main)
	for _frame in 8:
		await get_tree().process_frame
	main.current_map.set_process(false)
	_battle = main.battle_ui
	_check(_battle._setup_battle(9), "real Main battle fixture starts")
	_battle.show()
	_battle.black_fade.hide()
	await _check_attack_dynamics()
	await _check_hit_feedback()
	print("BATTLE_ACTION_VISUAL ", "PASS" if _errors == 0 else "FAIL",
		" checks=", _checks, " errors=", _errors)
	await Audio.shutdown()
	get_tree().quit(0 if _errors == 0 else 1)

## ---- ① / ③：动作期间隐藏站立帧、动作结束复位 ----
func _check_attack_dynamics() -> void:
	# 找一个**有 TKAct 普攻动作**的单位（warpc 武器块 > 0）。天翔在战斗 9 的默认
	# 配装里没有武器块（_attack_kon_index == 0），所以先扫描全场挑一个。
	var attacker: Dictionary = {}
	var kon_index := 0
	for unit in _battle.units:
		if not bool(unit.get("alive", false)):
			continue
		var kon := _battle._attack_kon_index(unit)
		print("[probe] ", unit["name"], " kon=", kon)
		if kon > 0:
			attacker = unit
			kon_index = kon
			break
	_check(not attacker.is_empty(), "fixture has a unit with a TKAct attack animation (kon=%d)" % kon_index)
	if attacker.is_empty():
		return
	var target: Dictionary = _battle.enemies[0]
	if target == attacker:
		target = _battle.allies[0]
	_battle.active = attacker
	_check((attacker.get("action_record", {}) as Dictionary).is_empty(),
		"attack starts from idle (empty action_record)")
	# _play_attack_anim 是协程：起手后不 await，靠轮询观察播放期状态。
	_battle._play_attack_anim(attacker, target)
	var saw_playing := false
	var saw_hidden := false
	var shot_taken := false
	var body_layer_action := false
	var checked_frames := 0
	for _i in 900:
		await get_tree().process_frame
		var action: Dictionary = attacker.get("action_record", {})
		if not bool(attacker.get("action_active", false)) or action.is_empty():
			if saw_playing:
				break
			continue
		saw_playing = true
		checked_frames += 1
		var node: BattleUnit = attacker["node"]
		if _battle._action_has_body_layer(action):
			body_layer_action = true
			if not node.sprite.visible:
				saw_hidden = true
		if not shot_taken and checked_frames > 2:
			shot_taken = true
			await _shot("action_playing")
	_check(saw_playing, "attack really enters action playback (layers=%d)" % checked_frames)
	_check(not body_layer_action or saw_hidden,
		"standing frame hidden while the action owns a type-1 body layer (0x444136-0x444147)")
	var idle_frames := 0
	for _i in 600:
		await get_tree().process_frame
		if not bool(attacker.get("action_active", false)) \
				and (attacker.get("action_record", {}) as Dictionary).is_empty():
			idle_frames += 1
			if idle_frames > 5:
				break
	var node: BattleUnit = attacker["node"]
	_check(idle_frames > 5, "action finishes and the unit returns to idle")
	_check(node.sprite.visible, "standing frame visible again after the action")
	var layer_visible := false
	for layer in node.action_sprites:
		if layer.visible and layer.texture != null:
			layer_visible = true
	_check(not layer_visible, "action layers cleared after the action")
	await _shot("action_after_idle")

## ---- ②：受击反馈（原版 3 层替换本体：20/12/6 of 32，偏移按 (8−h)）----
## 依据 `004434bc.asm`：
##   0x443fe9 `454D24(... a6=0x14)` 原位
##   0x44401a `454D24(... a6=0x0c)` x −= (8−h)/2、y += (8−h)/4
##   0x444069 `4559D0(... 0x6, 0x0)` x += (8−h)/4、y += (8−h)/2
## 该分支**不再画原始不透明帧**，所以受击期间本体 sprite 必须隐藏。
func _check_hit_feedback() -> void:
	var target: Dictionary = _battle.enemies[0]
	var node: BattleUnit = target["node"]
	var sprite: Sprite2D = target["sprite"]
	_battle._flash_unit(target, Color(1, 0.4, 0.35))
	_check(int(target.get("_hit_flash", 0)) == 15, "hit flash starts at h=0 (15 ticks left)")
	_check(node.hit_overlay.visible and node.hit_overlay_mid.visible and node.hit_overlay_far.visible,
		"three hit layers are drawn while flashing (20/12/6 of 32)")
	_check(not sprite.visible, "opaque body frame is replaced (hidden) during the flash")
	_check(is_equal_approx(node.hit_overlay.modulate.a, 20.0 / 32.0) \
		and is_equal_approx(node.hit_overlay_mid.modulate.a, 12.0 / 32.0) \
		and is_equal_approx(node.hit_overlay_far.modulate.a, 6.0 / 32.0),
		"layer alphas = 0x14/32, 0x0c/32, 0x06/32")
	var slack0 := 8.0
	_check(node.hit_overlay.position.is_equal_approx(sprite.position),
		"h=0 layer A stays at the body origin")
	_check(node.hit_overlay_mid.position.is_equal_approx(
			sprite.position + Vector2(-slack0 * 0.5, slack0 * 0.25)),
		"h=0 layer B = x−=(8−h)/2, y+=(8−h)/4")
	_check(node.hit_overlay_far.position.is_equal_approx(
			sprite.position + Vector2(slack0 * 0.25, slack0 * 0.5)),
		"h=0 layer C = x+=(8−h)/4, y+=(8−h)/2")
	await _shot("hit_flash_h0")
	var offsets := []
	for _tick in 8:
		_battle._tick_hit_flash()
		var h := 15 - int(target.get("_hit_flash", 0))
		var slack := maxf(0.0, float(8 - clampi(h, 0, 8)))
		offsets.append(node.hit_overlay_mid.position - sprite.position)
		_check(node.hit_overlay.position.is_equal_approx(sprite.position),
			"tick h=%d layer A stays at origin" % h)
		_check(node.hit_overlay_mid.position.is_equal_approx(
				sprite.position + Vector2(-slack * 0.5, slack * 0.25)) \
			and node.hit_overlay_far.position.is_equal_approx(
				sprite.position + Vector2(slack * 0.25, slack * 0.5)),
			"tick h=%d layer offsets = (8−h) pattern, got %s / %s" % [h,
				str(node.hit_overlay_mid.position - sprite.position),
				str(node.hit_overlay_far.position - sprite.position)])
	await _shot("hit_flash_h8")
	_check((node.hit_overlay_mid.position - sprite.position).is_equal_approx(Vector2.ZERO) \
		and (node.hit_overlay_far.position - sprite.position).is_equal_approx(Vector2.ZERO),
		"h>=8 后三层重合（(8−h) 截到 0）")
	for _tick in 8:
		_battle._tick_hit_flash()
	_check(not target.has("_hit_flash") and not node.hit_overlay.visible \
		and not node.hit_overlay_mid.visible and not node.hit_overlay_far.visible,
		"hit flash ends after 15 ticks and all three layers are cleared")
	_check(sprite.visible, "opaque body frame returns after the flash")
	print("[hit] 8 tick 层 B 偏移序列 = ", str(offsets))
