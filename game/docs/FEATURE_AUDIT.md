# 《三国群侠传》重制版 — 功能完整度审查清单

> 审查基准：`tools/TKSSuite/docs/` 逆向文档 + 原版数据文件（WarPC/TKItem/TKSkill/TKKon/TKAct/WarData/WarWay/TKD）。
> 状态图例：`PASS` 已实现且经运行验证 / `PART` 已实现但有偏差或覆盖不全 / `MISS` 未实现 / `N/A` 原版无此功能。
> 每项均给出**原版依据**与**验收标准**，便于逐条回归。

## A. 场景与世界地图

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| A1 | 场景加载（SC/GRP 背景 + 遮罩） | `scene_grp_mapping.md` | 全部场景 id 可进入，背景与碰撞一致 | PASS |
| A2 | L2 逐像素碰撞层 | `mat_editor/` L2 说明 | 0=阻挡、非 0=可走；不同地形值可走 | PASS |
| A3 | 实体类型调度 | `409618.c`、`405CBC.c` | type 5/10/15/16/20/110/200 分支均有行为 | PASS |
| A4 | 全部实体类型覆盖 | `tksexe/entity_map_event_system.md` | 每个 type id 都有对应逻辑，不落入 default | PASS（0/5/10/15/16/20/110/200 全覆盖，数据中仅此 7 类） |
| A5 | 传送点 / 场景边界切换 | `40B2D0` | 走上传送点触发 `ChangeScene` | PASS |
| A6 | 实体碰撞盒（raw[18..21]） | WarPC/TKMat | 角色被实体碰撞盒阻挡 | PASS |
| A7 | 交互距离（raw[15]） | `mat_editor` | 曼哈顿距离内才可交互，0=无限 | PASS |
| A8 | 门/栅栏路径线（type10, raw[62..]） | `405CBC` | SetBlock 可开/关路径线碰撞 | PASS |
| A9 | 随机战斗区（type16） | `mat_editor/随机战斗机制逆向分析.md` | 踩入按概率触发 War | PASS |
| A10 | 隐藏拾取点（type110，49 枚卦签） | 实体类型文档 | 49 处全部可拾取并计数 | PASS |
| A11 | 摄像机跟随 / SetCamera / SetView / SlideTo | `40C854/40C8E0/40C9E8` | 四种镜头命令行为正确 | PASS |
| A12 | 天气（SetWeather 类型+开关） | `40D2A0` | 雨天/雾等覆盖层正确绘制 | PART（粒子区已对齐 940×560，精灵未定位） |
| A13 | 场景 BGM 表（byte_755B74） | `ui_menu_world_flow.md` | 每场景恢复各自 BGM | PASS |
| A14 | 地图动画物件（SetAni） | `40C1A4` | 物件循环动画播放 | PASS |
| A15 | 阴影 / tick / 朝向 | `40C428/40C388` | 阴影帧、动画 tick、8 向朝向正确 | PASS |

## B. 界面与流程

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| B1 | 标题画面 | `TitleMenu.gxp` | 标题可进入新游戏/读档 | PASS |
| B2 | 开场动画/过场 | `OpeningCutscene.gd` | 开新游戏播放过场 | PASS |
| B3 | 过场可跳过与可达 | — | 过场不应阻塞流程，可跳过 | PASS（逐段推进 + Esc 跳过） |
| B4 | 主菜单六页签 | `ui_menu_world_flow.md`、`游戏菜单界面1比1复刻逆向指南.md` | 状态/技能/物品/装备/队伍/系统页全部可用 | PASS |
| B5 | 存档页与槽位数 | `save_editor/TKS存档系统硬编码分析报告.md` | 原版 9 槽（sav.1~9），3 页×3 行 | PASS |
| B6 | 对话框（立绘/打字机/翻页） | `40A220/40AEF4` | 打字机效果、头像、点击翻页 | PASS |
| B7 | 对话选项（MenuTalk） | `40B710` | 选项显示、结果写 result slot | PASS |
| B8 | 系统提示（SysTalk）/黑屏文字（BlackTalk） | `40B1B4/40B05C` | 顶部气泡与居中文字均正确 | PASS |
| B9 | 姓名输入（ShowMenu type0） | `40D2D0` | 可输入并写入 player_name | PASS |
| B10 | 商店界面（BuyMenu） | `40D804`、`shop_editor/` | 买/卖/条件价签正确 | PASS |
| B11 | 结局画面 | `TheEnd` | 各结局 id 可播放 | PASS |
| B12 | 小游戏界面 | `minigame_reverse_analysis.md` | 7 类小游戏均可进入并返回结果 | PASS |
| B13 | 菜单音效 | `Mu.jvg` | 移动/确认/取消音效 | PASS（统一 SSF 轨 0） |

## C. 人物与队伍

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| C1 | WarPC 527 字段解析 | `warpc_editor/warpc_schema.py` | 具名字段与原始表一致 | PASS |
| C2 | 队伍上限 | `warpc_editor/` | 超过上限拒绝入队 | PASS |
| C3 | 入队 / 离队（TeamMember） | `40DA00` | 入队隐藏地图实体，离队恢复 | PASS |
| C4 | 成长曲线（early/mid/late） | `43066C` | 升级按 21/41 段增长 | PASS |
| C5 | 经验曲线（8Lv²+92） | `43066C` | 升级所需经验吻合 | PASS |
| C6 | 属性列表（含悟性/仁德/勇气/医术） | `warpc_tail_fields_map.md` | 全部属性可显示并可被 Attribute 修改 | PASS |
| C7 | 装备四槽（武器/防具/饰品×2） | `warpc_editor/` | 四槽可穿可脱，属性即时结算 | PASS |
| C8 | 立绘（Fa.jvg / 战斗头像） | `warpc[526]` 说明 | 对话、战斗、菜单三处头像正确 | PASS |
| C9 | 战斗精灵映射（Awt/Awk/Aa/TKAct） | `tkact_record_structure.md` + `animation_sprite_binding.md` | 待机/行走/普通攻击/技能动作按原版层级与方向播放；受击/死亡另验 | **PARTIAL**：已接入 TKAct 方向表、Aa/Af 多层节点、技能动作链、start_delay/tick_interval/循环/方向步幅、2/3/4 混合与 mode2 位移；公共伤害飘字已按有效事件帧拆分且保持单次结算，受击/死亡、精确事件 tick 时序与逐帧原版截图核对待完成 |
| C10 | JP 与技能学习状态机 | `编辑器逆向逻辑核验进度.md §5.4` | 0/10/20/30/40 状态迁移正确 | PASS |
| C11 | 技能槽 6 格（2 武技/2 仙术/1 方术/1 异术） | `skill_slots raw[82..87]` | 装配受类别限制 | PASS |

## D. 战斗

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| D1 | 行动顺序/时序系统 | `battle_menu_state_machine.md` | 按 spd 计算下次行动 | PASS |
| D2 | 命令菜单（移动/攻击/技能/物品/防御/待机） | `447DAC` + `sub_452658` | 菜单矩形/选项与原版一致 | PASS |
| D3 | 移动范围与阻挡 | `43D53C` | 绿色格可达，不可穿越单位 | PASS |
| D4 | 攻击目标选择 | `43D8B0` | 相邻敌人可选 | PASS |
| D5 | 技能目标/范围/AoE | `43D8B0` | 依 TKKon exec_mode/target_param 判定 | PASS |
| D6 | 战斗物品使用 | `434188/439750` | 可选任意目标、可解除状态 | PASS |
| D6a | 战斗物品选目标 | `447DAC` state 20-23 | 治疗后可选队友而非固定自己 | PASS |
| D7 | 30 种状态效果 | `状态系统逆向分析与效果说明.md` | bit0-30 全部生效 | PASS |
| D7a | 状态覆盖完整性 | 同上 §2.1 | 31 种状态逐一实现 | PASS |
| D8 | 状态图标显示 | `4188D4` + Mu.jvg | 单位头顶显示状态图标 | PASS |
| D9 | 伤害公式 | `43E980` | 攻击²/(攻击+3防御) + 随机段 | PASS |
| D10 | 命中/闪避/暴击修正 | `43E980` | 命中率 10..95 钳制 | PASS |
| D11 | 技能专属伤害特判 | `技能硬编码逻辑_逆向清单.md` | 飞虹六式倍率、必杀/刺客秒杀、天候翻倍 | PASS |
| D12 | 连击（atk_count / 装备附带） | `4458B0:141-156` | 合击/连击/连续射击/龙战于野段数 | PASS |
| D13 | 敌人 AI（移动/攻击/技能） | `4359A4/435D68` | 会移动接近、攻击、选技能施法 | PASS |
| D14 | 战后奖励（经验/JP/金钱/掉落） | `43B7FC` | 存活均分、金钱 ×2..5、掉落上限 99 | PASS |
| D15 | 升级与回满 HP/MP | `43066C` | 升级后属性与血蓝更新 | PASS |
| D16 | 战果码（1 胜 / 0 负 / -1 逃 / 2 时限） | `43CA64` | 四种结局分支正确 | PASS |
| D17 | 回合限制 | WarData[482] | 超时按 2 结算 | PASS |
| D18 | 地形网格值语义 | `战场地图坐标体系分析.md` | 0=可走、255=障碍、1-5=放置区 | PASS（无地形伤害倍率，原版亦无） |
| D19 | 天候对技能加成 | `43E980 §3.3` | 烈阳/暴雨/冰雪翻倍 | PASS |
| D20 | 战斗 BGM（23/24/25 依等级） | `43CA64` | 战斗进入播放对应 BGM，结束恢复 | PASS |
| D21 | 战斗结果页（lm.gxp） | `43B7FC` | 左 Exp/JP、右物品、下战斗记录 | PASS |
| D22 | 召唤类技能 | `444BB0`、`召唤技能目标角色映射_逆向分析.md` | 222/251/224-231 召唤对应单位入场 | PASS |
| D23 | 特殊机制技能（异位/殊死战/打点/探宝等） | `4458B0` | 全部硬编码分支 | PASS |

