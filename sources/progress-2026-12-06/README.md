# 三国群侠传 · 重制版

## 社区开发进展 · 2026 年 12 月 6 日

从桃源乡再出发，在现代设备上重走三国群侠的旅程。

这是一个使用 **Godot 4.7 与 GDScript** 开发的非商业同人重制工程。本次进展完成宠物玩法运行时、技能特效表现和相关架构复核。项目仍以 Godot 2D 与原版 JVG 帧驱动宠物本体动画。

## 宠物玩法

| 系统 | 当前接入 |
| --- | --- |
| 物种与阵容 | 野狼、猛虎、巨象、翼蛇、毒蜘蛛、大鹏金翅鸟、北溟巨鲲、五爪金龙、麒麟；最多携带 3 只，可选择 1 只出战 |
| 捕获 | 《万兽亲和》沿用普通攻击命中与战斗动作，处理成功、失败、逃跑、奖励和宠物栏容量 |
| 培养 | 等级、技能学习、兽元花费、装备、治疗与旅店恢复 |
| 战斗 | 玩家手动控制宠物，宠物攻击、受击、阵亡、复活与战后 HP/MP 写回 |
| 地图 | 出战宠物沿用原版 JVG 待机与移动动画，跟随当前受控玩家实体 |
| 技能表现 | 四个通用技能、九个专属技能和《万兽亲和》共用 14 组 RGBA 特效图集 |
| 存档 | 宠物状态写入现代 JSON；原版 `.sav` 格式继续沿用原有字段范围 |

![宠物技能与捕获效果图集预览](../../game/assets/hd/pets/acceptance/03_all_skill_fx_review.png)

特效播放器按 8 帧、每帧 60 ms 播放，并依据技能元数据选择施法者、目标格或敌方群体中心作为锚点。

## 架构复核

- `CombatStats` 提供战斗单位共享属性派生。`BattleRules.scaled_enemy_stats()` 保留原调用入口，`PetRoster` 不再依赖战斗层。
- `PetSkills` 保存主动处理器、被动加成、目标模式、射程和特效锚点。`PetSkillResolver` 生成宠物技能结算计划，战斗场景继续负责输入和动画时序。
- `GameState` 统一接收宠物战后 HP/MP，成功写回后发出阵容变化信号。宠物升级、学习技能、装备、恢复和兽元限幅更新均经由状态入口。
- 当前战斗属性、随机顺序与既有技能结算通过原有回归探针复核。

## 验证结果

Godot 4.7.2 无界面编辑器扫描与以下专项探针通过。

| 探针 | 结果 |
| --- | ---: |
| `PET_CAPTURE_BATTLE` | 47 / 47 |
| `PET_MENU` | 24 / 24 |
| `PET_ROSTER` | 104 / 104 |
| `PET_RUNTIME` | 129 / 129 |
| `PET_BEHAVIOR` | 38 / 38 |
| `BATTLE_AI_DECISION` | 757 / 757 |
| `ORIGINAL_LOGIC` | 936 / 936 |
| `PASSIVE_REVIEW` | 82 / 82 |
| `SKILL_MATRIX` | 31 / 31 |

宠物五组专项探针合计 **342 项检查**。运行时探针验证九物种 JVG 资源、14 组特效图集加载、阵容跟随、宠物状态写回与信号通知。`SKILL_MATRIX` 的存档槽检查因测试环境缺少 `sav.1` 而跳过。

可在仓库根目录运行宠物专项探针。

```bash
godot --headless --path game --scene res://tests/pet_runtime_probe.tscn
godot --headless --path game --scene res://tests/pet_behavior_probe.tscn
SANGUO_SAVE_ROOT=/tmp/sanguo_pet_capture \
  godot --headless --path game --scene res://tests/pet_capture_battle_probe.tscn
SANGUO_SAVE_ROOT=/tmp/sanguo_pet_menu \
  godot --headless --path game --scene res://tests/pet_menu_probe.tscn
SANGUO_SAVE_ROOT=/tmp/sanguo_pet_roster \
  godot --headless --path game --scene res://tests/pet_roster_probe.tscn
```

## 美术与后续工作

九种低模 Blender 源文件、GLB、高清渲染图集和 14 组技能/捕获特效素材已纳入资产库。宠物本体图集目前仍处于视觉评审轨道，游戏运行时采用原版 JVG 帧。

后续工作继续推进非宠物技能与武器特效的原版帧对照、九物种轮廓精修、HD 图集 Godot 播放验证、完整剧情回归，以及 Android、iOS 和手柄真机验收。宠物玩法规则、资源清单与接入范围见 [宠物运行时交付清单](../../game/docs/design/pet_runtime_delivery_20261206.md) 和 [宠物资产验收记录](../../game/docs/design/pet_asset_qa_20261205.md)。

2026 年 12 月 1 日采集的地图、战斗和菜单对比，以及对应验证摘要保留在[历史进度页](../progress-2026-12-01/README.md)。
