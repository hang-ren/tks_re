# TKS 美术客户端 `tks_art.py`

单文件、零第三方依赖（只用标准库 + numpy + Pillow）。

```
redraw/tools/tks_art.py
```

## 为什么固化成一个文件

本项目的美术流程经过多轮试错才稳定下来，有效做法散落在若干临时脚本里。
本文件把**验证过的那部分**收敛为唯一入口，参数集中在文件顶部的 `STYLE` 字典，
改风格只需要改一处。

---

## 快速开始

```bash
C="python3 redraw/tools/tks_art.py"

$C health                     # 网关状态（image / tts 是否 up）
$C unload                     # 释放显存

# 生图
$C gen  "<完整英文描述>" out.png 1024 1024
$C edit "<编辑指令>" 参考图.png out.png

# 语音
$C tts  "你好" out.wav Vivian Chinese

# 后处理
$C cutout  white.png char_cutout.png      # 白底抠图（四角 alpha=0）
$C lock    raw.png locked.png --target 2.73  # 比例锁定
$C match   drawn.png ref.png fixed.png    # 转成原版色调
$C check   image.png                      # 检查亮度/饱和度是否合规

# 地图
$C map 17 /tmp/out --objects "a stone lion, a doorway, a tiled floor"
```

Python 内使用：

```python
import sys; sys.path.insert(0, 'redraw/tools')
import tks_art as T

T.edit(prompt, ['ref.png'], 'out.png')
img, seed = T.redraw_map(17, '/tmp/out')          # 已含色调校正
T.color_match_to(Image.open('a.png'), Image.open('b.png')).save('c.png')
ok, info = T.style_check('out.png')               # 判断是否落在定稿区间
```

---

## 风格参数（`STYLE` 字典）

```python
STYLE = dict(
    lum_target=(90, 145),   # 平均亮度区间，超出判为过曝或过暗
    sat_character=0.39,     # 角色参考饱和度
    aspect_character=2.73,  # 角色 H/W，必须对齐原版精灵
    max_squeeze=0.12,       # 非等比压缩上限，超过改为补白边
)
```

这些数值来自实际验收：亮度 147 被判"过曝"，88 被判"不如原版鲜活"，
压缩 25.5% 导致形体失真。**改之前先想清楚。**

---

## 核心能力与对应坑

### `hist_match` / `color_match_to`
逐通道直方图匹配，把重绘结果校回参考图的色调分布。

必要性：模型默认会偏暖偏亮。实测重绘后 RGB 均值 `(119,99,75)`，
原版为 `(108,88,63)`，肉眼可见偏色。校正后几乎完全吻合。

注意：**大数组统计一律用 `float64`**。用 float32 处理 4200 万像素时
均值会算错（154.9 被算成 102.3），曾误判为"文件损坏"。

### `cutout_white`
白底抠图。

必须用 **`abs(rgb-255).max(axis=2)`（最大通道偏差）**，不能用 `sum`——
求和会让角落残留半透明（alpha 92/220），合成到场景上出现白边。
判据是**四角 alpha 必须为 0**，函数会返回该值。

### `lock_aspect`
比例锁定。

- 偏窄（H/W 大于目标）→ **补白边**，绝不拉伸（拉伸会把脸拉宽）
- 偏宽 → 压缩，但**超过 12% 就不做**，改为按上限处理
  实际教训：压 25.5% 会让脖子变长、肩膀塌陷

### `redraw_map`
单张地图重绘 + 色调校正。

提示词分三段：
1. **构图锁定** — `every object at exactly the same position and size`、
   `Do not rescale, zoom, crop or move anything`、
   `keep surrounding empty background exactly the same shape and extent`
2. **物件级点名**（可选 `objects` 参数）—
   只说"保持原样"无效。必须写
   `a wooden stepladder with clearly separated horizontal rungs`、
   `a blue mat with pale border and stitching`
3. **材质禁令** — `do not change wood into stone`、`do not turn a ladder into a ramp`、
   `Do not add tile joints or dirt patches to surfaces that are plain`

第三类是最容易翻车的：曾把**素色地面画成带污渍的石板砖**。

---

## 不包含的部分

本文件只管生成与后处理，不含：
- 序列帧动画（走网关 `/sprite/animate`，见 `lan-image-gen` skill）
- 线 A 的保真高清化（Real-ESRGAN 那套，见 `SPEC.md`）
- 拼图/批量调度（如需批量，参考 `map_hd/README.md` 里的断点续跑脚本思路）

---

## 网关地址

`http://192.168.101.9:8800`，可用环境变量覆盖：

```bash
export LAN_GW_BASE=http://192.168.101.9:8800
export GATEWAY_TOKEN=            # 服务端启用认证时填
export TKS_PROJ=/path/to/sanguo  # 工程根目录，默认当前项目的绝对路径
```

> 旧端口 `8600`（图像）/ `8700`（语音）已关闭，`8650`（sprite）与 `8188`（ComfyUI）
> 不对外监听，直连必失败。
