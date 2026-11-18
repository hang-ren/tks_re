#!/usr/bin/env python3
"""构造一个「验证专用存档」：大地图 + 多角色 + 满 JP + 全技能可装备。

基于 sav.5（大地图，貂蝉 Lv52 + 吕布 Lv60），做以下修改：
  1. 队伍扩到 6 人（取存档里已有数据的角色）
  2. 每人 jp_total 设为 9999
  3. 每人学会全部 350 个技能（state=10 = 已学）
  4. 每人装备 6 个槽：武术/辅助/射击/仙术/方术/异术 组头 + 独立技能

输出到 sav.7 + 7.sav（第 3 页第 1 槽，避免覆盖原档）。

用法：
    python3 tools/make_test_save.py            # 生成
    python3 tools/make_test_save.py --dry-run  # 只报告将改什么
"""
import argparse
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "TKSSuite"))
from editor_utils.lzss import lzss_compress_save  # noqa: E402
SAVE_DIR = ROOT / "source" / "真三国群侠传" / "Save"
SRC = 5          # 源存档编号
DST = 9          # 目标存档编号（覆盖 9.sav，它也是大地图，可恢复自 5）

RING = 4096
INIT = 0x20
POS = 4078
WARPC_OFFSET = 9200
REC = 1054

# WarPC word 索引
W_LEVEL = 2
W_ROLE = 3
W_HP_MAX = 9
W_MP_MAX = 11
W_JP = 32
W_SKILL_SLOTS = 82      # 82..87 六槽
W_SKILL_LEARN = 88      # 88 起每 word 2 个技能

# 要装备的技能类别组头（type=0 且 sub_count>0）
HEAD_MARTIAL = 43       # 武术技能
HEAD_SUPPORT = 83       # 辅助技能
HEAD_SHOOT = 69         # 射击技能
HEAD_XIANSHU = 10       # 仙术
HEAD_FANGSHU = 21       # 方术
HEAD_YISHU = 32         # 异术


def decompress(data, total):
    win = bytearray([INIT] * RING)
    wp = POS
    out = bytearray()
    pos = 0
    flags = 0
    n = len(data)
    while len(out) < total:
        flags >>= 1
        if (flags & 0x100) == 0:
            if pos >= n:
                break
            flags = data[pos] | 0xFF00
            pos += 1
        if flags & 1:
            if pos >= n:
                break
            b = data[pos]
            pos += 1
            out.append(b)
            win[wp] = b
            wp = (wp + 1) & 0xFFF
        else:
            if pos + 1 >= n:
                break
            b1 = data[pos]
            b2 = data[pos + 1]
            pos += 2
            off = ((b2 & 0xF0) << 4) | b1
            ln = (b2 & 0x0F) + 3
            for j in range(ln):
                if len(out) >= total:
                    break
                b = win[(off + j) & 0xFFF]
                out.append(b)
                win[wp] = b
                wp = (wp + 1) & 0xFFF
    return bytes(out)


def frame_decode(blob, offset):
    total, orig = struct.unpack_from("<II", blob, offset)
    start = offset + 8
    return decompress(blob[start:start + total - 4], orig), offset + 4 + total


