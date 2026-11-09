# TKS 素材高清化重绘

> 📘 **权威规格见 [SPEC.md](SPEC.md)** —— 三套方案（人物/地图/UI）的最终参数、
> 失败记录与工程约定都整合在那里。本文件内容并入 SPEC.md，保留作过程记录。


本目录是**重绘产物**的独立存放区，不参与游戏工程构建，不改动 `game/` 下任何文件。

## 目录

```
redraw/
├── player/
│   ├── sr_x4/              # 路线1：AI 超分推理重绘（72 帧，4 倍）
│   │   ├── cha147_0000.png … cha147_0071.png
│   │   └── manifest.json        # 帧索引/方向/步序/HD 偏移
│   ├── photocraft_repaint/ # 路线3：PhotoCraft 引擎内重绘（72 帧，4 倍）
│   │   ├── cha147_0000.png … cha147_0071.png
│   │   ├── manifest.json
│   │   └── compare_8dirs.png    # 三路线对照图
│   ├── hybrid_hd/          # 路线4：混合（头部走路线3，身体走路线1）
│   │   ├── cha147_0000.png … cha147_0071.png
│   │   ├── manifest.json
│   │   └── compare_4routes.png  # 四路线同屏对照
│   ├── redesign/           # 路线2：参考原图重新设计（高细节柔和画风）
│   │   ├── 00_front_v1_1024.png
│   │   ├── 01_front_v2_1024.png
│   │   └── 01_front_v2_cutout.png
│   ├── compare_8dirs.png        # 原图 vs 超分
│   ├── compare_front.png
│   └── compare_walkcycle.png
├── tools/                  # 可复用流水线（不依赖项目代码）
│   ├── pipeline.py              # 超分批量
│   ├── photocraft_repaint.py    # PhotoCraft 重绘批量
│   ├── rrdbnet.py / rrbd_ext.py / sr2.py
└── _work/                  # 过程稿与对比图
```

## 数据来源（原版，非臆造）

玩家精灵链路已核实：

| 项 | 值 |
|---|---|
| 实体 | `tkmat.json` `index=0`（主角，`type=200`） |
| 精灵库 | `Cha.JVG` |
| 块号 | `raw[51] = 147` |
| 帧数 | 8 方向 × 9 帧 = 72 帧 |
| 帧文件 | `game/assets/jvg/Cha/b147/f0000…f0071.png` |
| 原始尺寸 | 约 24–47 × 102–116 px |

> 注：`raw[51]` 在 `MapEntity.gd:75` 被读作 `cha_block`。它与 `MapScene.gd:889` 里作为 `dir_mask` 使用的 `raw[51]` 并非同一字段——前者需按实体 `type` 分支解读，此处以实体 0 的实际渲染结果为准（8方向×9帧 = 72，且 `Cha/manifest.json` 块 147 恰为 72 帧，方向顺序与游戏内一致）。

## 路线 1：AI 超分推理重绘

- 引擎：Real-ESRGAN（RRDBNet）本地推理，Apple M4 Pro / MPS
- 权重：`4x-UltraSharp`（实测在 2D 精灵上比 `RealESRGAN_x4` 更锐、牛仔布纹与发丝更实）
- 关键修复：原图 `alpha=0` 处 RGB 为黑，直接送入网络会让剪影长出黑边。流水线先把透明区**边缘扩散填充**（不透明像素保持不动），推理后再用最近邻恢复二值 alpha，保证轮廓逐像素不变。

校验结果：72/72 帧尺寸精确 4 倍，alpha 剪影与原图最近邻 4 倍**逐像素一致**。

## 路线 3：PhotoCraft 引擎内重绘（基于原图内容）

全部由 `photocraft-cli` headless 执行，不使用任何生成模型：

1. 载入透明度通道选区 → 反选 → 背景填 `#646f65`（让滤镜有连续画面可画）
2. 放大到 **8x** 画布（`bicubic`）——先放大再处理，滤镜的小核才有像素可作用
3. `filter.noise.median` r=2 平滑插值阶梯 + `smartSharpen` 150/2.0 重建边缘
4. `levels` + `hueSaturation` 统一影调
5. 降到 4x（`bicubic`），再用源图 alpha 的最近邻放大重新盖回剪影

```bash
python3 redraw/tools/photocraft_repaint.py --src <png> --out <png>
```

**踩过的坑：**
- `filter.stylize.oilPaint` 会在白衬衫上抹出白色笔触、裤腿出现中性灰斑块 —— 已弃用，改 `median`。
- `--out` 一律压平图层（警告 `layers, masks and blend modes are not kept`），
  所以图层蒙版留不住，alpha 必须在外部重新合成。
- 直接用 `image.imageSize --resample nearest` 放大后跑滤镜，等于对硬边做平滑，出不来细节。

