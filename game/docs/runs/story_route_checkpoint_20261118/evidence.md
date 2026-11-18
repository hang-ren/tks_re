# 动态门锁检查点路线规划验收

2026-11-18，Codex实现并核验，DSH独占正式输入。

## 问题与改动

T35正常交盒子后4339已经SetBlock(4339,0)，但初始参考地图仍锁此门，
原规划器拒绝目标。裸portal:4339从(1112,1414)虽找到613格路径，
途中先触碰4340而进入44；这不能证明4339目的地51失效。
猜测框外点(1541,1450)则无路，长循环等待没有推进。

`story_route_plan.py --checkpoint <标签>`现在只读当前安全检查点，
校验会话、场景、起点、槽位及JSON/SAV双SHA256，将已验证字节复制到隔离目录。
独立Main正常读复制档，在其动态门锁和原AStar上避开其它有效门并复核分段。
不写正式存档或输入邮箱，不改变正式地图、旗标或人物。
规划前要求旧驱动已结束；规划期间会话、起点、安全状态或驱动改变即丢弃。
不带该参数时继续使用原初始参考模式。

## 自动检查

```sh
env PYTHONPATH=tools python3 -m unittest tools/test_story_route_plan.py tools/test_story_play.py
git diff --check
```

24项通过。覆盖移动/未结束驱动/不安全上下文拒绝、规划期间起点或会话变化、
同起点新驱动启动、环境隔离、双文件篡改、跨会话与跨起点、
检查点清单与实际JSON坐标冲突、非法槽、路径越界及源文件保持不变。

真实Main隔离运行：

```sh
python3 tools/story_route_plan.py 4339 --checkpoint p282_route_origin
```

输出610格、20次查询、10段，末段walk(1541,1387)要求to=51。
日志在`../story_route_plans/1794991690841234000/planner.log`，
无解析或脚本错误，快速退出有2个ObjectDB泄漏警告；不作为完整引擎回归结论。
本机未安装gdlint；GDScript编译和实际执行以本次Main运行核验。

## 正式同路

- 正式PID61972、session61972-1794990129，scene0起点(1103,1426)；
  `p282_route_origin`槽4为正常安全存档。
- JSON SHA256：`6b17e035752246cb2ce0166defdc4163e3762e82c4f76595bafef7c3da730bb6`。
- SAV SHA256：`749a3732f9d38cbb3556ef329715ba8408375770e03b18ad4d4bbafbaaafdc56`。
- DSH用既有task助手按返回路点逐段正常行走，
  `tasks/t35_to_guosi_verified.json`最终index=10、active=false。
- Codex独立读取正式state：scene51、位置(57,525)、moving=false、
  driver.finished=true/failures=0、safe_to_save=true。

这证明动态门锁规划与正式到达军营闭环；不表示T35战斗及归位已经完成。
原产品长途误入其它门的OBS-006与无路重复规划OBS-003仍留T59，
本次只补齐规划器读取合法动态状态的能力。
