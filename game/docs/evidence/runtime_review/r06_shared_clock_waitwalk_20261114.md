# R06 共享时间戳、WaitWalk 与解释器返回语义

日期：2026-11-14。只读取工作区的2002发行版恢复样本及已导出缓存，
未启动Ghidra、未重复反编译、未使用2013代码。
原版样本身份沿用[共享实体拍记录](r06_shared_tick_context_20261114.md)。

## 原版依据

| 入口与地址 | 已核事实 |
| --- | --- |
| `412BE8`、`40C6EC`、`409B30` | 使用同一DWORD `4E7CD0`，差值至少60ms才写入当前时间；卡顿后不按过去时间补跑。 |
| `40C6EC`、`409B30` | 首轮先更新、绘制，不先等待或写入时间戳。 |
| `40BCC0:0040BD64–0040BD6A` | 非零flag把实体记录指针压栈调用409B30；反编译的无参外观不能替代汇编。调用后POP ECX为调用者清栈。 |
| `409B30:00409B3F–00409C14` | 每轮先40944C和绘制，再检查busy；仍busy才等待共享60ms并开始下一轮。即使最初不busy，也更新、绘制一轮。 |
| `409B30`尾部、`40BCC0` | 同步循环返回位置是否等于目标；但调用者丢弃这个结果并返回成功。WaitWalk按busy清除返回，不能强制角色到达目标。 |
| `409618:00409627/00409815` | 普通遍历游标为`755278`，当前记录为`75528C`。执行器返回非负后继续后半轮，负数终止本轮。 |
| `40944C:0040944E/004095FA` | 刷新遍历游标为`755258`，当前记录为`75526C`。它与普通遍历分离；刷新中再次刷新才共享这组游标。 |

DSH辅助复核及原始回包保存在工作区
`tools/research/workspaces/original_tks/logs/`。
其早先的“无参调用”“所有遍历共用游标”“maxA=0时任何stage都会归零”
均已人工检查并纠正，不作为实现依据。

## 修复

- `MapScene.claim_logic_frame()`统一普通地图、Redraw和同步WaitWalk的共享时间戳，
  使用DWORD差值，跨地图保留，不卡顿补跑，也不进入存档。
  普通移动和实体拍都在同一次认领后按固定60ms推进。
- `WaitWalk(flag!=0)`进入专用40944C更新/绘制循环。首轮立即，
  后续busy轮次使用共享时间戳；禁用目标保持冻结，中止后释放专用模式。
  PC在同步等待期间停在当前命令，返回后才加3 WORD。
- 普通实体遍历等待同步命令后的解释器结束或出让，再根据返回码继续或中断。
  `dispatch_returned`标记End/结束、Nop、SetWait和非同步WaitWalk的出让边界。
  `_normal_script_tick_running`阻止等待期间重复启动普通遍历。
  主循环在这次遍历实际返回后才继续触发器、遇敌处理。
- `40EBD4`的WaitWalk无效目标（缺失、非type200或ID越界）返回0后，
  必须保留当前PC并退回派发器；下次派发重新解析目标。旧实现只留PC却继续执行，
  已复现“修复后续目标仍重放多次副作用”。
- 对照`40EBD4`完整直接返回出口，接入六类参数守卫：
  SetVar槽0..249、Random槽0..255且上界大于下界、
  SetFlagVar/AddFlagVar来源变量0..255、SetSwitch索引0..31、
  CheckResult索引0..23。非法操作返回负码、保留PC/savedPC及阶段，
  不触碰状态变量或后续指令。
- 对照`40EBD4`未定义opcode的`0x41060b`错误出口，未知命令与未知条件
  现在负返回并保留当前PC、savedPC及阶段；宿主不再执行其后的指令。
- `40EBD4`的opcode `0x37`以有符号WORD读取结局号，将`100 + 结局号`写入
  `0x951940`并返回-1。`412BE8`检查该值，大于等于100时调用`4128AC`结局处理，
  随后进入窗口关闭出口。复刻端`GameState.ending_result_code`保存对应结果码；
  TheEnd保留本条PC/savedPC，UI关闭前VM不完成派发，避免重复执行。
- 无MapScene的工具宿主保持既有回退；没有把工具宿主当成原版实机验证。

## 失败与验证

以下路径相对工作区根目录：

