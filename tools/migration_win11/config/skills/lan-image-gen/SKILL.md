---
name: lan-image-gen
cluster: game-dev
description: "局域网统一 API 网关（192.168.101.9:8800）的调用方法：FLUX 3 Image Klein 文生图/图生图 + Qwen3-TTS 语音合成 + 一键生成精灵序列帧（sprite-api）+ 8900 feedback-api 反馈改进。用于 AI 图片生成、图生图风格重绘、素材高清化、游戏配音、角色帧动画。包含必须遵守的完整描述规则、音色语言清单、尺寸限制、序列帧参数、客户端脚本、错误码与实战踩坑。Keywords: image generation, flux, comfyui, tts, text to speech, qwen3-tts, sprite, sprite sheet, frame animation, feedback, lan api, 图生图, 文生图, 语音合成, 配音, 素材重绘, 序列帧, 帧动画, 精灵图."
license: MIT
compatibility: 需与本服务同网段（192.168.101.x）。客户端仅用 Python 标准库，无第三方依赖。
metadata:
  author: tianzuoxin
  version: "2.1"
  type: utility
  mode: assistive
  domain: art-and-assets
---

# 局域网统一 API 网关（生图 + 语音 + 序列帧 + 反馈）

## 何时使用

- 需要**高质量 AI 生图或图生图**（风格重绘、素材高清化补细节、局部编辑）
- 需要 **1–10 张多参考图合成**
- 需要**语音合成 / 游戏配音**（9 音色、11 语言、情绪指令）
- 需要**一键生成角色序列帧**（idle / walk / attack / hit / death，自动抠像、对齐、导出图集与元数据）
- 需要把序列帧/生图问题**反馈给服务端 agent 改进工具**（8900 feedback-api，可多轮协商）
- 需要绕开第三方服务的积分与**水印**（WorkBuddy 每张 5.77 积分且打水印）

不要使用时：只需传统图像处理（缩放/锐化/调色）时，直接用 PhotoCraft 或 PIL 更快。

## 服务信息

| 项 | 值 |
|---|---|
| 地址 | `http://192.168.101.9:8800` |
| 引擎 | 图像：FLUX 3 Image Klein int8（ComfyUI）<br>语音：Qwen3-TTS-12Hz-1.7B-CustomVoice |
| 后端 | ComfyUI `127.0.0.1:8188`、图像 API `127.0.0.1:8600`、语音 API `127.0.0.1:8700`、精灵 API `127.0.0.1:8650` |
| 反馈服务 | feedback-api `http://192.168.101.9:8900`（独立进程，与 GPU 栈互不影响） |
| 对外暴露 | **只暴露 8800 与 8900**。8600 / 8650 / 8700 / 8188 **不对外监听**，直连必失败 |
| 硬件 | RTX 3060 Ti 8GB + i7-11700 + 32GB |
| 认证 | 默认无。若设 `GATEWAY_TOKEN`，POST 需 `Authorization: Bearer <token>`（GET 始终免认证） |
| 请求体上限 | 128 MB |
| 单请求上限 | 图像 700 s，语音 1000 s（超时 504） |

> ⚠️ **2026-11 起端口变更**：旧的 `8600`（图像）与 `8700`（语音）已关闭，
> 统一走 `8800`。若代码里还写着 8600，会得到连接超时。

## 端点总览

```
POST /generate          # 文生图        POST /tts       # 语音合成
POST /edit              # 图生图        POST /unload    # 释放显存
POST /sprite/animate    # 提交精灵任务（202 + job_id，异步）
GET  /sprite/jobs/{id}  # 任务状态/进度/结果
GET  /sprite/jobs       # 最近 20 个任务
GET  /sprite/actions    # 内置动作、帧数、fps、画布
GET  /health            # 两端状态      GET  /speakers  # 音色与语言清单
GET  /                  # 自描述文档    GET  /upsampler-prompts  # 官方扩写 prompt
```

---

## 一、生图

### 1.1 最重要的规则：必须扩写

**图像模型只接受 100–350 词的完整场景描述。短提示（关键词堆砌）会严重泛化，画面失控。**

扩写 system prompt 直接取用 `GET /upsampler-prompts`：

