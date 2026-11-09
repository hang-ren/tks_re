# 工具可用性验证记录（2026-11-08）

## 本机已装
| 工具 | 版本 | 位置 |
|---|---|---|
| ArtCraft Launcher | 0.16.1 | /Applications/ArtCraft Launcher.app |
| PhotoCraft | 0.21.0 | /Applications/PhotoCraft.app （含 photocraft-cli） |
| VectorCraft | 0.22.0 | /Applications/VectorCraft.app |
| EffectCraft | 0.22.0 | /Applications/EffectCraft.app |
| FilmCraft | 0.18.0 | /Applications/FilmCraft.app |
| FigCraft | 0.16.0 | /Applications/FigCraft.app |
| LightCraft | 0.19.0 | /Applications/LightCraft.app |
| Craft Anything CLI | 0.5.0 | tools/craft-anything/ |

## 实测通过
- `photocraft-cli info <png>` — 正确读出 160x436 / Rgb / 8bit
- `photocraft-cli run ... --cmd image.imageSize` — 41x110 → 164x440 成功
- `photocraft-cli run ... --cmd filter.sharpen.smartSharpen` — 滤镜执行并导出成功
- `photocraft-cli commands` — 993 条引擎命令可枚举（含 320+ 内省 schema）

## 关于 craft.wiki
craft.wiki 是 ArtCraft 套件的**文档站点**（Starlight/Astro 构建），提供各 Craft 应用的
使用指南（interface/menus/filters/AI agents 等），并非一个可调用的在线绘图服务。
其文档指向的本地能力即上述已安装的 Craft 应用。

## 额外补充的引擎（craft.wiki 未覆盖、但重绘必需）
PhotoCraft/VectorCraft 属传统图像与矢量管线，**不含 AI 超分**。为真正提升细节
（而非滤镜放大），本次补充 Real-ESRGAN 本地推理：
- 环境：~/.local/craft-upscale/venv（torch 2.15，Apple M4 Pro MPS）
- 权重：通过 hf-mirror 获取 4x-UltraSharp / 4x_fatal_Anime / RealESRGAN_x4 / UniversalUpscalerV2
- 网络限制：github.com / huggingface.co 均不可达，改走 pypi 清华镜像与 hf-mirror