## E. 技能与数值

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| E1 | TKSkill 94 字节字段 | `skill_editor/` | 全部字段解析 | PASS |
| E2 | JP 学习消耗公式 | `41E248:18` | `jp_cost*(250-wis)/200` | PASS |
| E3 | 技能升级 | `41E248` | 消耗递增、等级影响效果 | PASS |
| E4 | 技能类别（武/仙/方/异） | `438AFC` | 四类分页与槽位限制 | PASS |
| E5 | 组技能 / 技能树前置 | `41E248`（weight 20 写父技能） | 组头与子技能依赖 | PASS（`skill_tree_ready()` 按权重累计 ≥10 放行） |
| E6 | 技能描述文本与条件 | `tkskill_description_rule.md` | 描述按数值动态替换 | PASS |
| E7 | 被动技能（type2）生效 | `4458B0` | 被动影响属性/连击 | PASS |

## F. 物品与经济

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| F1 | TKItem 64 字节字段 | `item_editor/` | 全字段解析 | PASS |
| F2 | 六类物品分页 | `_draw_items` 六个 tab | 分类与图标正确 | PASS |
| F3 | 装备/卸下与四槽 | `422EF4` | 换装返还旧装备 | PASS |
| F4 | 装备附加技能学习 | `equip_learn` | 装备即获得技能 | PASS |
| F5 | 使用物品（战斗外） | `41E40C` | 可学技能/治疗/解状态 | PASS |
| F6 | 物品导致/解除状态 | `cause_lo/hi`、`cure_lo/hi` | 使用后施加或解除 | PASS |
| F7 | 商店买卖与价格 | `shop_editor/` | 买卖、条件价签 | PASS |
| F8 | 掉落（WarPC drop_item0-2） | `43B7FC` | 战后按表掉落 | PASS |
| F9 | 卦签收集（49 枚） | 类型 110 | 计数与全收集判断 | PASS |

### F 补充：重制版有意偏离原版的数值

| # | 项 | 原版 | 重制版 | 落点 |
|---|---|---|---|---|
| F10 | 金钱上限 | Block B +0x02 为 u16，实际钳 30000 | 1,000,000（`GameState.MONEY_CAP`）；原生存档写回时钳到 65535，超出部分只存 JSON 槽 | `GameState.add_money`、`TKSSaveCodec.from_state`、`Main._start_new_game` |
| F11 | 送信报酬（DEFINE 94109954） | `GetItem(10000,300)` | 600 两（×2）+ 全队 JP +50（`AddTeamJP(50)`，重制版专用指令） | `GameData.SCRIPT_PATCHES` + `ScriptVM` 的 `AddTeamJP` |

> 补丁在 `GameData._apply_script_patches()` 里改内存中的脚本文本，`game/assets/text/tkd_defines_sc.json` 保持原样，重新导出资源不会丢。

## G. 剧情与脚本

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| G1 | SCE 全部命令 0-82 | `script_command_mapping.md` | 每个 id 有实现 | PASS（TKD 实际使用的 58 个命令名全覆盖） |
| G2 | 空实现命令 | 同上 | SetHint/SetCursor/SetScene/Switch/Fix/Nop | PASS（SetCursor 接 Cur.JVG；Fix/Nop 原版即空） |
| G3 | 条件分支 + Else | `dword_755AAC` | Check* 嵌套与 Else 正确 | PASS |
| G4 | Flag/Var/Switch/Note/Result 数组与上限 | `40CB08/755E80/755E10/40DBF4` | 容量与钳制符合原版 | PASS |
| G5 | DefUnit 链推进（SetNowDef） | `4066F0`、`40B520.c:39-43`、`40EBD4`、`40BCC0`、`40BF88`、`409B30` | 阶段切换、等待/移动命令 PC 控制流、跨存档运行态恢复 | PART（阶段写入、越界归零、稳定 AST WORD 游标、原版 `raw[44]` DefUnit 与 DEFINE 一致性守卫、SetWait 当前/外部目标差异、WaitWalk busy 语义与停止未到目标后推进、`CheckTeam` 5 WORD 长度、War/MiniGame 分支内续播不重开前置交互、TalkB/pool1 确认与中止清理、确认期冻结 TalkA/自动调度、#1431/#1694/#1704 阶段回退隔离、真实 Main JSON/native SetWait/禁用实体跨存档续播及 35/35 全回归已通过；原始 SCE 字节码逐字节恢复、异常中断点和发行版移动阻挡分支仍未穷尽，见 `evidence/runtime_review/r04_setnowdef_semantics_20261113.md`、`evidence/runtime_review/r04_script_pc_resume_20261113.md`、`evidence/runtime_review/r05_runtime_raw_roundtrip_20261113.md`、`evidence/runtime_review/r05_setwait_save_load_20261113.md`、`evidence/runtime_review/r06_script_command_wait_semantics_20261113.md`） |
| G6 | 文本格式化标签 | `text_formatting_engine.md` | 颜色/换行/变量替换 | PASS |
| G7 | 全量脚本可跑通 | `validate all scripts` | 全地图实体脚本 0 未知命令 | PASS（静态扫描 58/58 已实现） |

## H. 音频 / 存档 / 输入

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| H1 | BGM 播放与循环 | `ui_menu_world_flow.md` | 场景/战斗音乐正确切换 | PASS |
| H2 | 音效库与播放 | `451C38` | 音效 id 全覆盖 | PASS |
| H3 | BGM/SFX 音量设置 | 系统页 | 音量滑杆实时生效 | PASS |
| H4 | 存档内容完整性 | `save_system_runtime.md` | 游戏与 TKMat 运行态跨格式持久化 | PART（单场景基础断言130项，另有6张代表性地图真实 Main 菜单矩阵450项；原版全部字段和发行版完整流程仍未穷尽，见 `evidence/runtime_review/r05_runtime_raw_roundtrip_20261113.md`、`evidence/runtime_review/r05_main_save_load_20261113.md`、`evidence/runtime_review/r05_main_save_load_matrix_20261113.md`） |
| H5 | 读档恢复场景与位置 | `41103C` | 读档回到存档点并恢复实体运行态 | PART（真实 Main 菜单 JSON/native-only 往返已在场景0/6/75/122/139/179通过，共450项，覆盖场景、控制实体、主角出生点/方向及非主角 TKMat 运行态；206图全量覆盖仍待验收，见 `evidence/runtime_review/r05_main_save_load_matrix_20261113.md`） |
| H6 | 键盘/鼠标输入 | `40B2D0` | 行走、菜单、对话均可用 | PASS |
| H7 | 全屏切换 | — | 可切换窗口/全屏 | PASS |

## H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据）

> 审查方式：REA（Ghidra 12.1.4）解析 `source/真三国群侠传/TKS.exe` PE 结构 + 全量脚本静态扫描 + `TKSkill.dat`/`WarPC.dat` 原始记录逐字段解码 + 真实存档 `Save/sav.N` 解压。
> 状态沿用 `PASS/PART/MISS`。编号 L 段为新增缺口，与 A–H 段并列。

### L. 数据层缺口

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| L1 | 场景 BGM 表 | `byte_755B74[250]`（存档 BlockA +0x5C，250 项） | 每场景 BGM 与原版存档表逐项一致 | **PASS**：`assets/data/scene_bgm.json` 由真实 sav.1 BlockA+0x5C 解出 250 项，`scene_default_music()` 直接查表 |
| L2 | 技能学习树字段入库 | `TKSkill` 字节 8–38 = 8×(ref_skill, weight) | 350 条技能的 8 组 `(ref, weight)` 可从 JSON 读取 | **PASS**：`extract_tks.py` 显式补 8 组 `ref_skillN/ref_typeN`，`tkskill.json` 255 条含前置；`GameData.skill_tree_ready()` 校验 |
| L3 | 技能类型语义 | `TKSkill.type`：0=指令 / 1=主动(装备加成) / 2=被动 / 3=移动 | 菜单 4 分类与技能槽按此分 | **PASS**：真实存档验证 6 槽 = `[type0, type0, type1, type1, type2, type3]`，与 `skill_slot_type()` 完全一致；技能页四页签改用 `TKSkill.type` |
| L4 | 技能状态字节打包 | WarPC[88..259] = 344×1 字节 | 学习状态 1/10/20/30/40 读写一致 | **PASS**（已按 `skill_id/2` + 移位读取） |
| L5 | WarPC 被动/装备技能槽 | WarPC[82..85] 装备技能、[86..87] 被动技能 | 6 槽全部生效 | **PASS**：`_apply_equipment_stats()` 汇总装备 attach_skill + 被动槽 + type2 技能，写 hp/mp/atk/def/hit/eva/spd/mov/atk_count/mp_reduce/special_flags/immunity/magic_def/exp_bonus/jp_bonus |
| L6 | 真实存档互通 | sav.1–9 二进制 LZSS | 可读原版存档（或至少能导入导出等价数据） | **PASS**：`core/save/TKSSaveCodec.gd` 实现原版 LZSS + BlockA/B/WarPC 读写，真实 sav.1 读出→写回字节级一致；存档同时写 `sav.N`，仅存原版文件时可直接导入 |