| 批次 | 结果 |
| --- | --- |
| `tools/research/workspaces/original_tks/validation/r06_shared_frame_clock_v2_20261114/` | 共享时间戳专项5/5；实体拍85、脚本581项。包含59/60ms、跨地图、DWORD回绕、卡顿不补跑及真实`_process()`门控。 |
| `tools/research/workspaces/original_tks/validation/r06_waitwalk_sync_before_v2_20261114/` | 修复前13项WaitWalk同步语义失败。首版探针类型错误另留在`before`及`v1`批次，不能作为行为失败证据。 |
| `tools/research/workspaces/original_tks/validation/r06_waitwalk_sync_v2_20261114/` | 4/4、脚本623项通过；空闲/移动/禁用目标、首轮不写时间戳、busy后续60ms、中止与PC覆盖。 |
| `tools/research/workspaces/original_tks/validation/r06_sync_return_before_20261114/` | 修复前12项普通遍历续接失败。 |
| `tools/research/workspaces/original_tks/validation/r06_sync_return_v1_20261114/` | 关联13/13通过，包含同步命令后正/负End、首次/挂起VM派发。 |
| `tools/research/workspaces/original_tks/validation/r06_sync_return_full_v2_20261114/` | 完整40/40；脚本707、实体拍85、动画65、玩法822项；两种战斗各34项队列和4次奖励事件独立复算通过，无退出告警。另覆盖同步返回后Nop/SetWait出让、倒计时及下次派发，不提前执行后续指令。 |
| `tools/research/workspaces/original_tks/validation/r06_main_waitwalk_v1_20261114/` | 真实Main原版行走片段无头20项、窗口21项；窗口脚本最终`script_pc_window_v2.log`714项通过。 |
| `tools/research/workspaces/original_tks/validation/r06_waitwalk_invalid_before_20261114/` | 修复前37项无效WaitWalk错误，包括越界/缺失目标后副作用仍执行及重复；错误目标需按该批合法ID上限重新解释。 |
| `tools/research/workspaces/original_tks/validation/r06_waitwalk_invalid_v2_20261114/` | 无效目标范围/类型专项通过；合法ID夹具下复测成功，越界ID持续保存PC并由中止清理。 |
| `tools/research/workspaces/original_tks/validation/r06_interpreter_guards_before_20261114/` | 修复前157项错误，覆盖正常/Redraw两宿主的六类操作守卫及TheEnd负返回/上下文。 |
| `tools/research/workspaces/original_tks/validation/r06_interpreter_guards_v1_20261114/` | 脚本1095项通过；窗口1102项通过。参数边界同时检查副作用、PC、savedPC、阶段和宿主实体拍。 |
| `tools/research/workspaces/original_tks/validation/r06_interpreter_exits_full_v1_20261114/` | 完整40/40、脚本1095项、实体拍85、动画65、玩法822；两种战斗各34项队列及4事件复算通过，无退出告警。 |
| `tools/research/workspaces/original_tks/validation/r06_interpreter_exits_v2_20261114/` | savedPC错误退出保存修复后，R06敏感关联检查11/11通过。 |
| `tools/research/workspaces/original_tks/validation/r06_unknown_opcode_ending_v1_20261114/` | 未知命令/条件中断、TheEnd UI挂起/关闭与PC/savedPC断言；SCRIPT_PC 1144项、选中场景4/4通过。 |
| `tools/research/workspaces/original_tks/validation/r06_main_ending_probe_v3_20261114/` | 真实Main结局流程无头20项通过；检查结果码102、结局资源、PC/savedPC、关闭后返回与中断后续命令。 |
| `tools/research/workspaces/original_tks/validation/r06_main_ending_window_v1_20261114/ending.png` | 窗口探针21项通过；已检查实际`05.png`结局画面与“返回标题”按钮，点击后地图卸载并显示标题。 |
| `tools/research/workspaces/original_tks/validation/r06_main_ending_full_v1_20261114/` | 纳入新增结局检查后的完整工程回归41/41通过，无退出告警。 |

完整回归：

```sh
python3 tools/verify_scene_refactor.py \
  --output-dir tools/research/workspaces/original_tks/validation/r06_unknown_opcode_ending_full_v1_20261114
```

## 原版剧情片段与窗口

`main_waitwalk_probe`在真实Main场景6载入原始L2、角色#2004及其帧资源，
取原版DEFINE65601536的`SetWalk(2004,228,638)`、
`WaitWalk(2004,1)`和随后`SetPos(2004,228,638,2)`。
起点`(270,602)`来自同一DEFINE前一段SetWalk目标，作为受控前置，
不是完整开场剧情回放。

WaitWalk期间PC590保持，返回后加3；随后原始SetPos执行至PC598。
窗口观察8个位置、6个动画帧，busy清除于`(228,638)`，
方向最终为2，Act(0)期间无切图请求。
`waitwalk_2004_window.png`已实际查看，角色可见，未出现弹窗或错误遮挡。
此截图是复刻运行结果，未作为原版Windows对照截图。

## 仍开放

- 刷新中再次刷新的`755258`覆盖、共享解释器寄存器及真实可达链。
  唯一静态bit28实体#2004的max/cur均为0、d42/d44为-1，
  本片段未证明它会执行自己的脚本，更未证明嵌套寄存器覆盖已发生。
- ~~地址索引列出30个读写`4E7CD0`的函数入口；地图、Redraw、WaitWalk之外模态的
  调用生命周期及复刻端拍时序仍需逐项核对。~~ 已完成分类与模态审计，见下节。
- 其余21个非模态、非主循环入口（战斗/状态/AI等）的调用生命周期仍需逐项核对。
- 未覆盖的错误型opcode、原始字节码执行、完整剧情覆盖及原版Windows实机对照。
  `TheEnd`全局值和主循环出口已静态确认，复刻端真实Main流程已验收；原版Windows
  的片尾动画播放时序仍未观测。

