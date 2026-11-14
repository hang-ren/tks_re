# 复刻运行问题核查清单

更新：2026-11-14。来源为用户本轮新增的要求。此表独立于强化版线索，只按原版数据、当前发行样本及复刻真实运行结果推进；尚未复现的症状不登记为修复完成。

后续总计划：[原版功能清单与复刻完整度核对](REPLICA_COMPLETENESS_PLAN.md)。现有清单推进完毕后，再建立原版全集、核对实现/缺陷/未实现项并量化进度，优先完善已做功能。

| 顺序 | 编号 | 工作 | 状态 | 完成证据 |
| --- | --- | --- | --- | --- |
| 1 | R00 | 清查BFS残留，确认Godot求路替换范围 | 已完成Godot原生迁移及等价回归 | 100地图404组完全一致；两种整场战斗签名不变；见下文R00验收 |
| 2 | R01 | 修复玩家精灵跨状态播放 | 已修复7类确认缺陷；普通攻击主块已接通，但技能TKAct多层动作、战斗受击/死亡仍是已确认覆盖缺口；连续行走1..末帧循环已按407AA8对齐 | 当前65断言、真实Main开窗20帧；多层动作审计见`evidence/original_tks_r01_tkact_gap_20261113.md`，时序见`evidence/original_tks_r01_animation.md` |
| 3 | R02 | 核对地图不应出现的精灵 | 已修复206图的无精灵实体误加载；剧情阶段显隐继续核对 | 3089实例中1485无精灵记录复核、653初始可见错误→0；见`evidence/original_tks_r02_nonvisual.md` |
| 4 | R03 | 排查隐藏物品点击拾取不稳定 | 已修复原框/点击入口/拾取状态与接近不结束；并按407430/4075C0/407AA8恢复整数逐拍点击移动；中心覆盖物品已用框内露出点实测拾取，重复位置边界已验证可被方向键取消；距离外直线不绕障仍按原版边界保留 | 50物品1250点、190断言；101组原版落点、140方向/24路径/312 tick内核断言；6组覆盖物品露出点、1组重复位置取消、3组Main开窗截图、完整101组回归；见`evidence/original_tks_r03_approach.md`与`evidence/runtime_review/r04_pickup_boundaries_20261113.json` |
| 5 | R04 | 碰撞、遮挡与脚本触发时序 | 碰撞/遮挡、传送入口、动态门缓存及 A/B 链记账修正已完成；40723C四边采样、407AA8方向滑动和AStar通行掩码已接入；传送盒目标改为在盒内筛选原版四边可走且可达的入口，地图15传送门4317已恢复长流程可达；7个真实路径线动态门已完成运行时封锁/解锁与AStar重建核对；#822 已通过真实 `Main.tscn` 脚本本体开门/关门、跨场景门线恢复及 AStar revision 核对；#888 八阵图 `MiniGame(2)` 开门链已通过真实 Main、门线和显隐重挂载核对；#1026 劫狱 A 链已通过真实 Main、走位、旗标、门线和显隐重挂载核对；已按原版d60/d61接入二次最终落点；A/B 链已在真实 Main 入口验证不互相污染；#492/#1074/#4339 已完成复刻端首帧/无输入/逐方向脱离探针，当前没有发现复刻端额外卡死或坐标漂移，但原版发行版首帧仍未捕获，因此暂不宣称完全对齐；#761/#762已确认是场景179无传入记录的孤立`(0,0)`原始记录，不计入运行时缺陷。原版 wait/tick/script_PC 逐 tick 核对继续推进：busy 分支已按原版放到 wait/tick 门控之后，复刻端已接入 AST WORD 游标续播和 DEFINE 守卫；R05 已将完整 TKMat runtime_raw 接入 native/JSON 保存、读档和地图重挂载并以55项往返/重挂载探针验证，但仍未宣称原始字节码逐字节恢复；#2429 剧情触发链已通过真实 Main 核对 | 206图3089实体86838点、四边碰撞13,412项、地图15入口复现、8组GPU像素、4图Main截图、动态门10,406项、#822脚本501项、#888脚本3077项、#1026脚本1252项、#2429脚本85项、#492/#1074/#4339边缘探针27项、395条传送记录审计（389个实际落点，3个边缘异常，6个(0,0)占位，2个孤立原始记录）；A/B 链真实入口复核覆盖 #357/#372/#507/#783，End(0) 重入覆盖 #367；完整回归24项通过；脚本探针见`evidence/runtime_review/r04_dynamic_gate_script_probe_20261113.txt`、`evidence/runtime_review/r04_story_gate_888_probe_20261113.txt`、`evidence/runtime_review/r04_story_gate_1026_probe_20261113.txt`、`evidence/runtime_review/r04_story_gate_2429_probe_20261113.txt`、`evidence/runtime_review/r04_script_pc_resume_20261113.md`、`evidence/runtime_review/r05_script_tick_order_20261113.md`、`evidence/runtime_review/r05_runtime_raw_roundtrip_20261113.md`；边缘入口记录见`evidence/runtime_review/r04_portal_edge_audit_20261113.md`与`evidence/runtime_review/r04_portal_edge_probe_20261113.txt`，脚本时序见`evidence/original_tks_r04_script_timing.md`；其余证据见`evidence/original_tks_r04_occlusion.md`、`evidence/runtime_review/r04_portal_entry.json`、`evidence/runtime_review/r04_dynamic_gates.json`与`evidence/runtime_review/r04_portal_landing_20261113.json` |

