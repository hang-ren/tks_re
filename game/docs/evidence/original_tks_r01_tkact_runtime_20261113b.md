# R01 TKAct 逐层推进与混合模式复核（2026-11-13）

本轮只使用 2002 原版证据，不使用 2013 强化版逆向代码。

## 原版证据

- REA/Ghidra 伪代码：`game/docs/evidence/original_tks_rea/headless/game-004434bc.json`。
- 目标函数：`FUN_004434bc`，请求地址 `0x004434bc`，证据状态 `complete`。
- 该伪代码观察到：每个 TKAct slot 在 `tick_interval` 达到后推进运行时帧；`start_delay` 是倒计时；`first_frame/last_frame/loop_behavior` 决定循环或停止；`move_mode=1` 使用动作位移增量，`move_mode=2` 按方向对 `step_value` 做斜向步进；`blend_mode` 分派到 0～5 号绘制函数；动作总帧由记录级时长控制。
- `tools/TKSSuite/docs/tksexe/tkact_record_structure.md` 与 `animation_sprite_binding.md` 记录了同一字段布局和 `type=1→Aa.jvg`、`type=2/3→Af.jvg` 绑定。

## 本轮实现

- `GameSkillCatalog.tkact_action()` 保留 `frame_direction`、`tick_interval`、`start_delay`、`move_mode`、`step_value`、`step_delta` 等 slot 字段。
- `BattleScene._action_visuals()` 按原版节拍计算当前 slot 帧：延迟期间继续显示首帧；之后按 `tick_interval` 取帧；支持正/逆向帧区间和 `loop_behavior`；所有 `direction_mode=4` 的 Aa/Af 层都使用 `dir_frame_offset`；`move_mode=2` 按原版四方向符号更新偏移。
- `BattleUnit` 为预置的 8 个 ActionLayers 缓存材质：blend 2=ADD、3=SUB；blend 4 按原版亮度 alpha 保留 alpha 调制，不再错误映射为 MUL；blend 5 使用灰度 CanvasItem shader。普通/染色模式保持默认混合。
- TKAct 尾部音效延迟改为按动作记录实际总帧归一，不再固定除以 16。

## 验证

```text
TKACT_ACTION PASS
SCENE_ARCH PASS
Scene regression: 5/5 passed
真实窗口 battle 101：无解析错误/崩溃；保存截图 /tmp/sanguo_action_battle_20261113.png
```

探针额外覆盖：TKAct 3 的 Af 方向层、Aa 方向步幅，TKAct 5 的 mode2 加速度，TKAct 349 的 ADD 混合字段。

## 事件帧分段推进（2026-11-13）

- `GameSkillCatalog.action_event_frames()` 按原版 `sub_4434BC` 语义只接受
  `param16[4..11]` 中严格递增、且 `< param16[2]` 的有效前缀；重复、乱序、负数和越界槽位不会被误算。
- `GameSkillCatalog.split_action_damage()` 接入原版剩余值向上取整分段：40/3=`14,13,13`，41/3=`14,14,13`，120/2=`60,60`。
- 普通攻击和技能的既有单次伤害结算现在把该分段结果用于飘字显示；HP、状态、击杀、奖励和 RNG 仍只执行一次。技能事务已移动到动作开始前，符合 `4434BC → 4400DC → TKAct` 顺序；技能伤害、治疗、MISS、反弹、状态和解除事件进入队列，并在有效事件帧触发，死亡目标的伤害浮字允许在死亡清理后显示。
- `move_mode=1` 已接入动作级直线位移：运行时深拷贝 TKAct，按攻击者与目标屏幕位置在图层上插值，不改动单位格子坐标。

本次 `TKACT_ACTION` 探针新增上述三类动作样本和乱序前缀断言；`battle_player`、`battle_ai`、`world_battle`、`original_logic` 回归均通过。真实窗口短跑也通过，采样图为 `/tmp/sanguo_event_split_20261113.png`（无解析错误或崩溃）。

## 尚未完成

- 普通攻击仍在既有动作结束后结算，因此其伤害浮字尚未迁移到与技能相同的预结算事件表；受击/死亡动作仍未接入。
- 原版 0/1/4/5 号绘制函数的颜色、亮度和十魔将特殊路径仍需逐函数截图核对；本轮完成 1/4 的 alpha 近似与 5 的灰度近似，2/3 有明确 Godot 混合等价物。
- 受击与死亡仍是当前复刻的简化闪烁/淡出，C9 保持 `partial`。
