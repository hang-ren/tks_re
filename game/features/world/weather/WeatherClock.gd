class_name WeatherClock
extends Node
## 时辰驱动的天气时间轴（非原版扩展）。
##
## 规则（由用户在天气方案问答里确认）：
##   · 一个时辰 = 15 分钟真实时间；
##   · 维护 4 个槽：0=当前，1..3=预告；光标走完一个时辰时整体前移并随机补一格；
##   · 离线不补算：读档时把当前时辰的计时重置为「现在」，天气序列沿用存档值。
##
## 「天变」类技能（诸葛亮 151 天變 / 152-157 六种变化）走 force_weather()：
## **同时改写槽 0 与槽 1**。只改当前槽的话，当前时辰一结束就会跳回原本预告的天气，
## 玩家会看到一次突兀的天象跳变；把下一格也改成同一个天气，
## 越过边界时就是平滑衔接，之后的边界才恢复正常轮换。

signal weather_changed(weather: int)
## 写盘失败时发出，供探针/日志观察；内存槽位不因 IO 失败丢失。
signal save_failed(path: String, error: int)

const SLOT_SECONDS := 900          # 15 分钟
const SLOT_COUNT := 4
const WEATHER_MIN := 1
const WEATHER_MAX := 6             # 1 烈阳 2 暴雨 3 风云 4 天阴 5 皓月 6 雷霆
const SHICHEN_NAMES := ["子時", "丑時", "寅時", "卯時", "辰時", "巳時",
	"午時", "未時", "申時", "酉時", "戌時", "亥時"]
const START_SHICHEN := 3
## 天气随存档走：每个存档槽一份文件，避免多存档共享同一条天气时间轴。
var save_dir := "user://saves"
const SAVE_PREFIX := "weather_clock_"
## 当前绑定的存档槽；0 为"尚未读档"的临时轴。
var save_slot := 0

## 槽位天气：slots[0] 当前，slots[1..3] 是未来三个时辰。
var slots: Array[int] = []
## 当前时辰的起始时刻（unix 秒）。
var slot_started_at := 0
var shichen_index := START_SHICHEN
## 随机数状态；存档保存它，读档后继续同一条序列。
var roll_seed := 1
## 调试/测试用的天气钉死：>=0 时 current_weather() 恒返回它，时钟不再推进显示。
var fixed_weather := -1
## 成功落盘次数（测试观察用）：无变化不写盘时不应增长。
var save_count := 0


## 每秒检查一次时辰边界；真实时间 15 分钟一格，不需要每帧推进。
var _tick_accum := 0.0

func _ready() -> void:
	if save_dir == "user://saves":
		save_dir = GameState.save_root
	shichen_index = system_shichen_index()
	load_state()
	# 离线不补算：读档后从现在起重新计时，天气序列沿用存档值。
	slot_started_at = now_unix()
	_ensure_slots()
	var pinned := OS.get_environment("SANGUO_WEATHER_FIXED")
	if not pinned.is_empty():
		fixed_weather = clampi(int(pinned), -1, WEATHER_MAX)

func _process(delta: float) -> void:
	_tick_accum += delta
	if _tick_accum < 1.0:
		return
	_tick_accum = 0.0
	advance_to(now_unix())

func now_unix() -> int:
	return int(Time.get_unix_time_from_system())

## 取出 4 格预报：第 0 项是当前天气。
func forecast() -> Array[int]:
	_ensure_slots()
	var result := slots.duplicate()
	result[0] = current_weather()
	return result

func current_shichen() -> String:
	return SHICHEN_NAMES[shichen_index]

static func system_shichen_index() -> int:
	var datetime := Time.get_datetime_dict_from_system()
	return posmod(floori(float(int(datetime.get("hour", 0)) + 1) / 2.0),
		SHICHEN_NAMES.size())

func current_weather() -> int:
	if fixed_weather >= 0:
		return fixed_weather
	_ensure_slots()
	return slots[0]

## 钉死天气（探针与回归用），-1 恢复跟随时钟。
func set_fixed_weather(weather: int) -> void:
	fixed_weather = clampi(weather, -1, WEATHER_MAX)
	weather_changed.emit(current_weather())

## 推进到指定时刻；只有跨过时辰边界才落盘（返回是否变化）。
func advance_to(now: int) -> bool:
	_ensure_slots()
	if slot_started_at <= 0:
		slot_started_at = now
		return false
	var changed := false
	while now - slot_started_at >= SLOT_SECONDS:
		slot_started_at += SLOT_SECONDS
		slots.pop_front()
		slots.append(_roll())
		shichen_index = (shichen_index + 1) % SHICHEN_NAMES.size()
		changed = true
	if changed:
		save_state()
		weather_changed.emit(current_weather())
	return changed