## R06：原版等待命令语义

2026-11-13：已基于 2002 原版离线恢复样本核对 `40EBD4` opcode 10/14、
`40BCC0`、`40BF88`、`409B30`。`WaitWalk` 未完成时保存当前 WORD PC 并重试；
flag 0 和非零 flag 都在 type-200 busy 清除后完成；非零 flag 虽调用 `409B30`，但 `40BCC0`
丢弃其坐标比较返回值。`SetWait` 总推进
4 WORD，但只对当前脚本实体目标让出；外部目标仅写 d[3]。SetWait 不清 d[5]，self
续播需等 d[3] 清零以及下一次 tick 门槛。type-200 的脚本移动 busy 和 d56/d57 目标
写入 runtime_raw，支持读档重挂载。此前Redraw的旧helper已由下述2026-11-14专项替代。

验证：SCRIPT_PC 144 项、Main SetWait JSON/native 31 项、Main 存档 75 项、禁用实体
跨存档 63 项、动态门 2960 项、#1026 剧情门 1747 项、#888 门 3296 项、#2429 门
85 项、SetNowDef 阶段回退 48 项、场景75开场 22 项（开窗截图路径 23 项）均通过。
R06 专项回归 12/12、完整场景回归 35/35。场景退出时先统一标记并中止 VM，再取消实体行走，
避免 walk_finished 唤醒尚未中止的 SetWait 协程。TalkB 确认改为状态门控，避免连续对话确认
早于下一次 await 连接而丢失。TalkB 确认等待期间冻结 TalkA 老化和自动脚本调度；
中止 TalkB 会清空 pool1 并释放输入锁。禁用实体存档分别验证 JSON 的复刻端
`script_define_id` 与 native-only 原版 `raw[44]` DefUnit 映射守卫。开窗截图见
`evidence/runtime_review/r06_scene75_opening_20261113.png`。命令长度表对原版
`DEFCMD.LST` 的64项核对已纳入完整验证器；非 type-200 的 `WaitWalk` 目标保持当前 PC
保存当前 PC 并让出本次 VM 执行，原版该路径还会输出诊断。部分退出期 `ObjectDB`
warning 仍待调查；`script_pc_probe` 修复未挂树测试节点后不再报告泄漏。
G5 继续为 PARTIAL；原始 SCE 字节级 PC、异常中断点与发行版移动阻挡行为仍待核实。
完整依据见 `evidence/runtime_review/r06_script_command_wait_semantics_20261113.md`。

2026-11-14 解释器出口续修：复用工作区`40EBD4`缓存，补齐未定义命令/条件按原版错误出口
返回负值并保留PC上下文；SCRIPT_PC专项1162项、选中场景4/4通过。TalkB双池/确认等待与
TalkA非阻塞开场均经探针覆盖，真实Main场景75开场无头22项、窗口23项通过。
窗口截图见`evidence/runtime_review/r06_scene75_opening_20261114.png`。原版缓存确认TheEnd写入
`100+有符号结局号`至`0x951940`并返回-1，主循环随后调用结局处理并关闭窗口。真实Main
结局探针无头20项、窗口21项通过，检查结局图、按钮关闭、地图卸载、回标题与VM返回边界；
最新完整工程41/41通过。原版Windows运行时、其余错误型opcode和R06剩余调度项继续开放。