def frame_encode(payload):
    """存档帧格式：[4B total=stream+4][4B original_size][LZSS stream]

    用 TKSSuite 的 lzss_compress_save —— 它输出的正是 [4B total][stream]。
    """
    blob = lzss_compress_save(bytes(payload))
    # lzss_compress_save 返回 [4B **原始长度**][stream]，但那 4 字节是 original，
    # 存档帧要的是 total = stream_len + 4（含自身这 4 字节）。
    stream = blob[4:]
    total = len(stream) + 4
    return struct.pack("<II", total, len(payload)) + stream


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--src", type=int, default=SRC)
    ap.add_argument("--dst", type=int, default=DST)
    ap.add_argument("--slots", type=int, default=6)
    args = ap.parse_args()

    src_path = SAVE_DIR / f"sav.{args.src}"
    if not src_path.exists():
        print(f"源存档不存在: {src_path}")
        return 1
    blob = src_path.read_bytes()
    tkmats, next_off = frame_decode(blob, 0)
    frame2, _ = frame_decode(blob, next_off)
    if len(frame2) < WARPC_OFFSET + REC:
        print("第二帧结构异常")
        return 1
    warpc = bytearray(frame2[WARPC_OFFSET:])

    def rd16(off):
        return struct.unpack_from("<H", warpc, off)[0]

    def wr16(off, val):
        struct.pack_into("<H", warpc, off, val & 0xFFFF)

    # ---- 找队伍成员（level > 1 且 role == 0）----
    party = []
    for i in range(143):
        b = i * REC
        name = rd16(b)
        if name == 0:
            continue
        level = rd16(b + W_LEVEL * 2)
        role = struct.unpack_from("<h", warpc, b + W_ROLE * 2)[0]
        hp_max = rd16(b + W_HP_MAX * 2)
        if role == 0 and level > 1 and hp_max > 50:
            party.append((i, level, hp_max))
    print(f"源存档 {args.src}: 找到 {len(party)} 个有效队员")
    for i, lv, hp in party[:args.slots]:
        print(f"  char{i}: lv={lv} hp_max={hp}")

    targets = party[:args.slots]
    if not targets:
        print("没有可用队员")
        return 1

    # ---- 修改 ----
    changes = []
    for idx, (i, level, hp) in enumerate(targets):
        b = i * REC
        # 1. JP 拉满
        old_jp = rd16(b + W_JP * 2)
        wr16(b + W_JP * 2, 9999)
        changes.append(f"char{i}: jp {old_jp} -> 9999")
        # 2. 学会全部技能
        learned = 0
        for sid in range(0, 344):
            woff = b + (W_SKILL_LEARN + sid // 2) * 2
            word = rd16(woff)
            shift = 8 * (sid % 2)
            cur = (word >> shift) & 0xFF
            if cur == 0:
                word = (word & ~(0xFF << shift)) | (10 << shift)
                wr16(woff, word)
                learned += 1
        changes.append(f"char{i}: 新学会 {learned} 个技能")
        # 3. 装备技能槽：三个类别组头 + 三个独立/被动
        slot_plan = [HEAD_MARTIAL, HEAD_SUPPORT, HEAD_SHOOT,
                     HEAD_XIANSHU, HEAD_FANGSHU, HEAD_YISHU][:args.slots]
        # 首槽给「使用物品」99 与「脱离战场」98 之一，便于验证独立技能
        if args.slots >= 6:
            slot_plan = [HEAD_MARTIAL, HEAD_SUPPORT, 99, 98,
                         HEAD_SHOOT, HEAD_XIANSHU]
        for si in range(args.slots):
            wr16(b + (W_SKILL_SLOTS + si) * 2, slot_plan[si])
        changes.append(f"char{i}: 装备槽 = {slot_plan}")

    if args.dry_run:
        print("\n[dry-run] 将做以下修改：")
        for c in changes:
            print("  " + c)
        return 0

    # ---- 重新打包 ----
    new_frame2 = frame2[:WARPC_OFFSET] + bytes(warpc)

    print("\n应用修改：")
    for c in changes:
        print("  " + c)

    out = frame_encode(tkmats) + frame_encode(new_frame2)
    dst_path = SAVE_DIR / f"sav.{args.dst}"
    idx_path = SAVE_DIR / f"{args.dst}.sav"
    dst_path.write_bytes(out)

    # 索引：复制源索引，只改场景字段保持大地图
    src_idx = (SAVE_DIR / f"{args.src}.sav").read_bytes()
    idx_path.write_bytes(src_idx)

    print(f"\n已写出: {dst_path} ({len(out)} 字节)")
    print(f"已写出: {idx_path} ({len(src_idx)} 字节)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