### M. 战斗系统缺口

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| M1 | TKKon 距离/范围/目标过滤 | `TKKon[0..5]`：exec_mode(距/形)、target_param(半径/扩散)、target_filter(格型/阵营) | 技能可选目标由 TKKon 决定 | **PASS**：`GameData.skill_kon_shape()` 解析 exec_mode/target_param/target_filter，`_choose_skill`/`_skill_effect_targets`/`_ai_try_skill` 均以 TKKon 为准（描述仅兜底） |
| M2 | 合击（44） | `4458B0:141` 联合邻近队友 | 相邻队友一起出手 | **PASS**：`_joint_attack()` 相邻队友联合出手 |
| M3 | 引导射击（75） | `4458B0:726` 联合所有弓箭手齐射 | 全场弓手参与 | **PASS**：`_joint_attack(adjacent_only=false)` |
| M4 | 殊死战（130） | `4458B0:676` 循环至一方死亡 | 攻击持续到分胜负 | **PASS**：`_death_match()` 双方互攻至一方倒下 |
| M5 | 打点（238） | `4458B0:466` 收买全部敌人 | 敌方转为中立/退场 | **PASS**：`_special_skill(238)` 按 60% 逐个收买退场 |
| M6 | 探宝（239） | `4458B0:500 → sub_42F8D4`，80/15/5 级联 | 摸取战利品入队 | **PASS**：`_treasure_dig()` 80/15/5 级联入队 |
| M7 | 陷阱技能（4–9） | `4458B0:90` 陷阱类型 = skill-3 | 战场放置陷阱并触发 | **PASS**：`_trap_cells` 布设 + `_check_trap()` 触发，334 飘浮免疫 / 337 解陷拆除 |
| M8 | 间谍（146）/直觉（240） | `4458B0:432,435` 显示宝物/陷阱 | 全场标记可见 | **PASS**：146 显示陷阱、240 显示宝物（overlay 标记） |
| M9 | 天变类 152–157 完整映射 | `4458B0:661` 写 `byte_95294D` | 6 个技能对应 6 种天候 | **PASS**：`weather_state_for_skill()` 152-157 → 1..6 完整映射 |
| M10 | 估价/审视/评量（234–236） | `4458B0:655` `byte_95294E` 位掩码 | 显示敌人情报 | **PASS**：234-236 汇总敌情到提示栏与战斗日志 |
| M11 | 逆势而行（125） | `4458B0:449` 行动时序取反 | 时序反向 | **PASS**：`_special_skill(125)` 反转 next_time |
| M12 | 设置障碍（197） | `4458B0:460` 放置障碍物 | 生成阻挡格 | **PASS**：`_obstacle_cells` 阻挡 + overlay 绘制 |
| M13 | 十八啦（243） | 当前发行样本4400DC随机入口、4458B0恢复后反噬 | 按战斗事务产生随机基础值，并核对施术者反噬/死亡时序 | **PASS（2026-11-13）**：已移除42A690四骰近似；按0..8生成0或40..110临时基础伤害，接入公共固定效果/法术减免路径，按角色TKKon恢复后的`hp_damage`处理反噬，并在战斗结束时跳过反噬。`original_logic_probe`覆盖9档随机映射、鲁肃TKKon#629反噬、最后敌人死亡边界；证据见[骰子核验](evidence/original_tks_a11_dice.md)。 |
| M14 | 辩才类 172–175 | `4458B0:537` 专属成功率公式 | 说服/劝诱/和解/囔嚷 | **部分修复，待核**：原先勇气/智慧几率和统一混乱的 PASS 结论错误；普通战斗抵抗、随机遭遇等级判定、172–175基本效果已接入，增援时序、随机序列与表现仍待核。见 [A24](BUGFIX_2013_REVIEW.md)。 |
| M15 | 修罗刀（136）额外代价 | 当前发行版4458B0/4400DC | 消耗50 HP、基础伤害加一半 | **部分接入，待核**：已修正烈阳变不额外倍伤；扣血、整数取整与完整伤害事务时序仍待核。见 [A16](BUGFIX_2013_REVIEW.md)。 |
| M16 | 破咒（94）豁免诅咒 | `4458B0:78` | 诅咒失败率不作用于 94 | **PASS**：破咒(94) 在诅咒判定中豁免 |
| M17 | 飚击（52）/移动射击（82） | `4355C4:73-82` 额外移动 | 攻击后可再移动 | **PASS**：52/82 置 `_extra_move_pending`，回合后再给一次移动 |
| M18 | 行动时序特判 132/133/79/121/1/117-119 | `43292C:52-75` | 时序惩罚按技能变 | **PASS**：`_skill_timing_penalty()` 132→1、133→2、79→−2、121/1/117-119→0、其余 3 |
| M19 | 技能伤害特判 118/128/58/45/53/137/49 | `43E980:80-145,277-353` | 每个公式独立 | **PASS**：118=3000、128=(Lv+1)/2×攻、58=Lv+Lv²/10、45/70/137 按失血比、53 按移动、49 背击、50 +10、136×1.5 |
| M20 | 诅咒/封印/禁制 对玩家技能的限制 | 状态 18/20/21 | 禁制不能放技能、封印不能放法术 | **PASS**：`_usable_skills()` 按 type/page 逐条过滤（禁制挡 type0，封印挡仙/方/异） |
| M21 | 战斗音效（TKAct 事件队列） | `TKAct.tail` 16 组 `[sound, frame]` | 命中/挥击按帧播放 | **PASS**：`attack_sound_events()`/`skill_sound_events()` 按 TKAct tail 帧延时播放，敌我皆播 |
| M22 | 战后经验公式 | `4400DC`：伤害经验 `2×dmg×(Lv+3)/3`，击杀个人 `HP×(Lv+3)/2`，池 `HP×(Lv+3)` | 逐项实现 | **PASS**：击杀个人 `HP×(Lv+3)/2`、池 `HP×(Lv+3)`、伤害经验 `2×dmg×(Lv+3)/3`、JP/金钱按原式 |
| M23 | special_flag 四枚戒指 | `43B7FC`：bit0 JP×2~3、bit1 战后全恢复、bit2 经验×2平分、bit3 经验独得 | 装备后结算变化 | **PASS**：bit0 JP×2~3、bit1 全恢复、bit2 经验×2 平分、bit3 经验独得 |
| M24 | exp_bonus / jp_bonus 战后加成 | `43B7FC:103,106` | 鬼才/天才加成 | **PASS**：`exp_bonus`/`jp_bonus` 按百分比追加 |
| M25 | 升级公式 | `43066C`：`exp_to_next = 8×Lv²+92`；六维 `stat/divisor+1`；速度 +1；上限 60 | 与原版逐级一致 | **PASS**：`exp_to_next=8×Lv²+92`、六维 `stat/divisor+1`、速度+1、上限 60 |
| M26 | 敌方等级成长 | `4302D8` 用 growth_early/mid/late | 属性从 Lv1 逐级成长 | **PASS**（`_scaled_enemy_stats` 已按 divisor 递推） |
| M27 | 战果码 TheEnd 与 TKObj 片尾 | `TKObj_analysis.md`：TheEnd(0/1/2)→100/101/102→先播 `TKObj.dat`（AVI）再显示 `00/04/05.gxp` | 片尾视频 + 原版结局图 | **PASS**：`EndingScreen` 改用 `gxp/00|04|05.png` 原版结局图；TKObj.avi 在存在 `.ogv` 转码时自动播放 |

### N. 菜单 / UI 缺口

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| N1 | SetCursor（363 次调用） | `sub_411BA4` 切换调色板/光标资源 | 光标贴图随场景变化 | **PASS**：`ScriptVM` 走 `MapScene.set_walk_cursor()`，按 Cur.JVG 块装载并支持 `group=-1` 还原默认光标 |
| N7 | 悬停指针块（可拾取物/出入口/NPC 各自的手型） | `sub_412390` → `sub_411BA4` → `sub_411D18` | 鼠标移到 type 110 显示抓取手势、type 10 显示门、NPC 显示对话气泡、不可走格显示禁止符、空地显示箭头 | **PASS（本轮）**：`GameCursor` 按 Cur.JVG 块绘制，`MapScene._update_walk_cursor` 逐分支复刻 `sub_412390`（详见 N3 段） |
| N2 | 技能页分类 | `438AFC` 组头 10/21/32 | 兵法/仙术/方术/武术 4 类 | **PASS**：四页签按 `TKSkill.type` 0/1/2/3（指令/主动/被动/移动），与指南 §4.3 一致 |
| N3 | 技能页名字前导空格 | `游戏菜单界面1比1复刻逆向指南 §4.3`：292/350 技能名带前导 ASCII 空格，`"%-10.10s%4d"` | 名字按字节原样、消耗右对齐 | **PASS**：`skill_display_name()` 保留前导空格，`_skill_name_field()` 按 10 字节补位后接消耗 |
| N4 | 菜单音效编号 | `指南 §4.3/§六`：点击=SSF 轨 0 | 所有点击播同一轨 | **PASS**：`Audio.play_menu_sfx()` 统一 SSF 轨 0 |
| N5 | 系统页第 5 项 | `_draw_system` 画了 5 行（`94+i`） | 5 个系统选项 | **PASS**：5 行全部有判定（2 音量行 + 存档/读档/离开） |
| N6 | 队伍页「记事/功绩/历史」 | 3 个页签 | 分页内容正确 | **PASS**：记事/功绩按 Note 值 1/2 分组并映射 TKT 11201/11401；团队页读 Block B 统计计数器 |