2026-11-14 退出告警复验：当前 `main_save_load_probe` 在释放 Main 后等待
`Audio.shutdown()`，`MainDiagnostics` 的数据自检退出也调用该清理路径。真实工程
`/tmp/sanguo_r06_exit_20261114` 中 `main_save_load` 和 `data_save` 连同三项前置检查
共 5/5 通过，前者 75 项断言通过；两份日志未出现 ObjectDB 或资源残留告警。
本次为无头运行，不能推断其他场景或实际音频设备的退出行为均已验证。

2026-11-14 分支布局续修：从工作区全量缓存恢复原版TKD运行时编译链，
确认Else占2 WORD，闭合花括号不生成命令。ScriptVM现按该布局生成分支游标，
保存于Else头部的PC按解释器入口标志复位规则跳过Else正文；显式空Else仍计入长度。
旧JSON使用layout1续播，新快照标记layout2；导出native时分别转换当前和A链暂存PC，
不修改JSON游标。`SCRIPT_PC_PROBE PASS checks=178 errors=0`，
含布局缓存隔离和两类存档来源。完整批次33/36中的Node构造问题已修复，
补验`/tmp/sanguo_r06_else_native_v2_20261114`为5/5；两场历史战斗签名未刷新。
这已越过“只靠命令长度表推算”的旧证据边界，但当前仍由AST执行，
完整编译输出、原版逐拍中断、更多错误型opcode和阻挡调度仍待验证，R06/G5保持开放。
见`evidence/runtime_review/r06_original_branch_pc_20261114.md`。

2026-11-14 Redraw续修：40C6EC的至少一轮更新、60ms后续节拍及返回后PC+2
已由缓存确认。复刻移除对owner d3/d5的直接改写和提前推进PC，独立帧时钟
不再被禁用owner的实体门控卡住；中止不执行下一条。专项9/9、
SCRIPT_PC 208项通过。原版40944C完整嵌套调度和共享时间戳仍开放，
见`evidence/runtime_review/r06_redraw_20261114.md`。

2026-11-14 刷新边界复验：`process_frame`发生在节点更新和绘制之前，单次等待
不能保证Redraw返回前已有新画面。从`frame_post_draw`后启动命令，去掉后续Nop的
额外等待，修复前n=-1/0/1有三项失败；现每轮等待完整更新及实际绘制，无头模式
等待完整更新，中止清理信号连接。SCRIPT_PC无头212项、窗口216项通过。
最近完整批次`/tmp/sanguo_a02_redraw_full_20261114`为37/37，战斗玩家/AI分别通过
34项队列和4个击杀奖励复算并采用新日期基准；仍不能由此宣称原版逐拍对齐。

2026-11-14 专用调度续修：Redraw现逐轮运行40944C已确认的脚本门控，阻止等待
期间继续运行普通409618或累积补跑；0x20在消耗tick后检查，bit28与bit12分开，
负PC且无A阶段不派发。完成和中止均释放专用模式。SCRIPT_PC无头238项、
窗口242项通过；真实Main的两条原版Enable/Redraw动画片段无头34项、窗口36项，
两张截图均检查到九鼎光球。该批动画/移动仍使用各自组件时钟，不把脚本门控通过
视为原版共用计数、完整嵌套调用、异常返回和共享时钟全部完成。

该批最终完整回归`/tmp/sanguo_redraw_dispatch_full_20261114`为38/38，
无退出告警。脚本无头238项/窗口242项，Main片段无头34项/窗口36项，
报告和日志副本随Redraw证据保存在工作区；R06/G5继续开放。

2026-11-14共享实体拍续修：正式地图Ani、busy移动与脚本统一使用d3/d4/d5，
负wait保持冻结；转向保留d17，输入处理不再重置busy玩家的脚本帧。
无A链上下文按d44在Redraw续播，JSON/native均覆盖；Act(0)时的传送误触发已复现并修复。
End负参数先恢复PC/更新阶段后中断本轮遍历，非法End保留PC；挂起VM同步唤醒，
Nop等待实体调度。最新完整39/39、实体拍70项、SCRIPT_PC无头578/窗口582，
24张可见动画截图已检查，日志无退出告警。以上替代旧“动画仍独立时钟”的当前状态。
该批之后的共享时钟与普通遍历同步返回已续修，见下段；完整嵌套/异常返回仍继续核查，
见`evidence/runtime_review/r06_shared_tick_context_20261114.md`。

