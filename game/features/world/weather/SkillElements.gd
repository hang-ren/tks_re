extends RefCounted
## 技能 -> 元素 的只读查询层，数据源 assets/data/tkskill_elements.json。
##
## 该表由技能名/说明文本判定得出：350 条中 43 条有元素（18 条 damaging=true、
## 25 条 damaging=false），307 条为「无」。天气对「无」不做任何加减
## （WeatherBalance 未声明元素时返回 1.0）。

const PATH := "data/tkskill_elements.json"

static var _map: Dictionary = {}
static var _weather_damage: Dictionary = {}
static var _loaded := false

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Dictionary = Assets.load_json(PATH)
	for row in raw.get("rows", []):
		var skill_id := int(row.get("index", -1))
		var element := String(row.get("element", "无"))
		_map[skill_id] = element
		_weather_damage[skill_id] = element != "无" and bool(row.get("damaging", false))

static func element(skill_id: int) -> String:
	_ensure()
	return _map.get(skill_id, "无")

static func has_weather_damage(skill_id: int) -> bool:
	_ensure()
	return bool(_weather_damage.get(skill_id, false))

## 测试/工具用：注入替身数据。
static func reload(rows: Array) -> void:
	_map.clear()
	_weather_damage.clear()
	for row in rows:
		var skill_id := int(row.get("index", -1))
		var element := String(row.get("element", "无"))
		_map[skill_id] = element
		_weather_damage[skill_id] = element != "无" and bool(row.get("damaging", false))
	_loaded = true
