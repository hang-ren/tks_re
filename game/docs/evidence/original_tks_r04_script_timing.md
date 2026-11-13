# R04 A 链与动态门脚本时序审计（2026-11-13）

范围：检查原版 `sub_409618` 的 A 链每帧触发、`End(0)` 恢复语义、脚本运行中的 `SetNowDef`，以及复刻端的完成记账。只依据原版发行数据、TKSSuite 已归档的原版反编译记录和当前 Godot 源码；未使用 2013 强化版代码。

## 已确认的原版语义

- 高层文档把 `sub_409618` 概括成“每帧按 `cur_A` 执行 A 链”，但当前发行样本的精确恢复记录 `game/docs/evidence/original_tks_rea/headless/game-00409618.json` 还显示了完整门控：实体必须启用；`wait` 为 0 才增加 tick 计数；tick 到期后，移动标志置位时走移动分支，否则按实体类型分派；进入脚本分支前还会检查 `cur_A`，并在 `script_PC == -1` 时初始化脚本 PC。因而“每帧重开完整 AST”不是可直接采用的原版结论。
- `tools/TKSSuite/docs/tksexe/script_engine_SCE.md` 的 `40EBD4` 记录显示：`End(0)` 恢复 `saved_PC` 并返回，不推进 A/B/C 阶段；`End(1)` 才推进 A 链并在超过 `max_A` 后清零。
- `tools/TKSSuite/docs/mat_editor/实体脚本关联机制分析.md` 记录 `SetNowDef` 直接改写指定子场景的 `cur`，之后链选择按新阶段重新计算。该条只说明阶段改写语义，不足以证明所有自改阶段脚本都应重复或停止。

## 已确认的复刻端风险

`game/features/world/map/MapScene.gd` 的 `_run_auto_scripts()` 在 `completed_auto` 已含当前 `entity:define` 时跳过执行；`_on_script_finished()` 则在 VM 结束后读取**当时的当前 A 链 DEFINE**并记入该表。该完成表跨本次地图场景生命周期保留。

这里不能把实体 #308 当作完成表差异：#308 属于 type 5，而结束回调明确排除 type 5，不会写入 `completed_auto`。#308（场景 3，A 链 DEFINE `20185088`，注释“南华在房中走路”）仍是原版 `End(0)` 和阶段不推进的负控样本，但不能证明复刻端会把它永久标记为完成。

真正需要优先核对的是非 type-5 且 A/B 同时有效的实体。复刻端的 `_start_script()` 被 A 自动、普通交互、拾取后、传送 B、事件区 B 共用，而 `_on_script_finished()` 无论实际启动的是哪条链，都按结束时当前 A DEFINE 写入 `completed_auto`；因此 B 链或阶段改写可能污染 A 完成记账。这是静态调用链确认的风险，尚未等同于运行时已复现 Bug。

| 原版实体 / DEFINE | 原版数据行为 | 审计用途 |
| --- | --- | --- |
| #372 / `24379392`，场景 59 A 链 | type 200，A/B 均为当前阶段 1；A 往返 `SetWalk/WaitWalk/SetWait` 后 `End(0)`，B 为书店菜单 | 非 type-5 的 A 重入样本；同时检查 B 完成是否错误写入 A 完成表 |
| #357 / `23396352`，场景 56 A 链 | type 200，A/B 均为当前阶段 1；A 两段 `SetWalk` 后 `End(0)`，B 为三句对话 | 无条件 A 链与交互 B 链共用启动器的最小复核样本 |
| #507 / `33226752`，场景 125 A 链 | type 200，A 为往返移动 `End(0)`；B 有 5 个阶段且当前为 1 | 检查 A 重入，并覆盖 B 阶段推进后当前 A 记账风险 |
| #783 / `51314688`，场景 172 A 链 | type 200，A 往返移动 `End(0)`，B 为对话 | 与 #357 结构相近的第二个地图样本，避免单点结论 |
| #308 / `20185088`，场景 3 A 链 | type 5；往返 `SetWalk` 序列，`End(0)`，A 阶段不推进 | 负控：结束回调排除 type 5，不应据此判定 `completed_auto` 抑制 |
| #1431 / `93782016`，场景 145 A 链 | type 5；两个 A 阶段，自身分支含 `SetNowDef(-2,1,0)` | 负控：A 清零与后续阶段选择的对照样本 |
| #1694 / `111017984`、#1704 / `111673344`，场景 210/211 A 链 | type 5；两个 A 阶段，剧情条件决定后续分支 | 负控：阶段条件与结束模式的对照样本 |
| #1386 / `90832896`，场景 0 A 链；#742 / `48627712`，场景 7 A 链 | 当前记录均以 `End(1)` 结束 | 正常推进正向样本 |
| #2429 / `159187200`，场景 0 B 链 | `End(2)`；该实体没有 A 链 | 排除为 A 自动触发样本；保留作动态门 / B 链触发对照 |

