# TKS 素材高清化重绘 —— 正式规格书

> 状态：人物/动画、城镇地图、菜单 UI 三套方案均已定稿并验证通过（2026-11-09）。
> 本文件是权威规格；参数一律与 `redraw/tools/` 下的实现逐项核对过。
> 所有产物只写入 `redraw/`，**不修改 `game/` 下任何项目文件**。
>
> 🔀 **双方案并存**：本文件是「高清化（原版保真）」线；另有「梦幻西游 FWX 重设计」线
> 见 [fwx/README.md](fwx/README.md)。两条线的分工、覆盖度与风格切换前提见
> **[STYLE_SWITCH.md](STYLE_SWITCH.md)**。

---

## 0. 一句话总结

| 素材类型 | 核心风险 | 方案 |
|---|---|---|
| 人物 / 动画 | AI 会**编造五官**（眼睛只有 2–3 像素） | **V5 混合**：头用 PhotoCraft 忠实版，身体用 AI 但对齐笔法 |
| 城镇地图 | AI 会**过度平滑**手绘大图 | AI 4x 补边 + **回混 50% 原图高频**，出 2x |
| 菜单 UI | AI 会**弄断细字笔画** | **完全不用 AI**，只做重采样 + 轻度锐化 |

三者的差异不是参数不同，而是**素材性质不同**，必须区别对待。

---

## 1. 规格与工程约定

### 1.1 精灵（人物 / 动画）
- 源：`game/assets/jvg/<Lib>/b<block>/f####.png`，RGBA，alpha 为**二值**
- 输出：**4 倍**，`redraw/player/<方案>/cha<block>_####.png`
- **alpha 必须逐像素等于源图 alpha 的最近邻放大**（见 §2.4）

### 1.2 城镇地图
- 源：`game/assets/grp/sc/sc_###_WxH.png`，RGB，无 alpha
- 输出：**2 倍**（不是 4 倍）
- 依据：`MapScene.gd:266 _load_hd_background()` 从 `art/hd/{scene_id}.png|webp`
  读取，且 `background.scale = Vector2(0.5, 0.5)`
- 命名：`redraw/map_2x/sc_%03d_2x.png`

### 1.3 菜单 UI
- 源：`game/assets/gxp/*.png`，640×480 RGBA
- 输出：**2 倍**，`redraw/ui_2x/{原名}_2x.png`

---

## 2. 方案 A —— 人物 / 动画（V5 统一笔法混合）

### 2.1 为什么要混合
玩家精灵 41×110，`Cha.JVG` 块 147，8 方向 × 9 帧 = 72 帧。
**眼睛在原图里只有 2–3 像素宽**，要求 4 倍超分从这点信息推断瞳孔、高光、眼白，
模型必然编造。实测**四个模型全部出错**：

| 模型 | 眼部表现 |
|---|---|
| 4x-UltraSharp | 纯黑眼窝 + 硬白块，瞳孔消失 |
| RealESRGAN_x4 | 同上，且嘴被压成硬直黑线 |
| 4x_fatal_Anime | 眼内出现脏污涂抹 |
| UniversalUpscalerV2-Sharp | 最差：额头/脸颊长黑点 |

补充验证：**2x 模型连跑两遍**（更温和的 4 倍）反而更糟 —— 嘴变成一颗牙。
这是像素信息量不足的**结构性缺陷**，调参数救不回来。

### 2.2 V5 的做法（不是折中，是同一套处理）

```
头部（上 32%）  ← PhotoCraft repaint（忠实，只重采样+锐化，不推断结构）
身体（下 68%）  ← Real-ESRGAN 4x-UltraSharp 结果
                  ↓ 但要再过一遍与头部相同的 PhotoCraft 链路
                  使两半共用同一种重采样+锐化质感
接缝            ← 10px 交叉淡入
alpha           ← 源图 alpha 最近邻放大后盖回
```

**身体那道 PhotoCraft 链（关键）**：

| 步骤 | 命令 | 参数 |
|---|---|---|
| 1 | `image.imageSize` | resample = **bicubic** |
| 2 | `filter.noise.median` | radius = **1** |
| 3 | `filter.sharpen.smartSharpen` | amount **70**, radius **1.8**, reduceNoise **14** |
| 4 | `image.adjustments.levels` | inBlack **8**, gamma **1.02**, inWhite **248** |

