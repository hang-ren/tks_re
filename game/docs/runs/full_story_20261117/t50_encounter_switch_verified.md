# 大地图随机遇敌开关：改动、验证与实测快照

**时间**：2026-11-19 14:2x
**commit**：`632d14c4b` fix: let the story launcher forward SANGUO_NO_ENCOUNTER

## 改了什么（只动工具链，不动游戏代码）

`tools/story_play.py` 的 `launch()` 原本把**所有** `SANGUO_*` 环境变量剔除：

```python
environment = {k: v for k, v in os.environ.items() if not k.startswith("SANGUO_")}
```

这让 `SANGUO_NO_ENCOUNTER` 根本进不到 Godot 进程。改为**只透传这一个名字**：

```python
PASSTHROUGH = ("SANGUO_NO_ENCOUNTER",)
environment = {k: v for k, v in os.environ.items()
               if not k.startswith("SANGUO_") or k in PASSTHROUGH}
```

其余 `SANGUO_SCENE` / `SANGUO_BATTLE` / `SANGUO_FLAGS` 等仍然被过滤，
所以不会把调试状态带进真实存档。

## 测试

```
cd tools && python3 -m unittest test_story_play            # 14 tests OK
cd tools && python3 -m unittest test_story_play.LaunchEnvironmentTests -v
   test_no_encounter_switch_reaches_the_game_process   ok
   test_other_sanguo_switches_stay_filtered            ok
   test_run_paths_are_always_present                   ok
```

新增的 3 个测试断言：
1. `SANGUO_NO_ENCOUNTER=1` 必须到达游戏进程；
2. `SANGUO_SCENE` / `SANGUO_BATTLE` / `SANGUO_FLAGS` 必须被过滤；
3. `SANGUO_STORY_RUN` / `SANGUO_SAVE_ROOT` 始终存在。

## 实际进程环境（`ps eww`）

重启后 PID 35365，环境里只有：

```
SANGUO_NO_ENCOUNTER=1
SANGUO_SAVE_ROOT=/Users/tianzuoxin/Desktop/sanguo/game/docs/runs/full_story_20261117/saves
SANGUO_STORY_RUN=/Users/tianzuoxin/Desktop/sanguo/game/docs/runs/full_story_20261117
```

没有任何 `SANGUO_SCENE` / `SANGUO_BATTLE` / `SANGUO_FLAGS`。

## 开关作用域（代码依据）

```gdscript
# MapScene.gd:2141
func _update_encounters(_delta: float) -> void:
    if OS.get_environment("SANGUO_NO_ENCOUNTER") == "1":
        return
```

- 只影响 **type 16 随机遇敌区**；
- 剧情/固定战走 `ScriptVM._run_war()`（`:643`），该函数**没有任何开关判断**，
  直接 `battle_ui.open(battle_id)`；
- 所以「关随机战、保留剧情战」在语义上成立。

## 大地图实测（开关生效）

从 scene 53 长沙街道经 `#316` 回大地图，落点 `(2243,2846)`，
然后连续 5 段短步（每步回读 `position` + `battle`）：

| 目标 | 实际位置 | battle.visible | battle.id |
|---|---|---|---|
| (2200,2800) | (2224,2825) | False | None |
| (2150,2750) | (2150,2750) | False | None |
| (2100,2700) | (2100,2700) | False | None |
| (2050,2650) | (2050,2650) | False | None |
| (2000,2600) | (2000,2600) | False | None |

**约 300px 移动、0 次随机战**；位置每步都正常变化（不是卡住）。

对比：同一区域此前每次短走都可能触发 War113 / War116 / War197，
本次全部干净。

## 读档与配置

```
restart p383_jiguan6  -> ok, prev_pid 12360, new_pid 35365
verify-load           -> ok: true, mismatches: []
configure             -> map_speed 8 / effective 2 / battle 8 / reward 10
state                 -> scene 59 長沙書店 (561,315), 8079 = 6
```

## 当前进度

`机关图 item_id 8079 = 6`，`flag143 = 1`。
按路线复核文档，累计交满 6 张即可得 `8072 楼船`。
下一步：到 31/2390 找周瑜交付 6 张机关图。
