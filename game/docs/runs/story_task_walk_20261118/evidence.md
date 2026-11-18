# 任务助手串行步行验证

2026-11-18。仅扩展`tools/story_play.py`的`task_steps()`，
支持正常`walk`步骤与最终可选`to`，未修改产品寻路或正式游戏状态。

- 每段单独`act play`，显式`expected_scene`，复用现有正常移动与碰撞。
- 等driver结束及`safe_to_save`，同场景再核坐标误差不超过0.75像素。
  原14像素接近容差不能使后段提前投递。
- 保留原任务标签、session、已提交回执与续跑机制；
  意外切图、战斗、选择、小游戏、失败及坐标不符均停止。
- 非法坐标与混合操作在输入前拒绝；不能用步骤参数注入其它命令。

## 自动检查

命令在`tools/`执行：

```sh
python3 -m unittest test_story_play test_story_route_plan test_story_battle_play test_story_puzzle_play
```

37/37通过。其中新增7项覆盖参数拒绝、串行准确到点及末段切图、
driver已结束但实际仍移动、近点未到、意外场景、战斗中断、异session续跑拒绝。

## 隔离真实Main

最终证据为`final/game.log`、`final/tasks/waypoint_actual.json`、
`final/actions.jsonl`及对应回执。PID56761，session56761-1794935209。
独立`SANGUO_STORY_RUN`和save-root，清除全部继承的`SANGUO_*`，
在真实Main参考大地图启动于(1383,1991)，仅隔离实例关闭随机遇敌。

正常输入顺序：

1. walk(1383,1986)，实际到点后继续。
2. walk(1385,1985)，实际到点后继续。
3. walk(1385,1982)，实际到点，任务`complete`、completed=3。

实际输出：

```text
{"reason":"complete","completed":3,"scene":0,"position":[1385.0,1982.0],"session":"56761-1794935209"}
STORY_TASK_WALK PASS 3/3 runtime waypoints; script errors=0
```

Godot在40秒诊断时限正常退出0，无SCRIPT ERROR或Parse Error。
此前根目录的短时限尝试只返回completed=2，第三段随后才到点，
所以不以该次中途结果计作完整任务验收；最终使用上述独立final会话。
本探针不代表正式DSH剧情路线已经使用或完成该助手。