**常量**：`HEAD_FRACTION = 0.32`，`FEATHER = 10`

### 2.3 失败的中间版本（不要再走）

| 版本 | 做法 | 结果 |
|---|---|---|
| v2 | 双向靠拢（头柔化+身锐化） | 比值改善，但身体质感仍不一致 |
| v3 | 只锐化身体去匹配比值 | **失败**：白衬衫出现灰褐噪点与色斑 |
| v4 | 只柔化头部至达标 | 无噪点，但头发和脸整体变糊 |
| **v5** | **身体也过同一套 PhotoCraft 链** | **采用** |

### 2.4 绝对不能违反的两条

1. **头身对比度比值不能当驱动指标。**
   原图自身各方向就在 **1.21–2.31** 浮动。强行统一到单一数值会把
   本来正常的帧改坏（v4 即如此）。问题在风格**种类**不同，不是数值不同。

2. **alpha 必须逐像素还原。**
   PhotoCraft 的 `--out` **一律压平图层**（警告 `layers, masks and blend modes
   are not kept`），图层蒙版留不住。必须在外部用
   `src_alpha.resize(4x, NEAREST)` 重新盖回，否则剪影会发虚外扩。

### 2.5 工具与产物
- 工具：`redraw/tools/hybrid_shared_brush.py`（V5 正式）
- 依赖：`redraw/tools/photocraft_repaint.py`（头部来源）、`pipeline.py`（身体来源）
- 产物：`redraw/player/hybrid_hd/` 72 帧 + `manifest.json`（含 `x_off_hd` / `y_off_hd`）
- 对照：`redraw/player/hybrid_hd/compare_4routes.png`

---

## 3. 方案 B —— 城镇地图（AI 补边 + 回混原图高频）

### 3.1 为什么不能只用 AI
地图是**手绘插画**（800×600），不是像素图，超分网络会**过度平滑**：

| 变体 | edge_std |
|---|---|
| 原图最近邻 4x | 5.05 |
| AI 4x 原生 | **2.64**（比原图还软） |

AI 的强项是补硬边，对大面积渐变笔触反而在抹平。

### 3.2 正式流程

| 步骤 | 操作 | 参数 |
|---|---|---|
| 1 | Real-ESRGAN **4x-UltraSharp** 推理 | 4x |
| 2 | Lanczos 降采样到 **2x** | factor = 2 |
| 3 | 原图 2x 后做 UnsharpMask 预增强 | r **1.2** / **120%** / t **1** |
| 4 | **blend 50%**（AI 与上一步） | `MIX = 0.50` |
| 5 | MedianFilter 去色噪 | size **3** |
| 6 | 终锐化 UnsharpMask | r **1.4** / **70%** / t **2** |

### 3.3 实测效果与代价

| 地图 | 原图 2x | 重绘后 | 提升 |
|---|---|---|---|
| 桃源鄉 sc_002 | 4.64 | **6.38** | +37% |
| 南華老仙住所 sc_003 | 2.79 | **3.89** | +39% |
| 英雄亭外 sc_006 | 4.66 | **6.19** | +33% |

代价控制：
- 平坦区高频噪声 2.88 → 3.04（几乎未变脏）
- 与原图亮度相关系数 **0.9974**（形体基本没动）

这正落在允许范围：**可以适当编造细节，但绝大部分形体不变**。

### 3.4 注意事项
- **大地图 `sc_000` 是 3500×3000**，2x 后 7000×6000（约 42MP），
  内存/显存需单独评估，不要并入常规批量。
- 地图有配套的 `_l1` / `_l2` 遮罩层，**不参与重绘**，保持原样。

### 3.5 工具与产物
- 工具：`redraw/tools/map_hd.py`
- 产物：`redraw/map_2x/` + `manifest.json`
- 对照：`redraw/map_2x/compare_maps.png`

---

## 4. 方案 C —— 菜单 UI（禁用 AI）

### 4.1 为什么禁用 AI
对 `TitleMenu.png` 实测，两类元素命运不同：

- **书法大标题**（三国群侠传）：AI 能保住笔锋结构，尚可接受
- **细笔画菜单文字**（新的旅程 / 继续游历 / 离开游戏）：
  AI 处理后**笔画断裂**，"的""旅""戏"尤其明显，并出现彩色条纹伪影

