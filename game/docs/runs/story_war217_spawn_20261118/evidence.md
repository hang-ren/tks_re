# War217战后斜向起步

2026-11-18。Codex只操作隔离Main，正式输入由DSH持有。

正式PID17357的game.log确认War217第11回合result=1，
正常ChangeScene(0,2360,2382,5)。接着普通导航无法走出落点，
反复报告`no legal movement can leave the obstructed start`。

## 诊断与修改

- `diagnostic.log`：真实18×16脚底edges=17，中心L2=1。
  四个正方向都不能移动，右上方向经正常碰撞核可以走出。
- `before.log`：调用真实_move_player(Vector2(1,-1))到(2363,2383)，
  can_walk=true；导航仍失败。修前12项中4项失败。
- 修改只限MapScene诊断导航：八方向候选、先X后Y预测、
  实际_move_player执行、步长扣费与预测结果比对。
  不修改正常移动核、原场景坐标、地形、战斗结果或正式存档。
- `headless.log`与`window.log`均13/13，真实71格路径走到(2400,2350)。
  无头有2个ObjectDB退出警告，开窗没有。截图为`window.png`。

## 正式胜利检查点

以下SHA256已由Codex独立重算并与各checkpoint.json匹配：

- p160_war217_won/slot_1.json：
  8ddbc7acd8f88fb346cb1867dacc99fac627d3e3a353a42ec132f2a14fc8ea91
- p160_war217_won/sav.1：
  88491f8fabbb93ac5e38e89ebdb2249c43c00c6350c55f3a11fc08f22dec8a59
- p161_t41_won/slot_2.json：
  7abc65226563d8b9fd9a89de383a0ad2b6aa92633f5d9c155db6e353a1de4835
- p161_t41_won/sav.2：
  a6a7be0dc5c2e516c0cafbadcc758189c0e0106124c3af175f37fa4bf1520f80

p161为money150744、party0/5/13/16、1007=10、2401/2402启用、
4256.cur_b=2，周瑜已离队。flag22尚无，伤兵送信与回报未完成。
相关回归`regression/report.txt`为8/8，含原地图碰撞13412项、
门碰撞、移动遇敌、占位门和既有成都/武陵导航；`git diff --check`通过。

## 正式同动作复验

PID21353/session21353-1794951141从p161真实标题读槽2恢复，
10倍收益、地图4倍和战斗8倍已重新开启。
game.log记录walk:2400,2350从(2360,2382)规划71格并实际到达，
驱动零失败。随后DSH留p162_bug035_verified，
正常走入柴桑181→182并与4256交谈，真实派发278921473受托。
Codex独立核实时state与日志，导航修复正式闭环。
p161的正式恢复收据为
`../full_story_20261117/load_checks/1794951166703470000.json`，
ok=true、slot2、scene0、money150744、mismatches=[]。

p162槽3的双格式SHA256已独立重算匹配：

- JSON：e9580a8c72f24c940380386c2286b8e51ffc1536187a582472e3395bf9f43bf8
- sav：148d15d427b493876ae0ab8bb7a613bd979f0d5d71d487c520e9708bdebec228

随后正常走4256受托、下邳4370送信及4256诚实回报。
p163_t41_complete槽4全局状态核验：flag22=1/1007=10，
4372.enabled=true/cur_b=2、4370.cur_b=5、2427.cur_b=2，
主角仁德62→66。两种格式SHA256独立重算匹配：

- JSON：9807e42af64a6a5d254a14dff6fe537de9ac6a9027696a8e56114592960c3020
- sav：32e77bb07032ffc297b50ad22bedd8bc72244d810f6efb98fd7e7a9585015acb

T41完整通过，继续T42。`inspect.entities`只列当前场景实体，
不能把scene182中没有列出下邳4372当成其未启用；跨场景后置查全局存档。
