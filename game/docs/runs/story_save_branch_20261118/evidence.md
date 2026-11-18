# BUG032 存档分支隔离

2026-11-18。正式p129 JSON没有2312/2306覆盖，但同槽原生文件残留旧分支
阶段。旧load_game为version2也从原生补缺，p130开始出现2312 cur_a=0、
2306 cur_b=2，而1014仍为0，导致军营出发自动事件已消费。
之后p135提前得刀不算T19通过。所有正式检查点保留。

隔离`save_branch_isolation_probe.tscn`在真实Main中准备两分支，覆盖相同
槽位；另人为配对新JSON与旧native模拟已受影响的历史检查点，通过实际
标题continue和槽1按钮正常加载。测试夹具不连接正式运行目录。

修前`before.log`17项3失败：原生未访问实体保留旧阶段、v2读档受污染、
纯原生读档回到旧阶段。修复后`fixed.log`与`window.log`均17/17。
版本2 JSON以自身为完整分支；仅版本1继续从native补旧runtime_raw。
save_native的TKMat从静态表叠加当前分支全部覆盖，避免复用目标槽旧Frame1。

相关真实Main回归：`save_regression.log`75/75；
`disabled_regression.log`76/76，`wait_fixed.log`46/46。
早期`wait_regression.log`漏设SANGUO_SCENE，停在标题，不作产品失败。
正式须从未污染的p129正常标题恢复，并重放后续进度；不手改flags或stage。
