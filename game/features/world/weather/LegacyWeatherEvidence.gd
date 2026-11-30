class_name LegacyWeatherEvidence
extends RefCounted
## 历史天变倍率的**只读证据**，不参与任何运行时伤害结算。
##
## 2026-11-27 天气整改后，全局有效天气统一由 WeatherClock 提供，
## 新的元素倍率只来自 assets/data/weather_balance.json。
## 这里保留旧代码里的 WEATHER_BOOST 表，以及 TKT 技能文案里的映射，
## 目的是把两套互相冲突的原版证据一起留存、供探针与文档核对；
## **不允许** BattleScene / BattleRules 在运行时引用本文件里的倍率。
##
## 已知冲突（未决，仓库内没有原始反编译 corpus 可复核）：
##   · 天陰變文案列「瘴氣陷阱 9、毒氣術 40、狂風術 36」；
##   · 历史静态分支却是 [37, 40]（冰雪術 37、毒氣術 40）。
## 在拿到可复核的反编译证据前，不按任一边改代码。

## 旧 BattleRules.WEATHER_BOOST：状态 -> 破坏力 ×2 的技能 ID。
const WEATHER_BOOST := {
	1: [70, 33, 41, 137],   # 烈陽變：火箭 / 火焰術 / 熔岩術 / 梟雄刀
	2: [42, 34],            # 暴雨變：海嘯術 / 洪水術
	4: [37, 40],            # 天陰變（历史静态分支）：冰雪術 / 毒氣術
}

## tkt_full.json 的技能文案映射：状态 -> 文案声明「破坏力加倍」的技能 ID。
const TEXT_MAPPING := {
	1: [7, 33, 41],         # 烈陽變：火焰陷阱 / 火焰術 / 熔岩術
	2: [6, 34, 42],         # 暴雨變：漩渦陷阱 / 洪水術 / 海嘯術
	4: [9, 40, 36],         # 天陰變：瘴氣陷阱 / 毒氣術 / 狂風術
}

## 冲突摘要：只用于文档/探针输出，不在运行时裁决。
const CONFLICTS := {
	4: {
		"legacy": [37, 40],
		"text": [9, 40, 36],
		"missing_in_legacy": [9, 36],
		"extra_in_legacy": [37],
		"status": "unresolved",
	},
}

## 旧倍率的只读复算：返回 2.0 / 1.0。仅供证据探针使用。
static func legacy_multiplier(skill_id: int, weather_state: int) -> float:
	var boosted: Array = WEATHER_BOOST.get(weather_state, [])
	return 2.0 if boosted.has(skill_id) else 1.0