## 尚未确认的时序风险

脚本执行途中若 `SetNowDef` 修改宿主实体的 A 阶段，当前 VM 仍持有启动时传入的 DEFINE ID，但 `_on_script_finished()` 用结束时的当前 DEFINE ID 做完成记账。理论上可能把新阶段标成已完成，或在重置后没有可用的当前 DEFINE；其是否造成实际漏播取决于原版等价流程、脚本命令顺序、阶段变化后的启用状态以及下一次扫描时机。尚未找到足够证据把所有自改 A 阶段脚本归为 Bug；特别是 `SetNowDef(-2,1,0)` 后清空 A 链可能是有意停用。

此前静态命中中包含其他链的 `SetNowDef`、条件分支里的不执行命令以及自身清零脚本，命中数不能当作缺陷数。本轮未使用“160 条”作为结论，也未再次反编译。

本轮将筛选条件、47 条候选的 A/B 链正文、数据源哈希和复核规则固化在 `evidence/runtime_review/r04_a_chain_end0_candidates_20261113.md` 及同名 `.json`。候选清单只用于安排运行对照，不把 47 条计为 Bug。

## 待运行复核矩阵

| 用例 | 原版样本 / 触发 | 观察点 | 判定标准 |
| --- | --- | --- | --- |
| T1 End(0) 重复 | 场景 59/#372 或场景 56/#357，等待完成一整段往返走路后继续停留 | 原版与真实 Main 中第二轮 `SetWalk` 是否启动、间隔及移动对象 | 若原版持续重入而复刻被完成表跳过，记录可见行为差异；若原版门控阻止重入，补充调用证据 |
| T2 自身清零 | 场景 145，实体 #1431，满足两个 A 链定义的实际条件 | `cur_A` 变 0 后是否停止自动执行，当前 VM 是否仍完整收尾 | 不能因完成表缺少旧 DEFINE 就误重启；状态与原版一致 |
| T3 多阶段切换 | 场景 210/#1694、场景 211/#1704，隔离存档逐个满足剧情分支 | SetNowDef、End(0)、End(1) 的先后、最终 `cur_A` 和 DEFINE | 每个分支的阶段与执行次数均对齐原版数据和实机 |
| T4 阶段推进正控 | 场景 0/#1386、场景 7/#742 | `End(1)` 后下一阶段 / 清零，以及 VM 重入时点 | 只推进一次并选择原版下一阶段，不重复旧 DEFINE |
| T5 动态门交叉检查 | 场景 0/#2429 B 链，并复用已验证七门缓存探针 | B 链只在原版触发条件下执行；`SetBlock` 对 L2/AStar 更新时序一致 | 不把动态门通行缓存 PASS 外推为剧情触发时序 PASS |
| T6 阶段回退 / 重入 | 选择一条真实流程会再次将 A 阶段设回已执行阶段的脚本 | 当前场景内完成表是否阻止第二次合法执行 | 对齐原版以实体阶段为准的触发语义 |

## 当前结论与限制

