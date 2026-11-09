# 《三国群侠传》资料库

本资料库由 `tools/build_codex.py` **自动生成**，只读 `game/assets/` 下已解出的原版数据 JSON。数据更新后重跑生成器即可同步，不存在手抄失配。

```bash
python3 tools/build_codex.py
```

## 保真声明

- 每一页都标注来源表与原版记录号；字段标签、状态描述、脚本指令语义全部复用 TKSSuite 的权威定义（`warpc_schema.py` / `game_defs.py` / `mat_constants.py` / `mat_script_desc.py` / `book_loader.py`），不另立术语。
- 文本为简体，由原版 Big5 繁体经 opencc 转换；繁体原文在 `game/assets/text/tkt_tc.json` 与 `tkt_sc_by_id.json` 对应的 `tkd_defines_tc.json`。
- 排版控制码（FCOLOR/FRESET/FSIZE/FTYPE/FCOLORD）已剥离；语义宏 NAME/TEXT/VARNUM/VARTXT 显式展开为占位符，不静默丢弃。详见 [文本控制码](reference/text_macros.md)。
- 原版没有的数据一律标注缺失，不臆造：战斗名（硬编码在 War.dll 字符串表 0x66A8，未导出）、WarPC 31+ 的列传、`TKSkill.trigger_prob` 的 50/75 档语义、`turn_shift` 接入时序、技能强化等级。
- 重制版自身的改动（如 `GameData.SCRIPT_PATCHES` 把 DEFINE 94109954 的 `GetItem(10000,300)` 改成 600 并追加 `AddTeamJP(50)`）**不属于原版数据**，本资料库只反映原版 TKD，不混入补丁。

## 统计

| 类别 | 页数 | 来源 |
|---|---|---|
| 人物 | 143 | WarPC.dat 143×1054B |
| 物品 | 334 | TKItem.dat 600 条，剔除 266 条占位（item_id ∈ {0,1,550}） |
| 技能 | 350 | TKSkill.dat 350×94B |
| 场景 | 215 | SC.GRP 214 段 + TKMat 全局实体 |
| 战斗 | 219 | WarData.dat 219×498B + WarWay.dat 100×1024B |
| 剧情 | 216 | TKD.dat 1539 DEFINE + TKDefUnit.dat 1541 节点 |

TKMat 实体 2477 条（导出时已按 `_has_data` 过滤空记录）；DEFINE 1539 个，其中 1539 个被 A/B/C 链引用，0 个的实体号无法定位场景。

## 参考表

- [状态表（31 种）](reference/statuses.md)
- [全局标志](reference/flags.md)
- [SCE 脚本指令表](reference/commands.md)
- [TKT 文本控制码](reference/text_macros.md)

## 人物

### 主角团 / 可招募（WarPC 0–30）

[主角](characters/0000.md), [曹操](characters/0001.md), [司马懿](characters/0002.md), [夏侯惇](characters/0003.md), [典韦](characters/0004.md), [许褚](characters/0005.md), [张辽](characters/0006.md), [荀彧](characters/0007.md), [贾诩](characters/0008.md), [刘备](characters/0009.md), [诸葛亮](characters/0010.md), [关羽](characters/0011.md), [张飞](characters/0012.md), [黄忠](characters/0013.md), [赵云](characters/0014.md), [马超](characters/0015.md), [马良](characters/0016.md), [孙权](characters/0017.md), [周瑜](characters/0018.md), [甘宁](characters/0019.md), [吕蒙](characters/0020.md), [太史慈](characters/0021.md), [黄盖](characters/0022.md), [陆逊](characters/0023.md), [鲁肃](characters/0024.md), [吕布](characters/0025.md), [貂蝉](characters/0026.md), [孙尚香](characters/0027.md), [华陀](characters/0028.md), [张角](characters/0029.md), [孟获](characters/0030.md)

### 特殊角色敌方副本（WarPC 31–35）

[吕布](characters/0031.md), [貂蝉](characters/0032.md), [华陀](characters/0033.md), [张角](characters/0034.md), [孟获](characters/0035.md)

### 敌军（WarPC 36–142）

[主角[敌]](characters/0036.md), [曹操](characters/0037.md), [司马懿](characters/0038.md), [夏侯惇](characters/0039.md), [典韦](characters/0040.md), [许褚](characters/0041.md), [张辽](characters/0042.md), [荀彧](characters/0043.md), [贾诩](characters/0044.md), [刘备](characters/0045.md), [诸葛亮](characters/0046.md), [关羽](characters/0047.md), [张飞](characters/0048.md), [黄忠](characters/0049.md), [赵云](characters/0050.md), [马超](characters/0051.md), [马良](characters/0052.md), [孙权](characters/0053.md), [周瑜](characters/0054.md), [甘宁](characters/0055.md), [吕蒙](characters/0056.md), [太史慈](characters/0057.md), [黄盖](characters/0058.md), [陆逊](characters/0059.md), [鲁肃](characters/0060.md), [吕布](characters/0061.md), [貂蝉](characters/0062.md), [孙尚香](characters/0063.md), [华陀](characters/0064.md), [张角](characters/0065.md), [孟获](characters/0066.md), [天师精魄](characters/0067.md), [董卓](characters/0068.md), [刑天](characters/0069.md), [魔•华雄](characters/0070.md), [魔•李儒](characters/0071.md), [魔•李傕](characters/0072.md), [魔•高顺](characters/0073.md), [魔•郭汜](characters/0074.md), [魔•颜良](characters/0075.md), [魔•文丑](characters/0076.md), [魔•袁绍](characters/0077.md), [魔•袁术](characters/0078.md), [魔•严白虎](characters/0079.md), [华雄](characters/0080.md), [李儒](characters/0081.md), [李傕](characters/0082.md), [高顺](characters/0083.md), [郭汜](characters/0084.md), [颜良](characters/0085.md), [文丑](characters/0086.md), [袁绍](characters/0087.md), [袁术](characters/0088.md), [严白虎](characters/0089.md), [张宝](characters/0090.md), [张梁](characters/0091.md), [李永](characters/0092.md), [周仓](characters/0093.md), [祝融夫人](characters/0094.md), [匈奴王](characters/0095.md), [西羌王](characters/0096.md), [匈奴士兵](characters/0097.md), [匈奴巫祭](characters/0098.md), [西羌勇士](characters/0099.md), [南蛮女兵](characters/0100.md), [南蛮士兵](characters/0101.md), [南蛮巫祭](characters/0102.md), [赤兔马](characters/0103.md), [黄巾将领](characters/0104.md), [黄巾道众](characters/0105.md), [黄巾士兵](characters/0106.md), [流亡将领](characters/0107.md), [流亡士兵](characters/0108.md), [盗贼头子](characters/0109.md), [盗贼大汉](characters/0110.md), [盗贼喽喽](characters/0111.md), [小混混](characters/0112.md), [流氓](characters/0113.md), [恶霸](characters/0114.md), [仆役](characters/0115.md), [董卓军战将](characters/0116.md), [董卓军锋将](characters/0117.md), [董卓军卫将](characters/0118.md), [董卓军参谋](characters/0119.md), [董卓军参谋](characters/0120.md), [董卓军参谋](characters/0121.md), [董卓军刀兵](characters/0122.md), [董卓军弓兵](characters/0123.md), [官差](characters/0124.md), [中立将领](characters/0125.md), [中立士兵](characters/0126.md), [僵尸](characters/0127.md), [僵尸兵](characters/0128.md), [老虎](characters/0129.md), [实战豆兵](characters/0130.md), [豆兵](characters/0131.md), [大鹏金翅鸟](characters/0132.md), [北溟巨鲲](characters/0133.md), [五爪金龙](characters/0134.md), [巨象](characters/0135.md), [翼蛇](characters/0136.md), [毒蜘蛛](characters/0137.md), [麒麟](characters/0138.md), [鬼将](characters/0139.md), [野狼](characters/0140.md), [关羽之父](characters/0141.md), [关羽之母](characters/0142.md)

## 物品

### 药品（25）

[小续命丹](items/0101.md), [续命丹](items/0102.md), [大续命丹](items/0103.md), [九转续命丹](items/0104.md), [小培元丹](items/0105.md), [培元丹](items/0106.md), [大培元丹](items/0107.md), [固本培元丹](items/0108.md), [黄天符水](items/0109.md), [冰焰草](items/0110.md), [铁牛散](items/0111.md), [仙鹤丹](items/0112.md), [昆仑蟠桃](items/0113.md), [长白古参](items/0114.md), [六破散](items/0115.md), [毒云烟](items/0116.md), [乱心尘](items/0117.md), [清净丹](items/0118.md), [天魔金丹](items/0119.md), [神瞳散](items/0120.md), [九堇黄](items/8037.md), [河沙散](items/8038.md), [罗汉丹](items/8039.md), [五香药包](items/8092.md), [金创药](items/8096.md)

