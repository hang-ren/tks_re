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

const SLOT_SECONDS := 900          # 15 分钟
const SLOT_COUNT := 4
const WEATHER_MIN := 1
const WEATHER_MAX := 6             # 1 烈阳 2 暴雨 3 风云 4 天阴 5 皓月 6 雷霆
## 天气随存档走：每个存档槽一份文件，避免多存档共享同一条天气时间轴。
var save_dir := "user://saves"
const SAVE_PREFIX := "weather_clock_"
## 当前绑定的存档槽；0 为"尚未读档"的临时轴。
var save_slot := 0

## 槽位天气：slots[0] 当前，slots[1..3] 是未来三个时辰。
var slots: Array[int] = []
## 当前时辰的起始时刻（unix 秒）。
var slot_started_at := 0
## 随机数状态；存档保存它，读档后继续同一条序列。
var roll_seed := 1
## 调试/测试用的天气钉死：>=0 时 current_weather() 恒返回它，时钟不再推进显示。
var fixed_weather := -1


## 每秒检查一次时辰边界；真实时间 15 分钟一格，不需要每帧推进。
var _tick_accum := 0.0

func _ready() -> void:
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
	var before := slots[0]
	advance_to(now_unix())
	if slots[0] != before:
		weather_changed.emit(slots[0])

func now_unix() -> int:
	return int(Time.get_unix_time_from_system())

## 取出 4 格预报：第 0 项是当前天气。
func forecast() -> Array[int]:
	_ensure_slots()
	return slots.duplicate()

func current_weather() -> int:
	if fixed_weather >= 0:
		return fixed_weather
	_ensure_slots()
	return slots[0]

## 钉死天气（探针与回归用），-1 恢复跟随时钟。
func set_fixed_weather(weather: int) -> void:
	fixed_weather = clampi(weather, -1, WEATHER_MAX)
	weather_changed.emit(current_weather())

## 推进到指定时刻；跨过几个时辰就前移几格并补随机天气。
func advance_to(now: int) -> void:
	_ensure_slots()
	if slot_started_at <= 0:
		slot_started_at = now
		return
	while now - slot_started_at >= SLOT_SECONDS:
		slot_started_at += SLOT_SECONDS
		slots.pop_front()
		slots.append(_roll())
	save_state()

## 天变：立即改写当前时辰，并默认把下一个时辰也改成同一天气，
## 避免当前时辰结束时天象突兀跳变。
func force_weather(weather: int, also_replace_next: bool = true) -> void:
	_ensure_slots()
	var clamped := clampi(weather, WEATHER_MIN, WEATHER_MAX)
	slots[0] = clamped
	if also_replace_next and slots.size() > 1:
		slots[1] = clamped
	save_state()
	weather_changed.emit(clamped)

## 每帧由宿主（MapScene 或全局）调用，返回是否跨越了时辰边界。
func tick() -> bool:
	var before := slots[0] if slots.size() > 0 else 0
	advance_to(now_unix())
	return slots.size() > 0 and slots[0] != before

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
	}

func from_dict(data: Dictionary) -> void:
	if int(data.get("version", 0)) != 1:
		return
	var raw: Array = data.get("slots", [])
	if raw.size() != SLOT_COUNT:
		return
	var parsed: Array[int] = []
	for value in raw:
		parsed.append(clampi(int(value), WEATHER_MIN, WEATHER_MAX))
	slots = parsed
	slot_started_at = int(data.get("slot_started_at", 0))
	roll_seed = int(data.get("roll_seed", 1))

func save_path() -> String:
	return "%s/%s%d.json" % [save_dir, SAVE_PREFIX, save_slot]

## 切换存档槽：先把当前轴落盘，再读新槽；新槽没有文件就从当前随机状态起一条新轴。
func use_slot(slot: int) -> void:
	if slot == save_slot:
		return
	save_state()
	save_slot = slot
	slots.clear()
	load_state()          # 该槽已有天气轴就沿用它
	_ensure_slots()       # 没有文件则现生成一条
	slot_started_at = now_unix()
	save_state()
	weather_changed.emit(current_weather())

func save_state() -> void:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var file := FileAccess.open(save_path(), FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(to_dict()))

func load_state() -> void:
	if not FileAccess.file_exists(save_path()):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path()))
	if parsed is Dictionary:
		from_dict(parsed)