1. C0/R04 的动态门通行标记与 AStar 缓存重建已有独立专项证据；A 链调用时序仍未验收。
2. #308 属于 type 5，结束回调排除 type 5，不能作为 `completed_auto` 差异；它保留为原版 `End(0)` 的负控样本。
3. 非 type-5 A/B 共用启动器时，B 完成或阶段改写导致 A 完成记账错位仍为风险项；先完成 T1/T2/T3/T6 的真实运行复核，再决定是否修代码。
4. 本轮没有新增反编译。原版证据继续使用既有 `409618`、`40EBD4`、`4066F0`、`40B520` 归档，不重复提取。

## 2026-11-13 运行复核与修正

为避免 B 链交互/传送/事件结束时污染 A 链完成记账，`MapScene.gd` 现在在 VM 启动时保存 `{define_id, chain}` 上下文；`_on_script_finished()` 只按启动链处理阶段与诊断记账。传送点和事件区明确以 `chain=1` 启动，普通交互/拾取通过 `interaction_script_for()` 返回实际链编号。A 链 `End(0)` 不再由 `completed_auto` 阻止后续调度；该表仅保留为诊断信息，A 链 `mode != 0` 时记录启动 DEFINE。

真实 `Main.tscn` 入口探针（`tests/play_harness.tscn`，`SANGUO_SCRIPT_CONTEXT_DEBUG=1`，随机遇敌关闭）结果：

- 场景 56/#357：直接交互启动 `chain=1, define=23396608`；`End(0)` 结束时 `stageA=1, stageB=1, completed=false`，随后 A 链仍以 `chain=0, define=23396352` 启动。该结果确认 B 链不会写入 A 链完成表。
- 场景 56/#357、场景 59/#372、场景 172/#783：从真实出生点等待 12–18 秒，均完成当前 A VM，阶段保持 `A=1/B=1`，没有出现 `completed=true` 或阶段污染。
- 场景 125/#507：等待 18 秒期间 A 链 `define=33226752` 多次启动/完成，`stageA=1/B=1` 保持不变；该样本包含多个并行自动脚本，证明 B/A 上下文记录不会把其他实体的结束事件算到 #507。
- 场景 58/#367：A 链 `define=24051712` 正文只有 `End(0)`，25 秒内重复启动 71 次并均以 `mode=0, stageA=1, stageB=1, completed=false` 结束；这与原版 `End(0)` 不推进阶段、允许后续调度的语义一致。

以上日志为 `/tmp/r04_script_context_357c.log`、`/tmp/r04_script_context_357.log`、`/tmp/r04_script_context_372.log`、`/tmp/r04_script_context_507.log`、`/tmp/r04_script_context_783.log`、`/tmp/r04_script_context_367_end0.log`；临时日志未作为工程输入。编辑器编译、`map_interaction_probe`、`map_behavior_probe`、`scene_architecture_check` 均通过。

## 2026-11-13 `SetNowDef` 阶段回退隔离复核

新增 `tests/setnowdef_stage_probe.tscn`，使用真实 `Main.tscn` 依次运行原版 A 链：

- #1431 / 场景 145 / DEFINE `93782016`
- #1694 / 场景 210 / DEFINE `111017984`
- #1704 / 场景 211 / DEFINE `111673344`

三条脚本都实际经过 `SetNowDef(-2,1,0)`。探针同时关闭同图其它 type-5 自动链，
并将 War 分支交给已有的“无战斗 UI 自动胜利”路径，只隔离运行时状态边界，不改变游戏代码。
三个样本均满足：A 阶段清零；VM 正常结束；`raw[42]`/`raw[43]`/`raw[44]` 和运行时
`script_define_id` 清除；后续 1.2 秒逻辑拍未重启旧 DEFINE；重挂载后 A 阶段仍为 0。

结果：`SETNOWDEF_STAGE PASS checks=48 errors=0`。因此 T2/T3 中“阶段回退后旧 PC
误续播/旧 DEFINE 重启”的复刻端风险已用真实 Main 排除；原始字节码 PC 的逐字节对齐仍待完成。