### O. 剧情 / 流程缺口

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| O1 | 开场过场可达 | `OpeningCutscene.gd` | 新游戏时播放 | **PASS**：`Main._start_new_game()` 在 `intro_stage==0` 时实例化并 await 过场 |
| O2 | 过场推进逻辑 | — | 空格/左键推进到下一段 | **PASS**：`_await_advance` 逐段等待 `_advance_requested`，Esc 才整段跳过 |
| O3 | 过渡黑屏 | 原版 `Logo1/Logo2/Title.avi` | 标题前播 Logo | **PART**：原始包内只有 TKObj.dat；Logo/Title.avi 缺失，无法复刻 |
| O4 | 结局片尾 | `TKObj.dat` + `00..07.gxp` | 见 M27 | **PASS**：见 M27 |
| O5 | 小游戏视觉 | `MG_*.gxp` + `MG_*.jvg` 共 7 套 | 用原版背景/精灵 | **PASS**：按类型加载 `gxp/MG_*.png` 作全屏背景（7 套齐全） |
| O6 | 小游戏 7 类规则 | `minigame_reverse_analysis.md` | 逐类规则一致 | **PART→本轮回补**：类型 1 棋盘几何改由 `MG_WA.gxp` 实测（4×5、格 62×67、缺口 x107..234=第1~2列），滑动语义修正为**一次一格**；`dword_4EAB7C` 方块形状表仍在 exe 加密 overlay 内不可读 |
| O7 | 天气 3 型 | `sub_405744`：粒子生成矩形 940×560（宽=640+2×150，高=480+2×40），行距 1712 | 雨/雪/雾粒子在屏幕外缘也生成 | **PART（已证实不可静态还原）**：本轮解析 `TKS.exe` PE 头确认 `.text` 仅到 VA 0x40B60D、文件末尾 541,233 字节为加密 overlay；`sub_405744` 与天气精灵资源都在 overlay 内，`0x4EAB7C`/`0x951378` 一类地址均超出文件范围，只能运行时 dump。粒子区仍在 940×560 |

### P. 脚本 / 地图缺口

| # | 功能 | 原版依据 | 验收标准 | 现状 |
|---|---|---|---|---|
| P1 | `War` 条件递归 | `40EB10` 战斗清空所有寄存器，条件里不能用 | `War` 只作语句 | **PASS**：`War` 条件分支改为恒假并只记一次日志 |
| P2 | End 模式 -1 / -4 / 5 | `script_command_mapping §4`：mode 0 恢复 PC，1-3 推进，4-6 清零，未定义报错；TKD 的负数是 16 位无符号值的有符号显示 | 特殊模式有定义 | **PASS**：`End(-1)` 在 VM 边界解码为模式 1（A 链递增），`End(-4)` 解码为模式 4（A 链清零），正模式 5 保持 B 链清零；#21/#34/#43 与真实 ScriptVM/MapScene 探针共 24 项通过，见 `evidence/runtime_review/r04_end_mode_semantics_20261113.md` |
| P3 | 实体类型 16 随机战斗 | `sub_4084E0` | 踩入按概率触发 | **PASS** |
| P4 | 实体类型 110 机关 | `sub_408B30` + `dword_755AC0[anim_set]` | 49 枚卦签 | **PASS** |
| P5 | `SetScene` 场景归属 | `sub_40BB70` 写实体场景 | 切场景后实体跟着走 | **PASS**：`scene_entities()` 已把 override `scene` 等于目标场景的实体纳入 |
| P6 | 全量脚本可跑通 | 1539 条 DEFINE | 0 未知命令 | **PASS**：59 个命令名全部实现，`SetCursor` 接 Cur.JVG、`End` 特殊模式补齐 |

## H3. 第三轮修复（2026-11-08 续）

| 类别 | 修复内容 |
|---|---|
| 数据层 | 原版 `sav.N` 读写（`core/save/TKSSaveCodec.gd`）：LZSS 窗口 4096/0x20/4078、双 Frame、BlockA 3432 + BlockB 5768 + WarPC 150722；真实 sav.1 读出→写回**字节级一致**；存档同时落 `sav.N`，读档在只有原版文件时自动导入 |
| 战斗 | 技能限制改逐条判定（禁制挡 type0、封印挡仙/方/异）；破咒(94) 豁免诅咒；修罗刀 ×1.5 + 自伤 50；十八啦按 sub_42A690 成对算点；枭雄刀/逆袭按 43E980 失血比；战斗音效敌我皆播（TKAct tail）；战后写胜/败/杀敌计数 |
| 菜单 | 技能页四页签 = `TKSkill.type`；组头红字；名字 `%-10.10s` 字节补位 + 消耗右对齐；记事/功绩映射 TKT 11201/11401；团队页读 Block B 统计 |
| 流程 | 结局改用原版 `gxp/00|04|05.png`（先播 TKObj 若已转码）；小游戏加载 `gxp/MG_*.png` 原版背景；`SetCursor` 支持 `group=-1`；`War` 条件分支恒假 |

## I. 判定优先级（本轮修复顺序）

1. **D6a** 战斗物品可选目标（直接影响可玩性）— ✅ 已修
2. **D20** 战斗 BGM — ✅ 已修
3. **D7a/D8** 状态补全 + 头顶图标 — ✅ 已修
4. **D19** 天候对技能加成 — ✅ 已修
5. **D13** AI 施法 — ✅ 已修
6. **H3** SFX 音量 — ✅ 已修
7. **G2** 空命令补齐 — ✅ 已修
8. **B5** 存档槽位对齐原版 — ✅ 原已是 9 槽
9. **D22** 召唤技能 — ✅ 已修
10. **D23** 特殊机制技能 — ✅ 已实现异位/陌上桑/泼风刀/锁足/缩地/必杀一击
11. **E5** 技能树前置校验 — ⬜ 待做（缺少 (ref, weight) 组表数据源）

## J. 本轮实际改动

| 文件 | 改动 |
|---|---|
| `core/data/GameData.gd` | 新增 `attack_anim()`（WarPC[525]→TKKon→TKAct）、`unit_skills()`、`skill_record()`、`status_icon_texture()`、`mu_frame_texture()`；加载 tkkon/tkact |
| `features/battle/BattleScene.gd` | 攻击块改用数据驱动；战斗物品可选目标；战斗 BGM；31 种状态效果与图标；天候加成；AI 施法；召唤技能；状态标签用原版名 |
| `core/audio/Audio.gd` | 新增 `set_sfx_volume()` |
| `core/state/GameState.gd` | 物品 `cause_mask` 施加状态 |
| `features/world/map/MapEntity.gd` | `set_hint()` / `set_walk_mode()` |
| `features/story/script_runtime/ScriptVM.gd` | `SetHint` / `SetScene` / `Switch` 由空实现改为实际行为 |
| `features/ui/GameMenu.gd` | SFX 音量滑杆接入 |
| `core/save/TKSSaveCodec.gd` | **新增**：原版 sav.N LZSS 编解码 + BlockA/B/WarPC 字段映射，读写往返字节一致 |
| `core/state/GameState.gd` | `save_native`/`load_native`/`native_save_path`/`_native_summary`；`has_save` 兼容原版文件 |
| `features/ui/EndingScreen.gd` | 改用 `gxp/00|04|05.png` 原版结局图，可播 TKObj 转码视频 |
| `features/ui/MinigameUI.gd` | 按类型加载 `gxp/MG_*.png` 原版背景，面板半透明让背景透出 |
| `features/ui/GameMenu.gd` | 技能页 type 分类/组头红字/`%-10.10s` 排版；记事功绩映射 TKT 11201/11401；存档页兼容原版 sav |
| `features/world/map/MapScene.gd` | `set_walk_cursor` 支持 `group=-1` 还原默认光标 |
| `features/story/script_runtime/ScriptVM.gd` | `War` 条件分支由自动获胜改为恒假 |

## L2. 第四轮修复（2026-11-08，数据层/技能/物品/升级 逻辑对齐）

> 本轮以真实 `sav.1` 的 WarPC 原始字值 + `warpc_schema.py` / `item_editor.py` / `kon_editor.py` / `编辑器逆向逻辑核验进度.md` 为依据，修复“实现存在但语义错位”的问题。

