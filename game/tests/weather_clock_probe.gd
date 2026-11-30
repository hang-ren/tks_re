extends Node
## 天气时钟的语义核对：时辰推进、天变改写当前+下个时辰、存档往返。
const CLOCK := preload("res://features/world/weather/WeatherClock.gd")

var _errors: Array[String] = []
var _checks := 0

func _ready() -> void:
	var a: Node = CLOCK.new()
	var b: Node = CLOCK.new()
	a.save_dir = "user://weather_clock_probe_%d_a" % Time.get_ticks_msec()
	b.save_dir = a.save_dir
	a.roll_seed = 12345
	b.roll_seed = 12345

	# 1) 初始化出 4 格，且都在 1..6
	a.slot_started_at = 1_000_000
	var fc: Array = a.forecast()
	_check("预报 4 格", fc.size() == 4)
	_check("四格都在 1..6", fc.all(func(v): return v >= 1 and v <= 6))

	# 2) 同种子必须同序列（存档可复现）
	b.slot_started_at = 1_000_000
	_check("同种子同序列", a.forecast() == b.forecast())

	# 3) 走满一个时辰 -> 整体前移一格，并补出新的一格
	var before: Array = a.forecast()
	var before_hour: int = a.shichen_index
	a.advance_to(1_000_000 + 900)
	var after: Array = a.forecast()
	_check("跨时辰后仍是 4 格", after.size() == 4)
	_check("跨时辰后当前=原下一格", after[0] == before[1])
	_check("跨时辰后预告整体前移", after[1] == before[2] and after[2] == before[3])
	_check("尾部补了新天气", after[3] >= 1 and after[3] <= 6)
	_check("时辰随天气时钟前进", a.shichen_index == (before_hour + 1) % 12)

	# 4) 天变：同时改写当前与下个时辰
	var snap: Array = a.forecast()
	a.force_weather(3)
	var forced: Array = a.forecast()
	_check("天变改写当前时辰", forced[0] == 3)
	_check("天变同时改写下个时辰（防边界跳变）", forced[1] == 3)
	_check("天变不动更远的预告", forced[2] == snap[2] and forced[3] == snap[3])

	# 5) 越界钳制
	a.force_weather(99)
	_check("天变越界钳制到 6", a.forecast()[0] == 6)

	# 6) 只改当前（可选行为）
	var snap2: Array = a.forecast()
	a.force_weather(1, false)
	var only: Array = a.forecast()
	_check("only-current 模式不动下一格", only[0] == 1 and only[1] == snap2[1])

	# 7) 存档往返
	var state: Dictionary = a.to_dict()
	var c: Node = CLOCK.new()
	c.from_dict(state)
	_check("存档往返保持槽位", c.forecast() == a.forecast())
	_check("存档往返保持随机状态", c.roll_seed == a.roll_seed)
	_check("存档往返保持时辰", c.shichen_index == a.shichen_index)
	var legacy := state.duplicate(true)
	legacy.erase("shichen_index")
	c.from_dict(legacy)
	_check("旧天气存档以当前时辰补缺", c.current_shichen() ==
		CLOCK.SHICHEN_NAMES[CLOCK.system_shichen_index()])
	_check("非法时辰不覆盖已读状态", not c.from_dict({
		"version": 1, "slots": [1, 2, 3, 4], "shichen_index": 12}))

	# 8) 离线不补算：读档后计时从「现在」重来，序列不变
	var d: Node = CLOCK.new()
	d.from_dict(state)
	var kept: Array = d.forecast()
	d.slot_started_at = d.now_unix()      # _ready() 里的行为
	d.advance_to(d.now_unix() + 60)        # 60 秒内不该翻时辰
	_check("离线不补算：1 分钟内不换天气", d.forecast() == kept)

	# 9) 存档槽隔离：不同槽各自一份天气轴，来回切换能还原
	var e: Node = CLOCK.new()
	e.save_dir = "user://weather_clock_probe_%d" % Time.get_ticks_msec()
	e.use_slot(1)
	e.slots[0] = 5
	e.slots[1] = 6
	e.save_state()
	e.use_slot(2)
	_check("切换槽后路径指向槽 2", e.save_path().ends_with("weather_clock_2.json"))
	e.slots[0] = 1
	e.save_state()
	e.use_slot(1)
	_check("回到槽 1 还原天气", e.slots[0] == 5 and e.slots[1] == 6)
	e.use_slot(2)
	_check("再回槽 2 还原天气", e.slots[0] == 1)

	# 10) 无变化不写盘；跨边界/force 才写。
	var f: Node = CLOCK.new()
	f.save_dir = "user://weather_clock_probe_%d_b" % Time.get_ticks_msec()
	f.slot_started_at = 2_000_000
	f._ensure_slots()
	f.save_state()
	var writes: int = int(f.save_count)
	f.advance_to(2_000_000 + 60)
	_check("无变化 advance_to 不写盘", f.save_count == writes)
	_check("无变化返回 false", f.advance_to(2_000_000 + 60) == false)
	f.advance_to(2_000_000 + 900)
	_check("跨时辰写一次", f.save_count == writes + 1)
	f.force_weather(3)
	_check("force_weather 写一次", f.save_count == writes + 2)

	# 11) 损坏/旧版本可观察地回退，不崩溃。
	var bad_path: String = f.save_path()
	var bad_file := FileAccess.open(bad_path, FileAccess.WRITE)
	bad_file.store_string("{not json")
	bad_file.close()
	var g: Node = CLOCK.new()
	g.save_dir = f.save_dir
	g.roll_seed = 777
	g.load_state()
	_check("损坏 JSON 不清空可用的默认槽", g.slots.size() == 0 or g.slots.size() == 4)
	_check("旧版本 from_dict 返回 false", g.from_dict({"version": 99, "slots": [1, 1, 1, 1]}) == false)
	_check("非法槽位 from_dict 返回 false", g.from_dict({"version": 1, "slots": [1, 9, 1, 1]}) == false)
	for malformed: Dictionary in [
		{"version": 1, "slots": "1234"},
		{"version": 1, "slots": [1, {}, 3, 4]},
		{"version": 1, "slots": [1, 2.5, 3, 4]},
		{"version": 1, "slots": [true, 2, 3, 4]},
		{"version": 1, "slots": [1, 2, 3, 4], "roll_seed": {}},
		{"version": 1, "slots": [1, 2, 3, 4], "slot_started_at": "bad"},
	]:
		_check("拒绝非法类型且保留状态 %s" % str(malformed), not g.from_dict(malformed))
	var signal_count := [0]
	f.weather_changed.connect(func(_weather: int): signal_count[0] += 1)
	f.slots.assign([2, 2, 3, 4])
	f.slot_started_at = 4_000_000
	f.advance_to(4_000_900)
	_check("相同天气跨时辰也刷新预报一次", signal_count[0] == 1)
	_check("跨时辰预报更新", f.forecast()[1] == 3)
	var reported := [-1]
	f.weather_changed.connect(func(weather: int): reported[0] = weather)
	f.set_fixed_weather(5)
	f.force_weather(2)
	_check("固定天气下信号使用有效天气", reported[0] == f.current_weather())
	_check("预报当前格使用有效天气", f.forecast()[0] == f.current_weather())
	var pinned_hour: int = f.shichen_index
	f.advance_to(f.slot_started_at + 900 * 12)
	_check("十二时辰循环", f.shichen_index == pinned_hour)

	# 12) 写失败：目录位置被文件占住 → save_state=false、save_failed 发出、内存槽不变。
	var block_dir := "user://weather_clock_blocked_%d" % Time.get_ticks_msec()
	var block_file := FileAccess.open(block_dir, FileAccess.WRITE)
	block_file.store_string("x")
	block_file.close()
	var h: Node = CLOCK.new()
	h.save_dir = block_dir
	h.slot_started_at = 3_000_000
	h._ensure_slots()
	var failed_count := [0]
	h.save_failed.connect(func(_path: String, _error: int): failed_count[0] += 1)
	var before_slots: Array = h.forecast()
	var ok: bool = h.save_state()
	_check("写失败返回 false", ok == false)
	_check("写失败发出 save_failed", failed_count[0] == 1)
	_check("写失败不丢内存槽", h.forecast() == before_slots)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(block_dir))

	# 清理隔离目录，避免污染玩家 user://saves。
	_cleanup_dir(f.save_dir)
	_cleanup_dir(e.save_dir)
	_cleanup_dir(a.save_dir)
	for clock in [a, b, c, d, e, f, g, h]:
		clock.free()

	for error in _errors:
		push_error(error)
	print("WEATHER_CLOCK ", "PASS" if _errors.is_empty() else "FAIL", " checks=", _checks, " failures=", _errors.size())
	get_tree().quit(0 if _errors.is_empty() else 1)

func _cleanup_dir(path: String) -> void:
	var abs_path := ProjectSettings.globalize_path(path)
	var dir := DirAccess.open(abs_path)
	if dir == null:
		return
	for file in dir.get_files():
		DirAccess.remove_absolute(abs_path.path_join(file))
	DirAccess.remove_absolute(abs_path)

func _check(label: String, ok: bool) -> void:
	_checks += 1
	if not ok:
		_errors.append(label)
