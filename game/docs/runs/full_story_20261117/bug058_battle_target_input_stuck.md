# BUG-058【已撤回：误判】所谓「commands=[] 空菜单卡死」其实是技能弹窗正常替换

**原始登记**：2026-11-19 12:1x
**撤回时间**：2026-11-19 13:3x
**状态**：**结论错误，已撤回**。战斗没有被阻断，不需要改代码。

## 我错在哪

我看到 `inspect` 里 `battle.state = "menu"` 且 `battle.commands = []`，
就断定「菜单状态却没有按钮 → 任何输入都无效 → 回合卡死」。

**漏看了一个关键字段**：同一份快照里 `battle.popup.kind = "skill"`、
`battle.popup.visible = true`，并且 `popup.entries` 有 5 个真实技能条目。

命令面板被技能弹窗替换，本来就是正常状态：`Commands` 清空之后
由 `popup_panel` 接管输入。`commands=[]` 只是「当前不是命令面板」，
不是「菜单空了」。

## 可核对的证据（`game/docs/runs/full_story_20261117/actions.jsonl`）

时段 `1795062082 – 1795062107`：

```
1795062082.12 key Escape
1795062083.27 click x=502.0 y=205.0        ← 点中许褚第 3 行「武术技能」类别
1795062086.42 inspect state=menu cmds=0 popup.kind=skill popup.visible=True entries=5
     entry 重  锤   内力 27 pos [308.0, 104.0]
     entry 狮 子 吼   内力 27 pos [308.0, 123.0]
     entry 连  击   内力 22 pos [308.0, 142.0]
     entry 震  击   内力 13 pos [308.0, 161.0]
     entry 灭 魂 击   内力 36 pos [308.0, 180.0]
1795062093.02 click x=502.0 y=250.0
1795062096.14 inspect state=menu cmds=0 popup.kind=skill visible=True entries=5
1795062102.40/103.00/103.53 key Down ×3
1795062104.13 key Enter
1795062107.30 inspect state=menu cmds=0 popup.kind=skill visible=True entries=5
```

`popup.entries` 里每一项都有 `input_position`，都是可点的真实 GUI 按钮
（来自 `StoryPilot._battle_buttons(battle.popup_panel._list, ...)`）。
所以当时**只要点 `[308,180]` 的「灭魂击」就能继续**，我却一直去点地图和命令按钮。

## 我为什么连续误判两次

1. 第一次把 ESC 前的 `state=select_target` 与之后的 `state=menu` 对比，
   以为 `_on_cancel()` 把按钮清空后没重建；
2. 随后读 `BattleScene._on_cancel()` 的
   `elif _state == "menu" and not _moved:` 分支，看到 `_moved=true` 时该分支不成立，
   就认定「函数空转 → 菜单空了」。

**但那段代码根本没被执行到**：ESC 发生在 `select_target`，
走的是更上面的 `if _state in ["select_target","select_cell"]` 分支，
该分支明确调用 `_open_action_menu(active)` 重建菜单。
之后点击 (502,205) 命中的是技能类别项，才打开了技能弹窗。

也就是说：**我根据代码推断出一个「应该卡死」的路径，
却没有回到 `actions.jsonl` 核对当时的 `popup` 字段来验证。**
这是第二次犯「凭单一线索下结论」的错（前一次是金羽/隐藏戒指的 item_id 混读）。

## 已清理

- 删除了基于错误结论写的一次性探针
  `game/tests/bug058_cancel_commands_probe.gd/.tscn`（未提交，已删除，无残留）。
- 未修改任何战斗代码。
- 未提交任何与 BUG-058 相关的修复。

## 真实待办

战斗本身仍在进行（War197，许褚行动中，只剩 1 只巨象 188 HP）。
下一步应当用 `popup.entries` 的实际 `input_position` 点一个可用技能条目，
把这一回合打完，再核对战果。