仍未完成的部分：原版 `sub_409618` 的 wait/tick/script_PC 门控与当前“结束后重新实例化 VM”之间的逐 tick 时序尚未逐条对齐；原始字节码 `script_PC` 仍未逐字节恢复（当前已接入基于命令 WORD 长度的稳定 AST 游标适配）；`#507` 的 `SetNowDef` 分支、T2/T3/T6 阶段回退与原版实机截图仍需隔离存档复核。因此本修正记录为“运行已证实的链记账修复与受限续播适配”，不把 C0/R04 标记为全部完成。

## 2026-11-13 逻辑拍门控复核

本轮在 `MapScene._run_auto_scripts()` 中修正了一个会改变原版主循环节奏的细节：输入锁或模态界面期间不再累计墙钟时间，解锁后不会追赶执行被跳过的 A 链 tick。实体按 `enabled → wait → tick → busy` 顺序进入脚本门控，busy 分支只在 wait/tick 门控完成后跳过脚本；完整实现与回归结果见 `evidence/original_tks_r04_script_tick_gate_20261113.md`。

统一回归 `architecture/maps/map_behavior/map_interaction/original_logic` 已 `7/7 passed`。这证明当前场景结构、地图签名、隐藏物品命中、原版逻辑探针未被本轮调度修正破坏，但不等同于字节码 `script_PC` 逐字节恢复已经完成。

## 2026-11-13 动态门脚本本体复核

新增 `tests/dynamic_gate_script_probe.tscn`，从真实 `Main.tscn` 挂载场景 3，
使用原版 B 链 DEFINE `19988737`（实体 #305，开启天师冢入口）执行完整
`ScriptVM → DialogueBox → SetBlock(822,0) → End(2)`。场景 3 的开场自动链
#34 会按原版先锁住玩家；探针只中止这条隔离链，不绕过门脚本。

通过项：

- 17 段原版对话自动确认后，#822 的全局 `entity_overrides.block` 变为开放；
- `End(2)` 将实体 #305 的 B 阶段从 2 推进到 3；
- 重新挂载场景 0 后，`MapScene._apply_gate_lines()` 恢复 #822 的原始 L2
  marker，`AStarGrid2D` revision 与当前 L2 revision 同步；
- 再挂载场景 3 执行原版 A 链 DEFINE `78970880`（实体 #1205，未完成天师冢
  事件），`SetBlock(822,1)` 写回全局封锁；重新挂载场景 0 后门线全部恢复为 0，
  AStar revision 再次同步。

真实运行结果：

```text
DYNAMIC_GATE_SCRIPT PASS checks=501 errors=0
```

证据日志：`evidence/runtime_review/r04_dynamic_gate_script_probe_20261113.txt`。
本项只确认 #822 的跨场景脚本执行、阶段推进与门线缓存恢复；#888/#1026 及
#2429 的剧情触发条件仍需分别跑真实链路，不能由本样本外推为全量通过。

## 2026-11-13 场景 75 #888 八阵图开门链

新增 `tests/story_gate_888_probe.tscn`，从真实 `Main.tscn` 挂载场景 75，执行原版
实体 #1981 的 B 链 DEFINE `129827072`。探针启用 `SANGUO_MG_AUTO=1` 让
`MiniGame(2,1,1)` 自动成功，但小游戏、对话、棋子移动、`SetBlock` 与实体显隐仍
由真实 `ScriptVM → MinigameUI → MapScene` 链完成。

通过项：

- `MiniGame(2)` 成功后，#888 与 #475 的全局 block override 均变为开放；
- #888、#1981 被禁用，#490 被启用，八阵图成功旗标 #140 写为 2；
- #888/#475 的所有原始门线 marker 恢复到 L2，AStar revision 与 L2 revision 同步；
- 重挂载场景 75 后，上述 block、显隐和门线状态全部恢复。

真实运行结果：