| # | 问题（修前） | 原版依据 | 修复 |
|---|---|---|---|
| L2-1 | `TKSSaveCodec` 的 HP/MP/装备/技能槽常量把**字节偏移当 word 索引**（`W_CUR_HP=10` 实为 word 5、`W_EQUIP_ID=146` 实为 word 73）；因读写对称，往返校验一直“通过”但字段全错 | `warpc_schema.py` HPMP/STAT/EQUIP_FIELDS 给的是**字节偏移**；真实 sav.1 word2=等级、w5=当前HP、w7=HP基础、w8=HP上限、w10=MP上限、w73..76=装备ID、w82..87=技能槽 | 常量改为字索引（`W_CUR_HP=5/6`、`W_HP_BASE=7`、`W_HP_MAX=8`、`W_MP_BASE=9`、`W_MP_MAX=10`、`W_EQUIP_ID=73`、`W_EQUIP_SKILL=82`、`W_PASSIVE=86`），并用真实 sav.1 解码验证（char1 lv36 / hp304 / 龙鳞剑+布甲 / 6 槽技能） |
| L2-2 | 空装备/技能槽写回会改写为 0，破坏原版存档字节 | 真实存档：未入队角色空槽=0，入队角色空槽=-1 | 空槽保持原字节，只有实际装备/技能才覆写；往返恢复“字节级一致” |
| L2-3 | 升级把 `max_hp/max_mp` 当成长基数，装备与被动加成每级再复利一次，数值爆炸 | `43066C`：成长字段是 WarPC[7][9][11][13][15][17] 的**基础值** | 新增 `base_hp/base_mp`；升级只成长基础值，`_apply_equipment_stats` 由基础值重算上限；读旧档时按等级回推 base |
| L2-4 | `make_character` 用 `*_cur` 当基础值，装备加成被重复叠加（读档+结算两次） | `42234C`：`*_cur = *_base + 装备/被动` | 基础值改取 `*_base`（空则回落 `*_cur`），当前值一律由结算得出 |
| L2-5 | 物品 `hp_inc` 用“当前上限”算百分比并同时加血，导致永久上限与回血混算 | `item_editor`：`≤1000` 固定、`>1000` 为**基础值**百分比 | 百分比以 `base_hp/base_mp` 为基数；`hp_inc` 只加上限，`hp_heal` 只加当前值 |
| L2-6 | 技能学习只写本技能=20/30，不向上游传播进度 | `41E248`：8 组 `(ref,weight)`，ref 状态 1..9 时 `+= weight`（≥10 可学） | `learn_skill` 逐组传播；weight==20 时本技能记 30 |
| L2-7 | 物品 `use_learn1/2` 直接“从零教会” | `41E40C`：只把 1..19 → 10（可学），不从零教 | 新增 `item_unlock_skill()` |
| L2-8 | 装备 `equip_learn` 直接加入技能栏；卸下不回退 | `42234C`：40 → 20/30（按 sub_count==-1）、1..19 → 10；`422EF4`：20/30 → 40，10..19 → 1 | 新增 `equip_learn_skill()` / `unequip_learn_skill()`，装/卸双向维护，卸下同时清技能槽与被动槽 |
| L2-9 | `WarPC[82..87]` 装备/被动技能槽未参与属性结算，`type1` 主动加成只能在技能列表里干看 | `422BBC`：装备槽 type1 与被动槽 type2/3 都计入属性 | 结算时合并 `skill_slots[82..85]`（type1）+ `passives` + 已学 type2，去重防叠加；`_sync_passives()` 保持 slots[4..5] 与 passives 一致 |
| L2-10 | 物品 `combat_flag`（四枚無X戒）从未生效 | `42234C`：`a2[33] |= TKItem[20]` | 结算时并入 `special_flags`，战后 JP×2~3 / 全恢复 / 经验×2 平分 / 经验独得全部接通 |
| L2-11 | 装备页八项对比恒为 0（用角色键 `def/eva/wis/mov` 读物品） | `item_editor` 字段为 `def_/dodge/spi/vit` | 新增 `ITEM_STAT_KEYS`；选中当前装备时对比“卸下”，正负号与箭头恢复意义 |
| L2-12 | 装备页候选只列背包，已穿的那件看不到，也无法卸下 | `422EF4` 换装/卸装 | 候选并入当前穿戴件；再点同一件=卸下；换装固定写入当前槽 |
| L2-13 | 队伍页“完成任务/特殊物品”直接显示原始计数（0~84），灵魂/兽元与胜败计数混用同一批槽 | `41A080:65` 收集度 = `100×计数/84`；`CheckTeam` case 10/11/12/13/15 与 Block B 0x167E/0x1680/0x163A/0x163C/0x163E 对位 | 新增 `COUNTER_*` 常量统一编号；收集度按 84 归一；灵魂/兽元改 16/17（0x1684/0x1686） |
| L2-14 | `apply_attribute` 把 1..4 当 HP/MP 等，实际是 WarPC[27..30] 五维；`CheckTeam case1/6` 语义错 | `40E11C`、`40E65C`：case1..4=智慧/仁德/勇气/医术，case5/6=当前HP/MP，case10/11=全局计数；`CheckTeam` case1=是否在队、case6=医术 | 按原版重写；`CheckMember` 增加 offset 参数（0=等级） |
| L2-15 | `TKKon.hp_damage` 全未使用（142 条为 -1，其余为固定/百分比/攻击力倍率档） | `kon_editor KON_FIELDS[4]`：-1=取攻击力、1..1000 固定、1001..2000 目标当前血百分比、2001..3000 攻击力+差值、>3000 倍率 | 新增 `_kon_hp_damage_multiplier()` 接入技能伤害；`hp_restore/mp_restore` 改为固定值或上限百分比（`_kon_resource_amount`） |
| L2-16 | 术法伤害不吃 `magic_def`，状态免疫掩码 `immunity` 未生效 | `4400DC` asm 1372-1567；`422BBC` type1 写状态抗性 | 技能按 `atk_type>=10` 走 `_reduce_magic_damage`；`_add_status` 按 `immunity` 位过滤 |
| L2-17 | 被动 307/308 远程反击、314 先发制人未接 | `422BBC` 反应组 2/4 | `_attack` 内加先发制人（近身前抢攻）与远程反击 |
| L2-18 | 战斗物品不看使用权限（战斗/非战斗场合位） | `41928C` + `item_editor` 位义（1=战斗 2=非战斗 4=主角限定） | 新增 `GameState.can_use_item(..., in_battle)`；战斗物品列表与菜单使用都过滤 |
| L2-19 | 技能页无法把技能从槽里取下，也无法指定装入某一槽 | `420844` case 3 | 点右侧槽内技能=卸下；有槽焦点时装入该槽，否则装第一个同类型空槽；`[82..83]` 指令槽不允许手动装卸 |
| L2-20 | `make_character` 的 `exp_next` 取记录里的 100（占位值） | `43066C`：`8×Lv²+92` | 初始即按公式计算 |

**验证**：`SANGUO_SELFCHECK=1` 全项通过（真实 sav.1 解码字段正确 + 写回 A/B/C 三段 `diff count=0`）；`SANGUO_BATTLE=1 SANGUO_BATTLE_AUTOPLAY=1` 自动战斗跑到 `result=1` 正常结算；菜单状态/队伍/物品/装备四页截图复核。

### 仍未对齐（需要 exe 或资源，本轮不臆造）

| # | 缺口 | 原因 |
|---|---|---|
| L2-X1 | `skill_levels`（技能强化等级）没有原版依据 | 反编译中未见“技能等级表”，TKSkill 也无等级字段；`upgrade_skill()` 目前只在内部使用，未上菜单 |
| L2-X2 | `TKSkill.trigger_prob` 的 50/75/100 特殊分支未实现 | 仅知“100 禁止附加状态”与被动反应参数复用该字，其余档位语义未在文档中钉死 |
| L2-X3 | `TKSkill.turn_shift` 速度相关系数未接入时序 | 公式为正/负两段但未确认作用时机（伤害路径另有判定） |

## L3. 第五轮修复（2026-11-08，战斗格子与单位错位）

| # | 问题（修前） | 原版依据 | 修复 |
|---|---|---|---|
| L3-1 | 战斗里所有单位都压在格子分割线上，不在格内 | 原版 `sub_4544EC(x, y, frame, …)` 对**所有** JVG 精灵统一用“绘制点 + 帧 `x_off/y_off`”；wm 地格帧 15 的 `y_off=-55`，即菱形底顶点落在格坐标上。重制版地格改用 `center + (-55,-28)`（按 110×56 居中），比同一格坐标上的单位整体低 27px = 半个格高，于是单位落在上一格的下沿 | `BoardOverlay._cell_sprite()` 改为读 wm 帧的 `x_off/y_off` 并用同一锚点绘制；新增 `_wm_frame()` 取帧元数据。角色无需改动，自动回到格内 |

**验证**：`SANGUO_BATTLE=1` 截图量像素——主角脚底 y=393.1，所在格菱形底顶点 y=393.8，误差 0.7px（缩放 0.945）；`SANGUO_BATTLE_AUTOPLAY=1` 自动战斗正常移动/攻击/结算。

## L4. 第六轮审查（2026-11-08，非战斗人物行走图与动作帧）

> 审查对象：地图（非战斗）状态下的角色精灵来源、8/4 方向帧组映射、行走动画节拍、锚点。

### L4-1 已确认正确（回归基线，本轮未改）

