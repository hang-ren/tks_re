# 练级机制取证：倍率生效，但只有「战斗结束时 alive」的队员分经验

**时间**：2026-11-19 16:3x–17:0x

## 1) 10 倍倍率确实生效（实测数据）

`act configure reward_multiplier=10` 之后打完一场 War113，`inspect` 的
`battle.rewards`：

```json
{
  "base_exp_pool": 3146,
  "base_gold_pool": 480,
  "base_jp_pool": 15,
  "granted_exp": {"0": 43230},
  "granted_gold": 4800,
  "granted_jp": {"0": 210},
  "multiplier": 10
}
```

- `granted_gold = 4800 = 480 × 10` ✅
- `granted_jp = 210 = 21 × 10` ✅
- `multiplier = 10` ✅

**注意**：战斗开始时读到的 `multiplier` 还是 1，因为
`BattleRewards.grant_rewards()` 在**结算时**才从环境变量读取并赋值，
战斗过程中的 inspect 当然看到旧值。这不是 bug。

`SANGUO_STORY_REWARD_MULTIPLIER` 由 `StoryPilot` 的 `configure` 用
`OS.set_environment()` 运行时写入，所以我方 4 名同伴也能吃满倍率。

## 2) 真正的问题：只有 alive 的队员进 `granted_exp`

`granted_exp` 里只有 `{"0": 43230}`（天翔），4 名同伴一个都没有。

`BattleScene._living_allies()`：

```gdscript
for unit in units:
    if bool(unit["alive"]) and bool(unit["ally"]):
        result.append(unit)
```

`_remove_unit()` 在 HP 归零时置 `unit["alive"] = false`，**之后不再复活**。
战斗结束后 `write_back_party()` 把 HP 写回 1（`1 if hp <= 0`），
所以截图里看到「HP=1」会被误读成「还活着」，**实际结算时已算阵亡**。

这解释了反复出现的现象：

```
战后 HP 全部显示 1/35、1/45、1/60 ...   ← 都是"死过一次"的痕迹
但 exp 一直停在 430（只有未死的那一场才加到）
```

## 3) 结论与正确练级方式

- 倍率没问题、传播没问题，**不需要改任何代码**。
- 要让同伴升级，必须让他们**整场都不倒下**：
  - 让他们保持远离敌人（`--protect` 只影响移动选择，敌人仍可能够到）；
  - 或者只在敌人已被清到很少时才让他们留在场。
- 天翔（Lv60 封顶）经验恒为 0 是正常的，他早就满级。

## 4) 已确认的非问题

| 现象 | 判定 |
|---|---|
| 战斗开始 `multiplier=1` | 正常，结算时才赋值 |
| `SANGUO_STORY_REWARD_MULTIPLIER` 不在 `ps eww` 里 | 正常，它是运行时 `OS.set_environment`，不属启动环境 |
| 天翔 exp 恒 0 | 正常，Lv60 封顶 |
| 同伴 HP 显示 1 却没经验 | 正常，`alive=false` 已判死 |
