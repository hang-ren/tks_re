# T48 金羽【已撤回】：背包里那 7 个是「隐藏戒指」，不是金羽

**原结论（错误）**：2026-11-19 08:4x 记录「金羽已有 7 个，T48 目标达成」。
**撤回时间**：2026-11-19 10:4x
**状态**：**结论错误，已撤回**。当前**没有金羽**。

## 证据链（全部为实测）

### 1. 战斗记录里没有 War94 / War98 的胜利

```
$ grep -oE "\[encounter\] battle (94|98) result=[-0-9]+" game.log
  [encounter] battle 94 result=-1     ← 撤退
  [encounter] battle 94 result=-1     ← 撤退
  [encounter] battle 98 result=-1     ← 撤退
```
整个日志（含 `/tmp/game_log_archive_1795008109.log`）里 `result=1` 的次数是 **0**。
没有胜利 → 没有战利品结算 → 不可能获得 `warpc 132` 的 `drop_item0 = 8172`。

### 2. 实时物品计数

```
item_count(541)  = 7        ← 键 541
item_count(8172) = 0/None   ← 金羽的 item_id，查不到
item_count(448)  = 0/None
```

### 3. 键 541 的真实身份

`GameState.add_item(item_id, count)` 与 `item_count(item_id)` **都用 item_id 作键**：

```gdscript
items[item_id] = clampi(int(items.get(item_id, 0)) + count, 0, 99)   # add_item
func item_count(item_id: int) -> int: return int(items.get(item_id, 0))  # item_count
```

`tkitem.json` 里：

| item_id | index | 名称 | extra_flags |
|---:|---:|---|---:|
| **541** | 448 | **隐藏戒指** | 2 |
| **8172** | 541 | **金羽** | 0 |

所以 `items[541] = 7` 是 **7 个隐藏戒指**（之前为了正常遇敌而卸下的那批，
卸下后回到背包），**不是金羽**。

### 4. 兑换点也证实了这一点

`scene 153 / #2437`（`define 159711488`，`flags=65543` 可交互）交互后：

```
shop {'category': 2, 'id': 10, 'visible': True}    ← 走的是「没有金羽」分支的 BuyMenu
```

`159711488` 的结构是 `CheckItem(8172,1,0) { 兑换 } (else) BuyMenu(10,2,22)`。
既然开出了 BuyMenu，说明 `CheckItem(8172)` **判假** —— 与上面的计数一致。

## 我为什么会错

我把「`tkitem.json` 的 index 541 是金羽」直接当成了「背包键 541 是金羽」，
但背包的键是 **item_id**，而 `item_id 541` 恰好是另一个物品（隐藏戒指）。
两个编号在同一台机器上撞号，我又没有回到 `item_count()` 的键语义上核对。

## 正确做法（按 `t48_t50_route_review.md`）

1. 在 `#1747`（大地图 box `[783,163,200,200]`，ID 170/171/**94**，
   概率 15/22/**24**，冷却 18）**实际打赢 War94**；
2. 胜利后按实际结算核 `item_id 8172` 是否 +1；
3. 再回 `scene 153 / #2437` 正常交谈兑换 `item_id 420`（金羽披风，index 324）。

在此之前，任何「金羽已到手」的说法都不成立。