| 项 | 原版依据 | 现状 |
|---|---|---|
| 8 方向编号 | `sub_4075C0`：1=上 2=右上 3=右 4=右下 5=下 6=左下 7=左 8=左上 | `MapEntity.dir_from_vector()` 按 y 向下屏幕坐标顺时针生成，实机 8 向截图逐一比对：上=背面、右=右向、下=正面、左=左向，四个斜向均为中间态，无镜像 |
| 4 向 NPC 帧组 | `sub_4077E4:23-26` `dir_grp=(d13-1)>>1`；8 向 `dir_grp=d13-1` | `_resolve_frame_index()` 分组与除数一致（Cha 147 为 8 向 9 帧/向，Cha 2 等 707 个为 4 向 7 帧/向） |
| 帧锚点 | `sub_4544EC` 统一“绘制点 + 帧 `x_off/y_off`” | `_update_frame()` 用 `sprite.position = (x_off, y_off)`，`centered=false`。Cha 147 每帧 `y_off` 在 -99…-106 间浮动，即原版帧自带的重心抖动，非 bug |
| 阴影 | `sub_406864:37` 用 **Cha.JVG** 的 d55 帧（block0 帧 1/2）在主精灵前画 | `_update_shadow()` 固定取 `cha_frames(0)[shadow_id]`，与主精灵来源解耦，NPC 切 Ani 后阴影不变 |

### L4-2 本轮修复

| # | 问题（修前） | 原版依据 | 修复 |
|---|---|---|---|
| L4-2-1 | **297 个会动的 NPC 全部静止**：重制版对 type 200 一律用 `Cha.JVG` 的 `d51` 方向帧，`d70/d64` 从未被读取 | `sub_405CBC:146-158`：type 200 且 `d70==1` 时 `d16=sub_4540E8(dword_755AFC, d64)`（Ani.JVG 帧数）、`d14=d17+d65`（Ani 帧索引）；只有 `d70==0` 才走 `sub_4077E4` 的 Cha 方向帧。数据：980 个 type 200 中 297 个 `d70==1 & d9==4`（覆盖 111 个场景），全部有有效 Ani 块 | `MapEntity` 新增 `anim_set/moving_mode/use_ani/tick_frames/cycle_wait/hold_last`；`setup()` 按 `d70` 选帧源，`_frame_path()` 按 `use_ani` 切 `jvg/Ani/` |
| L4-2-2 | type 20 与新增的 Ani NPC 没有帧循环语义：只用固定 `ani_frame_seconds` 推进并取模，忽略 `d4` tick、`d66` 循环等待、`d69` 停末帧 | `sub_408704`：`++d17 > d68` 时 `d17=d67` 回起点，`d66>0` 随机 `random(d66)` 等待、`d66<0` 不循环，`d69` 非零停末帧 | 新增 `_advance_ani()`：按 `d4×60ms` 推进、越界回 `d67`、`d66` 随机停顿、`d69`/`d66<0` 保留末帧。`set_tick()` 改为写 `tick_frames`（原写 `ani_frame_seconds`，语义错位） |
| L4-2-3 | 行走帧节奏 `max(0.05, speed/900)` ≈ 117ms/帧，只有原版一半 | `sub_412BE8` 剧情地图主循环硬编码 `0x3C`=60ms/帧（`configs/animation_speed.json` 与 `patch_engine._patch_map_movement` 均以此常量定位）；实体 tick 与移动都按该帧推进 | 统一改为 `TICK_SECONDS=0.06`（`MapEntity` 常量化），玩家键盘行走、`walk_to` 路径行走、Ani 帧推进共用同一节拍 |
| L4-2-4 | `set_walk_mode()`（脚本 `Switch`）只存字段，不切帧源 | `sub_40CB90`：mode=1 用 Ani.JVG（`d9=4`）、mode=0 回 Cha.JVG 并重算方向帧 | `set_walk_mode()` 按 mode 切换 `use_ani` 与 `frames`，重算 `ani_start/ani_end`，重置帧相位；加 type 200 限定（原版只对 NPC 生效） |
| L4-2-5 | `set_ani()`（脚本 `SetAni`）对 `d70==0` 的实体不生效：只在 `block != ani_block` 时换帧，若 `block==-1`（脚本 44 次调用中多数传 -1）则什么都不做 | `sub_40C1A4:28`：`v9[9]=4`，即 SetAni 强制把实体切到 Ani.JVG | `set_ani()` 中 `block<0` 沿用记录 `d64`，统一置 `use_ani=true` + `anim_set=4` 并换帧源 |
| L4-2-6 | `set_cha_pic()` 在 Ani 模式下会覆盖帧表，把 NPC 打回 Cha 帧 | 原版 `sub_40D0CC` 只改 `d51` 立绘 ID，帧源仍由 `d70` 决定 | Ani 模式下只记录 `cha_block`，不换 `frames` |

**验证**：
- `SANGUO_SCENE=94` 场景 94 的 4 个 Ani NPC（ani 124/179/55/56）逐帧推进打印确认：`local 0→1→2…`，`frame` 同步，循环回绕正常；截图两个时刻逐像素差 23.2（背景静止），确认是精灵在动而不是背景。
- `SANGUO_SCENE=145`（17 个 Ani NPC）与 `SANGUO_SCENE=146/200/171` 截图无报错、无空精灵。
- `SANGUO_SCENE=30` 键盘行走：`dir=3 frame 18→19→20` 每 60ms 推进一帧（原每 117ms）；四个斜向 `dir=2/4/6/8` 实测与 `sub_4075C0` 编号一致。
- `SANGUO_SELFCHECK=1` 全部项通过；`SANGUO_BATTLE=1 SANGUO_BATTLE_AUTOPLAY=1` 自动战斗 `result=1` 正常结算。

### L4-3 仍未对齐（缺少可直接验证的原始依据）

| # | 缺口 | 原因 |
|---|---|---|
| L4-X1 | 地图行走的**每 tick 位移量**没有原版常量 | 位移在 exe 的加密 overlay 内（`.text` 只到 `0x40B60D`，`sub_412BE8` 与相关的 `sub_40B2D0` 输入处理不在此段），启动器补丁只证实“每帧推进一步、速度与帧率成正比”，未给出像素数。当前 `speed=105`（玩家）/`80`（type20）为保持操作手感的值，帧节奏已对齐，像素步长仍属估计 |
| L4-X2 | `d66` 随机等待的**随机源范围** | 文档记 `random(d66)`，未说明是 `[0,d66)` 还是 `[0,d66]`；当前用 `randi_range(0, cycle_wait)`（闭区间） |
| L4-X3 | 主角 Cha 147 每组 9 帧中“待机帧 vs 行走帧”的分界 | 9 帧是连续步态循环（相邻帧差 0.75~3.25，无静止帧），原版站立时 `d14` 固定为组首帧（`sub_4077E4` 的 `frame = base`），重制版同此行为；若原版站立另有 idle 帧未在数据中体现，则无从验证 |

## K. 后续待办（剩余全部为"原始资源缺失"类）1. **A12 天气精灵**：`sub_405744` 的天气精灵在 exe 加密 overlay 内，未在资源包中定位；当前用程序化粒子，生成区已对齐 940×560。
2. **O3 Logo/Title.avi**：原始发行包内**只有** `TKObj.dat`，`Logo1/Logo2/Title.avi` 不存在，无法复刻。
3. **O6 类型 1 铁笼机关**：原版方块形状表 `dword_4EAB7C[]` 在 exe 内，未导出；当前实现为 5×4 数字滑块。
4. **M27 片尾视频**：`TKObj.avi` 为 MPEG-4/ADPCM，Godot 只能解 Theora；如需播放需外部转码成 `TKObj.ogv`（代码已支持自动加载）。

## L8. 第十轮修复（2026-11-09，受控实体 dword_755B5C 接入）

> 前九轮遗留：`MapScene` 把「玩家」硬编码成 TKMat `#0`，原版 `dword_755B5C`（受控实体）从未读写。
> 这是读代码时发现的逻辑缺口，不在原审查清单里。

| 项 | 原版依据 | 修前 | 修后 |
|---|---|---|---|
| 受控实体字段 | `dword_755B5C`：`sub_40C7CC` 写、`41103C:49` 读档定位；存档 BlockA `+0x44` | `A_CURRENT_CHAR` 常量定义了但全工程零引用 | `TKSSaveCodec` 读写该字段；`GameState.controlled_entity` 贯穿 JSON 存读档与 `sav.N` 原生读写 |
| 实体解析 | 同上 | `player = entities.get(0)` | 先取 `controlled_entity`，该实体不在本场景时回落 `#0` 并回写 |
| SetPlayer 语义 | `sub_40C7CC`：`a1 >= 0x1770`(6000) 报错；`dword_51AF40[96*a1] != 200` 报 Species error | 只改本次 `player`，切场景即失效，也不进存档 | 校验 id<6000 与 `entity_type == 200`；通过后写 `GameState.controlled_entity` |
| 玩家坐标同步 | `sub_407070` 对 `dword_8242E0`（=受控实体）写坐标 | 硬取 `entities.get(0)` | 取当前 `player` |

**验证**：
- `SANGUO_SELFCHECK=1`：A/B/C 三段 `diff count=0` 保持；新增断言 `native current_char=448 (expect 448)`，证明该字段能过真实 LZSS 原生存档往返。
- 端到端：`SANGUO_SCENE=98` 起步 → 运行中 `SetPlayer(430)` → 存档 → 两种格式均写入（JSON `controlled_entity=430`、`sav.9` 的 BlockA `+0x44=430`）→ 读档回来 `controlled=430 / cha=66 / pos=(307,401)`，与 TKMat 里实体 430 的原始数据一致。
- 反例归因（记录以免误判）：把受控实切到 448 时会立刻跳场景 0。查原始 TKMat 确认 448 位于 `(151,556)`，正落在传送点 #428 的包围盒 `(0,502,200,120)` 内，目标是场景 0 的 `(2322,309)` —— 属原版数据行为，不是 bug。
- 回归：场景 2/98/145 零报错；自动战斗 `result=1`。