```text
STORY_GATE_888 PASS checks=3077 errors=0
```

证据日志：`evidence/runtime_review/r04_story_gate_888_probe_20261113.txt`。
该项只确认 #888 的脚本本体与跨场景缓存恢复；#1026、#2429 的剧情触发链仍待分别
核对。

## 2026-11-13 稳定 AST PC 续播适配

在上述运行时链记账修正基础上，`ScriptVM` 已按
`tools/TKSSuite/docs/tksexe/script_command_mapping.md` 为 AST 节点生成稳定 WORD
游标；`Nop`、`SetWait`、`WaitWalk` 在异步让出前保存下一条 PC，`MapScene` 将其镜像到
`raw[42]`/`raw[43]`。条件节点根据保存 PC 所在正文/Else 范围恢复路径，避免重执行已经
完成的条件副作用。启动脚本时同时校验 `raw[44]` 的 DefUnit 索引和运行时 DEFINE ID，
阶段改变后清除旧 PC。

这项实现是可审计的 AST 游标适配，仍不等同于原始 SCE 字节码逐字节恢复。独立
`script_pc_probe` 通过 9 项断言，真实 #822 动态门 Main 探针通过 501 项断言；详细
边界和证据见 `evidence/runtime_review/r04_script_pc_resume_20261113.md`。

## 2026-11-13 场景 122 #1026 劫狱开门链

新增 `tests/story_gate_1026_probe.tscn`，从真实 `Main.tscn` 挂载场景 122，执行原版
实体 #1033 的 A 链 DEFINE `67698688`。对话由探针逐帧确认，玩家与 #4016 的走位、
等待、收尾仍由真实 `ScriptVM → MapScene` 执行。

通过项：

- `SetBlock(1026,0)` 写入全局开放状态，#1026 被禁用，#1024 被启用，#4016 按脚本退场；
- 旗标 #1011/#1002 均写为 1，Note #13 写为 0；
- `End(1)` 将 #1033 的 A 阶段清零，跨场景的 #4007 B 阶段=4、#4008 B 阶段=3；
- #1026 原始门线 marker 恢复到 L2，AStar revision 与 L2 revision 同步；
- 重挂载场景 122 后，block、显隐、门线和 AStar 状态全部恢复。

真实运行结果：

```text
STORY_GATE_1026 PASS checks=1252 errors=0
```

证据日志：`evidence/runtime_review/r04_story_gate_1026_probe_20261113.txt`。
该项只确认 #1026 的脚本本体与跨场景缓存恢复；#2429 的运行核对记录见下节。

## 2026-11-13 场景 139/#2306 → #2429 → 场景 138

新增 `tests/story_gate_2429_probe.tscn`，从真实 `Main.tscn` 进入场景 139，分别执行
#2306 B 阶段 2/3 的原版 DEFINE `151126273` / `151126274`，再通过场景 0 的真实
#2429 传送盒执行 B 链 DEFINE `159187200`。

通过项：

- 两个 #2306 分支都把 #2306 B 阶段推进到 4、设置 #2270 B 阶段 2，并将 #2429 B 阶段置为 1；
- 第一次进入 #2429 后，`End(2)` 清零 #2429 B 阶段，禁用并隐藏 #2285..#2292，跨场景到达场景 138；
- 第二次进入 #2429 时直接通行，不重复执行禁用脚本；
- #2306 阶段 4 重入使用原版 DEFINE `151126275`，不重新发放 #8023，且最终重挂载后阶段、显隐和禁用覆盖保持。

真实运行结果：

```text
STORY_GATE_2429 PASS checks=85 errors=0
```

证据日志：`evidence/runtime_review/r04_story_gate_2429_probe_20261113.txt`。
探针阶段在场景淡入未完成时不会强行挂载下一场景，避免把 `Main.changing` 的过渡态误判为生产链路失败。该结果确认 #2429 剧情链本体；原版 `wait/tick/script_PC` 逐字节续播与 `SetNowDef` 阶段回退仍保持待查。
