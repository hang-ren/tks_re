# 显式单次战斗输入

2026-11-18。`tools/story_battle_step.py`只执行操作者指定的一次正常GUI输入。
正式输入继续由DSH独占，以下均为隔离验证。

- 支持move整数格、command精确组名、skill/item精确entry_id、
  target唯一battle_slot、back。
- fresh inspect确认战斗、玩家WarPC和控制权；board_point保留浮点并避开菜单，
  每次点击带当前battle_token。记录先创建，收据随后补入；
  同token已尝试、丢回执均拒绝重放。
- NPC或自动控制、错战斗/行动者、隐藏/禁用条目、非法/遮挡格、
  死亡或超距目标均停止。不会选择其它技能、目标或替操作者防御。
- `python3 -m unittest discover -s tools -p 'test_story_battle*.py' -v`
  为53/53：单步新增10项、施法14项、既有战斗29项。
- 外部Python客户端启动隔离`story_cast_mailbox_fixture.tscn`内真实Main，
  从本次观察选择一个明确可达格，随后逐次调用move→command仙术→skill11
  →target0。无头`headless_final.log`为6/6，开窗`window.log`为7/7；
  HP50→110、MP100→80，实际调度推进回合，再client_done握手后退出。
  两次最终日志均无ERROR或退出ObjectDB警告。
- 初次`headless.log`对应客户端沿用旧测试的固定格[11,16]，本次随机出生格
  为[17,16]，该目的地不可达；工具正确返回movement_not_reachable_or_occluded，
  发送0次输入。后续改为本次实时观察，不放松可达性与目标效果断言。
- 开窗截图在`window_saves/pilot/screenshots/`。

`input_submitted`仅证明提交成功，不能替代命中、用药或剧情胜利验收。
工具与规则已交DSH；正式输入记录另在主运行目录`battle_inputs/`核验。
