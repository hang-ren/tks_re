# 宠物技能与捕获特效

14 项宠物技能与捕获效果由 PixelFX 的程序化绘制算法离线生成。施法者使用攻击/施法图集，命中或收到技能效果的单位使用独立受击/受效图集。

- `*_atlas.png` 与 `*_back_atlas.png` 是施法者攻击/施法阶段的前后景。
- `*_hit_atlas.png` 与 `*_hit_back_atlas.png` 是目标受击/受效阶段的前后景。
- 11 项主动技能及《万兽亲和》捕获动作均具有两个阶段，2 项被动技能具有施法者表现。合计 26 段动画、52 张 PNG。

## 图集约定

- 每张图集为 2048×896 RGBA，8 列、4 行，共 32 帧。
- 单帧为 256×224，播放速度为 30 FPS。
- 单位脚底挂点为单帧中的 `[128, 168]`，图集参考缩放为 1.0。战斗中的攻击和受击比例分别由 `PetSkills.EFFECT_SCALES` 与 `PetSkills.HIT_EFFECT_SCALES` 定义，并结合单位精灵实际脚底位置定位。施法者阶段按动作时长适配播放速度，持续到对应命中或效果结算时点。
- 首尾淡出写入图集。攻击/施法阶段包含蓄力、兽影、风水汇聚、帝光与金翅展开。受击/受效阶段包含目标爪伤、碎甲、风刃、治疗花瓣、毒网、威压印、浪峰与捕获光笼。
- 大鹏的完整双翅位于施法者阶段，目标呈现羽刃、羽片与风压火花。怒海狂澜的施法者汇聚水球与漩涡，目标承受浪峰与水花。天罗地网的施法者凝聚毒光，目标出现缠足毒网。
- `pixelfx_manifest.json` 使用 schema 2，逐项记录 `attack`、`hit` 的前后景资源、角色、生成器、可见时长、帧布局与挂点。顶层 `front`、`back` 字段指向施法者阶段。

## 来源

生成器取自 PixelFX for Godot，固定提交为 `b9b6c75a965f707b1f055c79f9bf6fabbf6aef2d`。组合、配色、时序、缩放、兽形接触蒙版、蛛网与金翅形状由 `tools/art/build_pet_pixelfx.gd` 定义。许可和署名见 `LICENSE` 与 `NOTICE.md`。[上游仓库](https://github.com/norvancc/pixelfx-godot)

## 重新生成

在项目仓库根目录执行。先生成到独立暂存目录，检查日志与画面后再替换资源。

```bash
git clone https://github.com/norvancc/pixelfx-godot.git /tmp/pet-pixelfx-source
git -C /tmp/pet-pixelfx-source checkout b9b6c75a965f707b1f055c79f9bf6fabbf6aef2d
/Applications/Godot.app/Contents/MacOS/Godot \
  --headless --editor --path /tmp/pet-pixelfx-source --import --quit
/Applications/Godot.app/Contents/MacOS/Godot \
  --headless --path /tmp/pet-pixelfx-source \
  --script "$PWD/tools/art/build_pet_pixelfx.gd" \
  -- --output /tmp/pet-pixelfx-staged
```

检查 14 项输出、52 张 PNG 和完整 JSON 清单。使用 `--only claw_rend` 等参数可在暂存目录重生成单项的两个阶段。完成整套画面检查后发布暂存资源。

```bash
python3 - <<'PY'
import json
import shutil
from pathlib import Path

staged = Path("/tmp/pet-pixelfx-staged")
target = Path("game/assets/effects/pets")
manifest = json.loads((staged / "pixelfx_manifest.json").read_text())
assert len(manifest["effects"]) == 14
files = ["pixelfx_manifest.json"]
for effect in manifest["effects"]:
    for phase in ("attack", "hit"):
        if phase in effect:
            files.extend((effect[phase]["front"], effect[phase]["back"]))
assert len(files) == 53
for name in files:
    assert (staged / name).is_file(), name
for name in files:
    shutil.copy2(staged / name, target / name)
PY
```

本轮生成与画面检查使用 macOS 上的 Godot 4.7.2。PNG 图集的运行时播放由项目自己的 `PetEffectOverlay` 负责。
