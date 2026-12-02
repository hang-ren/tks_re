extends Node
## 在真实 Main 中采样战斗的回合边界、结算与运行状态，用相同种子比较重构前后。
## 不改变产品随机入口；种子只由本验收宿主在战斗开始前注入。

const MAIN_SCENE: PackedScene = preload("res://app/main/Main.tscn")
const FIXED_SEED: int = 20261112
const UNIT_FIELDS: Array[String] = [
	"ally", "id", "slot", "name", "level", "hp", "max_hp", "mp", "max_mp",
	"atk", "def", "hit", "eva", "spd", "luk", "mov", "cell", "facing",
	"alive", "defending", "status", "status_turns", "skills", "magic_def",
	"immunity", "next_time", "last_skill", "moved_steps", "exp_reward",
	"jp_reward", "gold_reward", "drops", "block_idle", "block_move", "block_attack",
]
const STATE_FIELDS: Array[String] = [
	"flags", "variables", "switches", "notes", "last_acquired", "items", "money",
	"party", "characters", "player_name", "current_scene", "controlled_entity",
	"player_pos", "player_dir", "entity_overrides", "counters", "scene_music",
	"results", "player_act", "intro_stage",
]

var _main: Node
var _battle: Control
var _last_turn: int = -1
var _started_at: int
var _result_elapsed: float = 0.0
var _done: bool = false
var _finishing: bool = false
var _lines: PackedStringArray = []
var _mode: String = "player"
var _trace_path: String = ""
var _trace: Array[Dictionary] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_at = Time.get_ticks_msec()
	_mode = OS.get_environment("SANGUO_PROBE_MODE")
	if _mode.is_empty():
		_mode = "player"
	_trace_path = OS.get_environment("SANGUO_PROBE_TRACE")
	seed(FIXED_SEED)
	OS.set_environment("SANGUO_BATTLE", "101")
	OS.set_environment("SANGUO_BATTLE_AUTOPLAY", "1")
	OS.set_environment("SANGUO_BATTLE_AUTO", "1" if _mode == "ai" else "0")
	OS.set_environment("SANGUO_BATTLE_SPEED", "20")
	OS.set_environment("SANGUO_BATTLE_HOLD_RESULT", "1")
	OS.set_environment("SANGUO_AUTO", "1")
	OS.set_environment("SANGUO_PARTY", "1,11")
	OS.set_environment("SANGUO_NO_ENCOUNTER", "1")
	OS.set_environment("SANGUO_SCENE", "12")
	OS.set_environment("SANGUO_X", "360")
	OS.set_environment("SANGUO_Y", "340")
	var save_root := OS.get_environment("SANGUO_SAVE_ROOT")
	if save_root.is_empty():
		save_root = "/tmp/sanguo_battle_probe_saves"
	OS.set_environment("SANGUO_SAVE_ROOT", save_root)
	GameState.save_root = save_root
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	_battle = _main.battle_ui
	_battle._rng.reseed(FIXED_SEED)
	_battle.turn_started.connect(_capture_turn)
	_append("CASE battle=101 mode=%s seed=%d party=0,1,11" % [_mode, FIXED_SEED])

func _capture_turn() -> void:
	var turn: int = _battle._turn_serial
	if turn == _last_turn:
		return
	_last_turn = turn
	_append("TURN %d active=%s rng=%s snapshot=%s" % [
		turn, _active_key(), str(_battle._rng.state_value()), _hash(_units())])
	if not _trace_path.is_empty():
		_trace.append({
			"turn": turn, "active": _active_key(), "rng": str(_battle._rng.state_value()),
			"units": _trace_units(), "rewards": _trace_rewards(),
			"log": _battle._battle_log.duplicate(),
		})

func _process(delta: float) -> void:
	if _done or _battle == null:
		return
	if Time.get_ticks_msec() - _started_at > 90000:
		_done = true
		push_error("BATTLE_PROBE timed out before settlement")
		call_deferred("_finish", 1)
		return
	if not _battle.visible:
		return
	if _battle._turn_serial == 0:
		_capture_turn()
	if not _waiting_for_result():
		return
	_result_elapsed += delta
	# 43BFE8 标题阶段和 43B7FC 结算页现在各等待一次确认；无头模式下
	# 两次有界等待合计约 3.1 秒。这里在面板仍可见时采样，不能等到 4 秒。
	var settle_delay: float = 2.5
	if _result_elapsed < settle_delay:
		return
	_done = true
	var rewards: Dictionary = {
		"exp": _reward("exp_pool"), "jp": _reward("jp_pool"), "gold": _reward("gold_pool"),
		"personal": _reward("personal_exp"), "drops": _reward("drop_lines"),
		"drop_queue": _reward("drop_queue"), "levels": _reward("level_lines"),
		"kills": _battle._kills, "rounds": GameState.get_flag(354),
	}
	var state: Dictionary = {}
	for key in STATE_FIELDS:
		state[key] = GameState.get(key)
	_append("FINAL units=" + _hash(_units()) + " rng=" + str(_battle._rng.state_value()))
	_append("REWARDS " + JSON.stringify(rewards))
	_append("STATE " + _hash(state))
	if OS.get_environment("SANGUO_PROBE_STATE_DIAGNOSTIC") == "1":
		var without_resistance := state.duplicate(true)
		for character: Dictionary in without_resistance["characters"].values():
			character.erase("physical_resist")
		print("STATE_WITHOUT_PHYSICAL_RESIST " + _hash(without_resistance))
	_append("LOG " + JSON.stringify(_battle._battle_log))
	_append("RESULT_TEXT " + JSON.stringify([
		_result_text("exp_label", "result_exp"),
		_result_text("items_label", "result_items"),
		_result_text("log_label", "result_label")]))
	if not _trace_path.is_empty():
		var trace_file := FileAccess.open(_trace_path, FileAccess.WRITE)
		if trace_file == null:
			push_error("BATTLE_PROBE cannot write trace " + _trace_path)
			call_deferred("_finish", 2)
			return
		trace_file.store_string(JSON.stringify({
			"battle": 101, "mode": _mode, "seed": FIXED_SEED, "turns": _trace,
			"final": {"units": _trace_units(), "rng": str(_battle._rng.state_value()),
				"rewards": rewards, "state": state},
		}, "\t", true, true) + "\n")
	var output: String = OS.get_environment("SANGUO_PROBE_OUTPUT")
	if not output.is_empty():
		var file: FileAccess = FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			push_error("BATTLE_PROBE cannot write " + output)
			call_deferred("_finish", 2)
			return
		file.store_string("\n".join(_lines) + "\n")
	var expected: String = OS.get_environment("SANGUO_PROBE_EXPECT")
	if not expected.is_empty():
		if not FileAccess.file_exists(expected):
			push_error("BATTLE_PROBE missing expected signature: " + expected)
			call_deferred("_finish", 3)
			return
		if FileAccess.get_file_as_string(expected) != "\n".join(_lines) + "\n":
			push_error("BATTLE_PROBE signature differs from " + expected)
			call_deferred("_finish", 4)
			return
	_append("BATTLE_PROBE PASS")
	call_deferred("_finish", 0)

