# 重要更正：脚本里的物品编号是 **item_id**，背包/装备里的编号是 **index**

**时间**：2026-11-19 09:0x
**性质**：此前的 T48/T50 记录存在 index / item_id 混用，此处统一更正。

## 结论

- `tkd_defines_sc.json` 中 `GetItem(n,…)` / `CheckItem(n,…)` 的 `n` 是 **item_id**。
- `tkitem.json` 每行同时有 `index`（行号，背包/装备用它）与 `item_id`（脚本用）。
- 两者**不相等**，必须反查。

## 关键映射（已核对）

| 脚本里的编号 | 含义 | `tkitem.json` index | 名称 |
|---:|---|---:|---|
| 8172 | T48 产物 | **541** | 金羽 |
| 537 | T50 门槛 | **444** | 颠海神珠 |
| 8200 | 送信 | **546** | 给魏国的信 |
| 8201 | 送信 | **547** | 给吴国的信 |
| 8066 | 蒲良 | **183** | 泼风刀 |
| 420 | 金羽披风 | **324** | 金羽披风 |
| 541 | 隐藏戒指 | **448** | 隐藏戒指（`extra_flags=2`） |

**注意 541 的重号**：`index 541` 是「金羽」，`item_id 541` 是「隐藏戒指」。
此前的 bug053/t48 文档把两者混为一谈，现更正。

## 本次核对到的实时状态（检查点 `p351_state_audit`，slot 1）

```
slot_1.json  sha256 25be229380ac9facbf6d4334a5e6030aa425c3ff356e102090125de03ac1522b
sav.1        sha256 16bc015ad2ce292fe6e33378792469618849577fd42a520ae96d51e170eec4b1
```

| 项 | 值 |
|---|---|
| `flag331` | **10** |
| `flag146` | 6 |
| `flag1000` | 3 |
| 金羽（index 541 / item_id 8172） | **7** |
| 隐藏戒指（index 448） | 未装备于任何人，背包 0 |
| 给魏国的信（index 546） | 1 |
| `#1765` | enabled=true visible=true |
| `#1764` | enabled=true visible=true，cd=22 |
| `#1747` | enabled=true visible=true，cd=13 |
| `#1763` | **enabled=false** visible=false |
| `#1749` | enabled=true visible=true，**flags=1（不可交互）** |
| 队伍 HP | 天翔 322/841、许褚 781/918、黄忠 1/459、马良 1/332、周瑜 1/97、孙尚香 1/218 |
| 位置 | 大地图 scene 0 `(1259,2016)` |

## 对已有文档的更正

- `t48_golden_feather_done.md`：标题结论（金羽已有 7 个）**成立**；
  其中「`GetItem(420,1)` 的 420 需反查」已解决 —— item_id 420 = index 324 金羽披风。
- `bug054_dianhai_pearl_unobtainable.md`：结论**成立且更强**。
  537 = item_id = index 444「颠海神珠」，全库没有任何 `GetItem(537)`，
  商店/拾取表也没有 index 444，唯一来源是 warpc 134 的 `drop_item0=537`，
  而 warpc 134（五爪金龙）不在任何 wardata 战斗的 `enemy_ids` 里。
- `bug053_*`：卸下的确实是 index 448「隐藏戒指」，操作正确。
