# 全工程场景化最终回归 — 2026-11-12

环境：Godot 4.7.2.stable.official.ed1daf0bf，macOS，640×480逻辑视口。
完整迁移前基线 `/tmp/sanguo_scene_baseline_20261112`；用户默认存档备份 `/tmp/sanguo_scene_user_saves_backup_20261112`。
本报告属于当前工作区未提交的整组重构，规则/数据层上一阶段证据见 `arch_regression_20261112.md`。

## 实施结果

| 指标 | 迁移前 | 完成后 |
|---|---|---|
| src脚本 / 场景 | 38 / 214 | 67 / 267 |
| Main.gd | 1464行，运行时拼UI | 266行，静态组合根；诊断和数据自检是独立Node组件 |
| GameMenu.gd | 1214行 | 638行，六个页面+存档页；状态/查询/原字模绘制分离 |
| ShopUI.gd | 514行 | 331行；固定树+商品行/分类按钮子场景 |
| MinigameUI.gd | 1111行 | 103行；7个独立场景和根控制器 |
| BattleScene.gd | 2694行 | 2501行；补齐弹窗/单位HUD/开场/队伍槽/动态模板 |
| 脚本直接构造Node | 架构守卫拒绝旧工程，共149处结构错误 | 0；27处RefCounted/Resource构造均通过基类检查 |

`MainDiagnostics` 是验收驱动，`MainDataChecks` 是原始字段/存档验收；二者不持有Main宿主。PlayScript显式接收当前地图、对话和菜单。固定结构在场景内，跨组件意图通过9条场景信号连接（6条UI、3条诊断）。原始字模、地格/资源帧、碰撞数据、纯规则/字节编解码继续使用适合其职责的数据与绘制代码。

## 一键复现

```bash
python3 tools/verify_scene_refactor.py --output-dir /tmp/sanguo_scene_final_regression_20261112
```

输出：`Scene regression: 13/13 passed`。所有测试独立进程/独立存档目录，日志中脚本错误与运行错误会被判失败，PASS标记必须存在。退出码0单独不作为通过依据。检查结束后默认存档目录19个文件逐SHA256与备份一致，`source/`无修改。

| 检查 | 结果 | 日志（均在上述目录） |
|---|---|---|
| editor | 全脚本/资源导入通过，无编译错误 | editor.log |
| map_generator | 206地图、3089实体，written=0/stale=0/orphans=0 | map_generator.log |
| architecture | 67脚本、267场景、18571节点、27数据构造，failures=0 | architecture.log |
| maps | 206地图尺寸/实体/坐标、141个脚本传送目标一致 | maps.log |
| map_behavior | 12场景+reload，共13行签名与原fixture相同 | map_behavior.log |
| battle_player | 原51行逐行相同：行动/RNG/单位/奖励/持久状态/战报/结算文字 | battle_player.log |
| battle_ai | 同上，独立AI模式原51行相同 | battle_ai.log |
| ui | 40组摘要，7游戏关键输入/胜利/重开/Esc全部通过 | ui.log |
| menu | 33组菜单/装备/队伍/存取档/分类/交易/信号通过 | menu.log |
| world_battle | 22组/2757属性：HUD、指令、列表、状态、字帧、浮字、开场、天气环境 | world_battle.log |
| play | 真实8步拾取/走路/传送/存档，failures=0 | play.log |
| sequence | 5组组帧offset mismatch=0，实际播放offset一致 | sequence.log |
| data_save | 560物品/242附加文案0差异，123装备0差异，真实sav与字节往返通过 | data_save.log |

真实 `sav.1` 角色1：level=36，HP=304/304，equipment=[301,403,-1,-1]，技能=[99,121,270,277,315,333]；A/B/C diff均0。真实玩家路径仍为拾取8099，263格进入民房落点(536,444)，87格返回市集落点(504,391)。

## 新旧属性与实际窗口截图

| 范围 | 对照结果 | 当前会话证据 |
|---|---|---|
| 通用UI和7小游戏 | 40组/19152属性叶值相等，10张截图像素0差异 | `/tmp/ui_probe_{before,after}.json`、`/tmp/ui_shots_{before,after}/` |
| 菜单/商店 | 33组语义相等，37张截图像素0差异 | `/tmp/domain_{old,new}_results.json`、`/tmp/domain_{old,new}_*.png` |
| 战斗/地图组件 | 22组/2757属性相等，1张1600×1200截图像素0差异 | `/tmp/sanguo_world_battle_{old,new}.json`、同名.png |
| 真实Main集成层序 | 世界/对话/菜单覆盖对话/Fader覆盖菜单/Ending覆盖Fader，共5张像素0差异 | `/tmp/main_ui_integration_{before,after}/`、`/tmp/main_ui_integration_comparison.json` |
| Main诊断迁移 | 57行数据自检、6行动画自检、读档后items菜单快照完全相同 | `/tmp/sanguo_diag_*.log` |
| 实际动画探针 | 世界原点300/300、画布260/200、frame6、offset(-18,-106)、37×113、z500一致 | `/tmp/sanguo_seq_layout_{old,new}.log` |

共53张新旧配对截图逐像素一致，并已查看拼图与关键实际图。标题截图固定透明遮罩与隐藏随机粒子，Main集成截图冻结实体帧并隐藏粒子，保证比较的是布局与层序。独立动画探针保留实际播放，整图存在少量环境粒子差异，不列入53张像素相等的统计。

这是本轮结构迁移前后的保行为验收；不将之等同于全部原作UI已再次审核。原版依据仍是AGENTS.md所列资源与逆向文档：sub_452658菜单矩形、WarPC→TKKon→TKAct资源链、lm.gxp结算背景等。

## 捕获并修复的迁移差异

- 场景提前构造未启用的GPUParticles、首次配置额外restart各消耗全局随机数，造成战斗起始格与后续奖励漂移。天气层固定，粒子完整场景首次启用挂载，取消首次多余restart，原战斗fixture恢复，未改基准。
- Control/Label实例化与字体设定顺序造成最小高度差。按引擎实际度量及原调用顺序还原，商店按钮与战斗HUD截图相同。
- 复用战斗列表按每次begin清零滚动，保持原先新建列表的行为。
- Animator固定组件重复setup不重复连接frame_changed；环境再次配置仍保持原重建粒子的随机消费次数。

## 限制与退出警告

保留原测试宿主在协程/音频播放期间quit时的ObjectDB退出警告。统一并行回归中：地图完整性/结构/地图签名各1，AI战斗48，数据自检3；玩家战斗此次无警告，数量受音频线程收尾时机影响。没有脚本或运行错误，也没有通过屏蔽日志消除警告。菜单探针初次并行回归存在25个音频播放实例退出警告，随后补齐测试宿主停止播放器/释放playback/等待音频线程，重跑33组通过且无警告（`/tmp/sanguo_scene_menu_final.log`）。UI与world探针也完成相同测试收尾，无退出警告。产品播放/退出语义未为测试而改变。

没有修改游戏功能、原作数据、默认随机行为或默认存档。未进行提交。