| 键 | 用途 |
|---|---|
| `t2i` | 文生图扩写 |
| `i2i` | 图生图 / 编辑扩写 |
| `t2i_bbox` / `i2i_bbox` | 需要精确布局（边界框）时 |

### 1.2 参数

**`POST /generate`**

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `prompt` | string | 是 | — | 完整场景描述（100–350 词） |
| `width` / `height` | int | 否 | 1024 | 256–2048，向下取整 16 倍数，乘积 >210 万像素会等比压缩 |
| `seed` | int | 否 | -1 | -1 随机；≥0 可复现 |
| `steps` | int | 否 | 15 | 1–50，蒸馏模型 15 步最佳 |

**`POST /edit`**

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `prompt` | string | 是 | 编辑指令，用 `the first image` / `the second image` 指代参考图 |
| `images` | string[] | 是 | base64 图片 **1–10 张** |
| `width` / `height` | int | 否 | 默认沿用第一张图尺寸 |
| `seed` / `steps` | | 否 | steps 默认 16 |

响应统一：`{images:[base64 png], seed, width, height}`。**seed 必须记录**，用于复现。

### 1.3 图为全图重绘

`/edit` 是**生成一张新图**，不是局部修补。构图保留程度完全取决于提示词约束。
对文字/logo 要逐字写出，否则会被改掉。

---

## 二、语音合成

### 2.1 参数

**`POST /tts`**

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `text` | string \| string[] | 是 | — | 单条或数组（≤16 条），空串被拒（400） |
| `speaker` | string \| string[] | 否 | `Vivian` | 预置音色，见 2.2 |
| `language` | string \| string[] | 否 | `Auto` | 见 2.3 |
| `instruct` | string \| string[] | 否 | `""` | 自然语言风格/情绪指令 |
| `max_new_tokens` | int | 否 | 2048 | 256–8192，超长文本调高 |

**数组展开规则**：`speaker` / `language` / `instruct` 可传单值（应用到全部）或与 `text` 等长的数组（逐条对应）。长度不一致时按单值处理。

### 2.2 响应

```json
{
  "audios": ["UklGRiQAAABXQVZFZm10IBAAAA..."],
  "sample_rate": 24000,
  "durations": [2.72],
  "format": "wav",
  "elapsed": 8.0,
  "speakers": ["Vivian"],
  "languages": ["Chinese"]
}
```

音频为 **WAV / PCM 16-bit / 单声道 / 24 kHz**。
`speakers` / `languages` 回显实际生效值，**用来确认数组展开是否符合预期**。

### 2.3 预置音色（9 个）

| speaker | 描述 | 母语 |
|---|---|---|
| `Vivian` | 明亮、略带锐度的年轻女声 | 中文 |
| `Serena` | 温暖、柔和的年轻女声 | 中文 |
| `Uncle_Fu` | 低沉醇厚的成熟男声 | 中文 |
| `Dylan` | 年轻北京口音男声，清晰自然 | 中文（北京话） |
| `Eric` | 活泼成都口音男声，略带沙哑亮度 | 中文（四川话） |
| `Ryan` | 节奏感强的活力男声 | 英文 |
| `Aiden` | 阳光美国男声，中频清晰 | 英文 |
| `Ono_Anna` | 俏皮轻盈的日本女声 | 日语 |
| `Sohee` | 温暖、情绪丰富的韩国女声 | 韩语 |

**用音色的母语合成质量最好**；跨语言可用但口音可能不自然。

### 2.4 支持语言（11 种）

`Auto`、`Chinese`、`English`、`Japanese`、`Korean`、`German`、`French`、`Russian`、`Portuguese`、`Spanish`、`Italian`

已知语言时**显式传入**，比 `Auto` 更稳定。

### 2.5 instruct 用法

- 中英文均可：`用特别愤怒的语气说`、`用温柔轻声的语气说`、`Speak slowly with a warm tone`
- 越具体越稳定：语速、情绪、音量、口音、角色气质
- **情绪不要写进 `text`**，否则会被念出来

### 2.6 实测耗时

中文短句（约 3 s 音频）约 **8–13 s**；英文长句（约 7 s）约 25–30 s；
模型冷加载或跨引擎切换另加 5–10 s。

---

## 三、客户端脚本

