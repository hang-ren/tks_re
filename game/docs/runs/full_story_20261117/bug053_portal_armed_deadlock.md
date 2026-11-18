# BUG-053 `armed=false` 门户死锁 —— 根因在剧情驾驶器，不在 MapScene

**发现时间**：2026-11-19 00:4x
**定位时间**：2026-11-19 07:1x
**场景**：scene19 成都街道，#679（→大地图）
**最初判定**：阻断级（角色被卡死）
**实际结论**：**非阻断，游戏本体无死锁**；是剧情驾驶器选错离门格导致的空转
**状态**：已修复（驾驶器），已加回归

## 现场

角色位于 scene19 `(738, 530)`，`#679` box = `[690,433,150,150]`，
`inside=true` / `armed=false` / `cond_ok=true` / `dir_mask=62` 匹配 `player_dir=5`。
看起来像是「门不触发 + 角色不能移动」。

## 根因（由证据推翻最初判定）

最初报告里的「连续 8 个目标点位置全部不变」是**误读**。查 `actions.jsonl`：

```
walk:765,508 -> ok=True   (真正执行过)
walk:760,540 -> ok=False  error=driver_busy
walk:765,520 -> ok=False  error=driver_busy
walk:728,540 -> ok=False  error=driver_busy
walk:720,545 -> ok=False  error=driver_busy
walk:715,550 -> ok=False  error=driver_busy
walk:710,555 -> ok=False  error=driver_busy
walk:700,560 -> ok=False  error=driver_busy
```

**那 8 次尝试全部没有执行**：`PlayScript` 还有未完成的 `portal:679` 步骤，
`StoryPilot` 的 `play` op 直接回 `driver_busy`。所以「位置不变」不是角色动不了，
是根本没有下发移动。

真正的空转在这里：`PlayScript._exit_cell_for()` 只检查
`m.l2_at(cell.x, cell.y) == 0` —— 只看格子**中心点**的 L2 值。
从落点 `(738,530)` 向外扫描时它选中 `(680,530)`：

| 检查项 | `(680,530)` | `(679,518)` |
|---|---|---|
| 中心 L2 | 12（非 0，旧实现据此通过） | 12 |
| 原版 40723C 脚底四边碰撞（18×16） | **0x1110**（顶/左/右三面顶墙） | 0 |
| `can_walk()` | false | true |
| AStar 可达 | **否** | 是 |

于是 `debug_walk_towards((680,530))` 永远返回 `-1`（`no path`），
`_poll_portal` 下一帧又走一遍同一分支 → 每帧一条
`[walkto] no path ... from=(738, 530) to=(680, 530)`，
门永不布防，步骤永不完成。

地形依据：`assets/grp/sc/sc_019_800x600_l2.png` 解出的 L2 网格，
在 `(680,530)` 周边 `y=536..545 / x=660..680` 是 0（不可走），
所以该点即使中心在可走区，脚底框也压住了墙。

## 修复（只改剧情驾驶器）

`game/app/diagnostics/PlayScript.gd`：

1. `_exit_cell_for()` 候选必须同时满足
   - 脚底框完全不与门盒相交；
   - `MapScene._walk_edge_flags_at()` == 0（**原版 40723C 四边判定，用角色真实脚底尺寸**）；
   - `MapScene.can_walk()`；
   - `_find_grid_path()` 从当前落点可达（复用 MapScene 同一张 AStarGrid2D 与同一份脚底掩码）。
2. 半径从小到大扫描，第一个可达格即返回；被墙围死时退回「站立合法」的第一个候选。
3. 若选中的格子随后仍走不到，把该格加入 `exit_rejected` 重选，上限
   `EXIT_CELL_MAX_TRIES = 4`，超限记 failure 并结束该步 —— **有界，不再空转**。
4. 无候选时报错并结束该步，不再静默重试。

**未改动 MapScene 的任何传送语义**：`inside && !armed` 仍然不触发，
仍要求玩家真的走出门盒再走回来。回归里对此有专门断言。

## 回归

`game/tests/bug053_portal_exit_cell_probe.gd/.tscn`，注册名
`bug053_portal_exit_cell`（`tools/verify_scene_refactor.py`），
真实 `Main.tscn` + 真实 MapScene，18 项断言：

- 复现 `/` 前置条件：落点确在盒内、确未布防、`d50/d51` 确已满足；
- 原版语义未变：跑一帧 `_update_triggers()` 后仍未切场景；
- 驾驶器选到 `(679,518)`，**不再选** `(680,530)`；
- 该格脚底碰撞 0、`can_walk` 真、AStar 真可达；
- 被否决的 `(680,530)` 确实碰撞非 0（保护断言本身）；
- 走完整链：`(738,530)` → `(679,518)` 布防 → 回 `(765,508)` → `ChangeScene -> 0`，
  `failures=0`。

```
BUG053_PORTAL_EXIT chosen=(679, 518) landing=(738, 530)
[walkto] path cells=72 (738, 530) -> (679, 518) start_portal=679 goal_portal=-1
[walkto] arrived at (679.0, 518.0)
[walkto] path cells=97 (679, 518) -> (765, 508) start_portal=-1 goal_portal=679
ChangeScene -> 0 primary=(595,2022) spawn=(595,2022) dir=6
BUG053_PORTAL_EXIT PASS checks=18 errors=0
```

## 现场恢复

回退到 `p338_t49_round7`（槽 2）后从第 8 轮继续；该档为第 7 轮完成态，无进度损失。