## 路线 2：参考原图重新设计

- 通道：WorkBuddy 图生图（`hunyuan-image-alpha-edit`）
- v1 问题（已修正于 v2）：手臂过粗、肌肉感过强、站姿与头身比偏离原图
- v2 修正：纤细体型、约 7 头身、V 领深色滚边、直筒牛仔裤褶皱、软调赛璐璐上色

## 复现

```bash
# 超分（示例：玩家块 147）
~/.local/craft-upscale/venv/bin/python redraw/tools/pipeline.py sprite \
  --lib Cha --block 147 --model 4x-UltraSharp.pth --out redraw/player/sr_x4
```

PhotoCraft 可用于后处理与质检：

```bash
/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli info <png>
/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli run <in.png> \
  --cmd filter.sharpen.smartSharpen --params '{"amount":45,"radius":1.0,"reduceNoise":12}' \
  --out <out.png>
```

## 待确认后继续

其余素材（其他角色/帧动画 `Ani`、城镇地图 `grp/sc`、菜单 UI `gxp`）在风格确认后再批量执行。


## 路线 4：混合（Hybrid HD）—— 针对「AI 超分把眼睛画坏」的修正

### 问题
41×110 的精灵里，**眼睛只有 2–3 像素宽**。要求 4 倍超分从这点信息里"推断"
瞳孔、高光、眼白，模型必然编造。实测**四个模型全部出错**：

| 模型 | 眼部表现 |
|---|---|
| 4x-UltraSharp | 眼睛变纯黑眼窝 + 硬白块，瞳孔消失 |
| RealESRGAN_x4 | 同上，且嘴被压成硬直黑线 |
| 4x_fatal_Anime | 眼内出现脏污涂抹 |
| UniversalUpscalerV2-Sharp | 最差：额头/脸颊长黑点，像"瞪眼" |

进一步验证：把 **2x 模型连跑两遍**（更温和的 4 倍）反而更糟 —— 嘴变成一颗牙。
说明这不是参数问题，是**像素信息量不足的结构性缺陷**。

### 解法
把画面按区域拆开，各用擅长的：

- **头部（上 32%）**：用路线 3 的 PhotoCraft 重绘。它只做重采样+锐化，
  不"推断"结构，所以瞳孔、眉形、唇形原样保留。
- **身体（下 68%）**：用路线 1 的 Real-ESRGAN。布料、牛仔纹理、鞋子的
  清晰度收益最大，且这些区域没有"画错就崩"的密集小结构。
- **接缝**：在源像素边界上做 6px 交叉淡入，避免出现横向硬线。

`0.32` 这个比例是实拍调出来的：0.28 时发梢仍被 AI 改写，0.40 时发丝锐度流失。

### 校验
72/72 帧尺寸精确 4 倍，alpha 与源图最近邻放大逐像素一致。

### 迭代 v1 → v5：为什么最终不是"调参数"

v1 的问题是**两种笔法拼接**：头部是 PhotoCraft 的重采样+锐化质感、带硬轮廓线，
身体是 GAN 的平滑渐变。交界处看得出来。

我先后试了四个方向，记录如下（避免以后重复走）：

| 尝试 | 做法 | 结果 |
|---|---|---|
| v2 双向靠拢 | 头部轻微柔化 + 身体轻微锐化 | 比值 2.19→1.54，但身体仍不一致 |
| v3 只锐化身体 | 搜索到目标比值 | **失败**：白衬衫出现灰褐色噪点和色斑 |
| v4 只柔化头部 | soften=1.0 达标 1.67 | 无噪点，但头发/脸部整体变糊 |
| **v5 统一笔法** | 把 AI 身体**也过一遍头部那套 PhotoCraft 链路** | **采用**：全身共用一种笔法 |

### 两个走过的弯路（重要）

1. **"头身对比度比值"这个指标不足以驱动修改。**
   原图本身各方向就在 1.21–2.31 之间浮动，强行统一到单一数值
   会把本来正常的帧改坏（v4 即如此）。真正的问题是风格**种类**不同，不是数值不同。

2. **v5 的正解不是"折中"，是"同一套处理"。**
   让两半都经过相同的重采样+锐化链路，质感自然一致；
   头部依然用它自己的忠实版本，所以眼睛/嘴的结构不会被 GAN 篡改。

### 关于"脸部黑像素"指标
我曾尝试用"头部近黑像素数"量化保真度，结果 PhotoCraft(+42%) 比 AI(+3.5%) 更差。
**这个指标无效**：PhotoCraft 的软边会把浅灰推成深色，被计成"黑"，而 AI 把整个
眼白涂黑反而计入的面积更小。**此类保真只能看图判断，不能用单一像素统计代替。**
