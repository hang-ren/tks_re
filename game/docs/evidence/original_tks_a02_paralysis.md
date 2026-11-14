# A02 定身术左上方向角色本体缺失

日期：2026-11-14。

仅使用2002原版资源与恢复机器码。原始TKAct.dat的SHA-256为
`52a86560075ae23f49ad46a932e699ce9f0f1ada19af6d589841bc76d130b1b4`。
恢复玩法样本身份与全量缓存见[corpus](original_tks_rea/corpus/README.md)。

## 原始链路

- 马良WarPC16/52的技能27映射TKKon170，再映射TKAct170。
- 同一错误还存在于WarPC2/38的技能27：TKKon76、TKAct76。
- TKAct方向表为4组、每组8个字节槽号，0跳过、1..8选择80字节层。
  当前样本`4434BC`中的`4359A..435F4`汇编按`dir*8+k`取槽，不是八方向表。
- 两条记录的dir3均为`[3,4,5,4,2,0,0,0]`，重复slot4、遗漏唯一type1本体slot1；
  dir0为`[3,4,5,1,2,0,0,0]`，dir1/2为`[1,2,3,4,5,0,0,0]`。
- TKAct170的本体为Aa47，48帧分4组、每组12帧，区间0..11、loop11；
  其余Af166/167/53/31分别有28/4/7/21帧。TKAct76的本体为Aa11，
  每组11帧、区间0..10、loop10。素材均存在，没有用Awk/Awt替代Aa/Af。

定位资料：
`tools/TKSSuite/docs/skill_editor/TKAct方向表数据错误分析.md`、
`tools/TKSSuite/docs/tksexe/tkact_record_structure.md`、
`tools/TKSSuite/docs/tksexe/animation_sprite_binding.md`。
资料中的其他疑似记录未在本次批量修改。

## 修改

`GameSkillCatalog.tkact_action()`深复制方向数组，仅在TKAct76/170的dir3
仍精确匹配上述原始错误行时，将第4项恢复为slot1。原始二进制与导出JSON保留。
返回值的深复制同时阻止调用方修改动作方向后污染下一次施法。

这是以其他方向的完整五层集合、唯一角色层和现有资源闭环推导的最小修正；
没有声称原版错误行本来就会显示本体。

## 验证

- 修复前同一探针出现14项失败，覆盖本体缺失、数组污染和实际施法。
- `/tmp/sanguo_a02_v1_20261114`为6/6，包含架构、64项TKAct检查及822项玩法断言。
- 最终窗口日志`/tmp/sanguo_a02_window2_20261114.log`为68项通过：
  四条真实WarPC链路、四方向逐动作帧Aa纹理、全部其他648条方向数据不变、
  修改隔离、精确原始行守卫、真实Main战斗及朝左上施法后恢复待机。
- 已逐张检查下列最终截图，马良头像/属性及四方向本体可见：
  [dir0](runtime_review/a02_paralysis_20261114_dir0.png)、
  [dir1](runtime_review/a02_paralysis_20261114_dir1.png)、
  [dir2](runtime_review/a02_paralysis_20261114_dir2.png)、
  [dir3](runtime_review/a02_paralysis_20261114_dir3.png)。

截图来自复刻端真实Main，不是原版Windows运行。完整TKAct层延迟、循环、
目标锚点、混合和公共战斗事务仍需另行验收。
