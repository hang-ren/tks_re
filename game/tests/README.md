# 测试 / 验收脚本

全部用无头 Godot 跑真实工程，不 mock、不瞬移。

| 入口 | 作用 | 命令 |
|---|---|---|
| `map_scenes_check.tscn` | 206 张地图场景 ↔ 原版数据一致性（实体、坐标、尺寸、脚本/传送目标） | `godot --headless --path game tests/map_scenes_check.tscn` |
| `map_behavior_probe.tscn` | 对 12 个场景采样碰撞/深度/传送/寻路签名，用于**改动前后 diff** | 同上，看 `tests/baseline/` |
| `play_harness.tscn` | 像玩家一样跑 `SANGUO_PLAY` 步骤（寻路 + 传送 + 拾取 + 存档） | 改 `play_spec.txt` / `start_scene.txt` 后跑 |

## 为什么需要 `play_harness`

`SANGUO_*` 钩子在 `Main._ready()` 里读环境变量，而 `--script` 入口既没有 autoload
也传不了环境变量。harness 先 `OS.set_environment` 再实例化真实 `Main.tscn`，
走的是玩家启动游戏的同一条路径。起始场景与出生点写在 `start_scene.txt`
（`scene,x,y`）——**出生点必须落在可行走格上**，否则 `can_walk` 会拒绝一切移动，
表现为 `[walkto] no path`。

## 验收做法：改动前后跑同一套脚本

地图重构的行为回报不看截图，看可 diff 的签名：

```
# 改动前
echo -n before > tests/baseline/tag.txt && godot --headless --path game tests/map_behavior_probe.tscn
# 改动后
echo -n after  > tests/baseline/tag.txt && godot --headless --path game tests/map_behavior_probe.tscn
diff tests/baseline/map_signature_before.txt tests/baseline/map_signature_after.txt   # 必须为空
```

`play_harness` 同理：同一份 `play_spec.txt` 在改动前后各跑一次，逐行对比
`path cells=`、落点坐标、`failures=`。

## 校验器必须能失败

`map_scenes_check` 会先 `load()` 13 个关键脚本并检查 `can_instantiate()`，
失败直接退出 1。**加这条是因为踩过坑**：Godot 对脚本编译错误不改变进程退出码，
曾经出现依赖脚本编译失败、校验器照样打印 OK 并返回 0 的假通过
（那次是 `FloatText` 的类型推断错误）。

反向验证过一次：手改 `map_012.tscn` 里一个实体的坐标 →
`FAIL scene 12: entity 903 at (999,332), data says (313,332)`，退出码 1。

## 引擎组件替换怎么验

换 Godot 原生组件（Audio/粒子/FloatText/相机）同样用上面两套：
签名 `diff` 必须为空 + `play_harness` 逐行一致，另外对「渲染类」改动补一次
真机截图（雨景、浮动文字）做视觉核对——因为签名覆盖不到像素。
