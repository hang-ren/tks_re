# 书店高档商品受 **luck** 与 **600 秒缓存** 双重限制

**时间**：2026-11-20 11:0x

## 机制（`ShopUI._refresh_stock`）

```gdscript
var condition := int(record.get("condition", 0))
if condition == 1:
    random_pool.append(item_id)                    # 进随机池，每次抽 5 个
elif condition > 1:
    if GameState.rng.range_int(0, 99) < clampi(max_luck - condition, 0, 100):
        always.append(item_id)                     # 需 max_luck > condition
else:
    always.append(item_id)                         # 无条件
```

- `max_luck` = **队伍全员 luck 的最大值**（不是天翔单人）
- 库存缓存 **`STOCK_SECONDS = 600` 秒**，同 `(shop_id, category)` 内不重抽

## 两本书的门槛

```
tkshop row 42: area_id 1, item_ref 79 (item_id 214 遁甲天书),  condition 68
tkshop row 43: area_id 1, item_ref 80 (item_id 215 伏羲八卦图), condition 68
```

需要 `max_luck - 68 > rng(0..99)`。

### 装戒指前：永远买不到

| 成员 | luck |
|---|---:|
| 天翔 | 45 |
| 诸葛亮 | 55 |
| 司马懿 | 60 |
| 刘备 | 60 |
| 孙权 | 65 |
| 曹操 | 65 |

`max_luck = 65` → `65 - 68 = -3` → `clampi(...,0,100) = 0`
→ `rng(0..99) < 0` **永远为假** → 两本书**永不出现**。

### 装 `512 青铜戒指`（luk+15）后

孙权的饰品槽 2 原本是空的，装上后 **luk 80**，全队 `max_luck = 85`：

`85 - 68 = 17` → 每本书 **17%** 概率出现。

## 被缓存挡住

改完装备再开店，库存仍是旧的 5 本医书 —— 因为 `(shop_id=1, category=1)`
的缓存还没过 600 秒。

**解法**：
1. 等 600 秒后再开；或
2. 重启游戏（缓存是内存里的 `_stock_cache`，重启即清空）

## 已保存

`p429_luck_ring`（slot 1）：孙权装备 `[314 凤羽剑, 403 龙纹铠, 512 青铜戒指, -1]`、luk 80。