## 天变：立即改写当前时辰，并默认把下一个时辰也改成同一天气，
## 避免当前时辰结束时天象突兀跳变。
func force_weather(weather: int, also_replace_next: bool = true) -> void:
	_ensure_slots()
	var clamped := clampi(weather, WEATHER_MIN, WEATHER_MAX)
	slots[0] = clamped
	if also_replace_next and slots.size() > 1:
		slots[1] = clamped
	save_state()
	weather_changed.emit(current_weather())

## 每帧由宿主（MapScene 或全局）调用，返回是否跨越了时辰边界。
func tick() -> bool:
	return advance_to(now_unix())

func _ensure_slots() -> void:
	if slots.size() == SLOT_COUNT:
		return
	slots.clear()
	for i in SLOT_COUNT:
		slots.append(_roll())

## 确定性的小 LCG：不用全局随机数，避免和原版战斗/地图的随机序列相互影响。
func _roll() -> int:
	roll_seed = (roll_seed * 1103515245 + 12345) & 0x7FFFFFFF
	var span := WEATHER_MAX - WEATHER_MIN + 1
	return WEATHER_MIN + (roll_seed >> 16) % span

func to_dict() -> Dictionary:
	return {
		"version": 1,
		"slots": slots.duplicate(),
		"slot_started_at": slot_started_at,
		"roll_seed": roll_seed,
		"shichen_index": shichen_index,
	}

func from_dict(data: Dictionary) -> bool:
	var version: Variant = data.get("version", 0)
	if not _is_integer(version) or version != 1:
		push_warning("WeatherClock: unsupported save version %s; regenerate" % str(data.get("version", 0)))
		return false
	var raw: Variant = data.get("slots", [])
	if not raw is Array or raw.size() != SLOT_COUNT:
		push_warning("WeatherClock: invalid slots; regenerate")
		return false
	var parsed: Array[int] = []
	for value in raw:
		if not _is_integer(value) or value < WEATHER_MIN or value > WEATHER_MAX:
			push_warning("WeatherClock: invalid weather %s; regenerate" % str(value))
			return false
		parsed.append(int(value))
	var started: Variant = data.get("slot_started_at", 0)
	var seed_value: Variant = data.get("roll_seed", 1)
	var saved_shichen: Variant = data.get("shichen_index", system_shichen_index())
	if not _is_integer(started) or started < 0 or started > 9007199254740991 \
			or not _is_integer(seed_value) or seed_value < 0 or seed_value > 0x7FFFFFFF:
		push_warning("WeatherClock: invalid clock or random state; regenerate")
		return false
	if not _is_integer(saved_shichen) or saved_shichen < 0 or saved_shichen >= SHICHEN_NAMES.size():
		return false
	slots = parsed
	slot_started_at = int(started)
	roll_seed = int(seed_value)
	shichen_index = int(saved_shichen)
	return true

func _is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) == floor(float(value))

func save_path() -> String:
	return "%s/%s%d.json" % [save_dir, SAVE_PREFIX, save_slot]

## 切换存档槽：先把当前轴落盘，再读新槽；新槽没有文件就从当前随机状态起一条新轴。
func use_slot(slot: int) -> void:
	if slot == save_slot:
		return
	save_state()
	save_slot = slot
	slots.clear()
	shichen_index = system_shichen_index()
	load_state()          # 该槽已有天气轴就沿用它
	_ensure_slots()       # 没有文件则现生成一条
	slot_started_at = now_unix()
	save_state()
	weather_changed.emit(current_weather())

## 原子写：同目录临时文件 → flush/close → rename 替换。
## 失败时旧文件保留、内存状态不变，并通过 save_failed 可观察。
func save_state() -> bool:
	var path := save_path()
	DirAccess.make_dir_recursive_absolute(save_dir)
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		_report_save_failure(path, FileAccess.get_open_error())
		return false
	file.store_string(JSON.stringify(to_dict()))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		DirAccess.remove_absolute(temp)
		_report_save_failure(path, error)
		return false
	error = DirAccess.rename_absolute(temp, path)
	if error != OK:
		DirAccess.remove_absolute(temp)
		_report_save_failure(path, error)
		return false
	save_count += 1
	return true

func _report_save_failure(path: String, error: int) -> void:
	push_warning("WeatherClock: save failed %s error=%d" % [path, error])
	save_failed.emit(path, error)

func load_state() -> void:
	var path := save_path()
	if not FileAccess.file_exists(path):
		return
	var text := FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		push_warning("WeatherClock: corrupt save %s; regenerate" % path)
		return
	from_dict(parser.data)