### 道具（59）

[论语](items/0201.md), [史记](items/0202.md), [老子](items/0203.md), [庄子](items/0204.md), [诗经](items/0205.md), [易经](items/0206.md), [六韬](items/0207.md), [苗蛊书](items/0208.md), [太师符书](items/0209.md), [黄石兵书](items/0210.md), [太平清道](items/0211.md), [孟德新书](items/0212.md), [孙子兵法](items/0213.md), [遁甲天书](items/0214.md), [伏羲八卦图](items/0215.md), [霸王传](items/0216.md), [军神传](items/0217.md), [医圣传](items/0218.md), [始皇传](items/0219.md), [名相传](items/0220.md), [刺客传](items/0221.md), [搜魂册](items/0222.md), [神农经](items/0223.md), [百草书](items/0224.md), [异疗百法](items/0225.md), [剑仙录](items/0226.md), [刀王录](items/0227.md), [狼之魂](items/0228.md), [蛇之魂](items/0229.md), [虎之魂](items/0230.md), [象之魂](items/0231.md), [麒麟魂](items/0232.md), [蜘蛛魂](items/0233.md), [金龙魂](items/0234.md), [金鹏魂](items/0235.md), [兽之元](items/0236.md), [撼天定海石](items/0237.md), [腾龙八齐之卷](items/0238.md), [包子](items/6001.md), [治论](items/8001.md), [仇国论](items/8002.md), [乾象历注](items/8003.md), [左传春秋](items/8004.md), [战国策](items/8005.md), [汉书](items/8006.md), [五禽戏](items/8013.md), [英雄醉](items/8029.md), [策变论](items/8041.md), [木牛流马](items/8070.md), [霹雳车](items/8071.md), [山川社稷图](items/8073.md), [若愚书](items/8074.md), [恒天鉴法录](items/8076.md), [回天宝鉴](items/8082.md), [谜语大全](items/8087.md), [檀香沈木枕](items/8089.md), [麒麟角](items/8098.md), [青囊书](items/8162.md), [肉块](items/8171.md)

### 武器（92）

[青锋剑](items/0021.md), [龙鳞剑](items/0301.md), [百练剑](items/0302.md), [千锻剑](items/0303.md), [玄铁剑](items/0304.md), [灵蛇剑](items/0305.md), [杀影剑](items/0306.md), [白玉剑](items/0307.md), [越女剑](items/0308.md), [干将](items/0309.md), [莫邪](items/0310.md), [赤血剑](items/0311.md), [屠魂剑](items/0312.md), [鱼肠剑](items/0313.md), [凤羽剑](items/0314.md), [麒麟剑](items/0315.md), [百蛊剑](items/0316.md), [七星剑](items/0317.md), [双飞剑](items/0318.md), [龙鳞凤羽](items/0319.md), [赤血青锋](items/0320.md), [玄铁白玉](items/0321.md), [干将莫邪](items/0322.md), [千锻百练](items/0323.md), [虎纹刀](items/0324.md), [蝉翼刀](items/0325.md), [修罗刀](items/0326.md), [枭雄刀](items/0327.md), [紫玉刀](items/0328.md), [长枪](items/0329.md), [刺马枪](items/0330.md), [狼牙枪](items/0331.md), [祝融枪](items/0332.md), [黑龙枪](items/0333.md), [鹰爪枪](items/0334.md), [梨花枪](items/0335.md), [镶尖枪](items/0336.md), [破魔枪](items/0337.md), [碧凰枪](items/0338.md), [点钢矛](items/0339.md), [腾蛇点钢矛](items/0340.md), [铜尖矛](items/0341.md), [长槊矛](items/0342.md), [火灵矛](items/0343.md), [战矛](items/0344.md), [蝎尾矛](items/0345.md), [短弓](items/0346.md), [铁弓](items/0347.md), [角翼弓](items/0348.md), [连环弩](items/0349.md), [漆木弓](items/0350.md), [飞虎弓](items/0351.md), [金蝉弓](items/0352.md), [雷鸣弓](items/0353.md), [偃月刀](items/0354.md), [斩马刀](items/0355.md), [将军刀](items/0356.md), [狂战刀](items/0357.md), [烈火燎原](items/0358.md), [长柄大刀](items/0359.md), [沧浪刀](items/0360.md), [虎皇刀](items/0361.md), [狮头刀](items/0362.md), [金煌刀](items/0363.md), [金戈玉戟](items/0364.md), [卫圣戟](items/0365.md), [血焰戟](items/0366.md), [天妖戟](items/0367.md), [大骨锤](items/0368.md), [金刚锤](items/0369.md), [千斤巨锤](items/0370.md), [乌金锤](items/0371.md), [八角锤](items/2003.md), [诸葛弩](items/8008.md), [射日弓](items/8009.md), [青釭剑](items/8012.md), [破苍穹](items/8022.md), [啸月刀](items/8023.md), [飞翼枪](items/8024.md), [大漠金刀](items/8044.md), [方天画戟](items/8046.md), [青龙偃月刀](items/8049.md), [覆天剑](items/8062.md), [泣血刀](items/8063.md), [瀑雨枪](items/8064.md), [冽炎](items/8065.md), [泼风刀](items/8066.md), [澈云突](items/8067.md), [镇岳](items/8068.md), [掣星穿天](items/8069.md), [倚天剑](items/8075.md), [红颜知己](items/8078.md)

### 防具（48）

[磐石甲](items/0401.md), [将军铠](items/0402.md), [龙纹铠](items/0403.md), [蛇鳞铠](items/0404.md), [刺甲](items/0405.md), [金环甲](items/0406.md), [铁板甲](items/0407.md), [天魔甲](items/0408.md), [昊神甲](items/0409.md), [雷纹铠](items/0410.md), [晶冰甲](items/0411.md), [烈火甲](items/0412.md), [皇龙战甲](items/0413.md), [潜蛟甲](items/0414.md), [梦蛇幻甲](items/0415.md), [明镜铠](items/0416.md), [丧灵甲](items/0417.md), [浑天宝甲](items/0418.md), [铜片甲](items/0419.md), [金羽披风](items/0420.md), [黄沙披风](items/0421.md), [金缕衣](items/0422.md), [烈火金尘](items/0423.md), [巫袍](items/0424.md), [百鸟朝凰](items/0425.md), [千翎羽衣](items/0426.md), [龙盘虎踞袍](items/0427.md), [紫金袍](items/0428.md), [千鹤袍](items/0429.md), [龟甲衣](items/0430.md), [麻布衣](items/0431.md), [白衣](items/0432.md), [蚕丝衣](items/0433.md), [棉袍](items/0434.md), [楚锦袍](items/0435.md), [襄织袍](items/0436.md), [樱红翠绿](items/0437.md), [潮海衣](items/0438.md), [南蛮服](items/0439.md), [西羌服](items/0440.md), [匈奴服](items/0441.md), [千眼衣](items/0442.md), [护心甲](items/4010.md), [锁链甲](items/4012.md), [虎项龙纹铠](items/8081.md), [七星甲](items/8086.md), [籐甲](items/8090.md), [天炎锦](items/8097.md)

### 饰品（58）

[紫云靴](items/0501.md), [挪风靴](items/0502.md), [踏雪无痕](items/0503.md), [乾坤游步](items/0504.md), [彩霞靴](items/0505.md), [浪迹靴](items/0506.md), [云纹龙形靴](items/0507.md), [白玉冠](items/0508.md), [雪霞冠](items/0509.md), [妖灵冠](items/0510.md), [银匝冠](items/0511.md), [青铜戒指](items/0512.md), [铜雀戒指](items/0513.md), [神龙戒指](items/0514.md), [将帅印](items/0515.md), [天罡冠](items/0516.md), [地煞靴](items/0517.md), [金戒指](items/0518.md), [玉骰子](items/0519.md), [骨骰子](items/0520.md), [铁骰子](items/0521.md), [木骰子](items/0522.md), [银戒指](items/0523.md), [铁指环](items/0524.md), [彩珠环](items/0525.md), [流风冠](items/0526.md), [恶梦坠](items/0527.md), [圣心扣](items/0528.md), [镇邪腰带](items/0529.md), [九龙炼](items/0530.md), [白虎项巾](items/0531.md), [骷髅炼](items/0532.md), [战狂石](items/0533.md), [苍天石](items/0534.md), [幻岚珮](items/0535.md), [烽火石](items/0536.md), [颠海神珠](items/0537.md), [白玉老虎](items/0538.md), [玉玲珑](items/0539.md), [伪装戒指](items/0540.md), [隐藏戒指](items/0541.md), [虚无戒指](items/0542.md), [无常戒](items/0543.md), [无方戒](items/0544.md), [无双戒](items/0545.md), [无嗔戒](items/0546.md), [无道戒](items/0547.md), [无心戒](items/0548.md), [六无玄冥石](items/0549.md), [神兽砚](items/8007.md), [凤凰联紻扣](items/8018.md), [九明慎思冠](items/8019.md), [苡瑀巾](items/8020.md), [银骥](items/8025.md), [靛海珠](items/8033.md), [赤兔马](items/8045.md), [紫玉金鸰冠](items/8083.md), [凤凰彩翎笔](items/8084.md)

