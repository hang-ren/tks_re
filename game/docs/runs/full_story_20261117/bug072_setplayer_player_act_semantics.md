# BUG-072【已纠正并回归】SetPlayer 意外解除行动锁

**日期**：2026-11-21
**状态**：Codex 已在 Desktop 工作区撤除 `27a6b6dc9` 引入的自动解锁。
真实 Main 无头与开窗各 34 项、既有移动遇敌 18 项通过。剧情行动锁来源仍待逐步重放定位。

## 触发场景

T50 出海：`define 115147008`

```
CheckItem(8072,1,1) 有楼船
  MenuTalk(28639,0)「要出海吗」
  CheckResult(0,0)「要」
    FadeOut(0,0,0,100)
    Disable(0)
    SetPos(0,2863,2602,8)
    SetCamera(1758)
    SetPlayer(1758)
    Enable(1758)
    FadeIn(0,0,0,100)
    SetNowDef(-2,2,2)
    End(0)
```

**症状**：出海后 `player_act=false`、`map.player_act=false`，
`_update_encounters()` 在入口 `not player_act` 处 return，
type16 遇敌框（1768/1769 北溟巨鲲）永不触发；船可以被移动却卡死在海面。

## 我的错误归因（已推翻）

**错误主张**：「`Disable(0)` 把 player_act 置为 false，脚本没恢复。」

**反证**（Codex 独立核对原版 corpus `game_restored 0040C7CC` 的 C 与汇编）：

| 事实 | 依据 |
|---|---|
| 原版 `SetPlayer` 只校验 `type200` 并写 `DAT_00755b5c`、`DAT_008242e0` | `0040C7CC` |
| 原版 `SetPlayer` **完全不写行动开关 `DAT_00755b60`** | `0040C7CC` |
| 重制版 `Disable` 只调 `map.disable_entity()`（设 enabled/visible）| `ScriptVM.gd:464-466` |
| `player_act` 的写入点仅两处：`PlayerAct` 指令、`GameState.load_game()` 读档恢复 | `ScriptVM.gd:569`、`GameState.gd:945` |

因此：
- `Disable(0)` **不会**改 `player_act`
- 我给 `set_player_entity()` 加的**无条件** `player_act = true` **与原版不符**

## 真实成因（待追溯）

`p504_at_sea_kun_box/slot_4.json` 中 `player_act: False` 是**已写进存档**的。
需追溯是哪一次 `PlayerAct(0)` 或哪次读档把它固定为 false。候选：

- 出海链路上某处 `PlayerAct(0)`（如 `MenuTalk` 之前的脚本段）
- 更早的巨鹿/上党/黄巾战收尾脚本留下的 `PlayerAct(0)`

**结论**：应修正 `set_player_entity` 的实现（不加行动开关），
并从存档/脚本侧定位 `player_act=false` 的真正来源。

## 本地处置

- commit `27a6b6dc9` 保留了实现与更正后的 message，但**不作为正确修复**
- Codex 审查后在 DSH 实际使用的 Desktop 工作区修正
- 本条不影响本次会话已进行的剧情推进（会话内已用运行时开关恢复）

## 关联

- T50 出海链路：实体 1757（大地图 2905,2626）→ 船 1758
- 北溟巨鲲触发框：1768 (3395,2938)、1769 (3289,1729)
- War95，enemy 98 → warpc 133

## Codex 审查纠正（权威）

原版 corpus `game_restored 0040C7CC`（SetPlayer）：

- 仅校验 `type200`
- 只写 `DAT_00755b5c`（玩家实体指针）与 `DAT_008242e0`（相机/控制目标）
- **完全没有写行动开关 `DAT_00755b60`**

重制版 `MapScene.disable_entity()` 只设置实体的 `enabled`/`visible`，同样不碰 `player_act`。

**结论**：`e45242376`（现 `27a6b6dc9`）中无条件 `player_act = true` **与原版不符**（Codex 已撤掉该自动解锁），
Codex 已补齐保持 PlayerAct 语义的真实 Main 回归。

## 行动锁真实来源（待追溯）

Codex 实测：行动锁在 **p502（scene 36，未出海）** 时就已是 `false`。

因此成因早于出海，需回看**机关图收集途中**：
跨门时是否中断了某段 `PlayerAct(0)` 尚未结束的剧情
（例如 1275/1284/1928/1279/1927/1273 各脚本内部的 `SetWalk/WaitWalk` 段），
导致 `PlayerAct(0)` 写入后没有对应的 `PlayerAct(1)`。

**今后的操作纪律**：仅在当前 VM 结束、角色正常可控后，才进入下一扇门。

## 2026-11-21 回归证据

原版汇编仅在 `0040c841`、`0040c84a` 写入受控实体编号与指针。
缓存的 warnings 和 failures 未列出本函数。

新探针覆盖真实载具 1758、人物交接、非法目标、Disable、显式 PlayerAct、
锁定时的遇敌冷却，以及正常存档和标题读档恢复。无头、开窗均通过 34 项。
既有移动遇敌回归通过 18 项。日志位于 `runs/story_setplayer_semantics_20261121/`。

独立核对 p501 的行动开关为 true，p502 在出海前已为 false。
其间 DSH 通过调试接口直接移动实体并调用 `_trigger_portal()`，依次跨越
4337、4050、1019、4102、4398、4116，未在每次跨门前核验 VM 结束和正常可控。
这些记录与含 PlayerAct(0) 的过场有关联，具体漏执行的解锁指令仍待重放确认。
当前 DSH 会话曾运行时解锁，正式无调试跨门路线仍需单独复验。
