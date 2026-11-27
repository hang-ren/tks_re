extends RefCounted
## 天气属性平衡的运行层：只读 assets/data/weather_balance.json。
##
## 与 UI 共用同一份表（预报 hover 的文案也来自这里），避免"界面写 +20%、
## 战斗算 +10%"。乘区语义：返回的是**乘数**，1.0 表示无影响。
##
## 注意：这套系数是**独立乘区**，叠加在原版伤害公式之外；
## 原版 weather_state / BattleRules.WEATHER_BOOST 一个字都不改。

const PATH := "data/weather_balance.json"

static var _data: Dictionary = {}
static var _loaded := false

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	var raw: Dictionary = Assets.load_json(PATH)
	_data = raw if raw is Dictionary else {}

static func elements() -> Array:
	_ensure()
	return _data.get("elements", [])

static func ids() -> Array:
	_ensure()
	var out: Array = []
	for key in _data.get("weathers", {}).keys():
		out.append(int(key))
	out.sort()
	return out

static func weather(id: int) -> Dictionary:
	_ensure()
	return _data.get("weathers", {}).get(str(id), {})

static func display_name(id: int) -> String:
	return String(weather(id).get("name", ""))

static func summary(id: int) -> String:
	return String(weather(id).get("summary", ""))

## 技能元素 -> 伤害乘数。未知元素/未知天候一律 1.0（不静默改数值）。
static func damage_scale(element: String, id: int) -> float:
	var mods: Dictionary = weather(id).get("damage", {})
	if not mods.has(element):
		return 1.0
	return 1.0 + float(mods[element])

static func move_delta(id: int) -> int:
	return int(weather(id).get("move", 0))

static func hit_delta(id: int) -> int:
	return int(weather(id).get("hit", 0))

static func heal_scale(id: int) -> float:
	return 1.0 + float(weather(id).get("heal", 0.0))

## 供探针/工具复用的整体重载（测试可注入替身数据）。
static func reload(data: Dictionary) -> void:
	_data = data
	_loaded = true
