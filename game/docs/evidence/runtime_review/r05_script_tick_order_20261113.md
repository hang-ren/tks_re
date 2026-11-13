# R05 原版脚本逻辑拍门控顺序复核

日期：2026-11-13

本阶段只依据 2002 原版发行数据、已有 REA 归档和 TKSSuite 文档；没有使用 2013 强化版逆向代码。

## 原版依据

- `game/docs/evidence/original_tks_rea/headless/game-00409618.json` 的 `FUN_00409618`：实体通过启用位后，先处理 `raw[3]` wait；wait 为零时递增 `raw[5]`，达到 `raw[4]` 才清零并进入后续分支；此后才按 flags bit4 进入 `FUN_00407AA8` 忙碌/移动分支。
- `tools/TKSSuite/docs/mat_editor/字段验证规则_逆向依据.md` §1.4–1.5：d3 是等待计数，d4 是 tick 上限，d5 是 tick 累计；bit4 是 busy。
- `tools/TKSSuite/docs/tksexe/script_command_mapping.md`：`WaitWalk`、`SetWait` 等等待命令把 PC 写回实体后让出执行权，后续由主循环继续。

## 发现与修正

修正前 `MapScene._run_auto_script_tick()` 在 wait/tick 之前直接返回 busy 实体。这会使 busy 实体的 d3 不递减、d5 不累计，和原版主循环顺序不一致；若实体从 busy 状态恢复，脚本门控会比原版多停留若干逻辑拍。

当前顺序为：

1. 启用位和有效类型检查。
2. `script_wait_ticks > 0` 时递减并让出本拍。
3. 累计 `script_tick_count`，未达到 `tick_frames` 时让出本拍。
4. 达到上限后清零；busy 实体在这里分流到移动/忙碌路径，不启动 A 链 VM。
5. 非 busy 且无运行中 VM 时解析当前 A 链 DEFINE。

复刻端的逻辑计数存放在 `EntityRecord.script_wait_ticks/script_tick_count`，与 `EntityAnimator` 的动画时钟分离；这仍然是工程级运行态镜像，不宣称原始 SCE 字节码逐字节恢复。

## 探针

`game/tests/script_pc_probe.gd` 新增 `TickEntityStub` 隔离样本，覆盖：

- busy + wait：wait 逐拍递减，tick 计数保持；
- wait 清零后的 busy 实体：tick 先累计，达到上限后清零且不启动 VM；
- 禁用实体：wait/tick 均保持，不进入脚本调度。

结果：

```text
SCRIPT_PC_PROBE PASS checks=34 errors=0
DYNAMIC_GATE_SCRIPT PASS checks=501 errors=0
STORY_GATE_888 PASS checks=3077 errors=0
STORY_GATE_1026 PASS checks=1252 errors=0
```

Godot 退出时仍有既有的 CanvasItem/ObjectDB 资源告警；本阶段未把它们误记为脚本门控失败。

## 边界

G5 继续保持 `PARTIAL`。当前已验证实体 wait/tick/busy 顺序、AST WORD 游标续播、`raw[42]/raw[43]` 镜像和 DEFINE 一致性守卫；原始 SCE 的真实字节偏移、异常中断点以及跨存档逐字节恢复仍待后续原版运行样本核对。
