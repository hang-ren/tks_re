# 剧情实体与装备观察接口验收

2026-11-18，Codex实现并独立核验。正式输入仍由DSH独占。

## 问题与改动

推进中多次把自动事件静态坐标当作必走触发点，或因A链为零忽略B链：
南阳4306/4307、北平418已演完却仍反复向墙内中心行走；
南阳1299只有B链、可在180距离内交互，却被误认为自动事件。
这些是操作判断问题，不能按此改动原版剧情或碰撞。

`StoryPilot.snapshot(true)`现为实体提供运行态flags/visible、
interactive、交互距离/是否在范围内、是否有运行VM，
以及A/B/C链最大阶段、当前阶段和DEFINE。全部只读既有运行态。
装备页同时公开四个槽的物品和正常点击位置。

Python任务包装器仅在新观察明确`interactive=true`时接收5/20类实体，
并保留enabled、类型及既有PlayScript资格与距离检查。
旧进程缺少该字段时仍仅接受原110/200，避免把自动事件交给交互输入。
没有直接调用DEFINE、修改实体、写剧情标志或改变游戏规则。

## 验证

```sh
env PYTHONPATH=tools python3 -m unittest tools/test_story_play.py tools/test_story_route_plan.py
git diff --check
```

25项通过。新增覆盖合法5/20、非交互5、无新字段的20、
禁用实体、伪装成可交互的门以及旧200兼容；拒绝路径均无游戏输入。

隔离真实Main PID73858/session73858-1794993268，
运行目录`headless/`，仅复制不可变p285档到独立saves：

1. 正常标题菜单读槽3，44中观察4307：
   flags3、enabled=true、interactive=false，A最大1/当前0/DEFINE=-1。
   这直接反映End(1)后的阶段，不要求走向其静态中心。
2. 使用既有task正常走4169→4170→4173，实际进入50。
3. 观察1299：flags7、interactive=true、距离180、A最大0/当前0，
   B最大1/当前1/DEFINE85131520。
4. `task collect1299`从正常交互入口完成；
   后置同时验证8079=1与1299.enabled=false，返回complete。
   再次inspect显示interactive=false，未把禁用后仍保存的B阶段当可操作。
5. 正常打开`menu:equip`，page3/member0，四个槽分别公开356/8086/514/506，
   点击中心(512,60)/(512,99)/(512,138)/(512,177)，与实际输入布局一致。
6. 独立进程受控SIGTERM退出，运行日志无解析、脚本错误及警告。

正式源档与隔离复制档的双SHA256在测试后仍均为：

- slot_3.json：b1d1faf7b843ad9a555e00bb4bed199b4b5987c569b0381803fd78fd5199190c
- sav.3：15f5154faf9478d2c447ad9fc81a8672b37ce8e2aa8ea68d325d745958142b13

运行日志、完整inspect收据及task状态保存在该隔离目录；
本次未改变可见游戏界面，没有新增视觉验收结论。
正式进程须在下个安全检查点正常重启读档后获得新观察字段。
