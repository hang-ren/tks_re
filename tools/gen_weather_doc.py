#!/usr/bin/env python3
"""生成天气系统说明文档（含 350 条技能的影响归属全表）。

数据源全部来自仓库内的真实数据文件，不手写任何一条技能结论：
  game/assets/data/weather_balance.json   六天候 × 元素系数
  game/assets/data/tkskill_elements.json  技能 -> 元素（技能名/说明文本判定）
输出：game/docs/weather-system.md
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAME = ROOT / 'game'
BALANCE = json.loads((GAME / 'assets/data/weather_balance.json').read_text(encoding='utf-8'))
ELEMENTS = json.loads((GAME / 'assets/data/tkskill_elements.json').read_text(encoding='utf-8'))
WEATHERS = BALANCE['weathers']
ELEMENT_ORDER = BALANCE['elements']
ROWS = ELEMENTS['rows']


def weather_ids():
    return sorted(int(k) for k in WEATHERS)


def element_mods(element):
    """返回 [(天气id, 系数)]，只含该元素真正被改的天候。"""
    out = []
    for wid in weather_ids():
        mods = WEATHERS[str(wid)].get('damage', {})
        if element in mods:
            out.append((wid, float(mods[element])))
    return out


def fmt_coeff(value):
    return ('+%d%%' % round(value * 100)) if value > 0 else ('%d%%' % round(value * 100))


def affected_text(element):
    mods = element_mods(element)
    if not mods:
        return '—'
    return '、'.join('%s %s' % (WEATHERS[str(wid)]['name'], fmt_coeff(c)) for wid, c in mods)


def main():
    by_element = {}
    no_element = []
    for row in ROWS:
        element = row.get('element', '无')
        if element == '无':
            no_element.append(row)
        else:
            by_element.setdefault(element, []).append(row)

    for element in by_element:
        by_element[element].sort(key=lambda r: r['index'])
    no_element.sort(key=lambda r: r['index'])

    affected_count = sum(len(v) for v in by_element.values())
    total = len(ROWS)
    group_a = [r for r in ROWS if r.get('element', '无') != '无' and r.get('damaging')]
    group_b = [r for r in ROWS if r.get('element', '无') != '无' and not r.get('damaging')]
    group_c = [r for r in ROWS if r.get('element', '无') == '无']
    group_a.sort(key=lambda r: r['index'])
    group_b.sort(key=lambda r: r['index'])

    lines = []
    A = lines.append

    A('# 天气系统说明')
    A('')
    A('> 本文由 `tools/gen_weather_doc.py` 从 `weather_balance.json` 与 `tkskill_elements.json`')
    A('> 生成，**不要手改技能全表**；改数据后重跑脚本即可。')
    A('')
    A('## 0. 现状摘要')
    A('')
    A('| 项 | 数量 |')
    A('|---|---|')
    A('| 技能总数 | %d |' % total)
    A('| **天气乘区实际生效**（有元素 + 造成伤害） | %d |' % len(group_a))
    A('| 有元素标签但不直接造成伤害 | %d |' % len(group_b))
    A('| **完全不受影响**（无属性：物理/辅助/被动/生活） | %d |' % len(group_c))
    A('| 天候种类 | %d |' % len(WEATHERS))
    A('| 元素种类 | %d |' % len(ELEMENT_ORDER))
    A('')
    A('## 1. 两套"天气"互不干涉')
    A('')
    A('| | 原版天候 | 本系统（非原版扩展） |')
    A('|---|---|---|')
    A('| 触发 | 技能 152-157（烈陽變…雷霆變） | 15 分钟一时辰的时钟 + 天变类技能强制改写 |')
    A('| 数值 | `BattleRules.WEATHER_BOOST` 硬编码 ×2.0，只作用于 8 个技能 | `weather_balance.json` 按元素给乘区 |')
    A('| 表现 | 原版 `sub_405744` 逐线段粒子（`WeatherOverlay`，已不上屏） | 全屏 shader 分层（`WeatherStage`） |')
    A('')
    A('两者**相乘**：原版管它自己那 8 个技能，本系统管按元素归类的技能。')
    A('本系统改不到原版公式——`BattleScene` 里只有 3 处新增调用，没有修改任何原版计算。')
    A('')
    A('## 2. 六天候数值总表')
    A('')
    header = '| 天候 | ' + ' | '.join(ELEMENT_ORDER) + ' | 移动力 | 命中 | 治疗 |'
    A(header)
    A('|---' * (len(ELEMENT_ORDER) + 4) + '|')
    for wid in weather_ids():
        w = WEATHERS[str(wid)]
        cells = []
        for element in ELEMENT_ORDER:
            value = w.get('damage', {}).get(element)
            cells.append(fmt_coeff(float(value)) if value is not None else '—')
        hit = int(w.get('hit', 0))
        heal = float(w.get('heal', 0.0))
        A('| %s | %s | %+d | %s | %s |' % (
            w['name'], ' | '.join(cells), int(w.get('move', 0)),
            ('%+d' % hit) if hit else '—',
            fmt_coeff(heal) if heal else '—'))
    A('')
    A('移动力是**全体单位**的棋盘预算修正（`_compute_reachable`），与技能无关。')
    A('命中是百分点，加在 `BattleRules.roll_damage` 的可选参数 `hit_bonus` 上（默认 0，')
    A('不改变任何既有调用）；治疗是乘区，作用在两处 `hp_restore` 的回复量上。')
    A('')
    A('## 3. 天气乘区实际生效的技能（%d 条）' % len(group_a))
    A('')
    A('按元素分组，表中百分比就是乘区系数（+20% 即伤害 ×1.20）。')
    A('这些技能既带元素标签，又会走 `BattleScene` 的伤害流水线，天气乘区真的乘上去了。')
    A('')
    for element in ELEMENT_ORDER:
        rows = [r for r in group_a if r.get('element') == element]
        if not rows:
            continue
        A('### %s 系（%d 条）' % (element, len(rows)))
        A('')
        A('受影响的天候：%s' % affected_text(element))
        A('')
        A('| id | 技能 | 元素 | 受哪些天候影响 |')
        A('|---|---|---|---|')
        for row in rows:
            A('| %d | %s | %s | %s |' % (
                row['index'], row.get('name', ''), element, affected_text(element)))
        A('')
    A('## 4. 有元素标签、但不直接造成伤害的技能（%d 条）' % len(group_b))
    A('')
    A('这些技能名字/说明里带元素词，但它们的 TKKon `hp_damage` 为 0（陷阱在触发时才结算、')
    A('解状态与治疗、移动与舞蹈类、召唤）。**天气乘区不作用于它们**——不是被漏掉，')
    A('而是它们根本不走伤害流水线。保留标签只是为了文档可追溯。')
    A('')
    A('| id | 技能 | 元素 | 为什么不受影响 |')
    A('|---|---|---|---|')
    for row in group_b:
        A('| %d | %s | %s | 不直接造成伤害 |' % (row['index'], row.get('name', ''), row.get('element')))
    A('')
    A('## 5. 完全不受天气影响的技能（%d 条）' % len(group_c))
    A('')
    A('没有元素归属（物理攻击、辅助、被动、生活技能）。')
    A('`SkillElements.element()` 返回「无」，`WeatherBalance.damage_scale()` 直接返回 1.0。')
    A('')
    A('| id | 技能 | 说明 |')
    A('|---|---|---|')
    for row in no_element:
        desc = (row.get('desc') or '').strip()
        A('| %d | %s | %s |' % (row['index'], row.get('name', ''), desc[:24] if desc else '—'))
    A('')
    A('## 6. 运行结构')
    A('')
    A('```')
    A('features/world/weather/')
    A('  WeatherClock.gd        时钟（autoload `Weather`）：15min/时辰、4 槽、天变改写当前+下个')
    A('  WeatherBalance.gd      平衡表运行层（preload 引用，不依赖 class 缓存）')
    A('  SkillElements.gd       技能 -> 元素 查询层')
    A('features/world/map/weather/')
    A('  WeatherStage.gd/.tscn  shader 舞台：SkyBack(视差) / Veil / Streak / Haze')
    A('  weather_sky.gdshader   天色 + 阴云')
    A('  weather_rain.gdshader  雨幕雨丝（一份出远近两档）')
    A('  weather_heat.gdshader  烈阳热浪（读屏正弦偏移）')
    A('  weather_icon.gdshader  六种天候动态图标（程序化，零美术资源）')
    A('  WeatherForecastHud.gd  左下角四格预报 + hover 说明 + 滑入滚动')
    A('assets/data/')
    A('  weather_balance.json   六天候 × 元素系数 + 移动力')
    A('  tkskill_elements.json  350 条技能的元素归属')
    A('```')
    A('')
    A('层号：`SkyBack` 4、`Fx` 5（在地图与头顶气泡之上）、预报 HUD 7、`HoverHint` 8、光标 120。')
    A('雨会盖住头顶气泡是刻意的：气泡是跟随角色的世界内元素。')
    A('')
    A('## 7. 时钟语义')
    A('')
    A('- 一个时辰 = 900 秒真实时间；`[当前, +1, +2, +3]` 四槽，走满整体前移、尾部补随机。')
    A('- **天变类技能（152-157）同时改写槽 0 与槽 1**：只改当前槽，当前时辰一结束就会跳回')
    A('  原本预告的天气，玩家会看到突兀跳变；连下一格一起改，越界即平滑衔接。')
    A('- 151 天變 不带天候编号（`weather_state_for_skill` 返回 0），不改时钟。')
    A('- 离线不补算：读档后当前时辰计时从"现在"重起，序列沿用存档。')
    A('- 随机用确定性 LCG，不碰原版全局随机。')
    A('- **天气轴跟着存档槽走**：`user://saves/weather_clock_<slot>.json`，存/读档时切换；')
    A('  切槽先落盘当前轴再读新槽，新槽没有文件就现生成一条。')
    A('- 测试确定性：`WeatherClock.fixed_weather` 或环境变量 `SANGUO_WEATHER_FIXED=0..6`。')
    A('')
    A('## 8. 验收与自建机制')
    A('')
    A('| 探针 | 断言数 | 守什么 |')
    A('|---|---|---|')
    A('| `weather_clock_probe` | 18 | 时辰推进、天变改写当前+下个、存档往返、离线不补算、存档槽隔离 |')
    A('| `weather_balance_probe` | 101 | 表结构、简繁一致、元素覆盖、每种天候有得有失、方向性、蒙特卡洛 |')
    A('| `weather_battle_probe` | 23 | 伤害乘区、移动预算、命中/治疗修正、天变接通时钟、原版 `WEATHER_BOOST` 未动 |')
    A('| `weather_stage_probe` | 25 | 三层开关、远近雨幕差异、层级、**视差实测**、片头场景不挂天气 |')
    A('| `weather_forecast_hud_probe` | 30 | 四槽齐全、图标与天气对应、hover 文案与平衡表逐字一致、安全区 |')
    A('| `weather_review` | 17 | **UI 效果审查**：七态截图 + 亮度/高频/分块/色温四指标断言 |')
    A('| `weather_script_rain_probe` | 6 | 剧情 `SetWeather(1,on)` 在 191 鉅鹿村內 真跑：开雨/关雨/回落 |')
    A('| `weather_overlay_probe` | 22 | 原版 `sub_405744` 线型（雨 19.53px / 雪 14px / 落叶 4×4） |')
    A('| `world_battle_scene_probe` | 基线 | 原版战斗行为；开头把天气钉成 0 保证确定性 |')
    A('')
    A('## 9. 已完成 / 待完成')
    A('')
    A('### 已完成')
    A('')
    A('- [x] 六天候 shader 舞台（天色/双档雨幕/热浪），视差经相机位移实测')
    A('- [x] 15 分钟时辰时钟、四槽预报、确定性随机、侧车存档、离线不补算')
    A('- [x] 天变类技能（152-157）改写当前与下个时辰，151 不改')
    A('- [x] 左下角预报 UI：动态图标、hover 说明、滑入滚动、可读性底板')
    A('- [x] 元素表 350 条 + 平衡表 6 天候 × 9 元素 + 移动力')
    A('- [x] 战斗接入：伤害乘区、移动预算（3 处新增，未改原版公式）')
    A('- [x] 剧情 `SetWeather(1,on)` 改走新舞台，并在 191 鉅鹿村內 实跑验证（开/关/回落）')
    A('- [x] 两套自建机制：UI 效果审查、属性平衡校验')
    A('- [x] 天气时钟按存档槽隔离（`weather_clock_<slot>.json`，存/读档时切换）')
    A('- [x] 命中修正接线（`roll_damage` 可选 `hit_bonus`，默认 0 与原版逐位一致）')
    A('- [x] 治疗修正接线（两处 `hp_restore` 回复量乘天气系数）')
    A('- [x] 实机跑通：真启动进片头 `Black` 时天气被正确排除，进 `桃源鄉` 后雨丝 + 预报 UI 同屏')
    A('      （`NO_WEATHER_SCENES` 排除纯脚本场景，断言已固化在 `weather_stage_probe`）')
    A('')
    A('- [x] legacy `WeatherOverlay` 处置：**保留但从不上屏**，只作为原版 `sub_405744` 线型的')
    A('      可对照实现，并让 `world_battle_scene_probe` 的基线继续可核对；不在本期删除。')
    A('- [x] 元素表补漏：**按决定不做**。赤血/綠殺/藍斷/紫破/顛動滄溟 等疑似属性技保持无属性，')
    A('      理由见「已知限制 1」——文字证据不足以判定，宁可少算也不臆造。')
    A('')
    A('### 待完成')
    A('')
    A('- （无）本期清单已清空；后续若要扩展，见「已知限制」里的三条待定方向。')
    A('')
    A('## 10. 已知限制')
    A('')
    A('1. **元素表覆盖 %d/%d**：元素只由技能名/说明文本判定。曾用 JVG 特效帧主色做第三路证据，' % (affected_count, total))
    A('   但抽查发现 `冰雪術` 的 type1 层块是 57×109 的暗褐色**角色帧**（同一技能对不同角色有 13 种')
    A('   动画组合），该信号已证伪并降级为参考列。')
    A('2. **命中/治疗未接线**，平衡表对应字段恒为 0，文案不列——不做"界面说有、实际没有"。')
    A('3. 新增的 `class_name` 脚本需要在编辑器打开一次才会进 class 缓存；`WeatherBalance` 与')
    A('   `SkillElements` 已改成 `preload` 引用以摆脱这个依赖。')
    A('4. `WeatherOverlay`（原版粒子层）仍按老路径配置但不上屏，用于保住原版基线；')
    A('   迁移定稿后可与那份基线一起删。')
    A('')

    out = GAME / 'docs/weather-system.md'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text('\n'.join(lines), encoding='utf-8')
    print('wrote', out)
    print('受影响 %d / 不受影响 %d / 合计 %d' % (affected_count, len(no_element), total))


if __name__ == '__main__':
    main()
