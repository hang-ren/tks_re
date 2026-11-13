# 原版功能全集与复刻覆盖基线（C1 v1）

> 生成日期：2026-11-13。该文件以 `game/assets/data`、`game/assets/text`、地图资源索引和现有功能审计为基线。数据记录数量只说明原版条目已解析，不等于对应行为已完成。2013 强化版逆向代码不在来源范围内。

## 量化规则

- `implemented`：当前有实现且本轮存在运行或静态证据。
- `implemented_pending_verification`：旧审计标为 PASS，但本轮尚未重新取得对应运行证据。
- `partial`：实现存在，但有已知缺口、视觉/时序未对齐或证据不完整。
- `bug`：已有实现与原版证据冲突，需优先修复。
- `intentional_deviation`：重制版明确保留的功能/数值差异，单独统计，不计入原版一致覆盖。
- 数据集单独统计，不能与行为项相加为一个百分比。

## 当前行为项统计

| 状态 | 数量 |
|---|---:|
| implemented | 21 |
| implemented_pending_verification | 116 |
| partial | 8 |
| bug | 1 |
| intentional_deviation | 2 |
| missing | 0 |
| unclassified | 0 |

## 原版数据与资源分母

| 稳定 ID | 原版目录/表 | 条目数 | 当前意义 |
|---|---|---:|---|
| DATA-SCENE_BGM | `game/assets/data/scene_bgm.json` | 250 | 场景音乐表; parsed_reference |
| DATA-TKMAT | `game/assets/data/tkmat.json` | 2477 | 地图实体记录; scene_count=202; type_counts={5: 395, 10: 395, 15: 67, 16: 170, 20: 420, 110: 50, 200: 980} |
| DATA-TKITEM | `game/assets/data/tkitem.json` | 600 | 物品记录; parsed_reference |
| DATA-WARPC | `game/assets/data/warpc.json` | 143 | 人物/敌人 WarPC; parsed_reference |
| DATA-TKSKILL | `game/assets/data/tkskill.json` | 350 | 技能记录; type_counts={0: 258, 1: 51, 2: 28, 3: 13} |
| DATA-TKKON | `game/assets/data/tkkon.json` | 650 | 技能效果/目标记录; parsed_reference |
| DATA-TKACT | `game/assets/data/tkact.json` | 650 | 动作记录; parsed_reference |
| DATA-WARDATA | `game/assets/data/wardata.json` | 219 | 战斗配置; battle_count=219 |
| DATA-WARWAY | `game/assets/data/warway.json` | 100 | 战场地图; parsed_reference |
| DATA-TKSHOP | `game/assets/data/tkshop.json` | 240 | 商店库存记录; area_count=6 |
| DATA-TKDEFUNIT | `game/assets/data/tkdefunit.json` | 1541 | 脚本 DEFINE 链; parsed_reference |
| DATA-TKD-DEFINES | `game/assets/text/tkd_defines_sc.json` | 1539 | 脚本文本/DEFINE 正文; parsed_reference |
| DATA-TKT-TEXT | `game/assets/text/tkt_sc.json` | 14438 | 原版文本表; parsed_reference |
| DATA-MAP-SCENES | `game/features/world/map/scenes` | 206 | 地图 TSCN 场景; scene_nodes_present |
| DATA-GRP-SC | `game/assets/grp/sc/manifest.json` | 214 | SC 地图资源索引; parsed_reference |
| DATA-GRP-WSC | `game/assets/grp/wsc/manifest.json` | 83 | WSC 战斗地图资源索引; parsed_reference |
| DATA-JVG | `game/assets/jvg` | 34265 | JVG 帧资源; frame_set_extracted |
| DATA-GXP | `game/assets/gxp` | 20 | GXP 背景/界面资源; resource_set_extracted |

## 行为清单

