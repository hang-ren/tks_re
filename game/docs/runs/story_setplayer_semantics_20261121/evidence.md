# SetPlayer 行动开关语义回归

2026-11-21，Codex 在 Desktop 工作区修正 `27a6b6dc9`。

原版依据为 corpus 的 `game_restored/functions/0040c7cc.c` 与 `.asm`。
其写入地址为 `00755b5c` 和 `008242e0`，行动开关由独立指令维护。

验证入口为 `res://tests/player_act_after_setplayer_probe.tscn`，实例化真实 Main。
无头与开窗各通过 34 项。既有 `map_motion_encounter_probe.tscn` 通过 18 项。
三个运行分别使用隔离存档和桥接端口 19091、19093、19092，日志中无脚本错误。

```text
headless.log   PLAYER_ACT_SETPLAYER PASS checks=34 errors=0
window.log     PLAYER_ACT_SETPLAYER PASS checks=34 errors=0
encounter.log  MAP_MOTION_ENCOUNTER PASS checks=18 errors=0
```

第一次无头运行虽通过断言，但其桥接端口与正式剧情实例冲突，已使用独立端口重跑。
未将第一次运行计入上述干净结果。

剧情存档 p501 至 p502 的行动锁转变仍需重放追溯。