### 特殊（52）

[焦尾琴](items/8011.md), [石蛄](items/8014.md), [枯血藤](items/8015.md), [碧烟棠](items/8016.md), [酥麻草](items/8017.md), [邀聘书](items/8021.md), [粉彩](items/8026.md), [黏土](items/8027.md), [炭灰](items/8028.md), [诸葛亮的信](items/8030.md), [天丹灵](items/8031.md), [太平要术](items/8032.md), [海螺](items/8034.md), [黄符纸](items/8035.md), [清香](items/8036.md), [通行证](items/8040.md), [臭麻子花](items/8042.md), [曼陀罗果](items/8043.md), [令牌](items/8047.md), [魏国封将录](items/8050.md), [蜀国封将录](items/8051.md), [吴国封将录](items/8052.md), [中天鼎](items/8053.md), [干天鼎](items/8054.md), [坤天鼎](items/8055.md), [震天鼎](items/8056.md), [艮天鼎](items/8057.md), [坎天鼎](items/8058.md), [离天鼎](items/8059.md), [兑天鼎](items/8060.md), [巽天鼎](items/8061.md), [楼船](items/8072.md), [九天神鼎全录](items/8077.md), [机关图](items/8079.md), [晶矿](items/8080.md), [五雷破石符](items/8085.md), [杉树皮](items/8094.md), [干苔](items/8095.md), [文王卦签](items/8099.md), [董卓军军服](items/8163.md), [狼王皮](items/8164.md), [虎肉](items/8165.md), [华陀的信](items/8166.md), [彩球](items/8167.md), [彩带](items/8168.md), [铃鼓](items/8169.md), [风车](items/8170.md), [金羽](items/8172.md), [给魏国的信](items/8200.md), [给吴国的信](items/8201.md), [给蜀国的回信](items/8202.md), [给蜀国的回信](items/8203.md)

## 技能

### 指令技能（258）

[兵  法](skills/0000.md), [七 星 阵](skills/0001.md), [八 卦 阵](skills/0002.md), [猛 兽 阵](skills/0003.md), [山崩陷阱](skills/0004.md), [泥沼陷阱](skills/0005.md), [漩涡陷阱](skills/0006.md), [火焰陷阱](skills/0007.md), [滚木陷阱](skills/0008.md), [瘴气陷阱](skills/0009.md), [仙  术](skills/0010.md), [治 疗 术](skills/0011.md), [强 疗 术](skills/0012.md), [复 活 术](skills/0013.md), [灵 息 术](skills/0014.md), [破 邪 术](skills/0015.md), [定 心 术](skills/0016.md), [鼓 舞 术](skills/0017.md), [清 醒 术](skills/0018.md), [解 毒 术](skills/0019.md), [挣 脱 术](skills/0020.md), [方  术](skills/0021.md), [铠 甲 术](skills/0022.md), [敏 捷 术](skills/0023.md), [瀚 力 术](skills/0024.md), [迟 缓 术](skills/0025.md), [虚 脱 术](skills/0026.md), [定 身 术](skills/0027.md), [沈 默 术](skills/0028.md), [昏 迷 术](skills/0029.md), [疲 弱 术](skills/0030.md), [混 乱 术](skills/0031.md), [异  术](skills/0032.md), [火 焰 术](skills/0033.md), [洪 水 术](skills/0034.md), [土 崩 术](skills/0035.md), [狂 风 术](skills/0036.md), [冰 雪 术](skills/0037.md), [落 雷 术](skills/0038.md), [滚 木 术](skills/0039.md), [毒 气 术](skills/0040.md), [熔 岩 术](skills/0041.md), [海 啸 术](skills/0042.md), [武术技能](skills/0043.md), [合  击](skills/0044.md), [逆  袭](skills/0045.md), [牵  制](skills/0046.md), [回  斩](skills/0047.md), [突  击](skills/0048.md), [背  击](skills/0049.md), [连  击](skills/0050.md), [刺  击](skills/0051.md), [飙  击](skills/0052.md), [冲  锋](skills/0053.md), [逆  勾](skills/0054.md), [震  击](skills/0055.md), [重  锤](skills/0056.md), [点  穴](skills/0057.md), [五 禽 功](skills/0058.md), [劈 天 式](skills/0059.md), [狮 子 吼](skills/0060.md), [破 元 击](skills/0061.md), [封 魔 击](skills/0062.md), [灭 魂 击](skills/0063.md), [灭 灵 击](skills/0064.md), [武器破坏](skills/0065.md), [防具破坏](skills/0066.md), [闪避破坏](skills/0067.md), [命中破坏](skills/0068.md), [射击技能](skills/0069.md), [火  箭](skills/0070.md), [毒  箭](skills/0071.md), [咒  箭](skills/0072.md), [远程射击](skills/0073.md), [致命射击](skills/0074.md), [引导射击](skills/0075.md), [精准射击](skills/0076.md), [散箭射击](skills/0077.md), [贯穿射击](skills/0078.md), [快速射击](skills/0079.md), [定身射击](skills/0080.md), [连续射击](skills/0081.md), [移动射击](skills/0082.md), [辅助技能](skills/0083.md), [集  中](skills/0084.md), [云  身](skills/0085.md), [蓄  劲](skills/0086.md), [钢  体](skills/0087.md), [神  行](skills/0088.md), [自  疗](skills/0089.md), [急  救](skills/0090.md), [医  疗](skills/0091.md), [运  功](skills/0092.md), [解  毒](skills/0093.md), [破  咒](skills/0094.md), [刚  劲](skills/0095.md), [专  注](skills/0096.md), [战  令](skills/0097.md), [脱离战场](skills/0098.md), [使用物品](skills/0099.md), [飞虹六式](skills/0100.md), [赤  血](skills/0101.md), [幻  橙](skills/0102.md), [金  曦](skills/0103.md), [绿  杀](skills/0104.md), [蓝  断](skills/0105.md), [紫  破](skills/0106.md), [心  剑](skills/0107.md), [剑  一](skills/0108.md), [剑  三](skills/0109.md), [剑  七](skills/0110.md), [剑 十 一](skills/0111.md), [龙奔百里](skills/0112.md), [连破五岳](skills/0113.md), [凤舞九天](skills/0114.md), [破 魔 斩](skills/0115.md), [杀 神 斩](skills/0116.md), [神并天地](skills/0117.md), [腾龙八齐](skills/0118.md), [颠动沧溟](skills/0119.md), [霸  气](skills/0120.md), [乘时而起](skills/0121.md), [仁  义](skills/0122.md), [待机而动](skills/0123.md), [振  奋](skills/0124.md), [逆势而行](skills/0125.md), [龙战于野](skills/0126.md), [曳 刀 式](skills/0127.md), [断 头 斩](skills/0128.md), [驰 走 枪](skills/0129.md), [浴血奋战](skills/0130.md), [侠义一击](skills/0131.md), [天下无敌](skills/0132.md), [愤怒一击](skills/0133.md), [虎 纹 刀](skills/0134.md), [蝉 翼 刀](skills/0135.md), [修 罗 刀](skills/0136.md), [枭 雄 刀](skills/0137.md), [紫 玉 刀](skills/0138.md), [大漠金刀](skills/0139.md), [泼 风 刀](skills/0140.md), [啸 月 刀](skills/0141.md), [天摇地动](skills/0142.md), [奇  谋](skills/0143.md), [隐  藏](skills/0144.md), [伪  装](skills/0145.md), [间  谍](skills/0146.md), [误  导](skills/0147.md), [诡  道](skills/0148.md), [刺  客](skills/0149.md), [牺  牲](skills/0150.md), [天  变](skills/0151.md), [烈 阳 变](skills/0152.md), [暴 雨 变](skills/0153.md), [风 云 变](skills/0154.md), [天 阴 变](skills/0155.md), [皓 月 变](skills/0156.md), [雷 霆 变](skills/0157.md), [仙云游步](skills/0158.md), [御 风 行](skills/0159.md), [乘 云 起](skills/0160.md), [地 气 锁](skills/0161.md), [逆转乾坤](skills/0162.md), [梁 父 吟](skills/0163.md), [垓 下 歌](skills/0164.md), [大 风 歌](skills/0165.md), [佳 人 歌](skills/0166.md), [陌 上 桑](skills/0167.md), [蒿 里 曲](skills/0168.md), [战 城 南](skills/0169.md), [西 门 行](skills/0170.md), [辩  才](skills/0171.md), [说  服](skills/0172.md), [劝  诱](skills/0173.md), [和  解](skills/0174.md), [囔  嚷](skills/0175.md), [激  怒](skills/0176.md), [安  抚](skills/0177.md), [演  讲](skills/0178.md), [强词夺理](skills/0179.md), [精  算](skills/0180.md), [生命精算](skills/0181.md), [内力精算](skills/0182.md), [距离精算](skills/0183.md), [等级精算](skills/0184.md), [三](skills/0185.md), [五](skills/0186.md), [七](skills/0187.md), [十  一](skills/0188.md), [冰](skills/0189.md), [火](skills/0190.md), [治  愈](skills/0191.md), [解除状态](skills/0192.md), [地理技能](skills/0193.md), [锁  足](skills/0194.md), [缩  地](skills/0195.md), [异  位](skills/0196.md), [设置障碍](skills/0197.md), [挪空幻景](skills/0198.md), [幻景看破](skills/0199.md), [必杀一击](skills/0200.md), [剑 之 舞](skills/0201.md), [星 之 舞](skills/0202.md), [风 之 舞](skills/0203.md), [雪 之 舞](skills/0204.md), [涟 之 舞](skills/0205.md), [恋 之 舞](skills/0206.md), [梦 之 舞](skills/0207.md), [凤 之 舞](skills/0208.md), [医  学](skills/0209.md), [针  灸](skills/0210.md), [麻  醉](skills/0211.md), [归  真](skills/0212.md), [圣  手](skills/0213.md), [霸王项羽](skills/0214.md), [军神孙武](skills/0215.md), [医圣扁鹊](skills/0216.md), [始皇嬴政](skills/0217.md), [名相张良](skills/0218.md), [刺客豫让](skills/0219.md), [搜 魂 击](skills/0220.md), [猛虎落地式](skills/0221.md), [虎威震南天](skills/0222.md), [召 兽 术](skills/0223.md), [召唤野狼](skills/0224.md), [召唤翼蛇](skills/0225.md), [召唤猛虎](skills/0226.md), [召唤巨象](skills/0227.md), [召唤麒麟](skills/0228.md), [召唤毒蜘蛛](skills/0229.md), [召唤金龙](skills/0230.md), [召唤金翅鸟](skills/0231.md), [降 兽 击](skills/0232.md), [商  贾](skills/0233.md), [估  价](skills/0234.md), [审  视](skills/0235.md), [评  量](skills/0236.md), [交  易](skills/0237.md), [打  点](skills/0238.md), [探  宝](skills/0239.md), [直  觉](skills/0240.md), [博  奕](skills/0241.md), [单  双](skills/0242.md), [十 八 啦](skills/0243.md), [玉 骰 子](skills/0244.md), [骨 骰 子](skills/0245.md), [铁 骰 子](skills/0246.md), [木 骰 子](skills/0247.md), [富  豪](skills/0248.md), [纯金打造](skills/0249.md), [乾坤一掷](skills/0250.md), [闪闪生光](skills/0251.md), [啊！](skills/0344.md), [啊！](skills/0345.md), [啊！](skills/0346.md), [啊！](skills/0347.md), [啊！](skills/0348.md), [啊！](skills/0349.md)

