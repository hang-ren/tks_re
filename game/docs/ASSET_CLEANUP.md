# 资源目录清理记录

本轮只清理可以由工程事实证明为派生或重复的文件，原版资源库仍作为复刻依据保留。

## 已清理

- `assets/.gdignore` 会让 Godot 忽略整个原始资源目录；运行时由 `Assets.gd` 直接用
  `FileAccess`、`Image.load_from_file` 和 `AudioStreamWAV.load_from_file` 读取原始文件。
  因此 `game/assets/` 下的 `.import` sidecar 不是运行时输入，可以删除并由导入流程重建。
- `assets/grp/` 根目录的 14 张 `SC_*` / `WSC_*` 预览图逐像素等同于
  `assets/grp/sc/`、`assets/grp/wsc/` 中 manifest 指向的正式文件；运行时代码只寻址子目录，
  所以删除根预览及其 sidecar。正式 618 张 SC、249 张 WSC 图层全部保留。
- 删除没有对应脚本、也没有场景引用的孤立 `features/world/map/MapEntity.gd.uid`。

## 保留边界

- `data/raw/*.dat`、JSON、JVG/GXP/GRP 正式帧、完整 SSF/SWS/SMG 音频库和 `video/TKObj.avi`
  都保留。它们用于运行时动态寻址、原版数据核对或结局播放门槛。
- 静态搜索没有命中的 GXP 文件与音频重叠编号暂不删除；它们仍属于原版取证库，待发行包与取证库
  分离后再单独归档。

清理后应运行：

```bash
python3 tools/gen_map_scenes.py --check
python3 tools/verify_scene_refactor.py --output-dir /tmp/sanguo_scene_verify
```
