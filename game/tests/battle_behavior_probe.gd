extends Node
## 在真实 Main 中采样战斗的回合边界、结算与运行状态，用相同种子比较重构前后。
## 不改变产品随机入口；种子只由本验收宿主在战斗开始前注入。

const MAIN_SCENE: PackedScene = preload("res://src/main/Main.tscn")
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
var _lines: PackedStringArray = []
var _mode: String = "player"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_at = Time.get_ticks_msec()
	_mode = OS.get_environment("SANGUO_PROBE_MODE")
	if _mode.is_empty():
		_mode = "player"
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
	_battle._rng.seed = FIXED_SEED
	_append("CASE battle=101 mode=%s seed=%d party=0,1,11" % [_mode, FIXED_SEED])


func _process(delta: float) -> void:
	if _done or _battle == null:
		return
	if Time.get_ticks_msec() - _started_at > 90000:
		_done = true
		push_error("BATTLE_PROBE timed out before settlement")
		get_tree().quit(1)
		return
	if not _battle.visible:
		return
	var turn: int = _battle._turn_serial
	if turn != _last_turn:
		_last_turn = turn
		_append("TURN %d active=%s rng=%s snapshot=%s" % [
			turn, _active_key(), str(_battle._rng.state), _hash(_units())])
	if not _waiting_for_result():
		return
	_result_elapsed += delta
	var settle_delay: float = 4.0 if not OS.get_environment("SANGUO_RESULT_SHOT").is_empty() else 2.2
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
	_append("FINAL units=" + _hash(_units()) + " rng=" + str(_battle._rng.state))
	_append("REWARDS " + JSON.stringify(rewards))
	_append("STATE " + _hash(state))
	_append("LOG " + JSON.stringify(_battle._battle_log))
	_append("RESULT_TEXT " + JSON.stringify([
		_result_text("exp_label", "result_exp"),
		_result_text("items_label", "result_items"),
		_result_text("log_label", "result_label")]))
	var output: String = OS.get_environment("SANGUO_PROBE_OUTPUT")
	if not output.is_empty():
		var file: FileAccess = FileAccess.open(output, FileAccess.WRITE)
		if file == null:
			push_error("BATTLE_PROBE cannot write " + output)
			get_tree().quit(2)
			return
		file.store_string("\n".join(_lines) + "\n")
	var expected: String = OS.get_environment("SANGUO_PROBE_EXPECT")
	if not expected.is_empty():
		if not FileAccess.file_exists(expected):
			push_error("BATTLE_PROBE missing expected signature: " + expected)
			get_tree().quit(3)
			return
		if FileAccess.get_file_as_string(expected) != "\n".join(_lines) + "\n":
			push_error("BATTLE_PROBE signature differs from " + expected)
			get_tree().quit(4)
			return
	_append("BATTLE_PROBE PASS")
	get_tree().quit()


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
	return _battle.get(legacy_property).text


func _units() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for unit: Dictionary in _battle.units:
		var row: Dictionary = {}
		for key in UNIT_FIELDS:
			if unit.has(key):
				row[key] = unit[key]
		out.append(row)
	return out


func _hash(value: Variant) -> String:
	return JSON.stringify(value, "", true, true).sha256_text()


func _append(line: String) -> void:
	_lines.append(line)
	print(line)