2026-11-14共享时间戳与WaitWalk续修：普通地图、Redraw、WaitWalk统一认领
4E7CD0的60ms拍，卡顿不补跑；同步WaitWalk首轮无条件更新/绘制，
busy后续轮次才等待共享时钟。普通409618的755278与刷新40944C的755258独立，
现等待同步脚本真正返回/出让后再处理剩余实体，负End仍中断；
Nop/SetWait出让及下次派发有独立覆盖。完整40/40、脚本707/714项、实体拍85项，
真实Main原版#2004行走片段20/21项及窗口截图通过，无退出告警。
刷新内再刷新的游标覆盖、共享解释器寄存器、未覆盖的错误型opcode、原始字节码逐拍及
其他模态时钟者继续开放。地址索引已列出30个读写`4E7CD0`的函数入口，仍需逐项核对
地图、Redraw、WaitWalk之外模态的生命周期与复刻端拍时序；TheEnd的全局值/主循环出口
已静态确认，复刻端真实Main结局流程已验收，原版Windows运行时仍开放，
见`evidence/runtime_review/r06_shared_clock_waitwalk_20261114.md`。

2026-11-14 探针故障修复：SCRIPT_PC 探针的 follower EntityRecord 字典少了闭合括号，
导致脚本解析失败、回归没有启动。补齐后真实工程 `SCRIPT_PC_PROBE PASS checks=1162`；
真实 Main 场景75开场无头22项、窗口23项通过，#483 在 #484 的 TalkA 气泡期间正常接管，
没有进入阻塞 DialogueBox。TalkB 独立池、确认等待、调度让出及中止清理覆盖在SCRIPT_PC专项中。

## R05 TKMat 运行态跨存档恢复

已将当前地图的 96 DWORD `EntityRecord.raw` 接入保存边界；native Frame1 从静态 TKMat 起始并覆盖运行态，原生读档解码差异记录，JSON 旧档可从同槽位 native `sav.N` 补充缺失的 `runtime_raw`。地图重挂载应用记录快照，同时主角位置仍由本次存档出生点控制。脚本 PC、saved_PC、wait/tick、DefUnit、A/B/C 阶段与动画字段纳入快照。`script_pc_probe` 增加 native 与 JSON 往返及造型帧重挂载验证，55 项断言通过；随后新增真实 `Main.tscn` 菜单集成探针，JSON 与 native-only 回退两条读档路径经菜单信号重挂载均通过，再增加75项断言。完整证据见 `evidence/runtime_review/r05_runtime_raw_roundtrip_20261113.md` 和 `evidence/runtime_review/r05_main_save_load_20261113.md`。H4/H5 已完成单场景真实 Main 菜单往返验收，仍需扩展全地图与发行版动态脚本覆盖；原始 SCE 字节码逐字节恢复、发行版逐拍中断样本仍未完成，G5 保持 PARTIAL。

补充进展（2026-11-13）：真实 `Main.tscn` 在 `SetWait` 已写入实体 d[3]、下一条 WORD PC 已保存时执行菜单保存，再分别通过 JSON 和 native-only 读档。两条路径均恢复 wait=6、PC=4，并在 60ms 逻辑拍清零后从下一条 `SetFlag` 继续，未重放 `SetWait`；`MAIN_SETWAIT_SAVE_LOAD_PROBE PASS checks=31`。证据见 `evidence/runtime_review/r05_setwait_save_load_20261113.md`。这只证明复刻端当前 AST 游标与实体逻辑拍宿主的存档边界，原始 SCE 字节码逐字节恢复仍未完成。

补充进展（2026-11-13）：真实 Main 存档读档探针扩展到场景 0、6、75、122、139、179，
每张图的 JSON/native-only 往返均通过 75 项断言，共 450 项。场景 179 覆盖
#761/#762 所在地图；矩阵结果见 `evidence/runtime_review/r05_main_save_load_matrix_20261113.md`。

## R00 已定位范围

