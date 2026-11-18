# BUG036 大地图场景移动参数恢复

2026-11-18。正式游戏只由DSH输入；下述调试与验证均使用隔离Main及存档目录。

## 正式阻断与来源

- p172_nanman_approach：scene0/(1400,2450)，2166已启用、未锁；
  请求(1250,2480)反复no path，南蛮规划九个候选均失败。
- Codex独立核验p172的JSON与原生sav SHA256：
  `bbd8cae1ffc3ddb16533c2e7102b5da146d421d6cb7e758de40e5b59df6ddcaa`、
  `c2ca881e79aaca4ba119484f27f78f3578b467ff9b08d1f6b55febbdeb66c9b0`。
- 复制p172后由真实标题加载槽2；运行时18乘16脚底使南蛮成为39832格独立区域，
  bbox[567,2441,862,2684]。外界组件3166384格，最近合法点距离29。
  此地运行L2与发行PNG逐像素一致。`runtime_l2.png`、`walkable.png`及
  `components.png`保留；没有据此修改原地形。
- 恢复原样本`game_restored/functions/0040c044.c/.asm/.json`：
  汇编0040c0ef..0040c13f对**已经更新的新场景号**分支，0或0xc9写
  0051af90/0051af94/0051b008=5/5/10，其余写18/16/8。
  对应实体0的字节偏移0x50/0x54/0xc8，即DWORD20/21/50。
  记录SHA256为f9ba17d5e3ecc0fe618c23fa65ca364f4eaa0dd2ce8b6546c52257e56d866d46。
  `warnings.json`有全局符号重叠warning；`failures.json`无该项，
  上述具体写入已对照汇编，不把complete当语义验收。
- 0040723C以0x50/0x54计算碰撞边；00407AA8读取param+200作为剩余
  移动预算，逐段扣减。原TKMat静态hero尺寸18/16不能取代场景入口改写。
  旧文档`tools/TKSSuite/docs/mat_editor/场景BGM音乐设置分析.md`第三节
  也保留这些常量。0x60为DWORD跨度，96个DWORD=384字节。

## 修改与验证

- MapScene挂载hero0、应用旧运行态后，按当前场景写入原版碰撞尺寸及步长，
  重新同步碰撞框原点。NPC、地形、门锁、战斗属性、剧情旗标不改。
- `map_scene_movement_profile_probe`通过真实Main验证0/6/201切换，
  旧城镇尺寸快照恢复到大地图、JSON与原生格式存读、998格正常逐拍走到
  (769,2480)、每拍落点合法且L2逐字节未变，最终由真实门碰撞切140。
  无头与开窗各38/38，均无ERROR或退出对象警告。开窗已实际查看
  `nanman_preview.png`：村庄、孟获及部属、主角均可见。
- `profile_headless.log`、`profile_window.log`保留完整结果。
- 第一组回归：碰撞13412项、门/遇敌竞态、默认门锁、Main存读档、
  原逻辑823项通过。旧运动夹具硬编码8像素、旧武陵夹具以错误18乘16
  假设落点受阻，分别失败；修正为当前原版预算与5乘5落点后仍保留实际
  移动断言。旧大脚底滑步另在隔离fixture保留，新增真实大地图正常落点断言。
- 最终`regression_final/`六项场景均通过，框架9/9含三项预检：
  map_motion_encounter、story_chengdu_navigation、story_diagonal_escape、
  main_world_travel、story_pilot、map_scene_movement_profile。
  diagonal_escape有2个ObjectDB退出对象警告，其余该组无警告；
  不把退出警告记作玩法通过或忽略隐藏的运行错误。
- 只读参考规划器修后首次返回完整998格路线，2次查询，直接到(769,2480)，
  无其它门穿越。`../story_route_plans/1794955337076194000/planner.log`。
  该文件是参考规划证据，正式入口启用/存档恢复与同路复验另核。

## 正式复验

正式PID38216/session38216-1794955838从p172真实标题读槽2，
`load_checks/1794955868147549000.json`保留读档核对回执。
重新开启10倍收益/地图4倍/战斗8倍，正式日志记录同一
`walk:769,2480`从(1400,2450)走998格，再由2166真实门碰撞切140，
落点(424,569)，驱动failures=0。

Codex独立重算`p173_bug036_verified`槽3：

- JSON：`2174cb7760d61403d5c747ebd6e66fb5c47f2d6f13847aa5abf7d11c66717a3e`
- SAV：`c35e0d2ecca30f02c639f069c527498fdc9da5055e61ebb9ff32f5219f010bcd`

两者匹配清单，scene140、money144664、party=[0,5,13,16,27]，
等级53/39/37/37/20与p172一致。此处已是村内，18乘16为正确参数。
之后正式War14第5回合、War15第2回合均result=1，p174/p175共四个
存档哈希独立匹配；正常出村、重入、交谈与第二战可以继续。
BUG036完成正式同路复验，不以隔离探针代替正式剧情战果。