**仍未做**：`SetCamera`（`sub_40C7CC` 同族的相机目标）目前只影响 `camera_target`，不持久化；原版是否随存档保留未在反编译中确认，故不动。

---
## L7. 第九轮修复（2026-11-08，主角全局可见性与化妆造型 / 铁笼机关几何）

> 前一轮已确认：#0 是**全局实体**（TKMat `scene=-1`，全表仅 #0/#1921/#1949 三条），所以「每个场景都有主角」是原版行为。
> 本轮修的是「什么时候可见」与「造型是哪一套」。

### L7-1 主角开局应隐藏，召唤动画结束后才出现

| 项 | 事实 |
|---|---|
| 原版依据 | `DEFINE 2818048`「招唤法术」（桃源乡场景 2、type5 实体 #43 触发）：第 31 行才是 `SetVisible(0,1)`，前面是三名散仙实体 38/39/40 的 `SetEnabled` 与 41/42 特效 |
| 修前 | `GameState.set_entity_state()` 对 `id == 0` 直接 return，`MapScene.load_scene()` 也只对 `entity_id != 0` 应用 override → 主角在召唤动画里就已经画在场上 |
| 修后 | `set_entity_state` 允许写 #0；`reset_new_game()` 置 `entity_overrides[0] = {visible:false, enabled:false}`；`load_scene()` 对 #0 也应用 override |

### L7-2 化妆后造型应持久（Cha 147 → Cha 1）

| 项 | 事实 |
|---|---|
| 原版依据 | `DEFINE 19791872`「第二段剧情」（场景 3、实体 #302）第 2821 行 `SetChaPic(0,1)`；原版 `sub_40D0CC` 写实体表 `d51`，随存档 Frame1（TKMat 快照）保留 |
| 数据佐证 | 解 `source/真三国群侠传/Save/sav.0~9` 的 Frame1：**十份存档实体 #0 全部 `pic=1`**，而静态 `TKMat.Dat` 是 `147` |
| 修前 | `ScriptVM` 的 `SetChaPic` 只改当前 `MapEntity`，切场景即回退 |
| 修后 | `SetChaPic` 同时写 `entity_overrides[id].cha_pic`；`load_scene()` 用它对 #0 复原造型 |

**验证**：
- `SANGUO_SCENE=2` 截图：召唤期间主角不可见，场上只有南华老仙。
- `SANGUO_AUTO=1` 跑到 26 秒截图：主角以 **Cha 147（蓝发白衣）** 出现，三仙在场。
- 构造 `entity_overrides["0"].cha_pic=1` 的存档 → `SANGUO_LOAD_TEST=2` 截图：主角渲染为 **Cha 1（成年胡须）**，跨场景保留。

#### L7-2b 补：造型必须写回 TKMat 帧，而不是只活在 JSON 存档

上一轮只补了 `entity_overrides`，而 **原生 `sav.N`（Frame1 = TKMat 快照）没有这个字段**：
一旦走 `load_native()`（原版存档互通 / JSON 缺失时的回落），造型就退回 147。

| 项 | 事实 |
|---|---|
| 原版依据 | `sub_40D0CC`（unpacked exe）实际写的是**一整组派生字段**：`d51=block`、`d52=Cha 全局块首帧`（`45410C`）、`d16=帧数/d53`（`4540E8`）、`d17=min(d17,d16-1)`、`d14=d52+组索引*d16+d17`；并且入口先校验记录 `d0==0xC8(200)` |
| 数据佐证 | 真 `sav.1` 的 #0 记录：`d13=2 d16=9 d51=1 d52=3 d17=0 d14=12`，与 `d14=d52+(d13-1)*d16+d17` 完全吻合（块 1 全局首帧=3） |
| 数据佐证 2 | 全表比对 `sav.1` Frame1 与静态 `TKMat.dat`：**只有 #0(147→1) 与 #2306(170→4) 两条 d51 不同**，两条都是 type=200，与 `sub_40D0CC` 的 `0xC8` 守卫一致 |
| 修前 | `save_native()` 原样透传旧 Frame1；`load_native()` 完全不读 TKMat |
| 修后 | `save_native()` 遍历 `entity_overrides` 中带 `cha_pic` 的实体，按上述公式重写该记录的 d51/d52/d16/d17/d14（并在空表时补合法 d53/d13）；`load_native()` 反过来比对存档 d51 与静态表，只给**变过造型**的 type=200 实体写 override |

**验证**（`SANGUO_DRESSCHECK=1`，全部通过）：
```
[dress] after SetChaPic(0,1): cha_block=1
[dress] after scene reload:   cha_block=1
[dress] save/load ok=true     override_after={ "cha_pic": 1, ... }
[dress] native-only ok=true   sav_fields={ "d13": 1, "d14": 3, "d16": 9, "d17": 0, "d51": 1, "d52": 3, "d53": 8 }
[dress] after native load+mount: cha_block=1
[dress] scene 2 / 3 / 12:        cha_block=1
[dress] pre-dress sav load=true  override={}                     ← 反方向：读旧档要退回原造型
[dress] after pre-dress load+mount: cha_block=147 expected=147
```
（`d14=3` 是因为测试时机无方向数据、`d13` 被补成 1；真存档里 `d13=2` 时按公式得 12。）

`load_native()` 在折 override 前会先清掉所有残留的 `cha_pic`，否则先读换装档、
再读换装前的档时造型会赖在 Cha 1（原先 `entity_overrides` 只在 JSON 存档里整体替换，
原生读档不碰它）。上表最后一组即为这项的回归验证。

**真实剧情跑通**（`SANGUO_DRESSSCRIPT=19791872`，跑完整段南华换装 DEFINE）：
```
[cha] define-start  scene=3 cha_block=147
[cha] define-end    scene=3 cha_block=1    ← SetChaPic(0,1) 生效
[cha] after-mount   scene=2 cha_block=1
[cha] after-mount   scene=3 cha_block=1
```
窗口截图确认主角为**古代装束（蓝发、古袍、腰带）**，站在南华老仙身前。

### L7-3 铁笼机关（小游戏类型 1）

| # | 问题（修前） | 依据 | 修复 |
|---|---|---|---|
| L7-3-1 | 棋盘比木框宽、左侧溢出 | `MG_WA.gxp` 实测：木框内区 x36..297 / y66..407；`MG_WA.JVG` 四块为 62×67 / 124×67 / 62×134 / 124×134 → 格就是 62×67（4×62=248、5×67=335） | `T1_CELL` 59→62；`BODY_ORIGIN[1]` (42,66)→(43,69)、`BODY_SIZE[1]` (254,341)→(248,335) |
| L7-3-2 | 注释写「底边 x93..252 为缺口」，与美术不符 | 实测底边木条只有 x46..107 与 x234..297 两段 | 缺口实为 **x107..234**，正好第 1~2 列；胜利格 `(1,3)` 本来是**对的**，只是注释错 |
| L7-3-3 | 点击是「一路滑到底」，导致关卡无解 | `sub_42B464`/`sub_42C650`：一次点击移动一格 | 改成单格移动。用位棋盘 BFS 外部验证：原布局在**单格语义下可解（116 步）**，在滑到底语义下**不可达** |

**验证**：把 BFS 求得的 116 步回放进游戏逻辑，末态 `hero_cell=(1,3)`、`_failed=true`（胜利判定正确触发）；7 种小游戏逐个 `SANGUO_MINIGAME=1..7` 启动零报错。

---
## L6. 第八轮修复（2026-11-08，NPC 攻击自己/队友的真正根因）

> 第七轮（L5）只修了 `_ai_try_skill` 里 `victim` 的赋值与效果区阵营池，用户复测仍报「NPC 会攻击自己及其他 NPC」。
> 本轮用 `SANGUO_BATTLE_DEBUG` 在两个关键点加探针（`_ai_try_skill` 的施法目标、`_apply_damage` 的敌我判定）拿到真因。

| # | 问题（修前） | 原版依据 | 修复 |
|---|---|---|---|
| L6-1 | **纯增益技能也在造成伤害**。`_kon_hp_damage_multiplier` 对 `hp_damage == 0` 返回 `1.0`，于是 `_execute_skill` 的非治疗分支拿通用攻击力公式照样开打。探针实测 `skill=84`（集中）`caster=盗贼大汉 victim=盗贼大汉 same=true`，即 NPC 对自己放增益却扣血 | `TKKon.hp_damage`：`0` = **本技能不造成气血伤害**；16..20、84..88、97、160 这批 `faction=1` 的技能只有 `inflict_status` 位、`hp_damage` 全为 0，属纯增益（集中/刚体/无视/云身…） | 新增 `is_damaging := hp_damage != 0`；非治疗分支在 `is_damaging == false` 时 `extra_hits = 0`，只走状态位，不再进伤害循环 |
| L6-2 | AI 把纯增益当成攻击技能：用「到敌方距离」做射程判定，选出的技能再指向敌方 | 同上，`faction=1` 且 `hp_damage=0` 的作用域是施法者同阵营 | `_ai_try_skill` 新增 `is_buff` 分类：不参与敌方距离判定，选中后 `victim` 固定为同阵营（`buff_pick` 分支） |
| L6-3 | 治疗候选只在施法者自己身上判 60% 阈值（L5-3 的残留） | `43D8B0` faction=1 作用域 = 施法者同阵营 | 由 `_ai_heal_target()` 选同阵营中血量比例最低者 |