本批不关闭R06/G5或BUGFIX总体。

## 2026-11-14 补查：43B7FC 的共享时钟引用与入口重叠

复用工作区 `game_restored` 地址索引及既存连续指令记录，没有重新反编译。
当前Ghidra清单把 `0043B7FC` 的函数体只识别到 `0043B81D`（34字节）；
`0043B81F` 另有一个11字节的 `entry`，质量标记为 `bad_instruction`。
恢复玩法的函数体外可执行区总计163,145字节，其中 `0043B81E` 单字节未归属，
`0043B82A–0043BF1F` 连续未归属。

既存 Capstone 指令记录
`game/docs/evidence/original_tks_rea/headless/game-0043b819-0043bdc4.instructions.json`
显示从 `0043B81E` 开始的另一条解码流，延续到奖励/结算界面循环；
`0043BD41` 读取 `4E7CD0`，`0043BD55` 写入 `4E7CD0`，并在循环中以
`GetTickCount()` 差值至少60ms作为下一轮门槛。连续反汇编到 `0043BF1F`
可见释放 `0x30` 字节栈空间后返回。此解码与Ghidra在 `0043B81F` 开始的
`entry` 指令流重叠，不能仅凭旧的 `FUN_0043B7FC` 伪代码把它们合并成一个边界。

`game_restored.exe` 的PE头将入口RVA设为 `0x3B81F`（装载地址 `0043B81F`），
Ghidra的 `00400228` 数据引用正来自该字段；`0043BFE8` 在 `0043C326` 调用
`0043B7FC`。因此 `0043B81F` 不能按假入口直接删除，而当前函数体也不足以
覆盖调用路径。地址索引只统计已识别函数中的引用，所以不会列出
`0043BD41/0043BD55`；本轮没有手工补写索引。

只读Ghidra核验日志为
`tools/research/workspaces/original_tks/logs/r06_boundary_inspect_20261114.log`
和对应的 `_script.log`。尚未证明恢复PE入口的运行时意义，也未解决重叠流的
Ghidra表示方式；因此没有修改项目边界或刷新伪代码。该模态仍列为R06共享时钟
调用者待核项，不能据此声称R06完成。

## 2026-11-14 补充：30 个 `4E7CD0` 入口分类与模态时钟

详细表格、修复与验证见
`tools/research/workspaces/original_tks/validation/r06_modal_clock_20261114_v1/README.md`。

按「首次访问 `4E7CD0` 之前是否已有帧渲染调用」分类（渲染 =
`40A9BC/40B2D0/410934/44F83C/411DAC/44F77C`；`452658` 文本分页与 `4233C4`
菜单初始化不计）：

- **draw-then-wait 3 个**：`40C6EC`(Redraw)、`409B30`(WaitWalk 同步)、`4099B0`(Redraw 内层)。
- **wait-then-draw 27 个**：含 `412BE8`(主循环)、`40D2D0`(ShowMenu)、
  `40D804`(BuyMenu)、`40B710`(MenuTalk)、`40AEF4`(TalkB 确认)。

四个模态入口与主循环的循环体内**均无 `CALL 0x00409618`**，即模态期间
实体脚本遍历停止；模态自身持续推进 `4E7CD0`，不是冻结时钟。

已修复差异：复刻端 `MapScene.ui_modal_open()` 原先不含 GameMenu/ShopUI，
菜单打开期间 409618 等价物仍在执行。现 `setup()` 接收 `menu_node` 并绑定
`_game_menu`/`_shop_window`，`Main._mount_scene()` 传入 `game_menu`。

验证：新探针 `tests/main_modal_clock_probe.tscn` 14 项通过；完整回归 **42/42**，
日志在 `validation/r06_modal_clock_20261114_v1/full_regression_final/`。
`main_save_load` 探针因场景6开场 DEFINE `65601536` 的 `SetPos(-1,290,576,*)`
在首拍合法复位玩家，已改为读档后首帧冻结新实例再断言快照值，仍75项通过。

## 2026-11-14 补查：ShopUI 模态生命周期

独立运行 `tests/main_shop_modal_clock_probe.tscn`，真实 Main 场景6，12项通过：
商店打开期间 MapScene 的共享时间戳持续推进、实体脚本派发 revision 不增长；
关闭后实体派发与共享时钟恢复。当前验证日志为
`tools/research/workspaces/original_tks/validation/r06_resume_20261114/main_shop_modal_clock.log`。
另在本轮独立复跑 GameMenu 探针14项通过，日志为同目录
`main_modal_clock.log`。这两项只验证复刻端模态生命周期，不验证小游戏30ms刷新候选。

DSH 已列出余下 `4E7CD0` 地址的静态表；其 30ms 小游戏门槛尚不能单独证明 Godot
存在可观察玩法差异，待核 `FUN_428F40` 的绘制/输入/状态更新语义及 Type1–7 实际逐帧依赖。
其余入口生命周期、`43B7FC/43B81F` 重叠边界、原版Windows实机和原始字节码逐拍仍开放。
