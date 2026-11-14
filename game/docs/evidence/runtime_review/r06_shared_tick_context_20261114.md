# R06 共享实体拍、上下文续播与执行器返回

日期：2026-11-14。样本只使用工作区恢复的2002发行版，
`game_restored.exe` SHA-256：
`56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。
本批直接读取 `../original_tks_rea/corpus/game_restored/functions/`，
未重新反编译、未使用2013代码。

## 原版依据与实现

| 原版入口 | 已核事实 | 复刻修正 |
| --- | --- | --- |
| `409618` / `40944C` | 启用后先处理d3 wait，再累加d5并比较d4；busy走407AA8，否则Ani与脚本共用本次实体拍；40944C再检查0x20/bit28。 | `EntityRecord.advance_tick()`统一门控；正式地图不再由渲染帧另行推进脚本移动/Ani；负wait保持并冻结。 |
| `4077E4` / `4078FC` | 转向用已有d17重算方向组；停止才归零。 | `face()`保留相位，输入锁/无输入不再重置busy玩家的脚本行走。当前位置SetWalk保留既有目标，零预算停止，无精灵仍能移动。 |
| `40944C` / `40EBD4` | bit28且d42非负时允许无A阶段续播；执行器由d44低16位选DefUnit，d42低16位为WORD PC。 | Redraw从持久d44恢复DEFINE与PC，不经A链重新初始化。普通无A链启动仍不允许。 |
| `4081F8` / `408E5C` | 入口先检查`755B60`，由PlayerAct命令写入。 | `_update_triggers()`补齐Act门控；八阵图前置剧情期间不再触发`(0,0)`传送。 |
| `40EBD4:0040EF2E–0040EF91` | 合法End先更新阶段、d42=d43、d43=-1；负参数最后返回-1，非负返回0。非法模式错误出口不恢复PC。 | 链阶段模式和执行器返回码分开；负End/非法End终止本轮实体遍历，后续实体不消费wait/tick；非法End保留当前PC。 |
| `40EBD4` opcode15 / opcode14 | Nop保存下一WORD PC并返回；自身SetWait也返回宿主。下次需由实体门控允许才续播。 | VM按实体派发信号同步恢复，返回码在遍历下一实体前生效；Nop不再按渲染帧自行续播。 |

## 保存与真实流程

- `main_setwait_save_load_probe`：slot3/4继续覆盖正wait；slot5/6分别经JSON、
  native-only保存负wait=-3、Ani帧3及tick2，恢复后五拍仍冻结。共46项通过。
- `main_disabled_entity_save_load_probe`：slot7/8继续覆盖禁用冻结；
  slot9/10用原版B链DefUnit1 / DEFINE256承载受控续播样本，
  curA=0、d42=7、d44=1。普通拍不启动，Redraw后从PC7续播，
  前面的AddFlag/SetWait不重放。共76项通过。
- 八阵图先运行#474原版A链DEFINE31064064，启用并定位#488，
  再运行#1981原版B链DEFINE129827072。禁用棋子不再被旧渲染时钟错误推进；
  WaitWalk按busy清除完成，允许受阻停于目标之前。开门、显隐和重挂载共3301项通过。

## 失败证据与验证

所有路径相对工作区根目录：

| 批次 | 结果 |
| --- | --- |
| `tools/research/workspaces/original_tks/validation/r06_shared_tick_walk_before_v2_20261114/` | 修复前10个行走/转向断言失败，保留日志。 |
| `tools/research/workspaces/original_tks/validation/r06_native_context_before_20261114/` | 修复前无A链native上下文续播失败，保留日志。 |
| `tools/research/workspaces/original_tks/validation/r06_act_portal_before_20261114/` | 明确复现Act(0)前置期间意外请求scene0、坐标0/0。 |
| `tools/research/workspaces/original_tks/validation/r06_end_boundaries_before_v2_20261114/` | 负End未中断、非法End错误恢复PC、挂起VM未同步返回等失败。首版另有探针类型错误，单独保留。 |
| `tools/research/workspaces/original_tks/validation/r06_shared_tick_end_full_v1_20261114/` | 完整39/39；ENTITY_TICK 70、ENTITY_ANIMATION 65、SCRIPT_PC 578；两种战斗队列各34项、奖励各4事件复算通过，无退出告警。 |
| `tools/research/workspaces/original_tks/validation/r06_animation_diagnostics_v2_20261114/` | 最终`animation_window_visible.log`24图通过；`frames.txt`记录八方向帧3、脚本帧1/2/3与转向帧4。截图逐张检查，玩家可见；`script_pc_window.log`582项通过。早期失败日志保留。 |

完整命令：

```sh
python3 tools/verify_scene_refactor.py \
  --output-dir tools/research/workspaces/original_tks/validation/r06_shared_tick_end_full_v1_20261114
```

## 仍开放

本批之后已接入普通地图/Redraw/WaitWalk的共享`4E7CD0`时间戳，
普通输入只在共享拍推进；并修复WaitWalk首轮更新/绘制及普通遍历同步续接。
最新40/40、脚本707/714项见[共享时钟续修](r06_shared_clock_waitwalk_20261114.md)。
刷新中再次刷新的游标及解释器寄存器覆盖、其他模态写时钟者、
异常出口全集仍待实现或核查。
DSH对End负参数曾漏读公共尾部，已经汇编与本地缓存纠正；
不能采纳其早先“负End不返回-1”的结论。未执行原版Windows进程，
本批Godot验证不替代原版实机对照，R06/G5与BUGFIX总体保持未完成。