### 主动技能（51）

[生命＋20％](skills/0252.md), [生命＋40％](skills/0253.md), [生命＋60％](skills/0254.md), [内力＋20％](skills/0255.md), [内力＋40％](skills/0256.md), [内力＋60％](skills/0257.md), [命中＋10％](skills/0258.md), [命中＋20％](skills/0259.md), [命中＋30％](skills/0260.md), [闪避＋10％](skills/0261.md), [闪避＋20％](skills/0262.md), [闪避＋30％](skills/0263.md), [攻击＋10％](skills/0264.md), [攻击＋20％](skills/0265.md), [攻击＋30％](skills/0266.md), [防御＋10％](skills/0267.md), [防御＋20％](skills/0268.md), [防御＋30％](skills/0269.md), [速度＋10％](skills/0270.md), [速度＋20％](skills/0271.md), [速度＋30％](skills/0272.md), [二 连 击](skills/0273.md), [三 连 击](skills/0274.md), [四 连 击](skills/0275.md), [内息  １](skills/0276.md), [内息  ２](skills/0277.md), [内息  ３](skills/0278.md), [无隙  １](skills/0279.md), [无隙  ２](skills/0280.md), [无隙  ３](skills/0281.md), [破邪  １](skills/0282.md), [破邪  ２](skills/0283.md), [破邪  ３](skills/0284.md), [避瘴  １](skills/0285.md), [避瘴  ２](skills/0286.md), [避瘴  ３](skills/0287.md), [抗魔  １](skills/0288.md), [抗魔  ２](skills/0289.md), [抗魔  ３](skills/0290.md), [鬼才  １](skills/0291.md), [鬼才  ２](skills/0292.md), [鬼才  ３](skills/0293.md), [天才  １](skills/0294.md), [天才  ２](skills/0295.md), [天才  ３](skills/0296.md), [铁壁  １](skills/0297.md), [铁壁  ２](skills/0298.md), [铁壁  ３](skills/0299.md), [感应  １](skills/0300.md), [感应  ２](skills/0301.md), [感应  ３](skills/0302.md)

### 被动技能（28）

[近战反击１](skills/0303.md), [近战反击２](skills/0304.md), [近战反击３](skills/0305.md), [远程反击１](skills/0306.md), [远程反击２](skills/0307.md), [远程反击３](skills/0308.md), [法术反弹１](skills/0309.md), [法术反弹２](skills/0310.md), [法术反弹３](skills/0311.md), [先发制人１](skills/0312.md), [先发制人２](skills/0313.md), [先发制人３](skills/0314.md), [时序回馈１](skills/0315.md), [时序回馈２](skills/0316.md), [时序回馈３](skills/0317.md), [损伤赔偿１](skills/0318.md), [损伤赔偿２](skills/0319.md), [损伤赔偿３](skills/0320.md), [环境探索１](skills/0321.md), [环境探索２](skills/0322.md), [环境探索３](skills/0323.md), [国色天香１](skills/0324.md), [国色天香２](skills/0325.md), [国色天香３](skills/0326.md), [有福同享１](skills/0327.md), [有福同享２](skills/0328.md), [有福同享３](skills/0329.md), [国士无双](skills/0330.md)

### 移动技能（13）

[移动＋ 1](skills/0331.md), [移动＋ 2](skills/0332.md), [移动＋ 3](skills/0333.md), [飘  浮](skills/0334.md), [飙  行](skills/0335.md), [搜寻宝物](skills/0336.md), [解除陷阱](skills/0337.md), [自愈  １](skills/0338.md), [自愈  ２](skills/0339.md), [自愈  ３](skills/0340.md), [回气  １](skills/0341.md), [回气  ２](skills/0342.md), [回气  ３](skills/0343.md)

## 场景与剧情

<small>每行：场景页（地图/实体/传送/商店） · 剧情页（脚本链/对话/标志）</small>