**验证（本轮改用「反向探针」，不只看选目标，直接看有没有真的掉血）**：
在 `_apply_damage` 里对「`target.ally == attacker.ally`」的情况打印 `FRIENDLY-FIRE`。
- 修前：`skill=84` 类增益会让 `same=true` 的自伤出现在伤害路径上。
- 修后：`SANGUO_BATTLE=1 SANGUO_BATTLE_AUTOPLAY=1 SANGUO_BATTLE_DEBUG=1` 的 battle 1 / 5 / 20（`SANGUO_BATTLE_LEVEL=12`）三轮连跑 55–70 秒，`FRIENDLY-FIRE` 计数全部为 **0**；增益技能探针显示 `skill=84 victim=自己 same=true heal=false`（合法的自我增益，且不再扣血）；战斗均正常 `result=1` 结算。
- `SANGUO_SELFCHECK=1` 的 A/B/C 三段 `diff count=0` 保持通过。

## L5. 第七轮修复（2026-11-08，战斗面向与 AI 敌我目标）

| # | 问题（修前） | 原版依据 | 修复 |
|---|---|---|---|
| L5-1 | 敌方施法会打**自己**：`_ai_try_skill` 里 `victim` 无条件取施法者自身，实测 `盗贼大汉 skill=89 same_unit=true`、`盗贼喽喽 skill=51 same_unit=true`，攻击动画 `delta=(0,0)` | `sub_43E980 §5.3`：对自身非致命 `-300`、致命 `-3000`；同阵营 `v41 -= 命中+伤害`，敌对才 `+=`。AI 穷举后的最优解不可能是自己 | 非治疗技能改为取 `target`，若其已死或与施法者同阵营则回落 `_nearest_foe`；治疗走新增 `_ai_heal_target()` |
| L5-2 | 效果区阵营池写死玩家视角：`_skill_effect_targets` 用 `_living_allies()/_living_enemies()`，敌方施法时"同阵营"取到了玩家队 | `sub_43D8B0:162-195` 以 **施法者** 的 `byte_9DF761` 分组比较（异组=对立），faction 0=对立/1=同/2=任意 | 新增 `_side_of_caster(caster, same)`；`_skill_effect_targets` 与 `_execute_skill` 的全场群体分支都按 `shape.faction` 相对施法者取池 |
| L5-3 | 治疗只看施法者自己 HP ≥60% 就跳过，会治疗的单位从不救残血队友 | `sub_43D8B0` faction=1 作用域是施法者同阵营；`sub_43E980` 对同阵营给正值 | 候选评分改为同阵营中血量比例最低者，按缺口比例排序 |
| L5-4 | 面向会退化成背面：`_dir_group` 传入 `(0,0)`（同格，如治疗自己）时落到 `return 1 if sy>0 else 0` 分支，返回 0=背面 | `sub_449F84` 只在有 `target-current` delta 时定朝向 | 新增 `_facing_toward()`：delta 为 0 返回 -1，调用方 `_face_unit()` 忽略即保留原朝向 |
| L5-5 | 被攻击者要等攻击动画播完才转身，画面上先挨打再回头 | `sub_449F84` 在移动/出手开始时写 `byte_9DF446` 朝向 | `_play_attack_anim` 在出手瞬间同时给攻守双方定朝向并 `_set_unit_frame(force)` |

**验证**：`SANGUO_BATTLE=1 SANGUO_BATTLE_AUTOPLAY=1 SANGUO_BATTLE_DEBUG=1` 连跑 45–75 秒，
打印 `same_unit= / atk_ally= / tgt_ally=`：修后全程 `same_unit=false`，敌方技能全部 `atk_ally=false tgt_ally=true`，
且 `skill=89`（治疗）出现时 `same_unit=true` 属合法的自我治疗；战斗正常跑到 `result=1` 结算。
`SANGUO_SELFCHECK=1` 的 A/B/C 三段 `diff count=0` 与各项自检保持通过；`SANGUO_SCENE=145` 地图场景无报错。

## N3. 鼠标指针（Cur.JVG + 悬停换块）—— 2026-11-11

原版指针不是系统光标，而是 `Cur.JVG` 的贴图，块号由每帧的悬停判定决定。本轮按反汇编逐条复刻。

### 依据（TKS.exe 解包镜像，逐条对照）

| 地址 | 作用 |
|---|---|
| `sub_411BA4(块号, 间隔)` @0x411BA4 | 块号<0 直接返回；同块跳过；否则取块首帧(45408C)/块帧数(4540E8)，清零帧计数 |
| `sub_411C0C(显隐)` @0x411C0C | 写 `dword_4E7CF0`（`.data` 初值 1） |
| `sub_411D18(目标面)` @0x411D18 | `if(!0x4E7CF0) return`；`sub_4544EC(Cur.JVG, 鼠标X, 鼠标Y, 帧, dst, -1)`；每画一次帧计数+1，满间隔换帧、末帧回卷 |
| `sub_412390` @0x412390 | 每帧：`sub_410B74(2)` 求命中 → 取 L2 掩码 → 选块号 → `sub_411BA4(块号, 3)` |
| `sub_410B74(2)` @0x410B74 | 拾取缓冲 `word_78E276` 命中；未命中则对 `d9(anim_set)==0` 的实体做 bbox + `flags&1/&4` + `d50` 掩码兜底 |
| 脚本 opcode 16 `SetCursor` @0x40F422 | `sub_411BA4(参数2, 参数3)` + `sub_411C0C(参数4)` |

### 选块规则（`sub_412390` 逐分支）

```
命中实体：
  !(flags & 1)                      → 不改块
  type==10 && d62>0                 → 块 0（锁着的门 = 禁止符）
  d8 != 0                           → 块 d8
  type ∈ {5,20,110,200}             → 块 1（箭头）
  其它                              → 不改块
未命中：
  L2[鼠标格] > 0                    → 块 1（箭头）
  L2[鼠标格] == 0                   → 块 0（禁止符）
```

### 数据事实（`tkmat.json` 全量 2477 条）

| 类型 | n | d8 (cursor_id) |
|---|---|---|
| 110 可拾取物 / 隐藏物品 | 50 | **全部 = 4**（Cur.JVG 块 4 = 张手抓取，4 帧） |
| 10 出入口 | 395 | 388 条 = 3（门，3 帧开合） |
| 200 NPC | 980 | 517 条 = 2（对话气泡，3 帧） |
| 5 / 15 / 16 | 632 | 多为 0 → 箭头或保持不变 |

`d9(anim_set)`：type 5/10/15/16/110 全为 0（无精灵 → 走 bbox 兜底）；type 20/200 有精灵（走逐像素掩码）。

### 本轮改动

| 文件 | 改动 |
|---|---|
| `features/ui/GameCursor.gd` | **新增**：Cur.JVG 指针节点（CanvasLayer 120、`PROCESS_MODE_ALWAYS`、接管时 `MOUSE_MODE_HIDDEN`）；`set_block/set_shown/set_active`，按 `tick×间隔` 换帧并在末帧回卷 |
| `features/world/map/MapScene.gd` | 删掉旧的 `_cursor_sprite` 自绘逻辑；`_update_walk_cursor` 逐分支复刻 `sub_412390`；`_cursor_hit_entity` 按「有精灵→不透明像素 / 无精灵→bbox+flags+d50 掩码」判定，遍历顺序按 `(d29, 背景/普通/前景, pos_y)` 从末位（最前）向前找 |
| `features/world/map/MapEntity.gd` | 新增 `cursor_id`（读 d8） |
| `app/main/Main.gd` | 挂 `GameCursor`；`SANGUO_CURSOR_AT` / `SANGUO_CURSOR_DEBUG` 验收钩子；回标题交还系统指针 |

### 验收（实机截图 + 日志）

`SANGUO_SCENE=12 SANGUO_CURSOR_AT="313,330@1;443,420@4;360,359@5.5;240,300@7" SANGUO_CURSOR_DEBUG=1`：

```
[cursor] block=1 frames=1 png=b001/f0000.png   # 默认食指箭头
[cursor] block=4 frames=4 png=b004/f0000.png   # 隐藏物品 #903 → 张手抓取
[cursor] block=2 frames=3 png=b002/f0000.png   # NPC #1089 → 对话气泡
[cursor] block=3 frames=3 png=b003/f0000.png   # 传送门 #4312 → 门
[cursor] block=0 frames=1 png=b000/f0000.png   # 不可走格 → 禁止符
```

截图核对：隐藏物品上显示白手套抓取手势（块 4 首帧），空地显示食指箭头（块 1），
系统指针已隐藏、无重影；标题页不接管指针，仍用系统光标。

2026-11-12原版核验更正：M13先前的四骰算分PASS已撤回。`42A690`是赌博小游戏，战斗243由`4400DC`独立抽取；`4458B0`反噬读取的是公共事务恢复后的原始效果字段。历史实施日志保留作追溯，当前状态以M13及`BUGFIX_2013_REVIEW.md`为准。
