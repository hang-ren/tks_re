# 战斗点击坐标语义：`cellprobe` 与 `click` 必须同源、且中间不能滚相机

**时间**：2026-11-20 13:1x

## 关键实测对比

| 流程 | 结果 |
|---|---|
| `scrollcamera` → `inspect` → `cellprobe` → **立即** `click` | ✅ 3/3 成功 |
| `scrollcamera` → `inspect` → 稍后（中间又滚屏/隔了动作）→ `click` | ❌ 落点错（落到 `(14,16)` 而非 `(15,12)`） |

成功案例（本轮）：

```
scrollcamera dx=1 dy=1 ticks=6  → camera [384,256]
inspect                          → reachable 含 [15,12] → [423,165]
cellprobe(423,165)               → cell [15,12], in_reachable true
click(423,165)                   → 天翔移动到 [15,12] ✓
```

失败案例（上轮）：

```
scrollcamera dx=1 dy=1 ticks=10 → camera [288,160]
inspect                          → reachable 含 [15,12] → [519,261]
cellprobe(519,261)               → cell [15,12], in_reachable true
click(519,261)                   → 天翔落到 [14,16] ✗
```

## 尚未解释的部分（**保留为真实异常**）

两次 `cellprobe` 都正确反解到目标格、都 `in_reachable: true`，
但一次点击成功、一次落到别处。**差异原因尚未定位**，不做猜测性结论。

## 已加入的只读诊断（待重启验证）

`BattleScene` 记录、`inspect` 输出 `battle.last_mouse`：

```json
{"position": <_gui_input 收到的 event.position>,
 "cell": <该坐标反解出的格>,
 "canvas_local": <make_canvas_position_local(viewport mouse)>,
 "canvas_origin": <get_global_transform_with_canvas().origin>,
 "control_origin": <global_position>}
```

依据 Godot 官方语义：
- `Viewport.push_input(event, in_local_coords=true)` → `event.position` 是 **viewport 坐标**；
- `Control._gui_input` → `event.position` **相对该 Control 原点**；
- `CanvasItem.make_canvas_position_local()` / `get_global_transform_with_canvas()`
  → canvas(viewport) 与节点局部坐标之间的换算。

这三条链的实测值并列，就能判定差在哪一段，
而不是靠 `DisplayServer.window_get_size()` 比例去猜。

## 纪律（已生效）

1. 移动前必须 `cellprobe` 确认 `cell` 与 `in_reachable`；
2. **`cellprobe` 与 `click` 之间不做任何相机滚动**；
3. 点击后立即 `inspect` 确认 `active.cell` 变化，未变则判定失败并停止试探。

---

## 第三次异常 + 定量证据（2026-11-20 13:3x）

### 现场

```
round 7, state select_move, camera [384,256], turn_serial 110
cellprobe(535,277) → cell [18,13], in_reachable true      ← 期望
click(535,277)     → active.cell 变成 [15,15]            ← 实际
hover（同帧）       → [11,13]
```

### 定量反解

用 `cell_from_screen` 的完整公式（含 `camera`）：

```
map_pos = pos + camera
xd = map_pos.x - 359 ; yd = map_pos.y - 365
xc = xd/56 ; yc = yd/28
gx = round(10 + (xc+yc)/2) ; gy = round(15 + (yc-xc)/2)
```

| 输入 | 反解 |
|---|---|
| `(535, 277)` 原样 | `(18, 13)` ← 与 `cellprobe` 一致，是**我想要的** |
| `(535×0.25, 277×0.25)` | **`(11, 13)`** ← 与 `hover` 实测**完全一致** |
| `(208, 248)` | `(15, 15)` ← 实际落点 |

`s = 0.25` 时命中，`s = 0.3` 也命中（格很大，容差宽）。
而项目视口 640 / 窗口 2626 ≈ **0.2437**，落在同一区间。

### 结论（待 `last_mouse` 最终确认）

**`_gui_input` 实际收到的 `event.position` ≈ 我传入的坐标 × ~0.25**，
即坐标在投递链上被**多缩放了约一个窗口→视口的比例**。

三次异常的成因一致：
- `(519,261)` → 实落 `[14,16]`
- `(535,277)` → 实落 `[15,15]`
- 成功的那几次，恰好因为目标格与缩放后的落脚格**同属一格**（格足够大），
  所以看起来"成功"。

这解释了为什么 `cellprobe` 全部正确、`in_reachable` 全部为 true，
却仍会落错格 —— **probe 走的是 `cell_from_screen` 直算，click 走的是事件投递**，
两者坐标语义不同。

### 待验证

`battle.last_mouse` 已记录 `_gui_input` 真正收到的 `event.position`、
`make_canvas_position_local` 结果、`get_global_transform_with_canvas().origin`、
`global_position`。重启后读这四个值即可判定差在哪一段，
再决定是修 `push_input` 的调用方式还是换算坐标。
**在此之前不做猜测性修改。**

---

## 重启决定（2026-11-20 13:5x）

**重启原因**：坐标投递缺陷未定位，新诊断字段（`window_size`/`viewport_size`/
`content_scale`/`last_mouse` 全链路）需重启才加载；当前进程旧代码无法验证。

**重启前战斗状态（将丢失）**：

```
round 8, state select_move, camera [384,256]
天翔 hp672 / MP159
敌 5 体 8274 HP
已消灭 6 名：华雄、袁绍、郭汜、李傕、高顺（+ 第 6 名）
```

**恢复基线**：`p441_113_slotted`
（scene 114，天翔持 342 长槊矛、技能槽含 113、全员满状态）

**代价**：War53 需从头重打（10 敌 / 15876 HP），已清的 6 名作废。
**收益**：拿到全链路坐标诊断，定位并修复缺陷后才能稳定通关。

**同时确认的操作事实**（本轮 6 次点击中 4 次成功）：
`cellprobe` 与实际落点不一致时，`hover`（`mousemove` 的只读结果）
与点击落点**一致** → 缺陷在事件投递环节，不在 `cell_from_screen`。
