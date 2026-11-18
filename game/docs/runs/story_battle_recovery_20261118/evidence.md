# 战斗正常补给与可靠恢复

2026-11-18。正式输入由DSH持有，本目录均为隔离Main。

外部`story_battle_play.py`通过普通点击完成两次行动：先从真实可达格正常
移动进入动作菜单，再点物品、entry_id药品行、合法存活目标。
默认102补90HP，105补40MP；缺药、上下文改变、无目标均停止。
不改战场属性、不发战果、不跨战自动处理。

`final.log`无头、`window.log`开窗各4/4，外部助手各8次点击，
HP40→130、MP5→45、两药各扣1。总行动时间180包含两次移动20与用药160。
早期`fixed.log`把预期行动时间误写160，属于夹具断言问题。

`pilot_regression.log`52/52，含真实战斗结束关闭自动战斗；
`item_regression.log`21/21。Python两套操作保护共34/34。
标题四槽真实GUI无头29/29、开窗30/30见`../story_title_load_20261118/`，
Codex已实际查看加载面板截图。正常GUI读档后必须先`verify-load 标签`，
不能只看restart复制收据。

正式War166的105及新PID82485的102证据见
`../story_item_command_20261118/evidence.md`；HP/MP药均已正式复验。