func _finish(exit_code: int = 0) -> void:
	if _finishing:
		return
	_finishing = true
	if _main != null and is_instance_valid(_main):
		_main.queue_free()
	await get_tree().process_frame
	await Audio.shutdown()
	get_tree().quit(exit_code)


func _active_key() -> String:
	var active: Dictionary = _battle.active
	if active.is_empty():
		return "none"
	return "%s:%d:%d" % [str(active["ally"]), int(active["id"]), int(active["slot"])]


func _has_property(object: Object, property: String) -> bool:
	for description: Dictionary in object.get_property_list():
		if description["name"] == property:
			return true
	return false


func _waiting_for_result() -> bool:
	if _has_property(_battle, "_result_waiting"):
		return _battle.get("_result_waiting")
	return _battle.result_root.waiting


func _reward(property: String) -> Variant:
	if _has_property(_battle, "_rewards"):
		return _battle.get("_rewards").get(property)
	return _battle.get("_" + property)


func _result_text(property: String, legacy_property: String) -> String:
	if _has_property(_battle.result_root, property):
		return _battle.result_root.get(property).text
	return _legacy_result_text(legacy_property)

## 结算页已按原版 lm.gxp 改成「头像 + Exp/JP 数字 + 物品列表 + 金钱」，
## 不再有原来的三段 RichTextLabel；RESULT_TEXT 是 baseline 的
## 「奖励数值 + 战斗记录」指纹，这里按原格式从 _rewards / _battle_log 重建，
## 保证 baseline 仍然校验数值链路（而不是校验已删除的排版）。
func _legacy_result_text(legacy_property: String) -> String:
	match legacy_property:
		"result_exp":
			var lines: Array = []
			lines.append("[color=#8ff0f0]获得 Exp[/color]  [color=#ffe066]%d[/color]" % int(_reward("shared_exp")))
			lines.append("[color=#8ff0f0]获得 JP [/color]  [color=#ffe066]%d[/color]" % \
				(int(_reward("jp_pool")) * int(_reward("reward_multiplier"))))
			if int(_reward("reward_multiplier")) > 1:
				lines.append("战斗收益 ×%d" % int(_reward("reward_multiplier")))
			if int(_reward("granted_gold")) > 0:
				lines.append("[color=#8ff0f0]获得金钱[/color]  [color=#ffe066]%d[/color]" % int(_reward("granted_gold")))
			for line in _reward("level_lines"):
				lines.append("[color=#9fd6ff]%s[/color]" % String(line))
			return "\n".join(lines)
		"result_items":
			var items: Array = []
			for drop in _reward("drop_lines"):
				items.append("[color=#dfe6c0]%s[/color]" % String(drop))
			return "\n".join(items)
		"result_label":
			var log_lines: Array = _battle._battle_log.duplicate()
			if log_lines.size() > 3:
				log_lines = log_lines.slice(log_lines.size() - 3)
			return "\n".join(log_lines)
	return ""


func _units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for unit: Dictionary in _battle.units:
		var row: Dictionary = {}
		for key in UNIT_FIELDS:
			if unit.has(key):
				row[key] = unit[key]
		out.append(row)
	return out


func _trace_units() -> Array[Dictionary]:
	var rows := _units()
	for index in rows.size():
		var unit: Dictionary = _battle.units[index]
		for key in ["warpc_id", "battle_slot", "battle_faction", "battle_flags", "enemy_power",
				"action_time", "physical_resist", "status_slots", "reaction", "skill_slots",
				"reaction_group", "reaction_chance", "reaction_param"]:
			if unit.has(key):
				rows[index][key] = unit[key]
	return rows.duplicate(true)


func _trace_rewards() -> Dictionary:
	return {
		"exp": _reward("exp_pool"), "jp": _reward("jp_pool"), "gold": _reward("gold_pool"),
		"personal": _reward("personal_exp").duplicate(true),
		"drops": _reward("drop_queue").duplicate(true), "kills": _battle._kills,
	}


func _hash(value: Variant) -> String:
	return JSON.stringify(value, "", true, true).sha256_text()


func _append(line: String) -> void:
	_lines.append(line)
	print(line)
