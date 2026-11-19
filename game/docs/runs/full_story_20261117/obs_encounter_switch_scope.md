# 观察：没有「只关大地图随机遇敌」的现成运行时开关

**时间**：2026-11-19 14:1x
**结论**：现有机制只能**全局**关闭随机遇敌，无法限定 scene 0。
按要求不改代码、不伪造旗标，改用短步移动继续。

## 现有机制（唯一一处）

`game/features/world/map/MapScene.gd:2141`：

```gdscript
func _update_encounters(_delta: float) -> void:
    # Legacy isolated probes can suppress random battles. Continuous story runs
    # keep this unset so encounters, losses and rewards remain part of the run.
    if OS.get_environment("SANGUO_NO_ENCOUNTER") == "1":
        return
    ...
```

- 变量名：`SANGUO_NO_ENCOUNTER`
- 作用域：**进程环境变量**，`_update_encounters()` 整体提前返回
- 没有 `scene_id == 0` 之类的场景判断
- 全仓库 grep 只有测试探针在 `OS.set_environment` 里设置它

## 它确实只影响随机遇敌，不影响剧情战

| 战斗类型 | 入口 | 是否被该开关影响 |
|---|---|---|
| 随机遇敌（type 16 区域） | `MapScene._update_encounters()` | **是**（直接 return） |
| 剧情/固定战斗 | `ScriptVM._run_war()`（`War(n)` 语句） | **否**（不经该函数） |
| 主动触发 | `MapScene.debug_encounter(id)` | 否 |

所以「保留剧情战、只关大地图随机遇敌」在**语义上**可行，
但需要把开关做成场景限定的运行时开关——这要改代码。

## 为什么我没有直接用 `SANGUO_NO_ENCOUNTER=1`

1. 它是**启动期环境变量**：当前进程（PID 12360）已经跑起来，
   改不了自己的 `OS.get_environment`。
2. 要生效必须重启游戏进程 → 会打断当前长沙机关图路线，且需要读档。
3. 即便重启，它也是**全局**关闭，和「只影响 scene 0」的要求不符。

## 已确认的其他事实（排除误判）

- `BattleScene._random_encounter` 只是战斗**标记**（用于奖励/说服判定），
  不是可写开关，不能用来关闭遇敌。
- 没有 `SANGUO_ENCOUNTER=0` 之类的关闭语义：
  `MainDiagnostics.debug_encounter` 只用于**主动触发**指定战斗。

## 采取的做法

按指示**不改代码、不伪造状态**，改用：
- 短步 `walk` 分段推进（每步回读 `position` 验证变化）；
- 遇到随机战按既定规则 **stop + 撤退**；
- 把「大地图随机遇敌无法限定关闭」作为**导航/工具链非阻断项**登记，
  等后续需要时再向工具侧提需求（例如给 `_update_encounters` 加
  `SANGUO_NO_ENCOUNTER_SCENE0` 之类场景限定开关），而不是现在改游戏代码。
