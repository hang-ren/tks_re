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
