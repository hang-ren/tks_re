# BUG030 连续Else证据与验证

2026-11-18，Codex。正式输入暂停，产品修改限于ScriptVM分支解析/执行。

## 原版依据

恢复游戏样本SHA256：
`56e2bd4f12230feff3f93a5abc8fb88111e1809b4436c9e0cb0333fc19250d23`。
使用已有`corpus/game_restored/functions/0040ebd4.c/.asm`缓存，不重跑Ghidra。
该函数有全局符号重叠warning；分支事实由汇编交叉核对：

- 0040ec46：入口将全局00755aac清零。
- 0040ec77：每个实际执行的opcode先递减标记。
- 条件失败（例如004105d1）将标记设为2并跳过真正文。
- 004105dd..00410602：Else标记为正则PC+2进入正文，否则按长度跳过。
- `source/真三国群侠传/DEFCMD.LST`的NoArg段列Else=82（0x52）；
  其WORD头为opcode和长度，花括号不产生opcode。

因此Else不限于词法配对的条件。一段Else中的最后一个条件失败，可以令随后
独立Else执行；成功真正文中的最后一个条件失败，也可能令外层附属Else执行。

## 正式基线

`full_story_20261117/checkpoints/p96_huatuo_called/`，槽3：

```text
slot_3.json 998b3a7ea8cf33d3cd68fe0adc89b8cb6d7f35fecedca3643e5c2f793a48ea94
sav.3       b8b64c5bf5daafe5ac3f56e836a91e894317dea5caa3f9a0a2476f713d0aaab0
```

302=3、1021=1、1013=5、1018=0、999=2；1084禁用。旧解释“同分支Disable成功而
Enable失败”不成立，武威单太正文没有Disable2104，普通离场不证明命中过该分支。

## 实现

独立Else保留为AST节点并计两个WORD；所有条件/Else及普通命令按照实际执行
递减标记。条件失败设2，附属或独立Else按标记进入/跳过。只遍历恢复路径时
不扣标记，不重判条件、不重开战斗或小游戏。VM入口与正常dispatch恢复清零。
保留既有AST字段和legacy PC布局，不加入华佗ID或正式进度特例。

## 验证

`script_else_chain_probe.tscn`挂载真实Main，在独立SANGUO_SAVE_ROOT用正常加载器
读取p96副本。测试状态只在隔离实例构造。五处原始DEFINE均完整执行，真实地图
负责Enable/Disable和GameState变更；测试替身仅消除对白/淡入淡出等待并给出各
菜单选项，故这些检查不等同正式GUI游玩。正式读档与交谈复验另记。

- 五处全部8种委托组合，每个多委托选项全部覆盖，共65个原始DEFINE场景。
- 原始各城的后续事件ID不同，按正文分别校验。邺城单马正文没有GetItem8166，
  测试如实保留该数据差异，不据此改动原数据。
- 合成分支测连续Else、成功真分支内嵌套失败、普通opcode衰减、
  Else头/正文及内层条件PC续播、正常Nop让出。
- `before_valid.log`修前609项11失败；`fixed.log`无头610/610、
  `window.log`开窗610/610。修前因节点不存在少执行一项布局断言。
- 初版`before.log`因夹具错误共用城市后续ID、遗漏邺城数据差异、停用地图
  调度后直接等待Nop而终止，不作为有效产品缺陷或回归计数。
- `script_pc.log`及regression中的脚本PC1173/1173。
- `regression/`相关检查15/15，包括原指令长度、War返回/撤退、原逻辑、
  等待/存读档、禁用实体、Redraw、模态/小游戏时钟、WaitWalk。

正式恢复须由DSH使用受控restart、标题读槽3，恢复4/8/10倍率，
按当前999和enabled正常找华佗。1084启用、北海看诊1021=3与新存档才构成
本次阻断的正式闭环；本文件不提前宣称T24已完成。

2026-11-18正式复验已完成：PID44047/session44047-1794931680正常标题读p96，
普通交谈建业1088并经合法道路回北海70，实际1084启用、1021=3、348=0、
Note11=1。Codex独立读取实时inspect、检查点正文及计算两份文件SHA256：

```text
p97_taishi_diagnosed/slot_4.json 5b11996891f165caceabe4b580bf3581ee72d12c3fcca796fc8daf9930da71f0
p97_taishi_diagnosed/sav.4       b3d177e66dc178de268af3251a5aec3790d6bdd5bee5ac7c1f647dbf894d2c62
```

两者均与checkpoint清单匹配。连续Else阻断正式闭环；T24仍待正常取两药、
华山分支和手术归位，不能以看诊完成代替整项任务完成。
