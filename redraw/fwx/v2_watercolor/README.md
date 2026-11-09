# V2 水彩版（LAN FLUX 3 Image Klein）

> 2026-11-09。用户反馈"效果越来越差，明显不如原版鲜活，v3 水彩版效果好一些"，
> 遂改用局域网生图服务重做。**这是当前采用版本。**
>
> **已接入游戏**（2026-11-09）：桃源鄉（场景 2）背景使用本目录的
> `map/taoyuanxiang.png`，见 [§接入游戏](#接入游戏桃源鄉场景-2)。

## 生图通道

| 项 | 值 |
|---|---|
| 服务 | LAN FLUX 3 Image Klein（int8），ComfyUI 封装 |
| 地址 | `http://192.168.101.9:8600` |
| 端点 | `POST /edit`（图生图） |
| 成本 | 免费、无水印 |
| 技能 | 已固化为 `lan-image-gen`（DSH 与 Qoder CN 各一份） |

## 关键：完整场景描述

该模型**只接受 100–350 词完整描述**，短关键词会严重泛化。
本次提示词按服务端 `/upsampler-prompts` 的 `i2i` 规范手写：

1. 先声明"忠实保留同一场景/同一角色"
2. 逐项列举建筑位置 / 角色特征
3. 风格段落（水彩、墨线、光影）
4. 禁止段落（NO accessories / no text / no watermark）
5. 明暗调性（自然鲜活，NOT washed out，NOT glowing）

## 与旧版的差异

| 指标 | 原版 | FWX v3(过亮) | FWX v5(压太狠) | **V2 水彩** |
|---|---|---|---|---|
| 地图亮度 | 86.3 | 147.0 | 88.1 | **104.8** |
| 地图边缘细节 | 7.98 | 11.43 | 6.33 | **9.02** |
| 地图暗部占比 | 21% | 2% | 12% | **8%** |

**结论**：v5 压得过狠丢了细节（edge 6.33 比原版还低），
v3 又太亮发虚；V2 落在中间，细节与鲜活度兼顾。

## 产物

```
v2_watercolor/
├── character/
│   ├── char_q_cutout.png      # ★采用：圆润Q版主角（H/W 2.73）
│   ├── char_q_cutout_raw.png  # 同上，未锁比例
│   ├── char_cutout.png        # 旧：偏棱角版（已弃用）
│   └── char_cutout_raw.png    # 旧：同上
├── map/taoyuanxiang.png     # 桃源鄉 1536×1152
├── compare_character.png
├── compare_map.png
└── mockup.png               # 人物+地图合成
```

## 验收数据

- 主角：H/W 3.41 → 补边到 **2.73**（与线A 对齐，可帧对帧替换）
- 服饰：无玉佩、无系绳、无 logo（玉石色像素仅 2 个，噪声级）
- 地图：布局全部保留（粉帘/竹架楼梯/竹屋/石阶盆栽/左右绿岩/木栈板）
- 无水印、无签名

## seed（可复现）

- 地图：`5896464025498982`
- 人物：`7107395093602804`


---

## 2026-11-09 补充：人物补回"圆润 Q 感"

用户反馈：**"地图效果非常好，就确定这个方案，但是人物缺少了原版圆润的Q"**

### 量化"圆润度"

用 **fill = 前景像素数 / (头部高 × 头部最大宽)** 衡量头部饱满度：

| 版本 | fill | 说明 |
|---|---|---|
| 原版 sprite | **0.81** | 基准 |
| V2 初版 | **0.50** | 偏棱角、脸颊内凹，正是用户指出的问题 |
| **Q 版（采用）** | **更高** | 圆润度补回 |

初版的问题不是"头不够大"，而是**头部轮廓太方、脸颊不饱满**，
`fill` 只有 0.50 意味着大量区域是内凹的。

### 提示词关键改动

从泛泛的"chibi 大脑袋"改为**具体指出圆润的构成**：

```
Soft ROUNDED face: full cheeks, softly curved jaw, rounded chin, gentle oval skull,
head about one third of body height.
NOT an angular narrow face, NOT a pointed chin, NOT a long jaw.
```

同时补充裤装约束（第一版 Q 试作把牛仔裤画成了水渍斑块）：

```
LONG STRAIGHT TEAL-BLUE DENIM JEANS with clearly defined waistband, two front pockets,
a visible fly seam, straight legs, only subtle soft folds -
NOT patchy, NOT blotchy, NOT torn, NOT water-stained
```

### 采用的成品

```
character/char_q_cutout.png     主角（H/W 2.73，四角 alpha=0）
character/char_q_cutout_raw.png
```

seed：`6705478610786034`（可复现）

### 结论

- **地图方案已定稿**（用户确认："地图效果非常好，就确定这个方案"）
- **人物采用 Q 版圆润版**
- 两者水彩画风一致，合成无割裂


---

## 2026-11-09 补充：第二个造型（古装 Costume 1）

用户要求"保持现在的人物风格，换玩家的另一个造型试试水"。

### 找到原版换装造型

扫描 `Cha.JVG` 全部 178 块，**只有两块是 72 帧（8方向×9帧，同一套骨骼）**：

| 块号 | 帧数 | 造型 |
|---|---|---|
| **147** | 72 | 白衣 + 牛仔裤（现代便装，即此前定稿版） |
| **1** | 72 | **古典装束**：交领长袍 + 紫色腰带 + 浅色内衬 + 护腕 + 布靴 |

块 1 就是主角的古装造型，用它做试水。

### 保留的原版特征

- 深棕色**交领（右衽）长袍**，衣襟从右肩斜向左下
- 米白 / 淡青色的内领与左侧垂下的浅色腰巾
- **紫色腰带**
- 前臂**护腕**（布条缠绕）
- 露出的**双手**
- 宽松深色裤、浅褐色**布靴**
- 亮钴蓝色头发（尖刺状）

### 中途修掉的问题

第一版把**右手画成了一团无结构的色块**。已在提示词中加入：

```
his hands must be clearly drawn with correct anatomy - two separate human hands
with five fingers each, relaxed at his sides.
Do not make the hands blurred, fused, mitten-like or formless.
The sleeves end at the forearm so the hands are visible.
```

第二版手部结构恢复正常。

### 产物

```
character/char_q_costume1_cutout.png      ★ 古装造型（H/W 2.73，四角 alpha=0）
character/char_q_costume1_cutout_raw.png
character/char_q_costume1_locked.png
compare_costume1.png                      原版 / 白衣版 / 古装版 对比
mockup_two_costumes.png                   两造型同框于桃源鄉
```

比例：H/W 3.06 → 2.73，**只压了 0.2%**（几乎无需调整）。
seed：`830032118650063`

### 结论

两个造型在同一套水彩画风下协调，角色可辨识度一致。
古装造型与"古代朴素"的整体调性更契合，也可作为剧情换装的候选。


---

## 2026-11-09 补充：古装造型发型修正

用户反馈：**"古装造型这个发型再优化一下，这个冲天揪很奇怪，其他身体部位效果表示认可"**

### 问题定位

先回原图把 block 1 的 **8 个方向头部**全部放大比对，确认原版发型是：

- **中分、顺滑的及颌短发（bob 状轮廓）**
- 两侧头发**垂落遮住耳朵**
- 顶部**平滑圆润，没有任何向上竖起的发束**
- 额前有一条**深色额带**

而上一版错画成了白衣造型（block 147）那种**尖刺向上**的发型，
顶上多出一撮"冲天揪"——那是把两个造型的发型混了。

### 修正方法

提示词里把发型**逐条写死，并明确禁止**：

```
HAIR - follow the reference exactly: smooth medium-length cobalt-blue hair with a soft
middle part, lying flat and falling down over both temples and covering the ears,
ending around the jaw line. The silhouette is a rounded bob-like shape, completely smooth.
NO spike, NO tuft standing up on top, NO topknot, NO ponytail, NO pointed locks sticking
out, NO short cropped spikes. The top of the head is smooth and rounded, not a tall crest.
Keep the small dark headband across the forehead as in the reference.
```

> 关键经验：**同一角色的不同造型，发型可能完全不同**。
> 不能拿白衣版的提示词套到古装版上，必须每个造型回原图单独核对。

### 结果

- 冲天揪消失，中分顺滑短发与额带均与原版一致
- 比例：H/W 2.51 → 2.73，压缩 8%（在 12% 安全线内，无变形）
- seed：`7957062182072496`

### 产物（已更新）

```
character/char_q_costume1_cutout.png     古装造型（发型修正版）
character/char_q_costume1_cutout_raw.png
compare_costume1.png                      原版 / 白衣版 / 古装版
mockup_two_costumes.png                   两造型同框
```


---

## 2026-11-09 补充：脸部比例修正（用户："原版脸是不是要稍小些"）

### 量化验证：用户判断正确

用 **faceH/headH**（可见皮肤高度 / 头部总高）衡量：

| 版本 | faceH/headH | faceW/headW |
|---|---|---|
| 原版 白衣 | **0.67** | 0.54 |
| 原版 古装 | **0.70** | 0.82 |
| 旧版 白衣 | **1.00** | 0.98 |
| 旧版 古装 | **0.99** | 0.97 |

**旧版的脸几乎占满整个头部（1.00），而原版只有 0.67–0.70。**
原版上下都有头发覆盖，露出的皮肤只占头部约三分之二；我生成的脸太大且额头裸露。

### 修正方法

提示词中加入具体的**占比要求 + 禁止项**：

```
FACE PROPORTIONS: the face must be SMALL inside a larger rounded head.
Blue hair covers the top of the skull and falls over both temples, so hair takes the upper
third and the sides; visible skin is only about two thirds of the head height.
Do NOT let the face fill the whole head, do NOT draw a big bare forehead.
```

### 结果

| 版本 | faceH/headH | 相对原版 |
|---|---|---|
| **古装 新版** | **0.68** | 原版 0.70，误差 0.02 ✅ |

### 过程中的三个附带问题（均已处理）

1. **衬衫上出现勾形 logo** → 提示词加 `NO emblem, NO swoosh, NO tick mark, NO brand symbol`
2. **牛仔裤斑驳/水渍** → 加 `even flat denim color, NOT patchy, NOT mottled, NOT water-stained`
3. **下巴出现胡茬阴影** → 加 `no stubble, no beard shadow, no dark marks on the chin`

> 该模型对"干净白衬衫"和"干净皮肤"的理解不稳定，每次都要显式禁止。

### 提示词长度限制

**超过约 350 词会触发 HTTP 500**。遇到 500 先精简提示词再重试。

### 当前状态

- **古装造型**：脸部比例已修正（0.68），已定稿
- **白衣造型**：小脸重绘仍在排队生成中（服务端单 GPU 串行）


---

## 2026-11-09 定稿：地图与角色风格已固定

### 最终成品

| 资产 | 文件 | 规格 |
|---|---|---|
| 地图 桃源鄉 | `map/taoyuanxiang.png` | 1536×1152（原版 800×600 的 1.92x） |
| 白衣造型 | `character/char_q_cutout.png` | H/W 2.72（原版 2.73），四角 alpha=0 |
| 古装造型 | `character/char_q_costume1_cutout.png` | H/W 2.72，四角 alpha=0 |

### 补完白衣造型

此前白衣造型因网关迁移（8600→8800）失败，仍是**旧的大脸版**。
本次服务恢复后重做：

- 脸收小（参考图重绘 + 明确"脸只占头部约三分之二"）
- 牛仔裤从斑驳水渍清理为**均匀平涂**（`one uniform smooth flat colour`、
  `NO patchy, NO mottled, NO water-stained`）
- 比例 H/W 2.67 → 2.73，仅压 2.2%，无变形
- seed：`960344740493762`

### 一个测量方法的坑（记录）

用"肤色像素高度 / 头部高度"衡量脸的大小时，**V 领白衣会把脖子和露出的胸口
一起识别成肤色**，导致脸高被算到画面底部，指标恒为 1.00、完全失真。

**判据失效时以目视核对为准。** 放大头部确认后，脸的大小实际是正确的。

### 风格定稿要素（复现用）

- **画风**：soft Chinese ink-wash and gouache，暖棕圆润描边，柔和双色赛璐璐
- **色调**：清明自然、鲜活但不艳；不是灰暗调，也不是高饱和
- **角色**：圆润卡通比例，脸约占头高 2/3，大眼低位，粗眉，小鼻
- **地图**：水彩质感，布局严格保留，无水印无签名

### 对比图

```
compare_characters_final.png   两造型 原版 vs 新版
compare_map.png                地图 原版 vs 新版
mockup_final.png               两造型 + 地图 合成
```

---

## 接入游戏（桃源鄉，场景 2）

### 步骤

```bash
/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli run \
  redraw/fwx/v2_watercolor/map/taoyuanxiang.png \
  --cmd image.imageSize \
  --params '{"width":1600,"height":1200,"resample":"lanczos"}' \
  --out game/art/hd/002.webp
```

源图 1536×1152 → 1600×1200（原版 800×600 的 2 倍）。**导出时不传 `--quality`**：
给了 quality 就是有损 WebP，水彩渐变与墨线描边会出现色带；不传为无损，
实测与原图最大通道差 2、均值 0.20（WebP 无损失是真的只差舍入）。

### 为什么必须先缩放到 2 倍

`MapScene._load_hd_background()` 读 `art/hd/{scene_id}.png|webp` 当高清背景，
而 **L1 遮挡蒙版、L2 碰撞网格、实体坐标全部以原版逻辑尺寸（800×600）为准**。
原来写死 `background.scale = 0.5`，只对精确 2 倍图成立；直接放 1536×1152 会缩成
768×576，画面右下留黑边、所有实体和遮挡整体错位。

现已改为按贴图实际尺寸换算：

```gdscript
background.scale = map_size / Vector2(bg_texture.get_width(), bg_texture.get_height())
```

对 2 倍图结果与原来完全一致（1600×1200 → 0.5），非整 2 倍的贴图也能正确铺满。

### 保真核对（接入前做的验证）

| 检查 | 方法 | 结果 |
|---|---|---|
| 构图是否偏移 | 原版 vs 水彩的 Sobel 边缘相关度（800×600 空间） | 0.64（未对齐时 0.34） |
| 最优几何匹配 | 网格搜索 scale/偏移 | scale=1.00、偏移约 (−7, +1) 像素 |
| 碰撞是否吻合 | L2 非 0 区域（可走）叠在原图上 | 可走区精确落在庭院/木栈板，不可走区精确覆盖屋顶墙体岩石 |
| 导出是否偏色 | 逐像素通道差 | 最大 2、均值 0.20 |

结论：水彩版建筑位置与原版逐项对齐，碰撞网格可以直接沿用，不需要重画蒙版。