| ID | 场景 | 剧情 | 实体数 | 链上DEFINE |
|---|---|---|---|---|
| -1 | [全局实体](scenes/global.md) | [剧情 · 全局实体](story/global.md) | 3 | 3 |
| 0 | [大地图](scenes/000.md) | [剧情 · 大地图](story/000.md) | 333 | 89 |
| 1 | [Black](scenes/001.md) | [剧情 · Black](story/001.md) | 17 | 3 |
| 2 | [桃源乡](scenes/002.md) | [剧情 · 桃源乡](story/002.md) | 24 | 5 |
| 3 | [南华老仙住所](scenes/003.md) | [剧情 · 南华老仙住所](story/003.md) | 19 | 11 |
| 4 | [左慈住所](scenes/004.md) | [剧情 · 左慈住所](story/004.md) | 5 | 4 |
| 5 | [于吉住处](scenes/005.md) | [剧情 · 于吉住处](story/005.md) | 12 | 6 |
| 6 | [英雄亭外](scenes/006.md) | [剧情 · 英雄亭外](story/006.md) | 37 | 53 |
| 7 | [英雄亭内](scenes/007.md) | [剧情 · 英雄亭内](story/007.md) | 34 | 20 |
| 8 | [天师冢外](scenes/008.md) | [剧情 · 天师冢外](story/008.md) | 12 | 3 |
| 9 | [天师冢西玄穴](scenes/009.md) | [剧情 · 天师冢西玄穴](story/009.md) | 8 | 9 |
| 10 | [天师冢罗浮穴](scenes/010.md) | [剧情 · 天师冢罗浮穴](story/010.md) | 10 | 2 |
| 11 | [天师冢括苍穴](scenes/011.md) | [剧情 · 天师冢括苍穴](story/011.md) | 4 | 1 |
| 12 | [邺城市集](scenes/012.md) | [剧情 · 邺城市集](story/012.md) | 13 | 14 |
| 13 | [邺城书店](scenes/013.md) | [剧情 · 邺城书店](story/013.md) | 2 | 1 |
| 14 | [邺城武器店](scenes/014.md) | [剧情 · 邺城武器店](story/014.md) | 2 | 1 |
| 15 | [邺城民房](scenes/015.md) | [剧情 · 邺城民房](story/015.md) | 3 | 2 |
| 16 | [邺城民房](scenes/016.md) | [剧情 · 邺城民房](story/016.md) | 6 | 10 |
| 17 | [邺城内城](scenes/017.md) | [剧情 · 邺城内城](story/017.md) | 5 | 8 |
| 18 | [邺城王殿](scenes/018.md) | [剧情 · 邺城王殿](story/018.md) | 13 | 28 |
| 19 | [成都街道](scenes/019.md) | [剧情 · 成都街道](story/019.md) | 14 | 14 |
| 20 | [成都药材店](scenes/020.md) | [剧情 · 成都药材店](story/020.md) | 2 | 1 |
| 21 | [成都蒲良武器店](scenes/021.md) | [剧情 · 成都蒲良武器店](story/021.md) | 2 | 11 |
| 22 | [成都民房](scenes/022.md) | [剧情 · 成都民房](story/022.md) | 3 | 2 |
| 23 | [成都内城](scenes/023.md) | [剧情 · 成都内城](story/023.md) | 9 | 12 |
| 24 | [成都民房](scenes/024.md) | [剧情 · 成都民房](story/024.md) | 2 | 1 |
| 25 | [成都王殿](scenes/025.md) | [剧情 · 成都王殿](story/025.md) | 17 | 29 |
| 26 | [建业街道](scenes/026.md) | [剧情 · 建业街道](story/026.md) | 20 | 17 |
| 27 | [建业书店](scenes/027.md) | [剧情 · 建业书店](story/027.md) | 2 | 1 |
| 28 | [建业珠宝店](scenes/028.md) | [剧情 · 建业珠宝店](story/028.md) | 2 | 3 |
| 29 | [建业民房](scenes/029.md) | [剧情 · 建业民房](story/029.md) | 7 | 10 |
| 30 | [建业内城](scenes/030.md) | [剧情 · 建业内城](story/030.md) | 10 | 6 |
| 31 | [建业王殿](scenes/031.md) | [剧情 · 建业王殿](story/031.md) | 13 | 26 |
| 32 | [睢阳街道](scenes/032.md) | [剧情 · 睢阳街道](story/032.md) | 13 | 10 |
| 33 | [睢阳李府大门](scenes/033.md) | [剧情 · 睢阳李府大门](story/033.md) | 15 | 5 |
| 34 | [睢阳李府大厅](scenes/034.md) | [剧情 · 睢阳李府大厅](story/034.md) | 22 | 6 |
| 35 | [睢阳李府密道](scenes/035.md) | [剧情 · 睢阳李府密道](story/035.md) | 10 | 5 |
| 36 | [睢阳李府密室](scenes/036.md) | [剧情 · 睢阳李府密室](story/036.md) | 6 | 3 |
| 37 | [睢阳李府密室](scenes/037.md) | [剧情 · 睢阳李府密室](story/037.md) | 0 | 0 |
| 38 | [睢阳旅馆](scenes/038.md) | [剧情 · 睢阳旅馆](story/038.md) | 6 | 5 |
| 39 | [睢阳旅馆客房](scenes/039.md) | [剧情 · 睢阳旅馆客房](story/039.md) | 3 | 1 |
| 40 | [睢阳珠宝店](scenes/040.md) | [剧情 · 睢阳珠宝店](story/040.md) | 2 | 2 |
| 41 | [睢阳郊区](scenes/041.md) | [剧情 · 睢阳郊区](story/041.md) | 8 | 6 |
| 42 | [睢阳民房](scenes/042.md) | [剧情 · 睢阳民房](story/042.md) | 3 | 2 |
| 43 | [睢阳刘宅](scenes/043.md) | [剧情 · 睢阳刘宅](story/043.md) | 16 | 4 |
| 44 | [南阳城门](scenes/044.md) | [剧情 · 南阳城门](story/044.md) | 12 | 7 |
| 45 | [南阳大街](scenes/045.md) | [剧情 · 南阳大街](story/045.md) | 25 | 31 |
| 46 | [南阳药铺](scenes/046.md) | [剧情 · 南阳药铺](story/046.md) | 2 | 1 |
| 47 | [南阳民房](scenes/047.md) | [剧情 · 南阳民房](story/047.md) | 2 | 4 |
| 48 | [南阳民房](scenes/048.md) | [剧情 · 南阳民房](story/048.md) | 0 | 0 |
| 49 | [南阳内城](scenes/049.md) | [剧情 · 南阳内城](story/049.md) | 10 | 7 |
| 50 | [南阳太守府](scenes/050.md) | [剧情 · 南阳太守府](story/050.md) | 4 | 10 |
| 51 | [郭汜军营](scenes/051.md) | [剧情 · 郭汜军营](story/051.md) | 12 | 1 |
| 52 | [郭汜军营主帐](scenes/052.md) | [剧情 · 郭汜军营主帐](story/052.md) | 10 | 2 |
| 53 | [长沙街道](scenes/053.md) | [剧情 · 长沙街道](story/053.md) | 20 | 13 |
| 54 | [长沙酒楼](scenes/054.md) | [剧情 · 长沙酒楼](story/054.md) | 15 | 14 |
| 55 | [长沙马厩](scenes/055.md) | [剧情 · 长沙马厩](story/055.md) | 12 | 6 |
| 56 | [长沙宅区](scenes/056.md) | [剧情 · 长沙宅区](story/056.md) | 10 | 8 |
| 57 | [长沙鲁肃府庭院](scenes/057.md) | [剧情 · 长沙鲁肃府庭院](story/057.md) | 9 | 7 |
| 58 | [长沙鲁肃府大厅](scenes/058.md) | [剧情 · 长沙鲁肃府大厅](story/058.md) | 12 | 10 |
| 59 | [长沙书店](scenes/059.md) | [剧情 · 长沙书店](story/059.md) | 5 | 4 |
| 60 | [长沙民房](scenes/060.md) | [剧情 · 长沙民房](story/060.md) | 3 | 1 |
| 61 | [钟山山道](scenes/061.md) | [剧情 · 钟山山道](story/061.md) | 12 | 4 |
| 62 | [钟山密林道](scenes/062.md) | [剧情 · 钟山密林道](story/062.md) | 15 | 5 |
| 63 | [钟山山区](scenes/063.md) | [剧情 · 钟山山区](story/063.md) | 8 | 2 |
| 64 | [钟山南峰](scenes/064.md) | [剧情 · 钟山南峰](story/064.md) | 2 | 0 |
| 65 | [钟山南峰石洞](scenes/065.md) | [剧情 · 钟山南峰石洞](story/065.md) | 8 | 8 |
| 66 | [华山山脚](scenes/066.md) | [剧情 · 华山山脚](story/066.md) | 7 | 2 |
| 67 | [华山山道](scenes/067.md) | [剧情 · 华山山道](story/067.md) | 3 | 1 |
| 68 | [华山山顶](scenes/068.md) | [剧情 · 华山山顶](story/068.md) | 6 | 2 |
| 69 | [北海街道](scenes/069.md) | [剧情 · 北海街道](story/069.md) | 16 | 13 |
| 70 | [北海太史慈家](scenes/070.md) | [剧情 · 北海太史慈家](story/070.md) | 14 | 8 |
| 71 | [北海草药店](scenes/071.md) | [剧情 · 北海草药店](story/071.md) | 3 | 3 |
| 72 | [北海客栈一楼](scenes/072.md) | [剧情 · 北海客栈一楼](story/072.md) | 5 | 5 |
| 73 | [北海客栈二楼](scenes/073.md) | [剧情 · 北海客栈二楼](story/073.md) | 4 | 1 |
| 74 | [北海客栈二楼客房](scenes/074.md) | [剧情 · 北海客栈二楼客房](story/074.md) | 10 | 4 |
| 75 | [八卦石阵](scenes/075.md) | [剧情 · 八卦石阵](story/075.md) | 25 | 10 |
| 76 | [武威城门](scenes/076.md) | [剧情 · 武威城门](story/076.md) | 5 | 7 |
| 77 | [武威街道](scenes/077.md) | [剧情 · 武威街道](story/077.md) | 18 | 15 |
| 78 | [武威酒馆](scenes/078.md) | [剧情 · 武威酒馆](story/078.md) | 9 | 9 |
| 79 | [马腾旧宅前院](scenes/079.md) | [剧情 · 马腾旧宅前院](story/079.md) | 11 | 10 |
| 80 | [马腾旧宅](scenes/080.md) | [剧情 · 马腾旧宅](story/080.md) | 10 | 3 |
| 81 | [襄阳市集](scenes/081.md) | [剧情 · 襄阳市集](story/081.md) | 17 | 10 |
| 82 | [襄阳药店](scenes/082.md) | [剧情 · 襄阳药店](story/082.md) | 2 | 1 |
| 83 | [襄阳民房](scenes/083.md) | [剧情 · 襄阳民房](story/083.md) | 4 | 8 |
| 84 | [襄阳宅区](scenes/084.md) | [剧情 · 襄阳宅区](story/084.md) | 10 | 8 |
| 85 | [襄阳马良府](scenes/085.md) | [剧情 · 襄阳马良府](story/085.md) | 4 | 5 |
| 86 | [襄阳太守府大厅](scenes/086.md) | [剧情 · 襄阳太守府大厅](story/086.md) | 4 | 3 |
| 87 | [襄阳太守府刘琮房](scenes/087.md) | [剧情 · 襄阳太守府刘琮房](story/087.md) | 9 | 7 |
| 88 | [解良东北方宗祠](scenes/088.md) | [剧情 · 解良东北方宗祠](story/088.md) | 11 | 10 |
| 89 | [解良市集](scenes/089.md) | [剧情 · 解良市集](story/089.md) | 24 | 22 |
| 90 | [解良民房](scenes/090.md) | [剧情 · 解良民房](story/090.md) | 3 | 6 |
| 91 | [解良宅区](scenes/091.md) | [剧情 · 解良宅区](story/091.md) | 34 | 7 |
| 92 | [解良关羽家](scenes/092.md) | [剧情 · 解良关羽家](story/092.md) | 10 | 9 |
| 93 | [北平城门](scenes/093.md) | [剧情 · 北平城门](story/093.md) | 0 | 0 |
| 94 | [北平城区](scenes/094.md) | [剧情 · 北平城区](story/094.md) | 29 | 29 |
| 95 | [北平武器店](scenes/095.md) | [剧情 · 北平武器店](story/095.md) | 4 | 3 |
| 96 | [北平民房](scenes/096.md) | [剧情 · 北平民房](story/096.md) | 3 | 4 |
| 97 | [北平民房](scenes/097.md) | [剧情 · 北平民房](story/097.md) | 9 | 16 |
| 98 | [袁绍军营入口](scenes/098.md) | [剧情 · 袁绍军营入口](story/098.md) | 14 | 2 |
| 99 | [袁绍军营内区](scenes/099.md) | [剧情 · 袁绍军营内区](story/099.md) | 17 | 2 |
| 100 | [巨鹿村口](scenes/100.md) | [剧情 · 巨鹿村口](story/100.md) | 3 | 2 |
| 101 | [巨鹿村内](scenes/101.md) | [剧情 · 巨鹿村内](story/101.md) | 17 | 12 |
| 102 | [巨鹿张角家](scenes/102.md) | [剧情 · 巨鹿张角家](story/102.md) | 10 | 4 |
| 103 | [上党黄巾贼山寨口](scenes/103.md) | [剧情 · 上党黄巾贼山寨口](story/103.md) | 6 | 2 |
| 104 | [上党黄巾贼营区](scenes/104.md) | [剧情 · 上党黄巾贼营区](story/104.md) | 9 | 3 |
| 105 | [上党祭坛](scenes/105.md) | [剧情 · 上党祭坛](story/105.md) | 10 | 3 |
| 106 | [许家村](scenes/106.md) | [剧情 · 许家村](story/106.md) | 12 | 8 |
| 107 | [许家村许褚家](scenes/107.md) | [剧情 · 许家村许褚家](story/107.md) | 10 | 7 |
| 108 | [许家村民房](scenes/108.md) | [剧情 · 许家村民房](story/108.md) | 5 | 5 |
| 109 | [许家村村北破庙](scenes/109.md) | [剧情 · 许家村村北破庙](story/109.md) | 13 | 2 |
| 110 | [许家村村北破庙内](scenes/110.md) | [剧情 · 许家村村北破庙内](story/110.md) | 3 | 2 |
| 111 | [江夏城外](scenes/111.md) | [剧情 · 江夏城外](story/111.md) | 21 | 4 |
| 112 | [江夏街道](scenes/112.md) | [剧情 · 江夏街道](story/112.md) | 20 | 7 |
| 113 | [江夏民房](scenes/113.md) | [剧情 · 江夏民房](story/113.md) | 2 | 3 |
| 114 | [江夏武器店](scenes/114.md) | [剧情 · 江夏武器店](story/114.md) | 2 | 1 |
| 115 | [江夏太守府大厅](scenes/115.md) | [剧情 · 江夏太守府大厅](story/115.md) | 6 | 2 |
| 116 | [江夏太守府密道](scenes/116.md) | [剧情 · 江夏太守府密道](story/116.md) | 1 | 1 |
| 117 | [江夏城外平原](scenes/117.md) | [剧情 · 江夏城外平原](story/117.md) | 22 | 6 |
| 118 | [江夏城外长阪坡](scenes/118.md) | [剧情 · 江夏城外长阪坡](story/118.md) | 15 | 7 |
| 119 | [新野街市](scenes/119.md) | [剧情 · 新野街市](story/119.md) | 35 | 31 |
| 120 | [新野武器店](scenes/120.md) | [剧情 · 新野武器店](story/120.md) | 3 | 2 |
| 121 | [新野衙门](scenes/121.md) | [剧情 · 新野衙门](story/121.md) | 16 | 22 |
| 122 | [新野衙门牢房](scenes/122.md) | [剧情 · 新野衙门牢房](story/122.md) | 6 | 4 |
| 123 | [新野民房](scenes/123.md) | [剧情 · 新野民房](story/123.md) | 3 | 4 |
| 124 | [武陵城外](scenes/124.md) | [剧情 · 武陵城外](story/124.md) | 10 | 12 |
| 125 | [武陵街道](scenes/125.md) | [剧情 · 武陵街道](story/125.md) | 27 | 33 |
| 126 | [武陵书店](scenes/126.md) | [剧情 · 武陵书店](story/126.md) | 2 | 1 |
| 127 | [武陵茶楼](scenes/127.md) | [剧情 · 武陵茶楼](story/127.md) | 5 | 4 |
| 128 | [武陵民房](scenes/128.md) | [剧情 · 武陵民房](story/128.md) | 2 | 3 |
| 129 | [武陵吕府](scenes/129.md) | [剧情 · 武陵吕府](story/129.md) | 6 | 21 |
| 130 | [山越蛮荒区](scenes/130.md) | [剧情 · 山越蛮荒区](story/130.md) | 9 | 2 |
| 131 | [山越蛮荒区](scenes/131.md) | [剧情 · 山越蛮荒区](story/131.md) | 10 | 2 |
| 132 | [山越营地](scenes/132.md) | [剧情 · 山越营地](story/132.md) | 12 | 2 |
| 133 | [下邳城外](scenes/133.md) | [剧情 · 下邳城外](story/133.md) | 18 | 7 |
| 134 | [下邳市集](scenes/134.md) | [剧情 · 下邳市集](story/134.md) | 15 | 16 |
| 135 | [下邳药材店](scenes/135.md) | [剧情 · 下邳药材店](story/135.md) | 3 | 5 |
| 136 | [下邳民房](scenes/136.md) | [剧情 · 下邳民房](story/136.md) | 3 | 10 |
| 137 | [下邳内城](scenes/137.md) | [剧情 · 下邳内城](story/137.md) | 29 | 3 |
| 138 | [夏侯惇军营营区](scenes/138.md) | [剧情 · 夏侯惇军营营区](story/138.md) | 27 | 10 |
| 139 | [夏侯惇军营主帐](scenes/139.md) | [剧情 · 夏侯惇军营主帐](story/139.md) | 10 | 13 |
| 140 | [南蛮村庄](scenes/140.md) | [剧情 · 南蛮村庄](story/140.md) | 29 | 27 |
| 141 | [南蛮民房](scenes/141.md) | [剧情 · 南蛮民房](story/141.md) | 4 | 8 |
| 142 | [南蛮民房](scenes/142.md) | [剧情 · 南蛮民房](story/142.md) | 4 | 5 |
| 143 | [南蛮村长家](scenes/143.md) | [剧情 · 南蛮村长家](story/143.md) | 8 | 9 |
| 144 | [汜水关](scenes/144.md) | [剧情 · 汜水关](story/144.md) | 12 | 11 |
| 145 | [虎牢关](scenes/145.md) | [剧情 · 虎牢关](story/145.md) | 48 | 20 |
| 146 | [西羌部落](scenes/146.md) | [剧情 · 西羌部落](story/146.md) | 14 | 13 |
| 147 | [西羌武器店](scenes/147.md) | [剧情 · 西羌武器店](story/147.md) | 3 | 2 |
| 148 | [西羌饰品店](scenes/148.md) | [剧情 · 西羌饰品店](story/148.md) | 2 | 1 |
| 149 | [西羌王主帐](scenes/149.md) | [剧情 · 西羌王主帐](story/149.md) | 2 | 7 |
| 150 | [西羌部落马场](scenes/150.md) | [剧情 · 西羌部落马场](story/150.md) | 6 | 15 |
| 151 | [匈奴部落北区](scenes/151.md) | [剧情 · 匈奴部落北区](story/151.md) | 7 | 7 |
| 152 | [匈奴饰品店](scenes/152.md) | [剧情 · 匈奴饰品店](story/152.md) | 2 | 1 |
| 153 | [匈奴武器店](scenes/153.md) | [剧情 · 匈奴武器店](story/153.md) | 2 | 1 |
| 154 | [匈奴部落南区](scenes/154.md) | [剧情 · 匈奴部落南区](story/154.md) | 8 | 6 |
| 155 | [匈奴人帐棚](scenes/155.md) | [剧情 · 匈奴人帐棚](story/155.md) | 2 | 1 |
| 156 | [匈奴王主帐](scenes/156.md) | [剧情 · 匈奴王主帐](story/156.md) | 7 | 11 |
| 157 | [黄河南岸渡口](scenes/157.md) | [剧情 · 黄河南岸渡口](story/157.md) | 4 | 2 |
| 158 | [黄河北岸渡口](scenes/158.md) | [剧情 · 黄河北岸渡口](story/158.md) | 9 | 4 |
| 159 | [OAS工作室](scenes/159.md) | [剧情 · OAS工作室](story/159.md) | 0 | 0 |
| 160 | [乌林第一景](scenes/160.md) | [剧情 · 乌林第一景](story/160.md) | 9 | 2 |
| 161 | [乌林第二景](scenes/161.md) | [剧情 · 乌林第二景](story/161.md) | 11 | 2 |
| 162 | [乌林第三景](scenes/162.md) | [剧情 · 乌林第三景](story/162.md) | 11 | 1 |
| 163 | [长安城外](scenes/163.md) | [剧情 · 长安城外](story/163.md) | 6 | 5 |
| 164 | [长安街道](scenes/164.md) | [剧情 · 长安街道](story/164.md) | 7 | 7 |
| 165 | [长安道观](scenes/165.md) | [剧情 · 长安道观](story/165.md) | 5 | 3 |
| 166 | [长安道观书房](scenes/166.md) | [剧情 · 长安道观书房](story/166.md) | 3 | 5 |
| 167 | [长安道观厢房](scenes/167.md) | [剧情 · 长安道观厢房](story/167.md) | 1 | 0 |
| 168 | [长安市集](scenes/168.md) | [剧情 · 长安市集](story/168.md) | 10 | 10 |
| 169 | [长安珠宝店](scenes/169.md) | [剧情 · 长安珠宝店](story/169.md) | 2 | 1 |
| 170 | [长安酒馆](scenes/170.md) | [剧情 · 长安酒馆](story/170.md) | 6 | 6 |
| 171 | [洛阳城外](scenes/171.md) | [剧情 · 洛阳城外](story/171.md) | 21 | 4 |
| 172 | [洛阳市集](scenes/172.md) | [剧情 · 洛阳市集](story/172.md) | 21 | 25 |
| 173 | [洛阳珠宝店](scenes/173.md) | [剧情 · 洛阳珠宝店](story/173.md) | 7 | 4 |
| 174 | [洛阳赌场](scenes/174.md) | [剧情 · 洛阳赌场](story/174.md) | 8 | 7 |
| 175 | [洛阳天香阁](scenes/175.md) | [剧情 · 洛阳天香阁](story/175.md) | 14 | 17 |
| 176 | [洛阳内城](scenes/176.md) | [剧情 · 洛阳内城](story/176.md) | 20 | 16 |
| 177 | [洛阳吕布宅府](scenes/177.md) | [剧情 · 洛阳吕布宅府](story/177.md) | 14 | 19 |
| 178 | [洛阳皇宫殿前广场](scenes/178.md) | [剧情 · 洛阳皇宫殿前广场](story/178.md) | 29 | 3 |
| 179 | [洛阳皇宫殿前广场](scenes/179.md) | [剧情 · 洛阳皇宫殿前广场](story/179.md) | 2 | 0 |
| 180 | [洛阳皇宫正殿](scenes/180.md) | [剧情 · 洛阳皇宫正殿](story/180.md) | 39 | 5 |
| 181 | [柴桑城外](scenes/181.md) | [剧情 · 柴桑城外](story/181.md) | 28 | 10 |
| 182 | [柴桑城区](scenes/182.md) | [剧情 · 柴桑城区](story/182.md) | 31 | 27 |
| 183 | [柴桑民房](scenes/183.md) | [剧情 · 柴桑民房](story/183.md) | 3 | 3 |
| 184 | [柴桑药店](scenes/184.md) | [剧情 · 柴桑药店](story/184.md) | 2 | 1 |
| 185 | [新野衙门牢房](scenes/185.md) | [剧情 · 新野衙门牢房](story/185.md) | 2 | 2 |
| 186 | [睢阳李府门前](scenes/186.md) | [剧情 · 睢阳李府门前](story/186.md) | 0 | 0 |
| 187 | [睢阳李府门前](scenes/187.md) | [剧情 · 睢阳李府门前](story/187.md) | 3 | 1 |
| 188 | [睢阳李府大厅](scenes/188.md) | [剧情 · 睢阳李府大厅](story/188.md) | 3 | 1 |
| 189 | [睢阳李府密道](scenes/189.md) | [剧情 · 睢阳李府密道](story/189.md) | 0 | 0 |
| 190 | [北平城外](scenes/190.md) | [剧情 · 北平城外](story/190.md) | 24 | 6 |
| 191 | [巨鹿村内](scenes/191.md) | [剧情 · 巨鹿村内](story/191.md) | 7 | 8 |
| 192 | [巨鹿村口](scenes/192.md) | [剧情 · 巨鹿村口](story/192.md) | 6 | 5 |
| 193 | [洛阳天香阁二楼厢房](scenes/193.md) | [剧情 · 洛阳天香阁二楼厢房](story/193.md) | 3 | 3 |
| 194 | [江夏太守府大厅](scenes/194.md) | [剧情 · 江夏太守府大厅](story/194.md) | 27 | 8 |
| 195 | [江夏太守府大厅](scenes/195.md) | [剧情 · 江夏太守府大厅](story/195.md) | 0 | 0 |
| 196 | [长江北岸渡口](scenes/196.md) | [剧情 · 长江北岸渡口](story/196.md) | 2 | 1 |
| 197 | [长江南岸渡口](scenes/197.md) | [剧情 · 长江南岸渡口](story/197.md) | 2 | 1 |
| 198 | [保留](scenes/198.md) | [剧情 · 保留](story/198.md) | 0 | 0 |
| 199 | [保留](scenes/199.md) | [剧情 · 保留](story/199.md) | 0 | 0 |
| 200 | [潼关](scenes/200.md) | [剧情 · 潼关](story/200.md) | 13 | 2 |
| 201 | [过五关](scenes/201.md) | [剧情 · 过五关](story/201.md) | 8 | 14 |
| 202 | [散关](scenes/202.md) | [剧情 · 散关](story/202.md) | 0 | 0 |
| 203 | [阳平关](scenes/203.md) | [剧情 · 阳平关](story/203.md) | 0 | 0 |
| 204 | [葭萌关](scenes/204.md) | [剧情 · 葭萌关](story/204.md) | 0 | 0 |
| 205 | [涪水关](scenes/205.md) | [剧情 · 涪水关](story/205.md) | 0 | 0 |
| 206 | [英雄亭外](scenes/206.md) | [剧情 · 英雄亭外](story/206.md) | 23 | 4 |
| 207 | [英雄亭内](scenes/207.md) | [剧情 · 英雄亭内](story/207.md) | 1 | 0 |
| 208 | [大草原](scenes/208.md) | [剧情 · 大草原](story/208.md) | 33 | 8 |
| 209 | [英雄亭外](scenes/209.md) | [剧情 · 英雄亭外](story/209.md) | 26 | 1 |
| 210 | [大草原](scenes/210.md) | [剧情 · 大草原](story/210.md) | 12 | 2 |
| 211 | [江岸](scenes/211.md) | [剧情 · 江岸](story/211.md) | 12 | 2 |
| 212 | [草原之黄巾贼](scenes/212.md) | [剧情 · 草原之黄巾贼](story/212.md) | 9 | 2 |
| 213 | [官道之黄巾贼](scenes/213.md) | [剧情 · 官道之黄巾贼](story/213.md) | 9 | 1 |

