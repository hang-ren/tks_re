# 显式单回合施法工具

2026-11-18。正式输入仍由DSH独占，Codex仅开发及隔离测试。

- `tools/story_battle_cast.py`接受明确的战斗编号、玩家WarPC、GUI组名、
  弹窗技能entry_id、唯一目标battle_slot及可选明确移动格。
- 只发正常GUI点击，复用StoryPilot新鲜状态、battle_token和
  `story_battle_play.board_point`。不写角色、背包、旗标或战斗结果。
- 每个动作先落盘再提交，回执随后保存；每个turn最多一个施法尝试，
  有遗留记录时不重放。进程、generation、行动者变化均停止。
- 技能未学/禁用、目标死亡/超距/遮挡、未知弹窗、非法移动及输入拒绝
  交回操作者。不会猜替代目标、自动防御、跳过回合或接管NPC。
- 返回角色和目标HP/MP前后快照、回合变化和完整输入记录。
  `turn_advanced`不是伤害成功断言，仍须检查实际消耗、目标效果和剧情后置。

## 隔离验证

执行：

```sh
python3 -m unittest discover -s tools -p 'test_story_battle*.py' -v
```

结果43/43：新增施法14项、既有战斗助手29项。新增覆盖：

- 组名空格与繁简归一化，不能选错组。
- 只选准确已启用技能；隐藏行使用真实滚动区。
- 玩家周瑜与NPC孙权同id18时按slot选择正确NPC，非法/死亡/超距目标停止。
- 只接受明确可达移动格，不接管已有物品或未知目标选择。
- 完整三次GUI点击均带当前token，核验MP与目标HP前后。
- 错误战斗、AI行动、自动战斗、进程变化不继续点击。
- 同turn存在无回执的尝试也拒绝重放。

真实Main外部邮箱验证使用`game/tests/story_cast_mailbox_fixture.tscn`：

- `headless_final.log`为6/6：外部Python客户端正常移动、点击技能组、
  治疗11与自身，HP50→110、MP100→80，实际调度推进到下一回合。
- `window.log`为7/7，结果相同，并实际生成截图；已查看窗口截图，
  战场、角色、菜单均非空。开窗退出没有ERROR或ObjectDB警告。
- 首次`headless.log`失败源于夹具在调度清空`last_skill`后再检查该字段，
  并在客户端落盘前退出。已修夹具而未放松HP/MP与回合断言；
  最终无头仍有11个退出ObjectDB警告，补齐`await Audio.shutdown()`后的
  开窗验证无此警告。

这些是隔离真实Main中的实际GUI输入，不计本轮剧情战果。
工具已交DSH，正式剧情战场的复验另以`battle_casts`记录核验。
