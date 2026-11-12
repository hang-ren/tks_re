# R03/R04 隐藏物品接近完成条件（2026-11-13）

只使用原版发行样本。原文件SHA-256为`aa20fbe42bb9a46564c0855e339f60a4cb66ebcb0f670f70a7fa4f1a31f7fd6a`，恢复PE为`56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。本轮没有再次反编译，全部复用`original_tks_rea/headless/`中的现有完整C与汇编，不使用2013代码。

## 原版行为与确认缺陷

- `game-0040818c.json`：目标d15（偏移0x3C）为0时不限制距离；否则比较双方d10/d11的曼哈顿距离，`distance <= d15`时返回非零。
- `game-004099b0.json`：启动接近后，每轮先推进实体，再检查40818C；进入距离即退出，随后407A74清行走位并回待机帧、407A28朝向目标，最后再次检查距离并返回交互是否成立。
- `game-00408e5c.json`：点击时先40818C；距离不足进入4099B0，返回成功后type110调用408B30。不是要求走到物品脚底才发放。
- `game-00407aa8.json`与`game-00407430.json`：原版逐拍取向目标的直线采样并按四边阻挡侧移。这不等于点击物品时会自动绕过任意障碍；不能把存在AStar路径单独视作原版应当单击可达。

复刻`MapScene._handle_player_movement`原来只等距离点击终点4px以内或本拍位移小于0.2px。物品终点通常在地形之外，侧移仍有小位移时不会结束，`_finish_click_walk`不执行，造成走近后不拾取、腿还在动。修复为每拍移动前后检查待交互对象的d15范围，成立就停止、回待机并走原有交互入口；同时范围内的新点击取消上一次点击行走。禁用/隐藏的目标不能在完成时继续交互。

## 101组真实入口检查

新增`tests/map_pickup_approach_probe.tscn`，从TKMat的type10读取目标场景/落点/方向，覆盖50件物品、101组入口。全部入口均通过实际玩家脚底碰撞检查。每组重置存档与目标状态，调用真实`handle_world_click`与逐tick移动；修复后实际发放物品、检查背包增加及停步，并等待拾取提示协程结束再释放地图。

原版静态复算的分类为：4组初始就在范围、63组逐拍进入范围、33组在范围外停止、1组重复位置达到3600 tick。当前真实入口探针还保留了6组被更高绘制层覆盖、2组初始禁用的点击结果；这些入口不应被强行改成可选。

| 当前真实结果 | 组数 | 说明 |
| --- | ---: | --- |
| `ready_immediate` | 4 | 初始就在d15范围，立即发放并停止旧行走 |
| `walk_stopped_in_range` | 56 | 按原版整数逐拍路径进入d15范围，发放并回待机 |
| `blocked_outside_range` | 32 | 原版侧移后仍在距离外停止，保留直线点击边界 |
| `tick_limit_outside_range` | 1 | 场景125/#1286/入口501，原版第17拍重复位置；实测方向键可取消接近并恢复手动移动，保留原版点击边界 |
| `intercepted_by_2094` / `intercepted_by_4216` | 6 | #917/#1268中心被更高绘制层覆盖，保留原版优先级 |
| `inactive_in_current_state` | 2 | #918/#1282初始flags不可交互 |

当前实际发放60组，覆盖48件初始启用物品中的38件实体记录；10件启用记录仍没有由中心点击成功的入口：`893/901/917/1265/1267/1268/1289/1295/1300/1655`。其中917/1268的框中心分别被2094/4216覆盖；本批在框内露出采样点对4组917入口和2组1268入口逐一实测，全部选择目标、发放1件并在d15范围停步。每框5×5的命中结果及逐拍轨迹记录在`runtime_review/r04_pickup_approach_exact_after_20261113.json`，边界专项记录在`runtime_review/r04_pickup_boundaries_20261113.json`。

33组距离外结果均用Godot AStarGrid2D查询到进入d15范围的拓扑路径；其中32组原点击终点为solid，1组终点可走但直线路径受阻。AStar路径只作为边界诊断，本轮没有把点击移动改成自动绕路。`astar_range_search_complete`为真才表示候选搜索完整，不把有限候选未命中宣称为不可达。

## 证据与防回归

- 历史浮点移动结果：`runtime_review/r04_pickup_approach_after_20261113.json`；当前原版整数逐拍结果：`runtime_review/r04_pickup_approach_exact_after_20261113.json`。
- `tests/baseline/original_pickup_motion_20261113.json`由`tools/research/audit_original_pickup_motion.py`根据已归档的407430/4075C0/40723C/407AA8/40818C/4099B0证据静态生成，冻结方向、Bresenham采样、d50预算、侧移和101组入口轨迹；不是从修复后的Godot输出回填。
- 用旧提交的MapScene运行同一新探针，`SANGUO_PICKUP_APPROACH_CASE=6:921:2007`明确失败：进入范围不发放、旧移动不结束；日志`runtime_review/r04_pickup_approach_negative.txt`。运行后恢复工作区实现。
- 原有点击发放、地图签名、13,412条碰撞检查及新接近专项联合6/6通过；新增6组露出点和1组重复位置取消，完整101组回归仍为`failures=[]`；已有地图/战斗基线没有更新。
- 真实Main开窗：`runtime_pickup_approach_visual_probe.tscn`覆盖地图6/#921/入口2007（55 tick，晶矿8080）、地图59/#1279/入口349（40 tick，机关图8079）和地图119/#908/入口4338（29 tick，文王卦签8099）；三组均背包0→1、目标禁用/隐藏、`move_active=false`、`manual_moving=false`。截图与字段记录分别归档为`runtime_review/r04_pickup_map{6,59,119}_{before,after}.png`和`r04_pickup_approach_exact_visual.json`。夹具冻结剧情并明确显示主角，不将空画面算通过；这也不证明这些入口的所有剧情阶段已验收。

后续：33组距离外AStar可达但原版直线点击不绕路、全图传送可达性和动态门剧情时序继续开放。退出ObjectDB告警中音频实例已在`42f317cab`处理，序列用例剩余2实例及战斗/存档/游玩用例的其他实例仍单独追踪，不混入拾取修复。
