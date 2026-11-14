# R06 原版等待命令与逐拍续播核对

日期：2026-11-13

本阶段只依据 2002 年原版 `TKS.exe` 的离线恢复样本、原始 TKD/SCE 数据和仓库中 TKSSuite 文档；没有使用 2013 强化版逆向代码，也没有运行或借用 2013 代码。

## 原版证据

- 证据索引 `evidence/original_tks_rea/index.json` 将 6 份新增导出关联到原版 `TKS.exe` SHA-256 `aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a` 的离线文本恢复派生样本 `game_restored.exe`，SHA-256 `56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。这些记录不是原始发行文件的哈希；它们只用于恢复函数名与字符串后的原版指令分析。
- `headless/0x0040ebd4.json`：opcode 10 调用 `40BCC0`；未完成时将当前 WORD PC 写入实体 `raw[42]` 并返回，不增加 3 WORD。完成时才推进 3 WORD。opcode 14 调用 `40BF88` 后总推进 4 WORD；只有原始目标参数为 `-2` 或当前脚本实体 ID 时才保存下一 PC 并返回，其余目标继续当前解释器循环。
- `headless/0x0040bcc0.json`：`WaitWalk` 只接受 type 200。flag 为 0 时检查 flags bit `0x10`，busy 则未完成；flag 非 0 时转入 `40.9B30` 等待循环。
- `headless/0x00409b30.json`：等待循环在实体 busy 位清除后返回，并比较当前位置与 `d[56]/d[57]` 目标位置；但 `0x0040BCC0` 调用后不读取该返回值，而是无条件走成功出口。因此 `WaitWalk(flag!=0)` 在 busy 清除后推进，即使移动阻挡或中止后停在目标外。
- `source/真三国群侠传/DEFCMD.LST` 与 `headless/0x0040ebd4.json`：`CheckTeam` 有 3 个参数，条件命令额外带 1 个跳转 WORD，逻辑长度为 5 WORD。
- `headless/0x0040bf88.json`：`SetWait` 将随机等待值写入目标实体 `d[3]`；函数未写 `d[5]`。目标参数 `-1` 解析为当前控制实体，`-2` 解析为当前脚本实体上下文。
- `headless/game-00409618.json`：实体调度先递减正 `d[3]` 并让出该拍；等待归零后才累计 `d[5]`，达到 `d[4]` 后才进入 busy/脚本分支。因此 self-`SetWait` 即使 d[3] 归零，也要等下一个有效 tick 门槛才续播。
- `tools/TKSSuite/docs/tksexe/script_command_mapping.md` §1–2 给出 WORD 长度与命令编号；`WaitWalk` 长 3 WORD，`SetWait` 长 4 WORD。

## 修复

1. `ScriptVM._wait_walk()` 两种 flag 都以 type-200 busy 位清除为完成条件；非零 flag 等待移动结束，但不再把目标坐标相等作为额外条件。未完成时保存当前 PC，下一次实体调度重试；通过时推进到下一 PC。
2. `COMMAND_WORD_LENGTHS` 将 `CheckTeam` 修正为 5 WORD，与原版 3 参数条件命令的跳转 WORD 对齐。
3. `ScriptVM._set_wait()` 按原版写入实体 d[3]。只有目标为当前脚本实体（参数 `-2` 或显式实体 ID）才保存下一 PC、等待 d[3] 归零并等待下一次有效脚本调度；外部目标（包括 `-1` 控制实体）只设置它的 d[3]，不阻塞当前脚本。
4. `MapScene.set_script_wait()` 不再重置 d[5]。此前Redraw保留旧helper的tick起点处理；2026-11-14已由[Redraw专项](r06_redraw_20261114.md)替代，不再直接改写d3/d5或提前推进PC。
5. `SetWalk`/`StopWalk`/`WaitWalk` 对实体哨兵值 `-1` 使用当前控制实体。脚本行走把 type-200 busy 位和 `d[56]/d[57]` 目标同步到原始运行态；读档/地图重挂载可从同一 runtime_raw 恢复移动目标。

## 验证

```text
SCRIPT_PC_PROBE PASS checks=144 errors=0
MAIN_SETWAIT_SAVE_LOAD_PROBE PASS checks=31 errors=0
MAIN_SAVE_LOAD_PROBE PASS checks=75 errors=0
MAIN_DISABLED_ENTITY_SAVE_LOAD_PROBE PASS checks=63 errors=0
DYNAMIC_GATE_SCRIPT PASS checks=2960 errors=0
STORY_GATE_1026 PASS checks=1747 errors=0
STORY_GATE_888 PASS checks=3296 errors=0
STORY_GATE_2429 PASS checks=85 errors=0
SETNOWDEF_STAGE PASS checks=48 errors=0
STORY_GATE_75_OPENING PASS checks=22 errors=0 (headless)
STORY_GATE_75_OPENING PASS checks=23 errors=0 (window + screenshot)
```

Main 探针使用 `SANGUO_SCENE=6`，存档根目录为临时测试目录。`script_pc_probe` 曾有两个
未挂入场景树的测试节点；将其挂入测试地图后，`--verbose` 退出日志不再报告未挂树节点、
ObjectDB/CanvasItem 泄漏或 `ERROR`。完整回归通过 35/35；若干 Main/战斗探针仍报告
ObjectDB 退出 warning，单独保留待查，没有把 warning 隐藏或降级成通过依据。

场景退出/跳过过场时，复刻端先统一标记所有运行中的 VM，再取消实体行走，避免
`walk_finished` 唤醒尚未中止的 `SetWait` 协程；这条生命周期路径已在完整 35 项回归中覆盖。
命令长度检查将 `DEFCMD.LST` 的64条可执行命令与 `COMMAND_WORD_LENGTHS` 逐项比较，
并作为完整回归的独立前置检查。War/MiniGame 恢复到正文或 Else 内部 PC 时直接续播该分支，
不会再次启动战斗/小游戏，也不会重写已保存的小游戏结果。非 type-200 的 `WaitWalk`
保持当前 PC 并让出本次 VM 执行，原版该路径还会输出错误诊断。TalkB 等待期间，复刻端冻结
TalkA 的 60ms 老化和自动脚本调度；跳过键中止 TalkB
时会发出取消信号、清空 pool1 并释放输入锁。禁用实体跨 JSON/native-only 存档探针
核对 wait/tick/PC 冻结、恢复和重新启用后的续播，并在 native-only 路径验证原版
`raw[44]` DefUnit 与当前 A DEFINE 映射；复刻端专用 `script_define_id` 不属于原生存档格式。
TalkB 确认现在通过 `_talk_b_waiting` 状态门控等待，确认/取消先清状态再唤醒；
真实 #1431 第二次连续 TalkB 及 #1694/#1704 阶段回退路径均通过 `SETNOWDEF_STAGE 48`，
覆盖一次性 signal 在发射早于 await 连接时丢失确认的竞态。

场景 75 的窗口截图见 `r06_scene75_opening_20261113.png`。截图来自真实 `Main.tscn`
开场链，显示 #481 的 25289 文本及 Cur.JVG block 20 边框与尾巴。探针还按
40A220/409F4C 的原版几何断言文本尺寸、内边距、尾巴宽度和 pool0 生命周期；截图用于
视觉复核，不替代原版截图对照。

## 边界

本阶段验证的是原版命令控制流和复刻端运行态的逐拍对应，不是完整原版字节码解释器。AST 的 WORD 游标依赖命令长度表；仓库没有 2002 年编译后的 SCE 字节码，原始 PC 只能按 `DEFCMD.LST` 与解释器跳转规则核对。`WaitWalk` 被阻挡后若 busy 永不清零，原版和复刻端都会继续等待；本轮已覆盖“停止且未到目标”时 busy 清除后推进的分支。G5 继续标记 `PARTIAL`。新增反编译 JSON 已登记于 `evidence/original_tks_rea/index.json`；索引计数现为 111 份 headless 函数记录，其中 103 份完整、8 份不完整。

2026-11-14证据更新：全量缓存已包含TKD运行时编译器，现可从
`4030F0 → 402E88 → 41425C → 4146A0/414CC4/414F64`和原始DEFCMD
核对实际编译布局，故上段“只能按长度表推算”的边界由后续记录替代。
已确认并修复遗漏的2 WORD Else头、旧JSON布局兼容及native输出游标转换，
SCRIPT_PC增至178项通过。仍未建立完整原版字节码执行与Windows逐拍运行对照，
详见[r06_original_branch_pc_20261114.md](r06_original_branch_pc_20261114.md)。
