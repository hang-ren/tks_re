# 剧情操作驱动交互资格保护

日期：2026-11-18。正式输入仍由 DSH 持有；以下均为隔离真实 Main 验证。

## 缺陷与修复范围

`PlayScript._poll_interact` 直接调用 `MapScene.debug_interact`，后者直接进入
`_interact_with`，不会经过普通鼠标的 `_cursor_hits`。因此旧驱动即使发现实体
已禁用或没有交互标志，也可能派发其 B 链，绕过正常剧情前置。

正常命中入口要求 `record.flags` 的 1、4 两位同时存在，见
`MapScene.gd` 的 `_cursor_hits` 与其原版 `410B74` / `406864` 注释。
修复在诊断驱动派发前检查 `enabled_state`、`flags & 5 == 5` 和既有可交互类型
5/20/110/200；不符合时记一次失败并停止，保持已有距离、VM 和输入锁检查。
没有更改正式实体启用状态、剧情标志、角色或存档。

## 验证方法与结果

`tests/story_interaction_guard_probe.tscn` 实例化真实
`app/main/Main.tscn`，使用独立 `SANGUO_SAVE_ROOT` 与 `SANGUO_STORY_RUN`。
夹具仅移除药店 DEFINE 的问候选择，以隔离“能否派发交互”这一边界；
商店仍由实际 `BuyMenu(13,0,22)` 打开，并用正常 Escape 输入关闭。
这不是正式采购或剧情通过证据。

| 证据 | 结果 |
|---|---|
| `before_valid.log` | 9 项中 4 项失败；缺启用位、缺交互位均仍派发药店脚本 |
| `final.log` | 无头 9/9；两种无效目标均不派发脚本，合法药店正常开关 |
| `window_final.log` | 开窗 9/9；同样覆盖失败停止与正常商店关闭后驱动完成 |
| `pilot_regression.log` | 既有 StoryPilot 回归 52/52 |

2026-11-18 复核上述最终日志均有 PASS，未以早期夹具日志代替结果；
`git diff --check` 通过。正式 PID82485 启动早于此修复，应从已保存的
`p139_t19_unlocked` 受控重启、真实标题读档并 `verify-load`，再继续正常输入。
正式同动作效果待该新实例复验，不能据隔离药店结果声称已经完成采购。

## 正式加载与交谈复验

DSH 从 `p139_t19_unlocked` 受控恢复，新正式实例为
PID86428 / session `86428-1794942262`。
`full_story_20261117/load_checks/1794942296904810000.json` 返回
`ok=true`、槽4、场景18、银两49664、`mismatches=[]`。
Codex 独立核验 p139 的 JSON 与 sav 双格式 SHA256 均与清单匹配。

该实例随后正常进入场景82，并通过 `interact:2357@82` 打开药店实际GUI；
`actions.jsonl` 的1794942542.06276详细观察显示当前驱动仍在该交谈，
药店可见，随后正常购买按钮输入有回执。只读状态已实际出现
106培元丹20颗及104九转续命丹，银两按每颗80/320减少。
这验证新版资格保护不阻断合法药店交谈，不代表全部采购或T19连战通过。

登记回归入口后执行：

```sh
python3 tools/verify_scene_refactor.py --only story_pilot story_interaction_guard \
  --output-dir game/docs/runs/story_interaction_guard_20261118/registered_regression \
  --jobs 1
```

结果5/5通过，包括 editor、map_generator、script_command_lengths 与上述两项；
日志在 `registered_regression/`。验证器同步实际 StoryPilot 计数为52。