## 战斗

[战斗 #0](battles/000.md), [战斗 #1](battles/001.md), [战斗 #2](battles/002.md), [战斗 #3](battles/003.md), [战斗 #4](battles/004.md), [战斗 #5](battles/005.md), [战斗 #6](battles/006.md), [战斗 #7](battles/007.md), [战斗 #8](battles/008.md), [战斗 #9](battles/009.md), [战斗 #10](battles/010.md), [战斗 #11](battles/011.md), [战斗 #12](battles/012.md), [战斗 #13](battles/013.md), [战斗 #14](battles/014.md), [战斗 #15](battles/015.md), [战斗 #16](battles/016.md), [战斗 #17](battles/017.md), [战斗 #18](battles/018.md), [战斗 #19](battles/019.md), [战斗 #20](battles/020.md), [战斗 #21](battles/021.md), [战斗 #22](battles/022.md), [战斗 #23](battles/023.md), [战斗 #24](battles/024.md), [战斗 #25](battles/025.md), [战斗 #26](battles/026.md), [战斗 #27](battles/027.md), [战斗 #28](battles/028.md), [战斗 #29](battles/029.md), [战斗 #30](battles/030.md), [战斗 #31](battles/031.md), [战斗 #32](battles/032.md), [战斗 #33](battles/033.md), [战斗 #34](battles/034.md), [战斗 #35](battles/035.md), [战斗 #36](battles/036.md), [战斗 #37](battles/037.md), [战斗 #38](battles/038.md), [战斗 #39](battles/039.md), [战斗 #40](battles/040.md), [战斗 #41](battles/041.md), [战斗 #42](battles/042.md), [战斗 #43](battles/043.md), [战斗 #44](battles/044.md), [战斗 #45](battles/045.md), [战斗 #46](battles/046.md), [战斗 #47](battles/047.md), [战斗 #48](battles/048.md), [战斗 #49](battles/049.md), [战斗 #50](battles/050.md), [战斗 #51](battles/051.md), [战斗 #52](battles/052.md), [战斗 #53](battles/053.md), [战斗 #54](battles/054.md), [战斗 #55](battles/055.md), [战斗 #56](battles/056.md), [战斗 #57](battles/057.md), [战斗 #58](battles/058.md), [战斗 #59](battles/059.md), [战斗 #60](battles/060.md), [战斗 #61](battles/061.md), [战斗 #62](battles/062.md), [战斗 #63](battles/063.md), [战斗 #64](battles/064.md), [战斗 #65](battles/065.md), [战斗 #66](battles/066.md), [战斗 #67](battles/067.md), [战斗 #68](battles/068.md), [战斗 #69](battles/069.md), [战斗 #70](battles/070.md), [战斗 #71](battles/071.md), [战斗 #72](battles/072.md), [战斗 #73](battles/073.md), [战斗 #74](battles/074.md), [战斗 #75](battles/075.md), [战斗 #76](battles/076.md), [战斗 #77](battles/077.md), [战斗 #78](battles/078.md), [战斗 #79](battles/079.md), [战斗 #80](battles/080.md), [战斗 #81](battles/081.md), [战斗 #82](battles/082.md), [战斗 #83](battles/083.md), [战斗 #84](battles/084.md), [战斗 #85](battles/085.md), [战斗 #86](battles/086.md), [战斗 #87](battles/087.md), [战斗 #88](battles/088.md), [战斗 #89](battles/089.md), [战斗 #90](battles/090.md), [战斗 #91](battles/091.md), [战斗 #92](battles/092.md), [战斗 #93](battles/093.md), [战斗 #94](battles/094.md), [战斗 #95](battles/095.md), [战斗 #96](battles/096.md), [战斗 #97](battles/097.md), [战斗 #98](battles/098.md), [战斗 #99](battles/099.md), [战斗 #100](battles/100.md), [战斗 #101](battles/101.md), [战斗 #102](battles/102.md), [战斗 #103](battles/103.md), [战斗 #104](battles/104.md), [战斗 #105](battles/105.md), [战斗 #106](battles/106.md), [战斗 #107](battles/107.md), [战斗 #108](battles/108.md), [战斗 #109](battles/109.md), [战斗 #110](battles/110.md), [战斗 #111](battles/111.md), [战斗 #112](battles/112.md), [战斗 #113](battles/113.md), [战斗 #114](battles/114.md), [战斗 #115](battles/115.md), [战斗 #116](battles/116.md), [战斗 #117](battles/117.md), [战斗 #118](battles/118.md), [战斗 #119](battles/119.md), [战斗 #120](battles/120.md), [战斗 #121](battles/121.md), [战斗 #122](battles/122.md), [战斗 #123](battles/123.md), [战斗 #124](battles/124.md), [战斗 #125](battles/125.md), [战斗 #126](battles/126.md), [战斗 #127](battles/127.md), [战斗 #128](battles/128.md), [战斗 #129](battles/129.md), [战斗 #130](battles/130.md), [战斗 #131](battles/131.md), [战斗 #132](battles/132.md), [战斗 #133](battles/133.md), [战斗 #134](battles/134.md), [战斗 #135](battles/135.md), [战斗 #136](battles/136.md), [战斗 #137](battles/137.md), [战斗 #138](battles/138.md), [战斗 #139](battles/139.md), [战斗 #140](battles/140.md), [战斗 #141](battles/141.md), [战斗 #142](battles/142.md), [战斗 #143](battles/143.md), [战斗 #144](battles/144.md), [战斗 #145](battles/145.md), [战斗 #146](battles/146.md), [战斗 #147](battles/147.md), [战斗 #148](battles/148.md), [战斗 #149](battles/149.md), [战斗 #150](battles/150.md), [战斗 #151](battles/151.md), [战斗 #152](battles/152.md), [战斗 #153](battles/153.md), [战斗 #154](battles/154.md), [战斗 #155](battles/155.md), [战斗 #156](battles/156.md), [战斗 #157](battles/157.md), [战斗 #158](battles/158.md), [战斗 #159](battles/159.md), [战斗 #160](battles/160.md), [战斗 #161](battles/161.md), [战斗 #162](battles/162.md), [战斗 #163](battles/163.md), [战斗 #164](battles/164.md), [战斗 #165](battles/165.md), [战斗 #166](battles/166.md), [战斗 #167](battles/167.md), [战斗 #168](battles/168.md), [战斗 #169](battles/169.md), [战斗 #170](battles/170.md), [战斗 #171](battles/171.md), [战斗 #172](battles/172.md), [战斗 #173](battles/173.md), [战斗 #174](battles/174.md), [战斗 #175](battles/175.md), [战斗 #176](battles/176.md), [战斗 #177](battles/177.md), [战斗 #178](battles/178.md), [战斗 #179](battles/179.md), [战斗 #180](battles/180.md), [战斗 #181](battles/181.md), [战斗 #182](battles/182.md), [战斗 #183](battles/183.md), [战斗 #184](battles/184.md), [战斗 #185](battles/185.md), [战斗 #186](battles/186.md), [战斗 #187](battles/187.md), [战斗 #188](battles/188.md), [战斗 #189](battles/189.md), [战斗 #190](battles/190.md), [战斗 #191](battles/191.md), [战斗 #192](battles/192.md), [战斗 #193](battles/193.md), [战斗 #194](battles/194.md), [战斗 #195](battles/195.md), [战斗 #196](battles/196.md), [战斗 #197](battles/197.md), [战斗 #198](battles/198.md), [战斗 #199](battles/199.md), [战斗 #200](battles/200.md), [战斗 #201](battles/201.md), [战斗 #202](battles/202.md), [战斗 #203](battles/203.md), [战斗 #204](battles/204.md), [战斗 #205](battles/205.md), [战斗 #206](battles/206.md), [战斗 #207](battles/207.md), [战斗 #208](battles/208.md), [战斗 #209](battles/209.md), [战斗 #210](battles/210.md), [战斗 #211](battles/211.md), [战斗 #212](battles/212.md), [战斗 #213](battles/213.md), [战斗 #214](battles/214.md), [战斗 #215](battles/215.md), [战斗 #216](battles/216.md), [战斗 #217](battles/217.md), [战斗 #218](battles/218.md)
