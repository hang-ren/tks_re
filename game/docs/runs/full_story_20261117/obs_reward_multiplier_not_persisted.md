# OBS-014 reward_multiplier / map_speed 不随存档持久化

2026-11-18，正式 PID91685，从 p208_safe_no_travel（槽3）真实标题读档。

## 观察

存盘时（PID 71105）运行态为 `reward_multiplier=10, map_speed=8, battle_speed=8`；
读档后 inspect 回读为 `reward_multiplier=1, map_speed=4, battle_speed=8`。
`battle_speed` 保留，`reward_multiplier` 与 `map_speed` 回到默认值。

## 处置

用正常 `story_play act {"op":"configure", ...}` 入口设回 10/8/8，回读确认成功。
未修改存档文件或产品代码。

## 影响

- 每次 restart/读档后必须重新 configure，否则经验/金钱/JP 退化为 1 倍，
  浮点统计与"10 倍收益"验收会不一致。
- 建议（留结局后）：在 StoryPilot 恢复流程里持久化这两项，或读档后自动回填。
- 本条为非阻断，继续剧情。
