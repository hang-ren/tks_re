# 【已更正】`TksRandom` 种子不是固定 0；6 轮库存相同的真实待查

**时间**：2026-11-20 11:3x–11:1x
**状态**：**先前结论错误，已撤回**。正在实证中。

## 我先前的错误结论

我写了「`var rng := TksRandom.new()` 默认 seed=0 → RNG 确定 → 重启复现同样库存」。
**这是错的。** `TksRandom._init` 里有回退：

```gdscript
func _init(seed_value: int = 0) -> void:
    _buf.resize(BUF_SIZE)
    if seed_value == 0:
        seed_value = int(Time.get_ticks_usec()) & 0x7FFFFFFF   # ← 不是固定 0
    reseed(seed_value)
```

所以 `TksRandom.new()` 每次都取**微秒级时间戳**，种子逐次不同。

## 已核实的相关事实

| 检查项 | 结果 |
|---|---|
| `TksRandom.new()` 的所有实例 | 只有 2 处：`GameState.rng`、`BattleScene._rng`，都无参 |
| 是否有 `reseed(...)` 调用 | 全仓库（除 tests）**没有** → 种子只来自时间戳 |
| `GameState.rng` 消费者 | `ShopUI._refresh_stock`、`MapScene` 拾取/遇敌、`ScriptVM` 的 `Random`/`SetWait` |
| `_stock_cache` 是否持久化 | **否**，只是 `ShopUI` 的普通字典成员 |
| RNG 状态是否进存档 | **否**，`slot_*.json` 里没有 rng 字段 |

## 因此「6 轮库存雷同」尚未解释

既然种子随启动变化、缓存也不落盘，理论上每轮重启后开店都应得到不同货架。
我观测到的雷同可能来自：

1. **我读的是同一个检查点**（`p435_jianye_rolled`），
   而 `_refresh_stock` 的 `always` 部分（`condition > 1` 且判定通过者）
   在同样 luck 下**概率结构相同**，容易抽到相近组合；
2. 我看的是**截图**，多次截图的货架行数都偏少（6–9 行），
   而 `condition=1` 的随机池只有 10 项、固定取 5 个，
   视觉上很像；
3. 也可能存在**我没找到的确定性来源**——需要实证。

## 下一步（实证，不再靠推理）

在**同一进程**里连续做「关闭 → 开店」，把每次 `shop` 货架
（`selected_item` / 列表项）读出来比对：

- 若同进程内多次开店**货物不同** → 缓存只影响 600 秒内的重复，
  重启后本就该变 → 继续按 reboot 刷取，只是我比对方式不对。
- 若同进程内多次开店**完全一致** → 说明 `_refresh_stock` 没有按预期重抽，
  需要进一步查 `STOCK_SECONDS` 判定或 `_stock_cache` 键。

## 保留

- 存档未改；`p435_jianye_rolled`（槽3）为当前安全点。
