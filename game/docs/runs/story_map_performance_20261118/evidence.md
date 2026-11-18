# 大地图卡顿与内存增长修复

2026-11-18。BUG-053/054。仅在正式p333检查点的副本运行真实Main；
正式剧情输入暂停，没有覆盖正式存档。原版碰撞语义仍为40723C四边扫描，
光标排序/拾取语义仍为405CBC/406444/410B74。

## 根因及修改

1. 原MapScene每次revision变化都新建3500×3000的AStarGrid2D。
   建图约5秒、增加约690MiB；Enable/Disable也触发失效，
   切图返回又分配同样的网格，macOS分配器保留已释放内存。
   改为地形零/非零变化才增量刷新；按32×32小块外扩角色脚底，
   不将两处远门的中间区域合并刷新。只有一张大地图网格跨地图保留，
   L2快照不一致时比较碰撞变化后刷新，标题和结局清缓存。
2. 光标原来先排序全部实体，再对每个候选读回Image。
   改为矩形预筛、不可变帧的alpha位图缓存、仅排序实际命中者。
   原排序键、透明度大于0、逐帧offset/centered/flip及缩放保持。

普通实体不参与地形寻路障碍（can_walk既有约定）；Enable/Disable
保留全部剧情状态副作用，只取消与地形无关的寻路失效。

## 性能实测

设备：Apple M4 Pro，Godot 4.7.2，Compatibility/OpenGL 4.1 Metal。
窗口2626×1970，逻辑640×480；正式配置map_speed=8、logic_scale_cap=2。
大地图336个实体，1990个节点。不要把节点数当实体数。

| 项目 | 结果 |
|---|---|
| 改前光标三组位置，每组3次 | 10.308 / 9.608 / 9.150ms |
| 改后相同三组位置，每组3次 | 0.465 / 0.329 / 0.330ms |
| 地图正常运行240帧 | 中位16.675ms，P95 18.048ms，最大18.522ms |
| 首次建网（尚未解决） | 5018.529ms，约690MiB静态分配 |
| 同一网格开门/关门 | 59.986 / 60.454ms，RSS均3060384KiB |
| 3轮24次切图，12次回大地图 | 网格恢复0.189–0.679ms |
| 第2轮末/第3轮末大地图RSS | 3286640 / 3303648KiB（仍增加约16.6MiB） |
| 标题释放后 | 旧地图0，旧网格0，孤立节点0，静态约1.38GiB |

原先TIME_PROCESS监视值在60帧采样中长时间保持旧值，不能当作逐帧耗时。
本报告仅采用ticks_usec帧间隔与函数直接计时。
探针最初直接调用Main读档回调，窗口标题未隐藏，旧截图作废；
最终改用TitleScreen._load_slot后重新采集，world.preview.png已确认是地图。

三轮测试不能证明长期内存完全稳定。首次建网、约0.6秒地图挂载和
全局资源缓存仍有开销；本次不因未证实的缓存风险改Assets或动画/材质。

## 行为回归

`regression/`：15/15通过，含编辑器、场景生成、原指令长度预检，
地图碰撞、隐藏物品、深度、动态门、南蛮脚底、遇敌、传送竞争、
成都导航、战后脱困、story_pilot与保存读取。

最终小块集合版本`regression_final/`：8/8通过，包含相同三预检以及
map_collision、map_gate、dynamic_gate_script、story_pilot、main_save_load。
原斜向脱困测试仍有2个ObjectDB退出警告，其余无脚本/解析错误。

- map_collision：27831项，含206图原版签名及局部改写/跨实例缓存逐格对照。
- map_interaction：1163项，50物品/1250采样；alpha=1/255仍可命中，
  逐帧、翻转、居中和缩放对照。
- map_gate：10406项，3图7门。
- story_pilot：52项，含选择、战斗、奖励、存档与正常输入。

## 复现命令

先把p333的slot_1.json/sav.1复制到全新的隔离存档目录。
不得把SANGUO_SAVE_ROOT设为正式run的saves目录。

```sh
SANGUO_SAVE_ROOT=/tmp/sanguo_memory_window_final \
SANGUO_STORY_RUN=/tmp/sanguo_memory_window_final/pilot \
SANGUO_MEMORY_SPEED=8 SANGUO_MEMORY_CURSOR=1 SANGUO_MEMORY_GATE=1 \
SANGUO_MEMORY_NAV=1 SANGUO_MEMORY_CYCLES=3 \
SANGUO_MEMORY_OUTPUT=/absolute/output/result.json \
/Applications/Godot.app/Contents/MacOS/Godot --path game tests/story_memory_probe.tscn
```

加--headless可跑无头；输出路径和存档目录须独立。
SANGUO_MEMORY_SCREENSHOT为可选绝对截图路径。采样结束后回标题、
检查引用释放并退出，不写剧情存档。

正式检查点SHA256在测试后重新核验未变：

```text
slot_1.json 2346411a086196d814cf1b0be2ca268009630e42ad83e00030e2c0fc4aab9ad6
sav.1       d76f5ae01bc55a65c7545634cfe4e64d69223700ebcf904035c6fd9b2c998252
```

正式路线待修复提交后由DSH从p333标题加载、verify-load核对，再推进送信，
检查场景、flag331、存档与RSS；不把隔离切图测试当作正式剧情进展。