量化证据（小字区边缘锐度 std，越高越锐）：

| 方式 | 边缘锐度 |
|---|---|
| 原始 640×480 | 9.32 |
| **安全重采样 + unsharp** | **10.23** |
| AI 超分 2x | 8.51 |

**AI 让小字比原图还糊** —— GAN 把细笔画当噪声压掉了。
UI 文字对正确性零容忍，因此一律不走 AI。

### 4.2 正式流程

```
LANCZOS 2x → UnsharpMask(radius 1.6, percent 38, threshold 3)
```

既比原图锐（10.23 > 9.32），又完全不动字形。

### 4.3 工具与产物
- 工具：`redraw/tools/ui_hd.py`
- 产物：`redraw/ui_2x/*_2x.png`（20 张全量）
- 对照：`redraw/ui_2x/compare_ui_text.png`

### 4.4 边界规则
**UI 里如果存在纯装饰性面板（无文字），可以单独挑出来试 AI；
但只要含文字就必须走安全路径。**

---

## 5. 环境与工具链

### 5.1 已安装（ArtCraft 套件）
| 工具 | 版本 | 说明 |
|---|---|---|
| ArtCraft Launcher | 0.16.1 | 管理器 |
| **PhotoCraft** | 0.21.0 | 主力，含 `photocraft-cli` headless，993 条引擎命令 |
| VectorCraft | 0.22.0 | GUI |
| EffectCraft | 0.22.0 | GUI |
| FilmCraft | 0.18.0 | GUI |
| FigCraft | 0.16.0 | GUI |
| LightCraft | 0.19.0 | GUI |

> `craft.wiki` 是这些工具的**文档站**（Starlight/Astro 构建），不是在线绘图服务。
> PhotoCraft/VectorCraft 属传统图像与矢量管线，**不含 AI 超分**。

### 5.2 补充的推理引擎
- 环境：`~/.local/craft-upscale/venv`（torch 2.15，Apple M4 Pro / MPS）
- 权重：`4x-UltraSharp.pth`（首选）、`RealESRGAN_x4.pth`（备选，更软）
- 网络限制：github.com / huggingface.co **不通**；用 pypi 清华镜像 + hf-mirror.com

### 5.3 踩过的环境坑
- PhotoCraft 的 `filter.stylize.oilPaint` 会在白衬衫上留下白色笔触、
  裤腿出现中性灰斑块 —— **不要用**，改 `median`。
- 直接 `resample: nearest` 放大后跑滤镜 = 对硬边做平滑，出不来细节。
  必须先放大再处理。
- FLUX 生成模型需 5.8GB 空闲内存，本机（24GB，Docker 占 ~2.7GB）加载失败。

---

## 6. 目录结构

```
redraw/
├── SPEC.md                     # 本文件（权威规格）
├── README.md                   # 人物方案的迭代记录
├── README_map_ui.md            # 地图 / UI 试水结论
├── player/
│   ├── hybrid_hd/              # ★ 采用：V5 混合，72 帧
│   ├── sr_x4/                  # 路线1：纯 AI 超分（眼睛坏，留作对照）
│   ├── photocraft_repaint/     # 路线3：PhotoCraft 忠实重绘（V5 头部来源）
│   └── redesign/               # 路线2：AI 重新设计（仅样张）
├── map_2x/                     # ★ 地图 2x + manifest + 对照图
├── ui_2x/                      # ★ UI 2x（安全路径）
└── tools/
    ├── hybrid_shared_brush.py  # ★ V5 人物正式
    ├── map_hd.py               # ★ 地图正式
    ├── ui_hd.py                # ★ UI 正式
    ├── photocraft_repaint.py   # 路线3
    ├── pipeline.py             # 路线1 超分
    ├── rrdbnet.py / rrbd_ext.py / sr2.py   # 推理底座
    ├── hybrid_final.py / hybrid_balanced.py / hybrid_unify.py  # 中间尝试（已废弃）
```

---

## 7. 待办

- [ ] 地图批量：先跑 20 张验收一致性，再全量（共 206 张）
- [ ] 大地图 `sc_000`（3500×3000）单独的 2x 方案与内存评估
- [ ] UI 锐度是否再提一档（38% → 55%）待确认
- [ ] 其余角色 / 动画帧（`Ani` 库）按 V5 批量
