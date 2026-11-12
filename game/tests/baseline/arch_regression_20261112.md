# 架构重构回归记录（2026-11-12）

基线：修改前 `9017874a5` 的工程副本 `/tmp/sanguo_arch_baseline_20261112`。
运行器：Godot `4.7.2.stable.official.ed1daf0bf`，真实 `Main.tscn` 入口；未 mock 游戏规则。

| 检查 | 结果 |
|---|---|
| 战斗 101，玩家自动操作 | 同版基线重复两次逐行相同；重构后 51 行签名完全一致 |
| 战斗 101，全单位 AI | 同版基线重复两次逐行相同；重构后 51 行签名完全一致 |
| 战斗结果 | 44 次行动、15 杀敌、经验池 630、JP 32、金钱 821、主角升 Lv3，单位/RNG/战报/角色/背包/旗标签名一致 |
| 地图行为 | 12 张代表地图 + 重挂载，共 13 行签名逐行一致 |
| 地图数据与载入 | 26 个脚本可实例化，206 张地图、3089 个实体、141 个脚本目标校验通过 |
| 真实存档自检 | 51 行数据语义输出一致；sav.1 曹操 Lv36、HP304、装备301/403、六技能槽99/121/270/277/315/333；Block A/B/C 回写差异均0 |
| 玩家操作回归 | 文王卦签8099入包；263格进民房、87格回市集；落点(536,444)/(504,391)一致；存档成功，failures=0 |
| 菜单信号 | 实际 `Button.pressed` → `command_selected` → 战斗路由：攻击进入目标选择，待机/防御/撤退各结束一次行动，防御/撤退状态正确 |
| 结算真机截图 | 前后均2626×1970；除系统鼠标指针区域外RGB逐像素一致 |

截图差异矩形为 `(799,1124)..(918,1288)`，共13416像素，裁切观察确认是当前系统鼠标位置导致的禁用手形指针。
卷轴、标题、奖励文字、日志与背景全部一致。标题字形缺口与背景透出角色在修改前已经存在，本轮保留。

退出时仍有已有的 `ObjectDB` 警告：旧版战斗探针观察到48/49个，当前玩家探针49个；
旧版/当前玩家流程各3个，旧版/当前地图载入检查各1个。部分重复运行与真机截图运行没有输出该警告，
因此不能将数量当作确定性签名。战斗探针是在结算协程仍等待确认时退出；本轮未处理这些退出清理警告。
运行时 `SCRIPT ERROR` / `ERROR` 的最终验证日志均为0。

## 重跑命令

下列 `godot` 为 `/Applications/Godot.app/Contents/MacOS/Godot`。

```bash
SANGUO_PROBE_MODE=player SANGUO_PROBE_EXPECT=res://tests/baseline/arch_battle_player_20261112.txt SANGUO_PROBE_OUTPUT=/tmp/battle_player_current.txt godot --headless --path game tests/battle_behavior_probe.tscn
SANGUO_PROBE_MODE=ai SANGUO_PROBE_EXPECT=res://tests/baseline/arch_battle_ai_20261112.txt SANGUO_PROBE_OUTPUT=/tmp/battle_ai_current.txt godot --headless --path game tests/battle_behavior_probe.tscn
godot --headless --path game tests/map_behavior_probe.tscn
diff game/tests/baseline/arch_map_20261112_before.txt game/tests/baseline/map_signature_current.txt
godot --headless --path game tests/map_scenes_check.tscn
SANGUO_SCENE=12 SANGUO_SELFCHECK=1 SANGUO_ITEMCHECK=1 SANGUO_TEXTCHECK=1 SANGUO_GRANTCHECK=1 SANGUO_SAVE_ROOT=/tmp/sanguo_arch_current_saves godot --headless --path game
SANGUO_SAVE_ROOT=/tmp/sanguo_arch_current_saves godot --headless --path game tests/play_harness.tscn
SANGUO_RESULT_SHOT=/tmp/battle_result.png SANGUO_PROBE_OUTPUT=/tmp/battle_visual.txt godot --path game --rendering-driver opengl3 tests/battle_behavior_probe.tscn
```

菜单信号核验脚本位于临时工程 `/tmp/sanguo_menu_verify_20261112/tests/menu_signal_check.gd`，只用于本轮连接检查。
完整日志：`/tmp/battle_player_after.log`、`/tmp/battle_ai_after.log`、`/tmp/battle_result_final.log`、
`/tmp/map_after.log`、`/tmp/maps_check_final.log`、`/tmp/selfcheck_after2.log`、
`/tmp/play_after2.log`、`/tmp/menu_signal_check.log`。

## 测试宿主存档隔离修正

旧 `play_harness` 在 `_ready()` 才设 `SANGUO_SAVE_ROOT`，而 `GameState._init()` 已经读过环境变量，
导致第一次旧版基线把测试槽12写入 `user://saves/slot_12.json` 与 `sav.12`。
绝对目录为 `/Users/tianzuoxin/Library/Application Support/Godot/app_userdata/三国群侠传 · 重制版/saves/`。
两个文件的创建时间均为2026-11-10 16:46:16，修改时间均为本轮首次基线的2026-11-12 09:07:30，
确认覆盖了已有第12槽。没有运行前备份，无法确认或恢复旧槽内容，故未删除或再次覆盖该目录；随后所有回归均使用隔离目录。
宿主现同时设置 `GameState.save_root`，并保留从进程传入的目录，已实测保存路径落到 `/tmp/sanguo_arch_current_saves/`。

覆盖边界：这是行为与结构等价回归，不代表所有原版技能/道具界面均已完成保真验收。
