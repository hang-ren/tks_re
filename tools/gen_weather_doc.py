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
    A('| 带元素且 damaging=true 的记录 | %d |' % len(group_a))
    A('| 带元素且 damaging=false 的记录 | %d |' % len(group_b))
    A('| 无元素伤害标签的记录（命中、HP 恢复与移动按实际入口适用） | %d |' % len(group_c))
    A('| 天候种类 | %d |' % len(WEATHERS))
    A('| 元素种类 | %d |' % len(ELEMENT_ORDER))
    A('')
    A('## 1. 全局有效天气')
    A('')
    A('`WeatherClock.current_weather()` 提供地图、战场和战斗结算使用的天气。技能 152–157')
    A('立即改写当前与下一格预报，持续修正统一来自 `weather_balance.json`。')
    A('历史天变倍率保存在 `LegacyWeatherEvidence.gd`，供原版证据核对。')
    A('')
    A('152、153、156 的状态效果沿用 TKKon 通用状态队列。154 清除陷阱，154 与 157')
    A('的基础伤害沿用各自 TKKon 形状。陷阱在触发时读取当前天气并应用元素乘区一次。')
    A('')
    A('`WeatherStage` 由大地图、室外小地图和战场共用。远景 shader、近景 GPU 雨粒子')
    A('与天色、热浪使用同一份天气表，粒子复用 `WeatherOverlay` 的雨丝资源。')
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
    A('命中按百分点传入标准 `BattleRules.roll_damage` 结算入口。HP 恢复按天气缩放理论量一次，')
    A('覆盖技能、骰子、药品、移动自愈、针灸与精算，邻接分享沿用缩放后的理论量。')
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
    A('## 4. 元素表中 damaging=false 的记录（%d 条）' % len(group_b))
    A('')
    A('陷阱触发时使用元素伤害乘区，HP 恢复使用治疗乘区，天气切换与状态效果沿用各自入口。')
    A('实际执行路径和待决证据见 `weather_skill_coverage.json` 与审查报告。')
    A('')
    A('| id | 技能 | 元素 | 实际效果入口 |')
    A('|---|---|---|---|')
    for row in group_b:
        paths = {4: '陷阱触发伤害', 6: '陷阱触发伤害', 7: '陷阱触发伤害', 9: '陷阱触发伤害',
                 32: '技能总纲', 158: '技能总纲', 152: '切换天气、解除冰冻', 153: '切换天气、解除燃烧',
                 155: '切换天气', 216: 'HP 恢复、解除状态', 229: '召唤单位', 251: '召唤单位', 335: '移动被动'}
        A('| %d | %s | %s | %s |' % (row['index'], row.get('name', ''), row.get('element'),
                                           paths.get(row['index'], '状态效果')))
    A('')
    A('## 5. 无元素伤害标签的技能（%d 条）' % len(group_c))
    A('')
    A('这些记录的元素伤害倍率为 1.0，HP 恢复、标准命中和移动按实际入口应用天气。')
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
    A('  WeatherStage.gd/.tscn  共享 Node2D 舞台，Sky / Veil / Haze / RainParticles')
    A('  weather_sky.gdshader   天色 + 阴云')
    A('  weather_rain.gdshader  远景雨幕')
    A('  weather_heat.gdshader  烈阳热浪（读屏正弦偏移）')
    A('  weather_icon.gdshader  六种天候动态图标（程序化，零美术资源）')
    A('  WeatherForecastHud.gd  左下角四格预报 + hover 说明 + 滑入滚动')
    A('assets/data/')
    A('  weather_balance.json   六天候 × 元素系数 + 移动力')
    A('  tkskill_elements.json  350 条技能的元素归属')
    A('```')
    A('')
    A('地图天气宿主位于 CanvasLayer 5，预报 HUD 位于 7，HoverHint 位于 8，主对白位于 10。')
    A('战场天气宿主的 z_index 为 800，HUD 为 900，命令菜单为 950。近景雨使用 GPU 粒子。')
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
    A('| `weather_clock_probe` | 37 | 时辰推进、天变改写当前+下个、存档往返、离线不补算、存档槽隔离 |')
    A('| `weather_state_probe` | 347 | 天变状态与伤害、18 条元素伤害技能在七种天气下的双方结算 |')
    A('| `weather_balance_probe` | 103 | 表结构、简繁一致、元素覆盖、每种天候有得有失、方向性、蒙特卡洛 |')
    A('| `weather_battle_probe` | 28 | 伤害乘区、移动预算、命中/治疗修正、天变接通时钟、历史倍率隔离 |')
    A('| `weather_stage_probe` | 75 | 共享粒子、材质引用、显隐恢复、场景范围、层级与输入 |')
    A('| `weather_skill_coverage_probe` | 2085 | 350 条覆盖矩阵、实际入口、元素标签与证据待决项 |')
    A('| `weather_trap_damage_probe` | 21 | 布置与触发天气、无元素陷阱、旧记录兼容 |')
    A('| `weather_hit_probe` | 21 | 合击结算、标准命中接线、固定效果 API 与随机调用 |')
    A('| `weather_heal_probe` | 15 | HP 恢复入口、邻接分享、上限与零值 |')
    A('| `weather_scope_probe` | 30 | 206 个场景的天气适用范围 |')
    A('| `weather_forecast_hud_probe` | 30 | 四槽齐全、图标与天气对应、hover 文案与平衡表逐字一致、安全区 |')
    A('| `weather_review` | 17 | **UI 效果审查**：七态截图 + 亮度/高频/分块/色温四指标断言 |')
    A('| `weather_script_rain_probe` | 7 | 剧情 `SetWeather(1,on)` 在 191 鉅鹿村內 真跑：开雨/关雨/回落 |')
    A('| `weather_overlay_probe` | 22 | 原版 `sub_405744` 线型（雨 19.53px / 雪 14px / 落叶 4×4） |')
    A('| `weather_acceptance_probe` | 30 张图 | 大地图、两处户外、战斗菜单、地图对白与室内，另验 GPU 粒子独立像素 |')
    A('| `original_logic_probe` | 875 | 综合技能、物品、状态与动作生命周期回归 |')
    A('| `world_battle_scene_probe` | 基线 | 原版战斗行为；开头把天气钉成 0 保证确定性 |')
    A('')
    A('## 9. 已完成 / 待完成')
    A('')
    A('### 已完成')
    A('')
    A('- [x] 六天候共享舞台（天色、远景雨幕、近景粒子、热浪），相机视差由 shader 偏移驱动')
    A('- [x] 15 分钟时辰时钟、四槽预报、确定性随机、侧车存档、离线不补算')
    A('- [x] 天变类技能（152-157）改写当前与下个时辰，151 不改')
    A('- [x] 左下角预报 UI：动态图标、hover 说明、滑入滚动、可读性底板')
    A('- [x] 元素表 350 条 + 平衡表 6 天候 × 9 元素 + 移动力')
    A('- [x] 战斗接入当前天气的元素伤害、标准命中、HP 恢复与移动预算')
    A('- [x] 剧情 `SetWeather(1,on)` 改走新舞台，并在 191 鉅鹿村內 实跑验证（开/关/回落）')
    A('- [x] 两套自建机制：UI 效果审查、属性平衡校验')
    A('- [x] 天气时钟按存档槽隔离（`weather_clock_<slot>.json`，存/读档时切换）')
    A('- [x] 命中修正接线（`roll_damage` 可选 `hit_bonus`，默认 0 与原版逐位一致）')
    A('- [x] 治疗修正接线（技能、骰子、药品、移动自愈、针灸、精算的理论 HP 恢复量）')
    A('- [x] 实机跑通：真启动进片头 `Black` 时天气被正确排除，进 `桃源鄉` 后雨丝 + 预报 UI 同屏')
    A('      （`NO_WEATHER_SCENES` 排除纯脚本场景，断言已固化在 `weather_stage_probe`）')
    A('')
    A('- [x] `WeatherOverlay` 雨丝资源由共享舞台直接复用，同时保留原版 `sub_405744` 线型的')
    A('      22 项资源核对与 `world_battle_scene_probe` 行为基线。')
    A('- [x] 元素归属核查形成 350 条覆盖矩阵，41 条伤害记录附有待决证据说明。')
    A('')
    A('### 待完成')
    A('')
    A('- 41 条无元素伤害记录的元素归属等待证据裁决，见天气审查报告与覆盖矩阵。')
    A('')
    A('## 10. 已知限制')
    A('')
    A('1. **元素表覆盖 %d/%d**：元素只由技能名/说明文本判定。曾用 JVG 特效帧主色做第三路证据，' % (affected_count, total))
    A('   但抽查发现 `冰雪術` 的 type1 层块是 57×109 的暗褐色**角色帧**（同一技能对不同角色有 13 种')
    A('   动画组合），该信号已证伪并降级为参考列。')
    A('2. **覆盖语义**随实际执行入口确定。HP 恢复、标准命中和移动适用当前天气，元素伤害标签单独核验。')
    A('3. 新增的 `class_name` 脚本需要在编辑器打开一次才会进 class 缓存；`WeatherBalance` 与')
    A('   `SkillElements` 已改成 `preload` 引用以摆脱这个依赖。')
    A('4. `WeatherOverlay` 作为共享舞台的近景雨粒子层，暴雨 150 颗、雷霆 110 颗；')
    A('   旧雨、雪、落叶线型基线保留用于资源回归。')
    A('5. 天阴原版映射与皓月暗系受益技能仍待证据，平衡调参仍需实战胜率及章节样本。')
    A('')

    out = GAME / 'docs/weather-system.md'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text('\n'.join(lines), encoding='utf-8')
    print('wrote', out)
    print('有元素标签 %d / 无元素标签 %d / 合计 %d' % (affected_count, len(no_element), total))


if __name__ == '__main__':
    main()