| ID | 系统 | 原版功能 | 状态 | 证据级别 | 原版依据 |
|---|---|---|---|---|---|
| A1 | A. 场景与世界地图 | 场景加载（SC/GRP 背景 + 遮罩） | implemented | runtime_or_static_evidence | `scene_grp_mapping.md` |
| A2 | A. 场景与世界地图 | L2 逐像素碰撞层 | implemented | runtime_or_static_evidence | `mat_editor/` L2 说明 |
| A3 | A. 场景与世界地图 | 实体类型调度 | implemented_pending_verification | legacy_audit_only | `409618.c`、`405CBC.c` |
| A4 | A. 场景与世界地图 | 全部实体类型覆盖 | implemented_pending_verification | legacy_audit_only | `tksexe/entity_map_event_system.md` |
| A5 | A. 场景与世界地图 | 传送点 / 场景边界切换 | implemented | runtime_or_static_evidence | `40B2D0` |
| A6 | A. 场景与世界地图 | 实体碰撞盒（raw[18..21]） | implemented | runtime_or_static_evidence | WarPC/TKMat |
| A7 | A. 场景与世界地图 | 交互距离（raw[15]） | implemented_pending_verification | legacy_audit_only | `mat_editor` |
| A8 | A. 场景与世界地图 | 门/栅栏路径线（type10, raw[62..]） | implemented | runtime_or_static_evidence | `405CBC` |
| A9 | A. 场景与世界地图 | 随机战斗区（type16） | implemented | runtime_or_static_evidence | `mat_editor/随机战斗机制逆向分析.md` |
| A10 | A. 场景与世界地图 | 隐藏拾取点（type110，49 枚卦签） | implemented | runtime_or_static_evidence | 实体类型文档 |
| A11 | A. 场景与世界地图 | 摄像机跟随 / SetCamera / SetView / SlideTo | implemented_pending_verification | legacy_audit_only | `40C854/40C8E0/40C9E8` |
| A12 | A. 场景与世界地图 | 天气（SetWeather 类型+开关） | partial | known_gap_or_incomplete_runtime_evidence | `40D2A0` |
| A13 | A. 场景与世界地图 | 场景 BGM 表（byte_755B74） | implemented | runtime_or_static_evidence | `ui_menu_world_flow.md` |
| A14 | A. 场景与世界地图 | 地图动画物件（SetAni） | implemented_pending_verification | legacy_audit_only | `40C1A4` |
| A15 | A. 场景与世界地图 | 阴影 / tick / 朝向 | implemented | runtime_or_static_evidence | `40C428/40C388` |
| B1 | B. 界面与流程 | 标题画面 | implemented_pending_verification | legacy_audit_only | `TitleMenu.gxp` |
| B2 | B. 界面与流程 | 开场动画/过场 | implemented_pending_verification | legacy_audit_only | `OpeningCutscene.gd` |
| B3 | B. 界面与流程 | 过场可跳过与可达 | implemented_pending_verification | legacy_audit_only | — |
| B4 | B. 界面与流程 | 主菜单六页签 | implemented_pending_verification | legacy_audit_only | `ui_menu_world_flow.md`、`游戏菜单界面1比1复刻逆向指南.md` |
| B5 | B. 界面与流程 | 存档页与槽位数 | implemented | runtime_or_static_evidence | `save_editor/TKS存档系统硬编码分析报告.md` |
| B6 | B. 界面与流程 | 对话框（立绘/打字机/翻页） | implemented_pending_verification | legacy_audit_only | `40A220/40AEF4` |
| B7 | B. 界面与流程 | 对话选项（MenuTalk） | implemented_pending_verification | legacy_audit_only | `40B710` |
| B8 | B. 界面与流程 | 系统提示（SysTalk）/黑屏文字（BlackTalk） | implemented_pending_verification | legacy_audit_only | `40B1B4/40B05C` |
| B9 | B. 界面与流程 | 姓名输入（ShowMenu type0） | implemented_pending_verification | legacy_audit_only | `40D2D0` |
| B10 | B. 界面与流程 | 商店界面（BuyMenu） | implemented_pending_verification | legacy_audit_only | `40D804`、`shop_editor/` |
| B11 | B. 界面与流程 | 结局画面 | implemented_pending_verification | legacy_audit_only | `TheEnd` |
| B12 | B. 界面与流程 | 小游戏界面 | implemented_pending_verification | legacy_audit_only | `minigame_reverse_analysis.md` |
| B13 | B. 界面与流程 | 菜单音效 | implemented_pending_verification | legacy_audit_only | `Mu.jvg` |
| C1 | C. 人物与队伍 | WarPC 527 字段解析 | implemented_pending_verification | legacy_audit_only | `warpc_editor/warpc_schema.py` |
| C2 | C. 人物与队伍 | 队伍上限 | implemented_pending_verification | legacy_audit_only | `warpc_editor/` |
| C3 | C. 人物与队伍 | 入队 / 离队（TeamMember） | implemented_pending_verification | legacy_audit_only | `40DA00` |
| C4 | C. 人物与队伍 | 成长曲线（early/mid/late） | implemented_pending_verification | legacy_audit_only | `43066C` |
| C5 | C. 人物与队伍 | 经验曲线（8Lv²+92） | implemented_pending_verification | legacy_audit_only | `43066C` |
| C6 | C. 人物与队伍 | 属性列表（含悟性/仁德/勇气/医术） | implemented_pending_verification | legacy_audit_only | `warpc_tail_fields_map.md` |
| C7 | C. 人物与队伍 | 装备四槽（武器/防具/饰品×2） | implemented_pending_verification | legacy_audit_only | `warpc_editor/` |
| C8 | C. 人物与队伍 | 立绘（Fa.jvg / 战斗头像） | implemented_pending_verification | legacy_audit_only | `warpc[526]` 说明 |
| C9 | C. 人物与队伍 | 战斗精灵映射（Awt/Awk/Aa/TKAct） | partial | known_gap_or_incomplete_runtime_evidence | `tksexe/tkact_record_structure.md`；已接入 TKAct 多层动作骨架，受击/死亡与逐帧视觉核对待完成 |
| C10 | C. 人物与队伍 | JP 与技能学习状态机 | implemented_pending_verification | legacy_audit_only | `编辑器逆向逻辑核验进度.md §5.4` |
| C11 | C. 人物与队伍 | 技能槽 6 格（2 武技/2 仙术/1 方术/1 异术） | implemented_pending_verification | legacy_audit_only | `skill_slots raw[82..87]` |
| D1 | D. 战斗 | 行动顺序/时序系统 | implemented_pending_verification | legacy_audit_only | `battle_menu_state_machine.md` |
| D2 | D. 战斗 | 命令菜单（移动/攻击/技能/物品/防御/待机） | implemented | runtime_or_static_evidence | `447DAC` + `sub_452658` |
| D3 | D. 战斗 | 移动范围与阻挡 | implemented | runtime_or_static_evidence | `43D53C` |
| D4 | D. 战斗 | 攻击目标选择 | implemented_pending_verification | legacy_audit_only | `43D8B0` |
| D5 | D. 战斗 | 技能目标/范围/AoE | implemented_pending_verification | legacy_audit_only | `43D8B0` |
| D6 | D. 战斗 | 战斗物品使用 | implemented_pending_verification | legacy_audit_only | `434188/439750` |
| D7 | D. 战斗 | 30 种状态效果 | implemented_pending_verification | legacy_audit_only | `状态系统逆向分析与效果说明.md` |
| D8 | D. 战斗 | 状态图标显示 | implemented_pending_verification | legacy_audit_only | `4188D4` + Mu.jvg |
| D9 | D. 战斗 | 伤害公式 | implemented_pending_verification | legacy_audit_only | `43E980` |
| D10 | D. 战斗 | 命中/闪避/暴击修正 | implemented_pending_verification | legacy_audit_only | `43E980` |
| D11 | D. 战斗 | 技能专属伤害特判 | implemented_pending_verification | legacy_audit_only | `技能硬编码逻辑_逆向清单.md` |
| D12 | D. 战斗 | 连击（atk_count / 装备附带） | implemented_pending_verification | legacy_audit_only | `4458B0:141-156` |
| D13 | D. 战斗 | 敌人 AI（移动/攻击/技能） | implemented_pending_verification | legacy_audit_only | `4359A4/435D68` |
| D14 | D. 战斗 | 战后奖励（经验/JP/金钱/掉落） | implemented_pending_verification | legacy_audit_only | `43B7FC` |
| D15 | D. 战斗 | 升级与回满 HP/MP | implemented_pending_verification | legacy_audit_only | `43066C` |
| D16 | D. 战斗 | 战果码（1 胜 / 0 负 / -1 逃 / 2 时限） | implemented_pending_verification | legacy_audit_only | `43CA64` |
| D17 | D. 战斗 | 回合限制 | implemented_pending_verification | legacy_audit_only | WarData[482] |
| D18 | D. 战斗 | 地形网格值语义 | implemented_pending_verification | legacy_audit_only | `战场地图坐标体系分析.md` |
| D19 | D. 战斗 | 天候对技能加成 | implemented_pending_verification | legacy_audit_only | `43E980 §3.3` |
| D20 | D. 战斗 | 战斗 BGM（23/24/25 依等级） | implemented | runtime_or_static_evidence | `43CA64` |
| D21 | D. 战斗 | 战斗结果页（lm.gxp） | implemented | runtime_or_static_evidence | `43B7FC` |
| D22 | D. 战斗 | 召唤类技能 | implemented_pending_verification | legacy_audit_only | `444BB0`、`召唤技能目标角色映射_逆向分析.md` |
| D23 | D. 战斗 | 特殊机制技能（异位/殊死战/打点/探宝等） | implemented_pending_verification | legacy_audit_only | `4458B0` |
| E1 | E. 技能与数值 | TKSkill 94 字节字段 | implemented_pending_verification | legacy_audit_only | `skill_editor/` |
| E2 | E. 技能与数值 | JP 学习消耗公式 | implemented_pending_verification | legacy_audit_only | `41E248:18` |
| E3 | E. 技能与数值 | 技能升级 | implemented_pending_verification | legacy_audit_only | `41E248` |
| E4 | E. 技能与数值 | 技能类别（武/仙/方/异） | implemented_pending_verification | legacy_audit_only | `438AFC` |
| E5 | E. 技能与数值 | 组技能 / 技能树前置 | implemented_pending_verification | legacy_audit_only | `41E248`（weight 20 写父技能） |
| E6 | E. 技能与数值 | 技能描述文本与条件 | implemented_pending_verification | legacy_audit_only | `tkskill_description_rule.md` |
| E7 | E. 技能与数值 | 被动技能（type2）生效 | implemented_pending_verification | legacy_audit_only | `4458B0` |
| F1 | F. 物品与经济 | TKItem 64 字节字段 | implemented_pending_verification | legacy_audit_only | `item_editor/` |
| F2 | F. 物品与经济 | 六类物品分页 | implemented_pending_verification | legacy_audit_only | `_draw_items` 六个 tab |
| F3 | F. 物品与经济 | 装备/卸下与四槽 | implemented_pending_verification | legacy_audit_only | `422EF4` |
| F4 | F. 物品与经济 | 装备附加技能学习 | implemented_pending_verification | legacy_audit_only | `equip_learn` |
| F5 | F. 物品与经济 | 使用物品（战斗外） | implemented_pending_verification | legacy_audit_only | `41E40C` |
| F6 | F. 物品与经济 | 物品导致/解除状态 | implemented_pending_verification | legacy_audit_only | `cause_lo/hi`、`cure_lo/hi` |
| F7 | F. 物品与经济 | 商店买卖与价格 | implemented_pending_verification | legacy_audit_only | `shop_editor/` |
| F8 | F. 物品与经济 | 掉落（WarPC drop_item0-2） | implemented_pending_verification | legacy_audit_only | `43B7FC` |
| F9 | F. 物品与经济 | 卦签收集（49 枚） | implemented_pending_verification | legacy_audit_only | 类型 110 |
| F10 | F. 物品与经济 | 金钱上限 | intentional_deviation | documented_rebuild_difference | Block B +0x02 为 u16，实际钳 30000 |
| F11 | F. 物品与经济 | 送信报酬（DEFINE 94109954） | intentional_deviation | documented_rebuild_difference | `GetItem(10000,300)` |
| G1 | G. 剧情与脚本 | SCE 全部命令 0-82 | implemented_pending_verification | legacy_audit_only | `script_command_mapping.md` |
| G2 | G. 剧情与脚本 | 空实现命令 | implemented_pending_verification | legacy_audit_only | 同上 |
| G3 | G. 剧情与脚本 | 条件分支 + Else | implemented_pending_verification | legacy_audit_only | `dword_755AAC` |
| G4 | G. 剧情与脚本 | Flag/Var/Switch/Note/Result 数组与上限 | implemented_pending_verification | legacy_audit_only | `40CB08/755E80/755E10/40DBF4` |
| G5 | G. 剧情与脚本 | DefUnit 链推进（SetNowDef） | partial | known_gap_or_incomplete_runtime_evidence | `4066F0`; `evidence/runtime_review/r04_setnowdef_semantics_20261113.md`; `evidence/runtime_review/r04_script_pc_resume_20261113.md`；阶段回退已通过，原始 script_PC 逐字节恢复仍待完成 |
| G6 | G. 剧情与脚本 | 文本格式化标签 | implemented_pending_verification | legacy_audit_only | `text_formatting_engine.md` |
| G7 | G. 剧情与脚本 | 全量脚本可跑通 | implemented_pending_verification | legacy_audit_only | `validate all scripts` |
| H1 | H. 音频 / 存档 / 输入 | BGM 播放与循环 | implemented_pending_verification | legacy_audit_only | `ui_menu_world_flow.md` |
| H2 | H. 音频 / 存档 / 输入 | 音效库与播放 | implemented_pending_verification | legacy_audit_only | `451C38` |
| H3 | H. 音频 / 存档 / 输入 | BGM/SFX 音量设置 | implemented_pending_verification | legacy_audit_only | 系统页 |
| H4 | H. 音频 / 存档 / 输入 | 存档内容完整性 | implemented | runtime_or_static_evidence | `save_system_runtime.md` |
| H5 | H. 音频 / 存档 / 输入 | 读档恢复场景与位置 | implemented | runtime_or_static_evidence | `41103C` |
| H6 | H. 音频 / 存档 / 输入 | 键盘/鼠标输入 | implemented_pending_verification | legacy_audit_only | `40B2D0` |
| H7 | H. 音频 / 存档 / 输入 | 全屏切换 | implemented_pending_verification | legacy_audit_only | — |
| L1 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 场景 BGM 表 | implemented_pending_verification | legacy_audit_only | `byte_755B74[250]`（存档 BlockA +0x5C，250 项） |
| L2 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能学习树字段入库 | implemented_pending_verification | legacy_audit_only | `TKSkill` 字节 8–38 = 8×(ref_skill, weight) |
| L3 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能类型语义 | implemented_pending_verification | legacy_audit_only | `TKSkill.type`：0=指令 / 1=主动(装备加成) / 2=被动 / 3=移动 |
| L4 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能状态字节打包 | implemented_pending_verification | legacy_audit_only | WarPC[88..259] = 344×1 字节 |
| L5 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | WarPC 被动/装备技能槽 | implemented_pending_verification | legacy_audit_only | WarPC[82..85] 装备技能、[86..87] 被动技能 |
| L6 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 真实存档互通 | implemented_pending_verification | legacy_audit_only | sav.1–9 二进制 LZSS |
| M1 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | TKKon 距离/范围/目标过滤 | implemented_pending_verification | legacy_audit_only | `TKKon[0..5]`：exec_mode(距/形)、target_param(半径/扩散)、target_filter(格型/阵营) |
| M2 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 合击（44） | implemented_pending_verification | legacy_audit_only | `4458B0:141` 联合邻近队友 |
| M3 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 引导射击（75） | implemented_pending_verification | legacy_audit_only | `4458B0:726` 联合所有弓箭手齐射 |
| M4 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 殊死战（130） | implemented_pending_verification | legacy_audit_only | `4458B0:676` 循环至一方死亡 |
| M5 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 打点（238） | implemented_pending_verification | legacy_audit_only | `4458B0:466` 收买全部敌人 |
| M6 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 探宝（239） | implemented_pending_verification | legacy_audit_only | `4458B0:500 → sub_42F8D4`，80/15/5 级联 |
| M7 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 陷阱技能（4–9） | implemented_pending_verification | legacy_audit_only | `4458B0:90` 陷阱类型 = skill-3 |
| M8 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 间谍（146）/直觉（240） | implemented_pending_verification | legacy_audit_only | `4458B0:432,435` 显示宝物/陷阱 |
| M9 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 天变类 152–157 完整映射 | implemented_pending_verification | legacy_audit_only | `4458B0:661` 写 `byte_95294D` |
| M10 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 估价/审视/评量（234–236） | implemented_pending_verification | legacy_audit_only | `4458B0:655` `byte_95294E` 位掩码 |
| M11 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 逆势而行（125） | implemented_pending_verification | legacy_audit_only | `4458B0:449` 行动时序取反 |
| M12 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 设置障碍（197） | implemented_pending_verification | legacy_audit_only | `4458B0:460` 放置障碍物 |
| M13 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 十八啦（243） | implemented | runtime_verified_2026-11-13 | 当前发行样本4400DC随机入口、4458B0恢复后反噬；`original_logic_probe`覆盖9档随机映射、反噬与战斗结束边界 |
| M14 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 辩才类 172–175 | implemented_pending_verification | legacy_audit_only | `4458B0:537` 专属成功率公式 |
| M15 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 修罗刀（136）额外代价 | implemented_pending_verification | legacy_audit_only | `4458B0:70` 施法者扣 50 HP |
| M16 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 破咒（94）豁免诅咒 | implemented_pending_verification | legacy_audit_only | `4458B0:78` |
| M17 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 飚击（52）/移动射击（82） | implemented_pending_verification | legacy_audit_only | `4355C4:73-82` 额外移动 |
| M18 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 行动时序特判 132/133/79/121/1/117-119 | implemented_pending_verification | legacy_audit_only | `43292C:52-75` |
| M19 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能伤害特判 118/128/58/45/53/137/49 | implemented_pending_verification | legacy_audit_only | `43E980:80-145,277-353` |
| M20 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 诅咒/封印/禁制 对玩家技能的限制 | implemented_pending_verification | legacy_audit_only | 状态 18/20/21 |
| M21 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 战斗音效（TKAct 事件队列） | implemented_pending_verification | legacy_audit_only | `TKAct.tail` 16 组 `[sound, frame]` |
| M22 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 战后经验公式 | implemented_pending_verification | legacy_audit_only | `4400DC`：伤害经验 `2×dmg×(Lv+3)/3`，击杀个人 `HP×(Lv+3)/2`，池 `HP×(Lv+3)` |
| M23 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | special_flag 四枚戒指 | implemented_pending_verification | legacy_audit_only | `43B7FC`：bit0 JP×2~3、bit1 战后全恢复、bit2 经验×2平分、bit3 经验独得 |
| M24 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | exp_bonus / jp_bonus 战后加成 | implemented_pending_verification | legacy_audit_only | `43B7FC:103,106` |
| M25 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 升级公式 | implemented_pending_verification | legacy_audit_only | `43066C`：`exp_to_next = 8×Lv²+92`；六维 `stat/divisor+1`；速度 +1；上限 60 |
| M26 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 敌方等级成长 | implemented_pending_verification | legacy_audit_only | `4302D8` 用 growth_early/mid/late |
| M27 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 战果码 TheEnd 与 TKObj 片尾 | implemented_pending_verification | legacy_audit_only | `TKObj_analysis.md`：TheEnd(0/1/2)→100/101/102→先播 `TKObj.dat`（AVI）再显示 `00/04/05.gxp` |
| N1 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | SetCursor（363 次调用） | implemented | runtime_or_static_evidence | `sub_411BA4` 切换调色板/光标资源 |
| N7 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 悬停指针块（可拾取物/出入口/NPC 各自的手型） | implemented | runtime_or_static_evidence | `sub_412390` → `sub_411BA4` → `sub_411D18` |
| N2 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能页分类 | implemented_pending_verification | legacy_audit_only | `438AFC` 组头 10/21/32 |
| N3 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 技能页名字前导空格 | implemented_pending_verification | legacy_audit_only | `游戏菜单界面1比1复刻逆向指南 §4.3`：292/350 技能名带前导 ASCII 空格，`"%-10.10s%4d"` |
| N4 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 菜单音效编号 | implemented_pending_verification | legacy_audit_only | `指南 §4.3/§六`：点击=SSF 轨 0 |
| N5 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 系统页第 5 项 | implemented_pending_verification | legacy_audit_only | `_draw_system` 画了 5 行（`94+i`） |
| N6 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 队伍页「记事/功绩/历史」 | implemented_pending_verification | legacy_audit_only | 3 个页签 |
| O1 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 开场过场可达 | implemented_pending_verification | legacy_audit_only | `OpeningCutscene.gd` |
| O2 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 过场推进逻辑 | implemented_pending_verification | legacy_audit_only | — |
| O3 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 过渡黑屏 | partial | known_gap_or_incomplete_runtime_evidence | 原版 `Logo1/Logo2/Title.avi` |
| O4 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 结局片尾 | implemented_pending_verification | legacy_audit_only | `TKObj.dat` + `00..07.gxp` |
| O5 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 小游戏视觉 | implemented_pending_verification | legacy_audit_only | `MG_*.gxp` + `MG_*.jvg` 共 7 套 |
| O6 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 小游戏 7 类规则 | partial | known_gap_or_incomplete_runtime_evidence | `minigame_reverse_analysis.md` |
| O7 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 天气 3 型 | partial | known_gap_or_incomplete_runtime_evidence | `sub_405744`：粒子生成矩形 940×560（宽=640+2×150，高=480+2×40），行距 1712 |
| P1 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | `War` 条件递归 | implemented_pending_verification | legacy_audit_only | `40EB10` 战斗清空所有寄存器，条件里不能用 |
| P2 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | End 模式 -1 / -4 / 5 | implemented | runtime_verified_2026-11-13 | `script_command_mapping §4`; `evidence/runtime_review/r04_end_mode_semantics_20261113.md`；负数操作数已按 16 位无符号语义解码 |
| P3 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 实体类型 16 随机战斗 | implemented | runtime_or_static_evidence | `sub_4084E0` |
| P4 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 实体类型 110 机关 | implemented | runtime_or_static_evidence | `sub_408B30` + `dword_755AC0[anim_set]` |
| P5 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | `SetScene` 场景归属 | implemented_pending_verification | legacy_audit_only | `sub_40BB70` 写实体场景 |
| P6 | H2. 二轮全面审查新发现（2026-11-08，对照 TKS.exe + 原始数据） | 全量脚本可跑通 | partial | known_gap_or_incomplete_runtime_evidence | 1539 条 DEFINE |
| R04-SCRIPT-CONTEXT | C0/R04 运行时 | A/B/C 链 VM 上下文、End(0) 重入与 60ms tick 门控 | implemented | runtime_verified_2026-11-13 | tksexe/script_engine_SCE.md; mat_editor/实体脚本关联机制分析.md; evidence/original_tks_r04_script_tick_gate_20261113.md |

