# 巨鹿降雨剧情：已正常完成（此前"stage=0 是缺陷"的判断有误）

**时间**：2026-11-19 14:5x–15:0x
**结论**：`#4152` 的 `stage` 从 1 变 0 是 **`End(1)` + `max_stage=1` 的正常环绕**，
降雨剧情**已经执行完毕**。既不是 bug，也不需要改代码。

## 一开始的疑惑

scene 101 鉅鹿村內，`#4152`（降雨触发点）报：

```
script_chains.a = {max_stage: 1, stage: 0, define_id: -1}
```

`stage=0` 让 `_current_define_for_chain()` 返回 -1，看起来永远无法启动 A 链 `272105472`。

## 真正的机制（`GameState.advance_entity_stage`）

```gdscript
var current := get_entity_stage(id, chain, base_stage)
current += 1
if max_stage <= 0 or current > max_stage:
    current = 0                      # 环绕回 0，不是"清零"
set_entity_stage(id, chain, current)
```

`#4152`：`raw[30] max_stage = 1`、`raw[33] base stage = 1`。
A 链以 `End(1)` 结束 → mode 1 → chain 0 → `current = 1+1 = 2 > 1` → **归 0**。

所以 **stage=0 恰是"A 链已经跑完一轮"的标记**。

## 证据：A 链确实完整执行过

`define 272105472` 的关键副作用逐条核对（存档 `p386_rain_probe`）：

| 链中的命令 | 执行后的可观察结果 |
|---|---|
| `Enable(4130)`（第 8 行） | `#4130 enabled=True` ✅ |
| `Enable(4132)` | `#4132 enabled=True` ✅ |
| `Enable(4410)` → `Disable(4410)`（39/43 行） | `#4410 flags=0`（临时实体，用完即关）✅ |
| `Note(38,1)`（第 47 行） | **`note 38 = 1`** ✅ |
| `PlayerAct(1)`（第 48 行） | `player_act = True` ✅ |
| `End(1)`（第 49 行） | stage 1→2>max→归 0 ✅ |

六项全部对上，说明**降雨剧情完整跑完**。

## 关于存档污染（这条仍然成立）

我在取证中途存的 `p385_zhangjiao_probe`（slot 3）把当时的
`4152.cur_a = 0` 写了进去。在**没有跑过 A 链**的上下文中，
这个 0 会被误读成"从未启动"，从而真的卡死剧情。

对照 4 个存档：

```
slot 1: 4152.cur_a = None   ← 干净
slot 2: 4152.cur_a = None   ← 干净
slot 3: 4152.cur_a = 0      ← 我存的探针档（污染）
slot 4: 4152.cur_a = None   ← 干净（p384_louchuan）
```

所以续跑一律用 `p384_louchuan`（slot 4），本次已从它恢复并成功走完降雨。

## 教训

1. `stage` 是一个**环绕计数器**，0 既可能是"未开始"也可能是"刚跑完一轮"。
   判断剧情是否推进过，要看去重副作用（`note`、`Enable` 的实体、`flag`），
   不能只看 stage。
2. checkpoint 会持久化 `entity_overrides`（含 `cur_a`/`cur_b`）。
   取证用临时存档必须单独命名并标注不可续跑。
3. 同类"stage=0 是不是 bug"的问题，先比对**同场其它从未 clear 过的实体**
   的 stage 是否正常，再决定是否怀疑实现。
