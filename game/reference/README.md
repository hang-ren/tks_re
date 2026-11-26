# reference — 参考数据（不参与游戏运行）

本目录存放**仅供查阅与测试对照**的原版数据副本，游戏运行时不读取这里的任何文件。

## 与运行时数据的关系

游戏运行时只读 `game/assets/` 下已解析的 JSON：

| 参考文件 | 运行时实际使用 |
| --- | --- |
| `data/TKItem.dat` | `assets/data/tkitem.json` |
| `data/TKSkill.dat` | `assets/data/tkskill.json` |
| `data/TKKon.dat` | `assets/data/tkkon.json` |
| `data/TKShop.dat` | `assets/data/tkshop.json` |
| `data/WarPC.dat` | `assets/data/warpc.json` |

`.dat` 是原版二进制原始字节，保留它的目的是在需要核对字段偏移、LZSS 压缩格式或
复核 JSON 解析是否正确时，有一个项目内可直接读取的样本，不必再依赖 `source/` 下的原版文件。

## 使用位置

目前只有以下测试会读取本目录：

- `tests/review_char_growth_probe.gd` —— 读 `WarPC.dat` 做 LZSS 解码与成长字段交叉验证
- `tests/review_char_equip_probe.gd` —— 读 `WarPC.dat` 校验装备字段偏移

两个探针都写成「优先读本目录，读不到再回落到 `../source/真三国群侠传/`」，
所以本目录缺失不会让测试报错，只会失去项目内样本。

## 维护约定

- 这里只放未修改的原版字节，不要放入解析产物或中间结果。
- 新增参考文件时同步更新上面的对照表。
- 不要把运行时会用到的资源放在这里，运行时资源属于 `game/assets/`。