`client.py` 放在本 skill 目录，仅依赖标准库（urllib + socket）。
Qoder 侧路径 `~/.qoder-cn/skills/lan-image-gen/`，`.dsh` 侧有一份镜像。

可用环境变量覆盖默认值：`LAN_GW_BASE`、`GATEWAY_TOKEN`、`FEEDBACK_BASE`、`FEEDBACK_TOKEN`。

```bash
CLIENT=~/.qoder-cn/skills/lan-image-gen/client.py

# 健康检查 / 音色 / 释放显存
python3 $CLIENT health
python3 $CLIENT speakers
python3 $CLIENT unload

# 文生图 / 图生图
python3 $CLIENT gen "<完整英文描述>" out.png 1024 1024
python3 $CLIENT edit "<指令>" a.png,b.png out.png

# 语音
python3 $CLIENT tts "你好，测试。" out.wav Vivian Chinese

# 序列帧：动作预设 / 自定义姿势 / 查询
python3 $CLIENT sprite ref.png out_dir walk 64,128
python3 $CLIENT sprite-custom ref.png out_dir poses.json 128
python3 $CLIENT sprite-actions
python3 $CLIENT sprite-jobs
python3 $CLIENT sprite-job <job_id>

# 反馈改进（自动开一轮 agent，流式输出，结束时打印结果）
python3 $CLIENT feedback "<问题 + 期望>" sprite
```

```python
import sys
sys.path.insert(0, '/Users/tianzuoxin/.qoder-cn/skills/lan-image-gen')
from client import (generate, edit, tts, health, speakers, unload,
                    sprite_animate, sprite_actions, sprite_job,
                    save_sprite_result, feedback)

generate(prompt, 'out.png', width=1024, height=1024)     # -> (path, seed, (w,h))
edit(prompt, ['ref.png'], 'out.png')
tts('你好', 'out.wav', speaker='Vivian', language='Chinese')  # -> (path, durations, sr)
tts(['第一句', '第二句'], 'outdir/', speaker=['Vivian','Serena'], language='Chinese')

# 一键序列帧：提交 -> 轮询 -> 落盘（frames/<size>/, sheets/, meta/, job.json）
r = sprite_animate('ref.png', 'out/', action='walk', sizes=[64, 128])
# 自定义姿势（1-24 条，英文姿势描述）
r = sprite_animate('ref.png', 'out/', poses=[{'name': 'run_1', 'pose': '...'}])

# 反馈：target = image / edit / sprite / tts / gateway / other
r = feedback('walk 第 4 帧抬腿时角色变矮，期望髋部高度一致', target='sprite',
             followups=['只在 size=128 下检查过', '请用 seed 20261110 复现'])
print(r['session_id'], r['result'])
```

---

## 四、错误码（已实测）

| 码 | 触发条件 | 处理 |
|---|---|---|
| `400` | prompt/text 为空；images 不在 1–10；base64 非法；未知 speaker；精灵缺 ref_image / poses 超 24 条 / 未知 action | 修请求体 |
| `401` | 启用 token 未携带或错误 | 加 `Authorization: Bearer` |
| `404` | 精灵 `job_id` 不存在或已被清理（只保留最近 20 个） | `GET /sprite/jobs` 查有效 id |
| `500` | 引擎推理异常；生成完成但无输出 | 重试一次 |
| `503` | 对应引擎不可达（`/health` 里有 `up:false`） | 检查后端进程与端口 |
| `504` | 超网关时限（图像 700 s / 语音 1000 s） | 降尺寸/步数/文本长度 |

精灵任务的执行失败**不体现在 HTTP 状态码**上：提交仍返回 `202`，失败信息在
`GET /sprite/jobs/{id}` 的 `error` 字段（`status="error"`）。

实测确认：空 text→400、未知 speaker→400、images 为空→400、无 prompt→400、
`/unload`→`{"unloaded":{"image":200,"tts":200}}`。

---

## 五、性能与调度

