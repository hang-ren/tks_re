# R04 脚本逻辑拍与实体门控复核（2026-11-13）

本记录只使用 2002 原版发行数据、既有 REA 恢复结果和当前复刻工程；没有使用 2013 强化版逆向代码。

## 原版依据

- `game/docs/evidence/original_tks_rea/headless/game-00409618.json`：`sub_409618` 按实体处理 `raw[3]` wait、`raw[4]` tick 上限、`raw[5]` tick 累计；`flags bit0` 才参与；`flags bit4` 走忙碌/移动分支；`raw[42]`/`raw[43]` 是脚本 PC 与 saved PC。
- `tools/TKSSuite/docs/tksexe/script_engine_SCE.md`：`End(0)` 恢复 saved PC、不推进 A/B/C 阶段；`SetWait` 写入实体等待计时并让出当前 PC，后续主循环继续。
- `tools/TKSSuite/docs/mat_editor/字段逆向验证流程.md`：`d[3]` 是 SetWait 写入的等待计时器，`d[4]` 是 tick 上限，`d[5]` 是 tick 累计。

## 本轮实现

`MapScene._run_auto_scripts()` 已改为 60ms 逻辑拍：

1. 输入锁或模态界面期间暂停逻辑拍，不把墙钟时间追赶成批量 A 链执行。
2. 每个实体按启用位、wait、tick 上限顺序门控；达到 tick 上限后才按 busy 位分流。
3. `EntityRecord` 独立保存 `script_wait_ticks`、`script_tick_count`、`script_pc`、`script_saved_pc`；不与 `EntityAnimator` 的 Ani 时钟共享运行态。
4. A/B/C 启动上下文分开记录。`End(0)` 不受 `completed_auto` 一次性记账抑制，B/C 链结束不会污染 A 链诊断记录。
5. `ScriptVM._wait_ticks()` 将 `SetWait` 的目标实体、随机 tick 数写回 `MapScene.set_script_wait()`；结束或中止时清零，保留 `EntityRecord` 作为统一运行态。

补充（2026-11-13）：`ScriptVM._wait_ticks()` 的完成条件已改为读取 `MapScene.script_wait_remaining()`，由实体 d[3] 的逻辑拍递减驱动；没有 MapScene 宿主的探针才使用墙钟回退。这样输入锁或模态界面期间不会提前消耗 SetWait。

当前仍保留一个明确边界：复刻端 ScriptVM 以依据原版 WORD 长度表生成的稳定 AST 游标
承接 `script_PC`，并已镜像 `raw[42]/raw[43]`、恢复条件分支路径；这验证了复刻端的
续播语义，但尚未证明原始 SCE 字节码的每个真实 WORD 偏移、异常中断点和跨存档状态都
逐字节一致。实体级 VM 并发门控、`End(0)` 重入和 `SetNowDef` 阶段回退隔离已经接入。

补充（2026-11-13）：场景 122 的 #1033 自动剧情链只有在原版入口
`Enable(1033)` 后才会被 `sub_409618` 调度。#1033 初始 `flags=0`；若探针直接
调用 `_start_script(67698688, 1033, 0)`，首个 `Redraw(10)` 写入的 `d[3]` 不会
递减，VM 会保持等待。这一入口状态已在 `story_gate_1026_probe` 中按原版恢复，
`STORY_GATE_1026 PASS checks=1252`。

## 运行证据

统一回归命令：

```text
python3 tools/verify_scene_refactor.py --only architecture maps map_behavior map_interaction original_logic --jobs 2
```

结果：`Scene regression: 24/24 passed`，脚本、地图、战斗、UI、存档和原版逻辑回归全部通过。

脚本专项回归：`SCRIPT_PC_PROBE PASS checks=25`、`DYNAMIC_GATE_SCRIPT PASS checks=501`、
`STORY_GATE_888 PASS checks=3077`、`STORY_GATE_1026 PASS checks=1252`、
`STORY_GATE_2429 PASS checks=85`。

R05 补充：`script_pc_probe` 新增 busy/wait/tick 顺序隔离样本，当前结果为
`SCRIPT_PC_PROBE PASS checks=34 errors=0`；详见
`evidence/runtime_review/r05_script_tick_order_20261113.md`。

真实 Main 入口短跑（`SANGUO_SCRIPT_CONTEXT_DEBUG=1`，`SANGUO_EXIT_AT=3`）观察到：

- 场景 56/#357：A 链实体启动；公共 type-5 实体 #1949 的 `End(0)` 在后续逻辑拍再次启动，`stageA` 保持 1，`completed=false`。
- 场景 58/#367：A 链 `End(0)` 重复启动，未推进 `stageA`/`stageB`，未被完成表吞掉。
- 场景 59/#372、125/#507、172/#783、145、210、211：短跑未出现脚本解析错误、阶段污染或崩溃；完整 12–25 秒运行日志已记录在 `original_tks_r04_script_timing.md`。

## 结论

R04 的 60ms tick、实体 wait/tick/busy 门控、SetWait 目标实体写回、A/B/C 上下文隔离和 `End(0)` 重入已完成当前工程级验证；R04 仍保持部分完成状态，后续优先补齐字节码 PC 恢复和 `SetNowDef` 阶段回退的隔离存档复核。
