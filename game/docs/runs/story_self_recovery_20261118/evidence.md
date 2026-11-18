# 本人回合大药补给与真实滚轮选药

2026-11-18。正式输入由 DSH 持有；本目录测试使用独立存档和真实 Main。

## 行为与边界

- `story_battle_play.py --self-recovery` 只在当前行动者本人回合给本人补给。
  远处更重伤的队友不再抢占补给目标；不自动复活。
- 药品行被弹窗裁切时，从同次观察的行矩形和滚动区矩形确定上下方向，
  通过正常鼠标滚轮输入显示药品，不写滚动值。缺几何、缺药或上下文改变即停。
- StoryPilot 允许滚轮 4/5，并将弹窗滚动位置纳入输入 token；
  每次输入仍受 session、generation、turn、token 和回执约束。
- 正式实例必须重启并真实标题读档，旧 PID 不会热加载本次 GDScript 改动。

## 实测

`headless_final.log`、`window.log` 均为：

```text
STORY_SELF_RECOVERY actual_hp=260 actual_mp=95 item104=2 item106=2
STORY_SELF_RECOVERY PASS checks=6 errors=0
```

外部助手各发送 17 次正常 GUI 输入，完成两次移动及两次用药。
本人 HP40→260、MP5→95；104/106 均从 3 减至 2，更重伤的许褚仍 HP1。
真实弹窗滚动位置大于零，正常行动时间合计180。
输入和回执分别保存在 `headless_final_saves/pilot/battle_tactics/`、
`window_saves/pilot/battle_tactics/`。

开窗截图 `window_saves/pilot/screenshots/13453669.png` 已由 Codex 实际查看：
培元丹名称和本人上方“+90 内力”可见。本测试不代表所有药品或所有战斗通过。

首次 `headless.log` 的两项失败来自夹具：maxHP500 时第一颗大药后
260/500 仍低于70%，第二回合继续补HP。改夹具 maxHP300 后才按计划测试
第二回合补MP；未因此修改产品药效或恢复阈值语义。

```sh
cd tools
python3 -m unittest test_story_battle_play test_story_play test_story_puzzle_play test_story_route_plan
```

共48项通过，包括本人优先、滚动方向、缺几何拒绝及滚轮 token/回执保护。

`regression/report.txt`：7/7通过；其中 StoryPilot52/52、交互保护9/9、
战斗弹窗输入10/10、10倍战斗收益12/12。编辑器、地图生成及脚本长度检查通过。

## 正式交接

`p145_pre_war31_ready` 槽2两种文件 SHA256 已独立核验：

- JSON：`46591ead1c86d740d51a863a50485a9e146e1fcc4717e35ad3cd070b5294a257`
- sav：`343dc3896804221eb11bef0e18262e2776b30e82a66127e9c74b1f700dc99e36`

DSH 续跑请求 `mcp-f860de6d-45a8-41fd-85ff-556d75f43379` 已返回 started：
从 p145 受控重启、真实标题读档及 verify-load 后，正常打 War31/96。
started 只表示已交付；正式战果和离营后置另行验收。