| 任务 | 实测耗时 |
|---|---|
| 文生图 768² | 约 21–24 s |
| 文生图 1024² | 约 30–40 s |
| 单参考图编辑 | 约 42–70 s |
| 双参考图编辑 | 约 70–100 s |
| 语音 ~3 s 音频 | 约 8–13 s |
| 语音 ~7 s 音频 | 约 25–30 s |
| 跨引擎切换附加 | +5–10 s |
| 相同参数重复生图 | 约 1 s（ComfyUI 缓存） |
| 精灵单帧（448×1152） | 约 45–90 s（实测中位 ~60 s） |
| idle 4 帧（含一致性重跑） | 约 4 min |
| walk 6 帧 / attack 5 帧 / death 5 帧 | 约 6 min / 6 min / 7 min |

**调度要点**：

- 全部 GPU 任务在网关内**串行排队**，先到先服务（精灵任务也走同一队列，整组 4–8 分钟）
- 图像与语音**不能同时驻留**（8GB 卡），引擎切换自动进行，各需 5–10 s
- **批量做同类任务更高效**：先集中生图，再集中语音，避免来回切换
- 客户端超时建议：图像 ≥180 s、语音 ≥300 s，重试 1–2 次

---

## 六、连不上时的排查

```bash
curl -s --max-time 30 http://192.168.101.9:8800/health   # 先看网关
nc -z -w 3 192.168.101.9 8800                            # 再看端口
ping 192.168.101.9                                        # 最后看网络
```

判读：

- `8800` 连不上但 `8600/8700` 也不行 → **网关没起**，或你还在用旧端口
- `/health` 返回 `ok:false` 且 `image.up` 或 `tts.up` 为 false → **后端引擎宕机**
- 首次请求很慢（>60 s）→ 模型正在加载，把超时加到 120 s 以上
- `curl` 报 `code 7` / 连接被拒 → 服务没起，不是网络问题

---

## 七、提示词实战经验

### 7.1 结构（五段式）

1. **画面类型与风格**（照片/插画/游戏立绘 + 具体流派）
2. **主体逐项描述**（发型颜色、眉眼、服装每件、鞋、姿态、朝向）
3. **风格段落**（水彩、墨线、光影、调性）
4. **禁止段落**（见下）
5. **背景与构图**（白底、全身、竖直画幅）

### 7.2 禁止项必须逐条写死

AI 会自作主张加"看起来合理"的装饰。只写"简洁"没有用：

```
NO accessories: no pendant, no jade, no tassel, no cord, no jewelry, no pouch, no weapon.
ABSOLUTELY NO logo, no print, no letters, no emblem, no swoosh, no tick mark.
NO stubble, no beard shadow, no dark marks on the chin.
Jeans: NOT patchy, NOT blotchy, NOT mottled, NOT water-stained.
```

**出图后必须回查**是否新增了原图没有的元素。

### 7.3 比例要写具体数值关系

泛泛说"大脑袋/chibi"无效，要写清构成：

```
the face must be SMALL inside a larger rounded head.
Hair covers the top of the skull and falls over both temples, so visible skin is only
about two thirds of the head height. Do NOT draw a big bare forehead.
```

### 7.4 同一角色不同造型，发型可能完全不同

**不要把一个造型的提示词套到另一个造型上**，每个造型都要回原图单独核对。
（实测：某角色白衣版是尖刺竖发，古装版是中分顺滑短发。）

### 7.5 关于 HTTP 500（此前结论已更正）

**500 与提示词长度无关。** 我曾在本文档写下"超过约 350 词会触发 500"，
后经复测证伪：两个真实失败请求分别只有 233 / 297 词，
而压力测试中 **805 词仍然成功**。

500 通常意味着**引擎侧异常**：工作流校验失败、显存不足、
后端迁移期不匹配、超时被误包装等。

处理顺序：
1. `GET /health` 看 `image.up` / `tts.up`
2. 等待 30–60 s 重试一次（可能是引擎重载）
3. 仍失败则附**完整请求体 + 时间戳 + health 快照**报服务端

超时建议：图像 ≥180 s，语音 ≥300 s。

---

## 八、后处理踩坑（实测）

- **alpha 归一化 bug**：把 0–255 的 alpha 也除以 255、再乘 255 输出，会得到**全透明图**。
  alpha 始终保持原始 0–255，不参与归一化。
- **白底抠图**：用 `abs(rgb-255).max(axis=2)`（最大通道偏差），不要用求和；
  阈值 `clip((d-6)/26,0,1)`，再 `MedianFilter(3)` 清理。判据：**四角 alpha 必须为 0**。
