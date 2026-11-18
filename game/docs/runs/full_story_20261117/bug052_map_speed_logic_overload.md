# BUG-052 地图 8 倍时间缩放导致全量逻辑过载

**发现时间**：2026-11-18 22:xx  
**严重级别**：性能阻断  
**状态**：已修复并完成正式重启复验

## 现象

完整剧情运行把 `map_speed` 配为 8。Godot 窗口可见，但主线程长期满载，
输入和路径操作出现明显卡顿；运行约 50 分钟后进程 RSS 达到约 4.0 GB。

现场 PID `27539` 的对比读数：

| 地图速度 | CPU | RSS |
|---:|---:|---:|
| 8 | 约 96–100% | 约 4.0 GB |
| 1 | 约 9% | 约 2.98 GB |
| 2 | 约 18–22% | 约 2.40 GB |

降速后剧情仍停在可控地图状态，说明主要瓶颈跟地图速度缩放相关，
不是当前场景贴图本身或日志洪泛。

## 根因

`StoryPilot.gd` 原先直接把 `map_speed` 写入 `Engine.time_scale`。同时
`MapScene.claim_logic_frame()` 按 `60ms / Engine.time_scale` 缩短实体逻辑拍，
导致 8 倍地图速度把实体脚本、触发器、遇敌与碰撞扫描全部提高到约 8 倍频率。
地图上的 `PlayScript` 自动寻路又依赖这些逻辑拍，CPU 消耗随速度近似线性增长。

## 修复

- StoryPilot 地图逻辑时间缩放上限设为 `2.0`，并把故事运行窗口上限设为
  60 FPS，避免 120 FPS 的额外渲染开销。
- `MapScene.debug_walk_speed_multiplier` 只作用于诊断自动寻路的每拍位移预算，
 以 `请求地图速度 / 实际逻辑速度` 补回 8 倍路线推进速度。
- 普通玩家方向输入、碰撞判定、实体脚本和战斗时间缩放不改。
- 状态快照同时记录请求的 `map_speed` 与实际 `effective_map_speed`，便于验收。

## 回归计划

重启正式剧情后确认：

1. `state.json` 显示 `map_speed=8`、`effective_map_speed=2`；
2. 大地图 CPU 稳定在可接受范围，RSS 不再持续增长；
3. 自动寻路速度与修复前的 8 倍配置相当，传送、遇敌、存档行为不变；
4. 战斗仍按 `battle_speed=8`，奖励倍率仍为 10。

## 正式复验结果

- 重启前安全检查点：`p331_pre_perf_fix`，槽3；`slot_3.json` SHA256
  `b6172a9a6184646eefad5a4dad188892466d977b4effd250667a5a98e9ad4d5b`，
  `sav.3` SHA256 `6252e6b86fdf33e84c2b17e264f6b1a06db365f74e62ec0fe73fad79f2ce3781`。
- 旧 PID `27539` → 新 PID `40684`；读档回到 scene124 `(96,523)`，
  `verify-load ok=true`、`mismatches=[]`。
- 正式快照同时确认 `map_speed=8`、`effective_map_speed=2`、`speed=8`、
  `battle_speed=8`、`reward_multiplier=10`。
- 新进程无剧情操作连续采样20次、每2秒一次：CPU `8.1%–27.8%`，
  RSS约 `1.66 GB` 且全程稳定，进程状态无 `Rs` 尖峰；相较修复前
  约4.0GB与100% CPU，卡顿的逻辑拍过载已解除。
