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
- `BattleUnit` 为预置的 8 个 ActionLayers 缓存 CanvasItemMaterial：blend 2=ADD、3=SUB、4=MUL；普通/染色模式保持默认混合，避免在没有原版颜色参数语义时臆造色值。
- TKAct 尾部音效延迟改为按动作记录实际总帧归一，不再固定除以 16。

## 验证

```text
TKACT_ACTION PASS
SCENE_ARCH PASS
Scene regression: 5/5 passed
真实窗口 battle 101：无解析错误/崩溃；保存截图 /tmp/sanguo_action_battle_20261113.png
```

探针额外覆盖：TKAct 3 的 Af 方向层、Aa 方向步幅，TKAct 5 的 mode2 加速度，TKAct 349 的 ADD 混合字段。

## 尚未完成

- `param16[4..11]` 事件帧目前仍只保留在数据层；公共伤害/受击/飘字尚未按每个事件帧拆分驱动。
- 原版 0/1/4/5 号绘制函数的颜色、亮度和十魔将特殊路径仍需逐函数截图核对；本轮仅完成有明确 Godot 混合等价物的 2/3/4。
- 受击与死亡仍是当前复刻的简化闪烁/淡出，C9 保持 `partial`。
