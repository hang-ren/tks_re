# 玩家属性派生与A18清槽续修

更新：2026-11-14。复用当前2002发行样本的加载链和派生哈希，见 `original_tks_rea/loader_progress.md`。本记录仅包含静态代码核对与Godot复刻验证，未运行原版Windows进程。

## 原版依据

- `original_tks_rea/headless/game-0042234c.json`：42234C按基础属性、四件装备、装备附加技能与技能槽2..5重算玩家属性。装备缓存索引位于WarPC +8A..+90；物品ID位于+92之后，两者不能混用。
- `original_tks_rea/headless/0x00422bbc.json`：每个技能来源分别从基础值计算百分比并取整，再累加。type1、type2、type3走不同分支；反应组为单值后写覆盖，已学列表不是生效列表。
- `original_tks_rea/headless/0x00422794.json`：敌军初始化使用不同入口。A18明确调用42234C，因此清槽后不能再用422794代替。
- `original_tks_rea/headless/game-004458b0.json`，4466D0–446725：公共事务4434BC返回后，按效果目标列表清空+AC/+AE并调用42234C。此前死亡清理与提前返回仍优先。
- 42234C的4226E5–422725上限针对幸运、悟性的基础/派生值；基础速度另有100上限，派生速度可超过100。

## 确认并修复

1. 百分比加成逐来源读取未变基础值、分别取整；不乘装备加成，不合并重复来源。HP派生值不误限9999。
2. type3移动标志、移动恢复和战后奖励分开；移除没有原版依据的“飘浮闪避+10%”。
3. 队员使用独立战斗角色副本重算，战后写回队员与存档。
4. 敌军/召唤单位清槽时，从成长后的基础属性和原始装备缓存索引构造42234C输入；同步剩余技能派生的反应、抗性、内息、移动等字段。保留其非队员身份。
5. 清槽移至本次伤害及状态处理之后；本次效果目标全死或战斗结束时跳过，防止当前命中提前丢失抗性。

## 实际验证

`python3 tools/verify_scene_refactor.py --godot /Applications/Godot.app/Contents/MacOS/Godot --output-dir <目录> --jobs 2 --only original_logic story_gate_75_opening main_save_load data_save`

| 批次 | 结果 |
| --- | --- |
| `/tmp/sanguo_player_derived_red_20261114` | 修复前复现七项玩家派生差异 |
| `/tmp/sanguo_player_derived_v1_20261114` | 7/7，玩法729条断言通过 |
| `/tmp/sanguo_a18_order_red_20261114` | 修复前复现五项A18差异；另有状态夹具污染已独立修正 |
| `/tmp/sanguo_a18_dice_derived_v1_20261114` | 7/7，玩法737条断言通过，无退出资源告警 |

737条批次同时覆盖骰子31767/31768伤害标记回绕边界及活跃参战顺序抽样。A18真实动画、完整通用伤害事务、原版随机序列和实机视觉仍开放，不能以本记录声称整个技能完成。
