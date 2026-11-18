# BUG-034 友军NPC与剧情战目标存亡

2026-11-18。正式输入由DSH独占，Codex仅修复及运行隔离测试。
正式失败尝试不计T41完成；本文件的夹具战果也不计正式剧情。

## 正式发现与原版依据

- PID93813/session93813-1794944181的War216，第6回合孙权HP0、
  ally=false，战斗仍继续。孙尚香也为ally=false。
  见`../full_story_20261117/obs_war216_sunquan_killed.json`。
- 原`data/wardata.json`第216条：NPC槽0/9的阵营为20；
  孙权与袁术的enemy_flags均为1。NPC池ID转WarPC须+35：
  18→53孙权，53→88袁术，28→63孙尚香。
- `original_tks_rea/corpus/game_restored/functions/004307cc.c/.asm`：
  00430f02..00430f64读取阵营并以signed byte<10/≥10统计敌我及flags1/2。
  该函数有全局符号重叠warning，已交叉核对汇编，不采用旧文档的阵营位推测。
- `0043c734.c/.asm`：0043c868..0043c95f按同样阵营分界处理死亡。
  敌方flag1死亡即胜、flag2组最后一人死亡即胜；同侧对应情况立即败。
  队伍存活计数仅阵营100，NPC20不能代替玩家存活。
  同次效果先胜后失去保护对象或最后队员时，失败覆盖先前胜利。
  43C734无warning/failure条目。

## 修改

- BattleScene从原WarData阵营派生ally，同侧NPC保持AI；
  保留allies/enemies来源池、NPC池ID、原始槽及出生参数。
- 按实际存活方及目标标记决定结束，关键目标死亡保留终局结果；
  同侧NPC不计杀敌，不须作为胜利清除目标。
- NPC不借用同编号玩家角色的技能等级、连击或钱包；
  队伍奖励与写回仍由非空character筛选。
- StoryPilot公开battle_slot、battle_faction、battle_flags、ai_controlled。
  Python助手不向AI控制NPC发玩家指令，选敌仍使用已纠正的真实ally字段。

## 验证

- 真实Main隔离修前：`before.log`，28项、12项失败。
  后续新增了同次结算优先级、实际NPC行动，并在成功结束后执行结果码断言，
  所以修前后检查总数不同。
- 最终真实Main无头：`regression/battle_story_objective.log`，39/39；
  开窗：`window_final.log`，39/39。测试使用真实War216，
  覆盖友军/敌军选敌、正常攻击目标、观察字段、孙权死亡失败、
  袁术死亡胜利且仍有杂兵、flags2成组条件、队伍全灭及同次结算失败优先。
  实际孙权AI行动后玩家无伤、永久人物和钱包不变。
  无头39项与开窗39项均不发奖励，不保存正式进度。
- 开窗截图`window_final/preview.png`已实际查看：友军头像为蓝框，
  敌军为红框；仅证明隔离战场显示，正式救援另验收。
- Python battle助手29/29、基础输入助手10/10。
- `regression/`所选场景除original_logic外均通过：
  战斗玩家/AI及队列与奖励审计、剧情目标、StoryPilot52项、
  倍率收益12项、War返回33项。
- 原逻辑首跑823项有6项失败：旧夹具在复活单位后仍复用上一案例
  的终局结果。只在其`_reset_mulberry_units`内清空终局状态，
  保留全部原断言；`regression_fixture_fixed/original_logic.log`
  最终823/823。此测试夹具修正不改变产品的结果保留规则。
- `git diff --check`通过。

## 正式恢复

干净档`p155_zhouyu_ready`槽4已独立重算SHA256并匹配：

- slot_4.json：f67c01d484cb69f96e68685654638d4ca859db73fcec86b46d48c396fd9cfcb0
- sav.4：529a7439feb7733461b1e6f79800eb912144cbff670eadfa471d3903bf12763e

由DSH受控restart、真实标题选择槽4，再verify-load；核scene58、
money130744、队伍50/39/37/35/25与关键孙线旗标。重新配置地图4倍、
战斗8倍、收益10倍。按已验证路线正常触发救援，实际战斗ID由随机分支决定，
不得强设War216。战前另存不可变档，实际打赢并确认保护目标存活及后置后
才能记T41通过。当前隔离验收通过，正式复验待补。

### 正式重打记录

- PID8465/session8465-1794947812实际加载p155并通过verify-load。
  正常剧情触发War216，Codex独立inspect确认孙权和孙尚香为阵营20的
  AI友军、袁术阵营0且flags1。第8回合孙权199/240、袁术803/1244，
  主角及许褚已倒下，三名远程没有有效持续输出。
- 该次War216第10回合正常`result=0`，不计T41通过，证据保全在
  `../full_story_20261117/obs_war216_attempt2_failed.json`。
  正确友军阵营已正式观察；完整救援及胜利后置仍待实际通过。
- 战前p156_pre_war216_retry槽1双格式SHA256由Codex独立重算匹配：
  JSON `34628df6d98c13de82b48537172fea312fd53206758f95d0775206edfbf1bf03`，
  sav `600d21cb8d2e5a3938f4a469fd8f189b084c1bd5f8b0c0b34279cc69e39e3175`。
- DSH从p156受控恢复到PID9940/session9940-1794948198；
  `load_checks/1794948223447489000.json`为ok=true、mismatches=[]。
  收益10倍、地图4倍、战斗8倍已重新开启，第三次War216改为正常手动技能、
  物品和移动输入。Codex独立观察到第1回合黄忠MP83→73、袁术1192→1133，
  火箭已实际输出；尚未到胜利，不提前验收。
- 后续PID9940第三次War216于第3回合正常`result=1`并返回大地图，
  Codex独立核对正式game.log。p157_war216_won槽2双格式哈希匹配：
  JSON `1afdba5102b60fdcebe6d3a03de9d03fcea9d2af50838ba026dbefb4dce760d8`，
  sav `74dcc1f95bbcb8327b31c15066ae9f79d1e1e3f3e7e1508669f901e1a38ba63f`。
  scene0、money150744、等级50/39/37/36/25。
- 后续War217首战第6回合正常战败；已从p157真实恢复，正常学装与补给后
  留p158。PID13330第二次War217的“全面免疫”报告经独立隔离实测不成立，
  详见`../story_war217_damage_20261118/evidence.md`。
  War216胜利保留，完整救援仍需War217及后续传信，不提前将T41通过。
- 后续PID17357从p158真实恢复、verify-load成功，正常补周瑜MP并留p159；
  War217第11回合正常result=1回scene0/(2360,2382)，独立核game.log。
  p160/p161四个双格式哈希已独立重算匹配，1007=10、2401/2402启用、
  周瑜离队、4256.cur_b=2。详见
  `../story_war217_spawn_20261118/evidence.md`的精确哈希。
  两场救援战斗已完成；伤兵受托、下邳送信及诚实回报尚待完成。
