# 坐标链已排除：投递原样、正反换算 12/12 自洽

**时间**：2026-11-20 14:0x
**依据**：`last_mouse` 诊断 + `cellprobe`（均为只读）

## 1. 投递无缩放（关键反证）

```
我 push 的坐标            (320, 240)
_gui_input 收到 event.position  (320, 240)   ← 完全一致
```

`battle.last_mouse.position` 直接记录 `_gui_input` 拿到的 `event.position`，
**与我传入的值逐分量相同**。

→ **不存在「被 content_scale 缩小」**。
先前用 `hover` 反推得到的 `×0.25` 是被**残留 hover** 误导：
`hover` 记录的是**上一次** motion 的结果，不是当次。

## 2. 正反换算 12/12 自洽

同帧 12 个 `reachable` 目标，用 `input_position` 反解回 `cell`：

```
cell(16,15) → input[695,533] → 反解(16,15) ✓
cell(15,14) → input[695,477] → 反解(15,14) ✓
...
不一致 0 / 12
```

`cell_to_px`（生成 `input_position`）与 `cell_from_screen`（反解）
互为精确逆运算，`camera` 也正确参与。

## 3. 实测尺寸（澄清，不作修复依据）

```
viewport_size  [640, 480]
window_size    [2636, 1970]
content_scale  [0.2428, 0.2437]
```

这些只是记录事实。**不据此做除法修复**。

## 4. 因此「点击落错格」的真因收缩为

坐标链既已排除，剩余可能就是**时序**：

- 点击时 `_state` 已不是 `select_move`（例如前一次点击落进菜单项，
  先消耗了移动/行动），于是 `_on_board_click` 走 else 分支；
- 或 `active` 已切换到别的单位，`_reachable` 属于上一个单位。

**这与实际观察吻合**：失败的几次，事后再看 `active` 都变成过别人
（孙权/曹操），或 `state` 变成 `menu`。

## 5. 作战规程（据此收紧）

每次移动必须：

1. 同一帧 `inspect` 得到 `state / active.cell / reachable / camera`；
2. `cellprobe(x,y)` 确认反解格等于目标、且 `in_reachable == true`；
3. **确认 `state == "select_move"` 且 `active` 是预期单位**；
4. 立即 click；
5. 立刻 `inspect` 复核 `active.cell` 是否变化；若 `state` 变成 `menu`
   且 `cell` 未变，说明点击被当作其它指令，停止并重读。

## 6. 待办

- `hover` 语义需修正为「当次 motion 结果」——目前会残留，
  已影响诊断可信度（记录为工具缺陷，非游戏缺陷）。
