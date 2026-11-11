#!/usr/bin/env python3
"""把 redraw/fwx/v2_watercolor/map_hd/ 的 V2 水彩重绘接入 game/art/hd/。

约定（见 game/src/map/MapScene.gd:_load_hd_background 与 redraw/STYLE_SWITCH.md）：
    res://art/hd/{scene_id:03d}.png|webp  =  原版 2 倍尺寸，运行时按贴图实际尺寸缩回逻辑地图尺寸。

要点：
  * 只认 NNN_*.png 正式文件；136_fixed / 201_fixed 是「原版 vs 返工」对比图，
    _fix_* / _inspect_* / _samples 是检查产物，一律排除。
  * 每张必须与 grp/sc/manifest.json 的 width/height * 2 严格一致，否则拒绝。
  * PNG -> 无损 WebP，像素逐一比对一致后才落盘。
  * 先写同目录 .tmp 再 os.replace 原子替换；旧版由 git 回退。
  * 000（大地圖）/ 002（桃源鄉）不在 V2 范围内，绝不触碰。

用法：
    python3 redraw/tools/map_hd_to_hd.py --dry-run
    python3 redraw/tools/map_hd_to_hd.py
"""
import argparse
import glob
import json
import os
import re
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "redraw/fwx/v2_watercolor/map_hd")
DST = os.path.join(ROOT, "game/art/hd")
MANIFEST = os.path.join(ROOT, "game/assets/grp/sc/manifest.json")

from PIL import Image  # noqa: E402

NAME_RE = re.compile(r"^(\d{3})_.+\.png$")
KEEP = {0, 2}  # 大地圖 / 桃源鄉，V2 未覆盖


def official_files():
    """权威白名单：_batch_log.jsonl 里每张 ok=true 的 file 字段。

    README 记录的 204 张正式产物以这里为准。这样 136_fixed / 201_fixed
    （「原版 vs 返工」左右对比图）与 _fix_* / _inspect_* / _samples 等检查
    产物即使恰好符合 NNN_ 命名，也绝不会被误当作地图替换进工程。
    """
    log = os.path.join(SRC, "_batch_log.jsonl")
    out = []
    with open(log, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            rec = json.loads(line)
            if rec.get("ok") and NAME_RE.match(rec.get("file", "")):
                out.append(os.path.join(SRC, rec["file"]))
    return sorted(set(out))


def load_manifest():
    with open(MANIFEST, "r", encoding="utf-8") as f:
        data = json.load(f)
    return {int(r["scene_id"]): r for r in data if r.get("type") == "image"}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true", help="只列清单，不写文件")
    ap.add_argument("--quality-lossless", action="store_true", default=True)
    args = ap.parse_args()

    mani = load_manifest()
    files = official_files()
    plan = []
    for f in files:
        m = NAME_RE.match(os.path.basename(f))
        if not m:
            continue
        sid = int(m.group(1))
        if sid in KEEP:
            print("SKIP (保留) %03d" % sid)
            continue
        if sid not in mani:
            print("ERROR %03d 不在 manifest image 中: %s" % (sid, f), file=sys.stderr)
            sys.exit(2)
        r = mani[sid]
        expect = (int(r["width"]) * 2, int(r["height"]) * 2)
        im = Image.open(f)
        if im.size != expect:
            print("ERROR %03d 尺寸 %s != 期望 2x %s: %s" % (sid, im.size, expect, f), file=sys.stderr)
            sys.exit(2)
        plan.append((sid, f, im.size))

    excluded = [os.path.basename(f) for f in sorted(glob.glob(os.path.join(SRC, "*.png")))
                if f not in set(files)]
    print("权威清单(_batch_log ok=true): %d 张；排除的非正式 PNG %d 个: %s"
          % (len(files), len(excluded), ", ".join(excluded)))
    print("保留不动: %s" % sorted(KEEP))
    print("将写入: %s" % DST)

    if args.dry_run:
        for sid, f, size in plan[:8]:
            print("  %03d.webp  <- %s  %s" % (sid, os.path.basename(f), size))
        print("  ... 共 %d 张" % len(plan))
        return

    os.makedirs(DST, exist_ok=True)
    t0 = time.time()
    done = 0
    for sid, f, size in plan:
        im = Image.open(f).convert("RGB")
        target = os.path.join(DST, "%03d.webp" % sid)
        tmp = target + ".tmp.webp"
        im.save(tmp, "WEBP", lossless=True, method=4)
        back = Image.open(tmp).convert("RGB")
        if back.size != size or back.tobytes() != im.tobytes():
            os.remove(tmp)
            print("ERROR %03d 无损回读像素不一致，已中止" % sid, file=sys.stderr)
            sys.exit(3)
        os.replace(tmp, target)
        done += 1
        if done % 20 == 0 or done == len(plan):
            print("  %d/%d  (%.1fs)" % (done, len(plan), time.time() - t0), flush=True)
    print("DONE: %d 张写入 %s，用时 %.1fs" % (done, DST, time.time() - t0))


if __name__ == "__main__":
    main()