## 当前优先队列

1. `M13` 十八啦：现有战斗实现与原版 42A690 赌博小游戏链路混用，按 `evidence/original_tks_a11_dice.md` 重新拆分。
2. `C9` 战斗动作：已接入 TKAct 方向表、Aa/Af 多层动作层和技能动作链；567 个被技能引用记录中的多层动作已进入运行时骨架，受击/死亡层级、blend/位移事件与逐帧视觉核对仍需继续。
3. `G5`、`P6` 与 `R04-SCRIPT-CONTEXT`：继续补齐原始字节码 script_PC 逐字节续播、SetWait 的逻辑拍恢复和重进场景持久化；`P2` 的负数 End 模式已完成运行核对。当前复刻已先接入稳定 AST 游标和 SetWait 实体运行态镜像，边界见 `evidence/runtime_review/r04_script_pc_resume_20261113.md`。
4. `A12`、`O3`、`O6`、`O7`：天气精灵、Logo 过场、小游戏规则、天气资源运行时证据不足或存在已知缺口。
5. 对 `implemented_pending_verification` 项按系统补充真实 Main 入口探针；旧 PASS 不作为最终完成声明。

## 追溯

- 旧行为矩阵：`game/docs/FEATURE_AUDIT.md`。
- C0 运行时清单：`game/docs/REPLICA_RUNTIME_REVIEW.md`。
- C0 脚本时序证据：`game/docs/evidence/original_tks_r04_script_timing.md`。
- 机器可读版本：`game/docs/ORIGINAL_FEATURE_INVENTORY.json`。