- **压暗必须补偿饱和度**，否则青蓝等中间色会褪成灰绿。
- **RGBA 合成**用 `paste(im, pos, im)` 保留 alpha；
  直接 `convert('RGB')` 会把透明区当黑色（白衬衫显示成黑衬衫）。
- **非等比压缩超过约 15% 会明显变形**。偏窄时补白边，不要拉伸。

---

## 九、与其他生图通道的取舍

| 通道 | 成本 | 水印 | 画质 | 建议 |
|---|---|---|---|---|
| **本网关** | 免费 | 无 | 最好 | **首选**（生图 + 语音 + 序列帧一体） |
| 本机 MLX FLUX `127.0.0.1:11234` | 免费 | 无 | 中等 | 快速试稿 |
| WorkBuddy | 5.77 积分/张 | 有 | 中等 | 不推荐 |

本机 MLX-Serve 另有 `mlx-community/Qwen3-TTS-12Hz-1.7B-Base-bf16`，
可离线合成语音，作为网关不可用时的备份。

---

## 十、精灵动画 / 一键生成序列帧（sprite-api，2026-11-10 新增）

网关第 13 章。**异步任务**：一组帧 = 每帧一次 `/edit`（45–90 s），整组 4–8 分钟，
超过单请求 600 s 上限，所以走「提交 → 轮询」。后端 `sprite-api` 仅监听
`127.0.0.1:8650`，局域网只能经 8800。

### 10.1 提交 `POST /sprite/animate` → `202`

| 字段 | 类型 | 必填 | 默认 | 说明 |
|---|---|---|---|---|
| `ref_image` | string | 是 | — | base64 PNG 角色参考图（全身站立）；透明/纯色底自动转洋红 |
| `action` | string | 否 | — | `idle`/`walk`/`attack`/`hit`/`death`，与 `poses` 二选一 |
| `poses` | object[] | 否 | — | `[{name, pose}]`，1–24 条自定义英文姿势，覆盖 `action` |
| `sizes` | int[] | 否 | `[128]` | 导出尺寸 8–256（游戏常用 16/32/64/96/128） |
| `seed` | int | 否 | 20261110 | 所有帧共用；**不要用 -1**，会破坏帧间一致性 |
| `steps` | int | 否 | 16 | |
| `width`/`height` | int | 否 | 动作预设 | 生成画布 256–2048 |
| `fps`/`loop` | int/bool | 否 | 动作预设 | 只写入元数据，不影响生成 |
| `consistency` | bool | 否 | true | 离群帧用双参考重跑一次 |

返回：`{"job_id":"998bffe1d3c3","status":"queued","action":"walk","frames":6,"sizes":[64,128]}`

### 10.2 内置动作

| 动作 | 帧数 | fps | loop | 画布 | 一致性 |
|---|---|---|---|---|---|
| idle | 4 | 6 | 是 | 448×1152 | 开 |
| walk | 6 | 10 | 是 | 448×1152 | 开 |
| attack | 5 | 12 | 否 | 576×1152 | 开（阈值放宽 25%） |
| hit | 3 | 12 | 否 | 448×1152 | 开 |
| death | 5 | 10 | 否 | 768×1152 | 关 |

`attack` / `death` 假定角色持械；`death` 采用「跪下 → 前扑」，
因为从站立参考图直接生成躺姿不可靠。

### 10.3 查询 `GET /sprite/jobs/{id}`

`status`：`queued | running | done | error`；运行中 `progress = {done, total, refining}`。
完成后 `result` 含：

- `frames`：`{size: [base64 png, ...]}`（已抠像、对齐、缩放）
- `sheets`：`{size: base64 png}`（横条图集，文件名取 `meta.image`，如 `sheet_64.png`）
- `meta`：`{size: {frame_width, frame_height, pivot:{x:0.5,y:1.0}, fps, loop, frames:[{name,x,y,w,h,trim}]}}`
- `stats`：宽高/面积范围、`iou_vs_first`、`ref_aspect`、`retried`

`GET /sprite/jobs` 最近 20 个；`GET /sprite/actions` 内置动作。

### 10.4 处理流程（服务端）

