# 城镇/室内地图重绘（V2 水彩）

## 状态：已完成

覆盖原版 **204 张**地图（排除大地圖 scene 0、桃源鄉 scene 2）。

| 指标 | 值 |
|---|---|
| 完成 | **204 / 204** |
| 失败 | **0** |
| 平均耗时 | 79 秒/张（合计约 4.5 小时）|
| 磁盘占用 | 507.9 MB |
| 尺寸校验 | 204/204 全部等于原版 2 倍 |
| 色调偏差 | 与原版平均亮度差 0.42（最大 2.44）|

每个文件的 seed 记录在 `_summary.json`，可复现。

## 规格
- 输出 = 原版 **2 倍**尺寸（工程约定：`art/hd/{scene_id}` 运行时 `scale 0.5`）
- 命名：`{scene_id:03d}_{场景名}.png`
- 例：800×600 → 1600×1200；1312×1716 → 2624×3432

## 管线
`redraw/tools/map_redraw.py`

1. `/edit` 用原图作参考重绘（目标 2x）
2. **逐通道直方图匹配**把色调校回原版分布（防止偏暖/偏亮）
3. 落盘

日志：`_batch_log.jsonl`（每张一行：scene / file / seed / size / 耗时 / ok）



## 抽检与返工记录（2026-11-11）

十张分层随机抽样（覆盖 6 种尺寸，含竖图 640×800、1200×800 与 1312×1716），
其中 **5 张发现缺陷并已返工**。

### 发现的缺陷类型与修法

| 场景 | 缺陷 | 修法 |
|---|---|---|
| 136 下邳民房 | 素色浅灰地面被画成**带污渍的石板砖** | 显式声明材质并逐项否定：`PLAIN SMOOTH LIGHT GREY floor… NOT stone tiles, NOT paving slabs, NO tile joints, NO grout lines, NO cracks, NO dirt patches` |
| 054 長沙酒樓 | 房间**膨胀**，两侧黑边被填充 | 量化黑边占比并写死：`roughly a third of the frame… is empty black. You MUST keep that black area exactly the same size and shape` |
| 208 / 210 大草原 | **地平线抬高**，天空变大 | 量化比例：`the mountain ridge and sky occupy only a thin band, upper 8 to 10 percent`；`Do not raise the horizon, do not enlarge the sky` |
| 201 過五關 | 黄土高原被染**偏绿** | 声明地域色调：`warm ochre-yellow loess… Do NOT shift the terrain toward green` |

### 通用结论

1. **"保持原样"这类笼统约束无效**，必须给出**可量化的比例**：
   "黑边占三分之一"、"天空只占上边缘 8–10%"、"房间占画面同样比例"。
2. **材质是最容易出错的一类**：木→石、布→砖、素面→纹理。
   必须同时写"是什么"+"不是什么"。
3. **地平线/构图漂移是系统性问题**，不是偶发。抽样 10 张里 3 张有构图变化。

### 当前状态

204 张全部为 2x 尺寸；本次抽检的 5 处缺陷已修复。
剩余未抽查的 194 张中可能仍有同类问题，如有需求可继续分批抽检。

## 提示词要点（决定成败）

必须显式约束的三类信息：

1. **构图锁定**
   `every object at exactly the same position and size` /
   `Do not rescale, zoom, crop or move anything` /
   `keep surrounding empty background (black void) exactly the same shape and extent`

2. **物件级点名**（本次实测最有效）
   不要只说"保持原样"，要逐项写：
   `a wooden stepladder with clearly separated horizontal rungs`、
   `a blue mat with pale border and stitching`、`two round brown ceramic pots`
   —— 否则模型会把木梯画成斜坡、把蓝垫画成瓷砖

3. **材质禁令**
   `do NOT turn wood into stone` / `do NOT change cloth into tile` /
   `do NOT turn a ladder into a ramp` / `no add or remove furniture`

## 已知的失败模式

| 现象 | 原因 | 对策 |
|---|---|---|
| 房间整体缩小、黑边变多 | 模型重新排版 | 加"same extent"约束 + 物件点名 |
| 木梯变成斜坡/木板 | 只写"ladder"不够 | 明确 `with clearly separated horizontal rungs` |
| 木地板变石板 | 材质未锁定 | 写 `do NOT turn wood into stone` |
| 色调偏暖偏亮 | 模型默认加饱和 | 直方图匹配到原版分布 |

## 与 Qoder 版本的差异

Qoder 生成的一批实际是**模糊放大 + 锐化**：
- 细节没有增加，线条反而更糊
- 部分图把原版黑边一并放大
- detail 指标（edge）虚高但属于假边缘

本管线是真正的**重绘**：石狮有毛卷、瓦片有层次、木纹有年轮、织物有褶皱。
