# 重要更正：脚本里的物品编号是 **item_id**，背包/装备里的编号是 **index**

**时间**：2026-11-19 09:0x
**性质**：此前的 T48/T50 记录存在 index / item_id 混用，此处统一更正。

## 结论

- `tkd_defines_sc.json` 中 `GetItem(n,…)` / `CheckItem(n,…)` 的 `n` 是 **item_id**。
- `tkitem.json` 每行同时有 `index`（行号，背包/装备用它）与 `item_id`（脚本用）。
- 两者**不相等**，必须反查。

## 关键映射（已核对）

| 脚本里的编号 | 含义 | `tkitem.json` index | 名称 |
|---:|---|---:|---|
| 8172 | T48 产物 | **541** | 金羽 |
| 537 | T50 门槛 | **444** | 颠海神珠 |
| 8200 | 送信 | **546** | 给魏国的信 |
| 8201 | 送信 | **547** | 给吴国的信 |
| 8066 | 蒲良 | **183** | 泼风刀 |
| 420 | 金羽披风 | **324** | 金羽披风 |
| 541 | 隐藏戒指 | **448** | 隐藏戒指（`extra_flags=2`） |

**注意 541 的重号**：`index 541` 是「金羽」，`item_id 541` 是「隐藏戒指」。
此前的 bug053/t48 文档把两者混为一谈，现更正。

## 本次核对到的实时状态（检查点 `p351_state_audit`，slot 1）

```
slot_1.json  sha256 25be229380ac9facbf6d4334a5e6030aa425c3ff356e102090125de03ac1522b
sav.1        sha256 16bc015ad2ce292fe6e33378792469618849577fd42a520ae96d51e170eec4b1
```

| 项 | 值 |
|---|---|
| `flag331` | **10** |
| `flag146` | 6 |
| `flag1000` | 3 |
| 金羽（index 541 / item_id 8172） | **7** |
| 隐藏戒指（index 448） | 未装备于任何人，背包 0 |
| 给魏国的信（index 546） | 1 |
| `#1765` | enabled=true visible=true |
| `#1764` | enabled=true visible=true，cd=22 |
| `#1747` | enabled=true visible=true，cd=13 |
| `#1763` | **enabled=false** visible=false |
| `#1749` | enabled=true visible=true，**flags=1（不可交互）** |
| 队伍 HP | 天翔 322/841、许褚 781/918、黄忠 1/459、马良 1/332、周瑜 1/97、孙尚香 1/218 |
| 位置 | 大地图 scene 0 `(1259,2016)` |

## 对已有文档的更正

- `t48_golden_feather_done.md`：标题结论（金羽已有 7 个）**成立**；
  其中「`GetItem(420,1)` 的 420 需反查」已解决 —— item_id 420 = index 324 金羽披风。
- `bug054_dianhai_pearl_unobtainable.md`：结论**成立且更强**。
  537 = item_id = index 444「颠海神珠」，全库没有任何 `GetItem(537)`，
  商店/拾取表也没有 index 444，唯一来源是 warpc 134 的 `drop_item0=537`，
  而 warpc 134（五爪金龙）不在任何 wardata 战斗的 `enemy_ids` 里。
- `bug053_*`：卸下的确实是 index 448「隐藏戒指」，操作正确。

---

## 追加实测（2026-11-19 10:3x，检查点 `p357_party_full_hp`）

**存档 `items` 字典的键在两套编号间混用**，实测确认：

- 消耗品（药品）用 **item_id** 作键：`102`(续命丹) 71、`104`(九转续命丹) 24、
  `105/106`(培元丹类)、`230`(方天画戟) 等。
- 部分装备/剧情物用 **index** 作键：例如 `541` = **7**（即 金羽，index 541 / item_id 8172）。

因此核对库存时必须**两套都查**：
```python
count = items.get(item_id, items.get(index, 0))
```
只看一套会把「有 7 个金羽」误判成「没有金羽」，或把「71 个续命丹」看漏。

### 本次核对到的补给（`p357_party_full_hp` slot 2）

```
slot_2.json sha256 c5c2afbefc9ddc675278b0a1ebf7bf47b02186096fe177a4094b980237ee0d88
sav.2       sha256 56032f644cc801ffc4c4fe7e19923916f1dfb1bb15e4f0bb48ef6e99cbe47e0a
```

| 项 | 值 |
|---|---|
| 金钱 | 984560（买药前 1000000） |
| 续命丹（item_id 102，+90HP） | 71 |
| 九转续命丹（item_id 104，+220HP） | 24 |
| 金羽（index 541） | 7 |
| 全队 HP | 天翔 841/841、许褚 781/918、黄忠 459/459、马良 332/332、孙尚香 218/218 |
| 位置 | scene 46 南陽藥鋪 |

采购地点：**scene 46 南陽藥鋪**，店主实体 `#866`（type 200），
B 链 `56754432` = `TalkB(866,…) → BuyMenu(25,0,0)`。
`ShopUI.open(shop_id, category, extra)` 里 **category 0** 才决定货架
（`CATEGORY_TABS[0] = [0]`），所以 `BuyMenu(25,0,0)` 卖的是 `tkshop` 中
`area_id == 0` 的药品，包括续命丹 80 两、九转续命丹 320 两。
