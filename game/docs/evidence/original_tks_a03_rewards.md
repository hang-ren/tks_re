# A03 原版奖励证据台账

## 数据来源

本记录只使用当前复刻工程提取的原版资源：`game/assets/data/tkitem.json`、`game/assets/text/tkt_sc_by_id.json`，以及发行版脚本文本 `game/assets/text/tkd_sc.txt`。未使用 2013 强化版代码。

## 物品映射

`tkitem.json` 中 `item_id` 是物品 ID；`index` 是记录序号；`tkkon_index` 是另一层 TKKon 关联索引，不能与物品 ID 混用。

| item_id | 名称/描述 | extra_flags | 关键字段 |
|---:|---|---:|---|
| 545 | 无常戒（name 10454 / desc 11054） | 0 | combat_flag=2 |
| 546 | 无方戒（name 10455 / desc 11055） | 0 | combat_flag=4 |
| 547 | 无双戒（name 10456 / desc 11056） | 0 | combat_flag=8 |
| 548 | 无心戒（name 10457 / desc 11057） | 16 (0x10) | dodge=50, tab_code=4 |
| 549 | 六无玄冥石（name 10458 / desc 11058） | 32 (0x20) | atk/def/hit/dodge=20, spd=10, vit=2, tab_code=4 |

当前数据中 `tkkon_index=545..549` 出现在其他记录（如 item_id 115/116/117/8029/8089），因此奖励逻辑必须按 `item_id` 读取饰品记录，不能拿 `tkkon_index` 直接当物品 ID。

## 文本语义

- 文本 ID 11057：战斗结束后获得银两乘以 2～5 倍；装备移动 +5。
- 文本 ID 11058：战斗结束后全员生命/内力完全恢复并解除异常状态；经验与 JP 均乘以 2；银两乘以 5；装备属性加成如表中字段。

`tkd_sc.txt` 还包含 `GetItem(548,1)//无心戒` 与 `GetItem(549,1)//六无玄冥石`，证明脚本奖励使用的是 item_id 548/549。

## 结论边界

资源与文本足以确认两个饰品的字段语义和 ID 映射。当前台账不把 TKSSuite 文档中关于 0x10/0x20 的反编译描述当成发行版机器码证明；真正的发行版 `TKS.exe` 奖励函数仍需独立 REA 伪代码或运行时黑盒验证后才能标记为“机器码已确认”。
