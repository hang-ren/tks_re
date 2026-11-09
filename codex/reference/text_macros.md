# TKT 文本控制码

<small>字节长度取自 `tools/TKSSuite/mat_editor/mat_constants.py` _CONTROL_TAGS（与 `tkt_editor` 编码器、`docs/tkt_editor/控制标签体系.md` 一致）。渲染依据 `sub_44E49C`，展开依据 `sub_409C60`。</small>

| 码 | 名称 | 参数字节 | 语料出现次数 | 本资料库处理 |
|---|---|---|---|---|
| 0x01 | FRESET | 1 | 439 | 剥离（颜色还原） |
| 0x02 | FCOLOR | 1 | 450 | 剥离（设色 1–32） |
| 0x03 | FCOLORD | 3 | 0 | 剥离（仅渲染器使用） |
| 0x04 | FSIZE | 1 | 15 | 剥离（字号 12–48） |
| 0x05 | FTYPE | 1 | 9 | 剥离（字体 1–8） |
| 0x14 | TEXT | 2 | 3 | 递归展开为目标 TKT 文本（小端 uint16） |
| 0x15 | VARNUM | 1 | 1 | 渲染为 {数字变量N} |
| 0x16 | VARTXT | 1 | 1 | 渲染为 {文本变量N} |
| 0x1D | NAME | 1 | 403 | 1 → {主角姓}，2 → {主角名} |
| 0x1E | 换行 | 0 | — | 导出时已转为 \n |


## 已知数据缺陷

- TKT #9 / #10（`GetItem` 的「得到银两 X 两」「得到 X」系统提示）的 VARNUM/VARTXT 参数字节在 Big5 解码时成为 U+FFFD，原版变量号不可从现有 JSON 恢复，本资料库渲染为 `{数字变量?}` / `{文本变量?}`。修复需回到 `source/TKT.dat` 按字节重解。

- 必须**顺序**消费控制码及其参数字节：单独扫描 0x14 会把 FCOLOR,20（`0x02 0x14`）误判为 TEXT 宏。语料中真正的 TEXT 宏只出现在测试条目 TKT #19。