- `features/world/map/MapScene.gd`：`_build_astar/_find_grid_path`使用Godot `AStarGrid2D`；`debug_walk_towards`、`SANGUO_BFS_DEBUG`及`app/diagnostics/PlayScript.gd`有旧BFS措辞。名字残留不是算法残留。
- `features/battle/BattleScene.gd`：`_compute_reachable`以`frontier.pop_front()`手动遍历四邻格并存整条路径；`_distance_field`另有队列遍历。需先保留格子规则、占格、步数以及同长路径顺序，再比较Godot原生求路方案。可达范围枚举与点到点求路的输出不同，不能只换一次API调用就宣称完成。
- `features/ui/minigames/Type1.gd`和`docs/FEATURE_AUDIT.md`中的BFS是此前华容道外部穷举的证明文字，尚无证据表明它们是运行时移动实现。
- 2026-11-12验收：新增`BattleNavigation`固定子节点，两个入口均交给Godot `AStarGrid2D`求最短路。等长路线的方向字典序仅用于稳定路径/可达字典排序，不再维护手写搜索队列。
- 迁移前从真实`BattleScene.tscn`保存100张WarWay、404组签名，覆盖完整可达路径、插入次序、距离场、AI选路、动态障碍、占格、孤岛及被封起点。原生实现逐项相同，最慢组合查询5777μs（本机单进程；旧实现1445μs）。目标距离场有32项缓存，地形/障碍变化时失效。
- 专项及关联回归7/7通过：场景编译/结构、生成地图、404组导航、两种45回合整场战斗、地图行为签名。没有更新既有战斗或地图基线。日志归档`evidence/runtime_review/r00_*`，固定签名为`tests/baseline/battle_navigation_20261112.txt`。
- 地图已有AStarGrid2D，调试变量增加`SANGUO_NAV_DEBUG`；保留`SANGUO_BFS_DEBUG`作为旧命令兼容别名。历史BFS性能说明与华容道穷举证明不属于运行时移动算法。
- 退出ObjectDB告警仍单独待查；本项没有将其登记为修复。

## R01 核查步骤

1. 复用`animation_sprite_binding`、`awt_awk_switch`、`tkact_record_structure`及已归档原版地址，列出地图Cha/Ani和战斗Awt/Awk/Aa状态来源，禁止猜块号。
2. 对`EntityAnimator.advance_walk/rest/tick_ani/set_paused`记录动画名、帧、播放状态；检查`AnimatedSprite2D`自动播放与手工改帧是否同时推进。
3. 对战斗待机→移动→待机、普通攻击→待机、技能→待机、受击/死亡、武器造型、8方向连续切换采样。检查技能动作是否需要独立TKAct链、动作未结束就固定延迟切回。
4. 用真实工程隔离存档、开窗回放并存截图/序列；已有静态帧offset测试仅作数据校验。

## R02 核查步骤

1. 将206个地图的生成场景实体ID、TKMat源记录、场景归属、类型、造型、flags列成对应表。
2. 查`SetVis/SetAct/SetRole/SetAni`及开场脚本的可见性写入，覆盖首次进入、重新进入、读档、剧情阶段切换。
3. 排查角色/特效/机关/拾取物误选同一种场景或造型，先核原版记录再决定修复。
4. 对确认为差异的地图逐一保存原始字段、实际截图和修复后截图；不以“场景节点都加载成功”代替视觉验收。

## R03 核查步骤

2026-11-13续批：已复用原版40818C/4099B0/408E5C并新增复用407430/4075C0/407AA8证据，无重复反编译。接近进入d15范围就停步并交互；当前101组中60组实际发放。#917/#1268中心被2094/4216覆盖的层序保持原版，但四件/两件物品分别从框内露出采样点实测成功，且与原版静态终点和拍数一致。地图125/#1286/入口501在第17拍复现原版重复位置`(620,405)`，方向键取消后接近状态清除并恢复手动移动。33组距离外仍能由Godot AStar找到d15拓扑路径，但原版点击仍保持整数直线/侧移边界，不能把AStar存在路径当作单击必达。新增全量395条type10有效传送记录审计，并按原版d60/d61实现最终落点；目前389条实际落点中3条脚底碰撞异常（#492/#1074/#4339）、6条(0,0)占位记录，异常已保存待原版运行时复核。动态门剧情触发时序仍待查。完整证据及前后分类见[接近记录](evidence/original_tks_r03_approach.md)、边界记录与[传送落点审计](evidence/runtime_review/r04_portal_landing_20261113.json)。

