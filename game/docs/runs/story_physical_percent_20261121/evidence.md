# BUG-056 物理百分比伤害修复

2026-11-21，原版依据取自 Desktop 工程已有的恢复版缓存。

## 原版证据

`game/docs/evidence/original_tks_rea/corpus/game_restored/functions/004400dc.c`
约 490 行使用目标当前 HP 计算百分比，约 570 行要求百分比标记为零才进入
普通防御掷骰。对应汇编 `004415e1..004415f3`。

样本指纹为 `9948edaccd9cb26d64c97f125cf496905545a90e3d52c024bc52966270115344`。
该函数无失败记录，警告为全局变量重叠。本次结论来自所列分支与汇编核对。

| 技能 | TKKon | hp_damage | 原记录 |
|---|---|---|---|
| 63 灭魂击 | 603 | 1020 | 当前 HP 的 20% |
| 113 连破五岳 | 51 | 1200 | 当前 HP 的 200% |
| 115 破魔斩 | 53 | 1050 | 当前 HP 的 50% |

全人物映射扫描的这三条记录均为 `atk_type=0`、`exec_flags=4`。
数值超过 1000 的这一区间是百分比编码。

## 修改

`BattleRules.physical_percentage_damage()` 保留原命中与 35% 次级命中，
以当前 HP 计算并取整，应用有符号物理抗性和燃烧加倍，跳过防御掷骰。
原 `five_peaks_damage()` 兼容入口委托该路径。
`BattleScene` 按百分比区间、攻击类型与物理标志分派，沿用物理反弹语义。

## 回归

| 验证 | 结果 | 日志 |
|---|---|---|
| 原逻辑无头 | PASS 841 | headless.log |
| 原逻辑开窗 | PASS 841 | window.log |
| Main War95 无头 | PASS 9 | main_headless.log |
| Main War95 开窗 | PASS 10 | main_window.log |
| A05 连破五岳 | PASS 15 | a05_lianpo.log |
| A06 连击 | PASS 19 | a06_combo.log |
| A07 龙奔 | PASS 15 | a07_dragon.log |
| 法术反弹 | PASS 23 | spell_reflect.log |
| A04/A08 技能数据与分派 | PASS 40 | skill_data.log |

Main 测试使用隔离存档，以真实指令按钮、技能行和目标点击施法。
巨鲲使用原 War95 数据，HP11632、抗性50，额外设置高防御和魔防夹具。
施法后 HP8724，单次伤害2908，MP374→339，行动完成一次。
开窗截图为 `main_window_saves/pilot/screenshots/2126151.png`，已视觉检查。
该隔离测试验证伤害事务与输入流程，正式剧情胜负仍待重启后复验。

首次 A05 和 A04/A08 失败均由源码断言仍匹配旧 113 专属分支导致，
已将断言更新为本次百分比分派条件，两项重跑均通过。

统一 runner 因工作树缺少 ignored 的 `source/真三国群侠传/DEFCMD.LST`
提前退出，随后逐项直接启动真实工程的回归场景完成验证。