1. 参考图归一：透明合成洋红；不透明图取边框色填充连通域与封闭空洞。
2. 逐帧 `/edit`，固定 seed，提示词 = 统一风格 + 姿势 + 背景/构图约束。
3. 一致性重跑：长宽比/身高离群帧用 `[参考图, 锚点帧]` 双参考重跑。
4. 键色抠除 + 洋红系色域剔除 + 反预乘去溢色。
5. 对齐：水平取髋部中线，竖直取脚底，全组共用缩放。
6. 导出：预乘 alpha 缩放，输出各尺寸 PNG、横条图集、带 pivot 的元数据。

### 10.5 耗时与限制

- 单帧约 45–90 s；idle 4 帧约 4 min，walk/attack 约 6 min，death 约 7 min。
- 任务串行，与 `/generate`、`/tts` 共享 8 GB 卡，在 ComfyUI 队列排队。
- 结果只保留最近 20 个 job；产物落盘 `C:\AI\sprite-api\jobs\<job_id>\`。
- 客户端整组预算建议 ≥ 30 min（`sprite_animate(timeout=3600)`）。
- 服务端另有离线脚本 `C:\AI\sprite-lab\run_all.bat`（无 HTTP 接口）；本地调用方用 HTTP 即可。

---

## 十一、反馈改进服务（feedback-api 8900）

调用方提交「哪里不对、期望什么返回」，服务端 Qoder CLI 在 `C:\AI` 中定位并改进工具代码，
WebSocket 实时推回过程与结果；可多轮追问。与 8800/8600/8650/8700/8188 **完全独立**，
agent 重启 GPU 服务不会中断会话。

| 项 | 值 |
|---|---|
| 地址 | `http://192.168.101.9:8900`（服务端本机 127.0.0.1:8900） |
| 鉴权 | `Authorization: Bearer db0740b8059bdd6b32a52de2659b32f6`；WS 用 `?token=` |
| 限制 | 最多 8 会话、并发 2 个 agent、单轮 1800 s |

### 11.1 生命周期

```
POST /sessions              -> session_id（auto_start=true 自动开始第 1 轮）
WS   /ws/{id}               -> 收取事件；发 message 开始下一轮
GET  /sessions/{id}?since=N -> 断线重连 / 补事件
DELETE /sessions/{id}       -> 结束并释放
```

### 11.2 `POST /sessions`

| 字段 | 说明 |
|---|---|
| `issue` | 必填，问题说明（纯文本，要可执行） |
| `target` | `image` / `edit` / `sprite` / `tts` / `gateway` / `other` |
| `context` | 任意 JSON（请求参数、seed、job_id、日志） |
| `auto_start` | 默认 true |

### 11.3 WS 事件

`hello`、`round_start`、`agent_init`、`assistant`（流式文本）、`tool_use`、`tool_result`、
`round_result`（ok/result/num_turns/credits/denials）、`round_end`、`error`、`status`、`pong`。

客户端消息：`{"type":"message","text":...}`、`{"type":"ping"}`、`{"type":"cancel"}`。
一轮运行中再发 `message` 会被拒绝，需等 `round_end`。

### 11.4 什么时候用 / 怎么写

- 序列帧：帧间比例漂移、肢体畸变、抠像边缘、对齐基线错、动作语义不对 → `target="sprite"`。
- 网关接口/路由/超时问题 → `gateway`；普通文生图 → `image`；编辑 → `edit`；语音 → `tts`。
- 报告必须具体：endpoint、请求参数（含 seed/steps/sizes/action）、实际返回、job_id、帧名、期望结果。
- agent 会自动改 `C:\AI` 代码，并可重启 8600/8650/8700/8800/8188（不允许碰 8900）。**token 不要外泄。**

```bash
python3 $CLIENT feedback "walk_4 抬腿帧角色变矮，期望髋部高度与 walk_1 一致；action=walk seed=20261110 job_id=..." sprite
```

多轮：`feedback(..., followups=['...', '...'])`，每轮 `round_end` 后自动发送下一条。

> 文档版本：2026-11-10。网关 API 文档 `C:\AI\api-gateway\API.md`（26,566 B，第 13 章为精灵动画）；
> 精灵 API 文档 `C:\AI\sprite-api\API.md`（6,743 B）。