1. 复用type110原版字段和拾取入口资料，核定命中矩形、可交互位、图层覆盖、玩家与目标距离。
2. 在点击入口、目标选择、接近完成、脚本锁检查、物品生成、taken写入分别记录结果，确定丢在哪一步。
3. 固定物品、世界坐标及角色起点重复点击；分别测试正中心、边缘、被精灵覆盖、阻挡/绕路、菜单与脚本执行中点击。
4. A15只确认资源没有独立成功概率字段，不能据此认定用户的“点不中/拿不到”反馈已排除；不通过增加随机成功率掩盖输入或移动问题。

## R04 核查步骤

1. 逐图校验L1/L2宽高、逻辑坐标与贴图缩放、行走采样、门的动态SetBlock以及AStar失效更新。
2. 用同一脚底世界坐标对照L2通行值、L1遮挡深度、sprite原始x_off/y_off，验证遮挡shader采样原点。
3. 保存墙边、门洞、树后/桥下、不同深度、贴图缩放、NPC交错等样例的叠图与开窗路径。
4. 分别修复通行/路径和视觉遮挡偏差，再回归动态门及剧情可达性。

## R04 补充：`SetNowDef` 阶段语义

2026-11-13：已按原版 `40B520.c:39-43` 修正 `SetNowDef`。阶段值写入目标实体的 `cur_A/B/C`；小于 0、链长度为 0 或超过对应最大阶段时归零，不再钳制到最大阶段。实体 `#0` 是 `scene=-1` 的全局实体，DEFINE `65601536` 的 `SetNowDef(0,2,1)` 现在可以正确写入。新增原版逻辑探针覆盖全局实体、零长度链、越界和合法阶段四种情况；`Scene regression 3/3`、`original_logic` 和动态门脚本 501 项回归通过。证据见 `evidence/runtime_review/r04_setnowdef_semantics_20261113.md`。

这项修复不等于完整恢复原版脚本调度。`game/docs/evidence/original_tks_rea/headless/game-00409618.json` 中的 `script_PC` 仍是 16 位字偏移，当前 `MapScene._run_auto_scripts()` 仍从 DEFINE AST 入口执行，`wait`/tick/PC 的逐字节续播待下一阶段实现和验证。

补充进展（2026-11-13）：`ScriptVM` 已依据 `script_command_mapping.md` 为 AST 节点生成稳定 WORD 游标，`Nop`/`SetWait`/`WaitWalk` 在让出执行权前保存下一条 PC，`MapScene` 同步 `raw[42]`/`raw[43]` 并按保存游标恢复条件分支路径。启动时同时校验原版 `raw[44]` DefUnit 索引和复刻端 `script_define_id`，防止 `SetNowDef`、读档或外部阶段改变后误用旧 DEFINE 的 PC。该实现是可核对的 AST 续播适配，尚非原始 SCE 字节码逐字节恢复；证据见 `evidence/runtime_review/r04_script_pc_resume_20261113.md`。

补充进展（2026-11-13）：原版 TKD 文本中的 `End(-1)`/`End(-4)` 已按 16 位无符号操作数解码为模式 1/4。#21/#34 的 A 链递增环绕、#43 的 A 链清零且 C 链保持均由真实 `ScriptVM`/`MapScene` 探针通过 24 项断言；负模式不再由 `MapScene` 侧猜测映射。证据见 `evidence/runtime_review/r04_end_mode_semantics_20261113.md`。

阶段回退补充（2026-11-13）：真实 Main 探针依次执行 #1431/#1694/#1704 的原版 A 链
`SetNowDef(-2,1,0)` 样本，48 项断言全部通过。三个实体均在脚本结束后清零 A 阶段，
清除 `raw[42]`/`raw[43]`/`raw[44]` 与运行时 DEFINE，后续逻辑拍不重启旧脚本，重挂载后
状态仍为 A=0。证据见 `evidence/runtime_review/r04_setnowdef_semantics_20261113.md`
和 `evidence/original_tks_r04_script_timing.md`；G5 仍因原始字节码 PC 逐字节恢复未完成而保持 PART。
