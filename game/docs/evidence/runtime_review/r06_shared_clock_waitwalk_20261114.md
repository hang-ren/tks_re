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
| `40944C:0040944E/004095FA` | 刷新遍历游标为`755258`，当前记录为`75526C`。索引确认两者**只被`40944C`访问**，与`409618`的`755278/75528C`完全隔离；嵌套刷新时内层入口`0040944E`重置`755258=0`，外层`INC`后越界即`RET`。 |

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

- ~~刷新中再次刷新的`755258`覆盖、共享解释器寄存器及真实可达链。~~
  已完成审计：`755258/75526C` 仅被 `40944C` 访问，`755278/75528C` 仅被 `409618`
  访问，两组游标完全隔离，不存在共享覆盖。重入链
  `40944C → 40EBD4 → 40C6EC(Redraw) → 40944C` 确会把外层游标推到末值并
  使外层 `RET`（`004095FA INC` 后越界），且该路径在原版资源中真实可达：
  8 个 type=200 实体的 DEFINE 含 `Redraw`（实体 545/605/619/625/813/846/884/1119，
  同场景另有 9–333 个实体）。复刻端以 `_redraw_scripts` 登记 +
  `MapScene.gd:1574` 提前 `return` 实现等价截断，判定**已对齐、非缺陷**。
  `tests/main_redraw_cursor_probe.tscn` 9 项通过；完整回归 45/45。
  证据见 `tools/research/workspaces/original_tks/validation/takeover_20261114/redraw_cursor_755258.md`。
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

## 2026-11-14 补查：小游戏 30ms 门槛独立复核（已结论）

复核报告见
`tools/research/workspaces/original_tks/validation/takeover_20261114/README.md`。

逐条核对结果：

- 7 个入口 `428DAC/429C20/42AC40/42D3A4/42DD88/42E414/42ED40` 均读 `4EAC6C`；
  `0x429C10` 把它写成 `0x1E`(30ms)，且是全程序唯一写点（1 写 + 7 读）。
  **注意**：函数入口是 `0x429BBC`（`add esp,-0x0C` 序言），写入在 `+0x54` 处的 `0x429C10`。
- `428F40` 自身无 `4E7CD0`/`4E4FFE`、无自回跳，尾部 `CALL 44F5EC` 后 `RET`；
  循环头 `00428DE8` 先调它，`00428E02 JC 0x00428DE8` 未满门限即再跑一帧，
  满门限才写 `4E7CD0`。

> **2026-11-15 实机纠正（Win11 真机运行原版取得）**：上一条的「30ms 是提交节拍」
> **不成立**。实测把 `4EAC6C` 从 60(`0x3C`) 改成 30(`0x1E`) 后，
> `4E7CD0` 的变化间隔**毫无变化**（62.00ms 不变）。
> 真正的门限是 **27 处硬编码 `cmp eax, 0x3C`**，它们根本不读 `4EAC6C`。
> 另实测 `4EAC6C` 当前值恒为 `0x3C`（= 磁盘初值），说明 `0x429C10` 那处
> `mov [0x4EAC6C], 0x1E` 所在路径**从未执行**。
> 因此该变量的真实角色与触发时机**仍为未知**，不能当作小游戏节拍已确认。
> 详见 `tools/research/workspaces/original_tks/validation/win11_realtest_20261115/findings.md`。
- **纠正**：`44F5EC` 按 `param+0xC9C` 分流，`==1` 走 vtable `+0x2C`(Flip)、否则 `+0x14`(Blt)，
  两者都对 `DDERR_WASSTILLDRAWING` 自旋。corpus 中 `+0xC9C` 仅 2 处写：
  `44E9D8` 写 `-1`(构造)、`44EC0C` 写 `0`(DirectDrawCreate 后)，**无任何代码写 1**，
  故 Flip 分支不可达、实际走 Blt。**原版实际渲染节奏标记为未知**，不采用 VSync 定论。
- Type1–7 沿 `extends` 链检查（含 `MinigameBoard.gd`）均无 `_process`/`_physics_process`/
  `set_process`/`NOTIFICATION_PROCESS`；`MinigameBoard.gd` 仅一处 `create_timer(0.75)`
  为成功演出停顿，非玩法节拍。
- 真实 Main 探针 `tests/main_minigame_clock_probe.tscn` **13 项通过**：实测小游戏期间
  `_logic_frame_stamp_msec` 增长、实体 dispatch revision 不增长，关闭后两者恢复；
  静态断言覆盖 Type 与基类继承链。反向验证两项注入均使探针 FAIL(errors=2)。
- 完整回归 **44/44**（`takeover_20261114/full_regression_v2/`）。

结论：**属"仅刷新/提交频率差异"，无证据支持可观察玩法缺陷；Godot 端不可观察。**
原版实际渲染节奏、`4EAC6C` 初始值、30ms 对限时玩法的语义、7 入口与 Type1–7 对应关系
仍为未知。

## 2026-11-14 定案：43B7FC / 43B81F 重叠边界

详见 `tools/research/workspaces/original_tks/validation/takeover_20261114/boundary_43b7fc_43b81f.md`。

- **不是 Ghidra 边界错误，而是恢复样本 PE 入口点错位一字节。**
  `game_restored.exe` 的 `AddressOfEntryPoint RVA = 0x3B81F`（→ VA `0x43B81F`），
  但原始字节显示真实指令从 `0x43B81E` 开始：
  `66 c7 44 24 04 00 00` = `MOV word [ESP+4],0`。
  从 `43B81F` 解码得到 `MOV dword [ESP+4],0xC7660000`（吞掉下一条的 `66` 前缀），
  后续全部错位 → 这就是 `bad_instruction` 的来源。
- 既有 Capstone 记录 `headless/game-0043b819-0043bdc4.instructions.json`
  第 2 条即 `0x43B81E`，独立确认该边界。
- `0x43B7FC` 的 34 字节完整正确（末条 `0043B819 MOV [0x4E7CEC],EAX` 5 字节收在 `43B81D`），
  与 `43B81F` 区域**相邻不重叠**。
- `0x43B81F` 的 11 字节 `entry` 是错位解码产物，但**不得删除**（PE 头仍指向它）。
- 该区域的 `4E7CD0` 读写 `0x43BD41`/`0x43BD55` 在真实指令流内，属**第 31 个未入索引的访问者**；
  按约束不手动补写索引。
- 处置：不删记录、不补索引、不改边界；若要覆盖需先定位 `0x43B81E` 起函数的调用者，
  再按精确入口 `--refresh` 并记录 PE 入口错位原因。

仍未知：`0x43B81E` 起函数的真实入口与名字、PE 入口为何错位、原版 `TKS.exe` 对应入口、
该函数在奖励/结算流程中的作用。
