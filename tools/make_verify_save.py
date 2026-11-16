#!/usr/bin/env python3
"""在 Win11 端构造验证存档：JP 拉满 + 学全技能 + 装备类别组头。

自包含：不需要任何第三方库，只用标准库。

用法：
    py make_verify_save.py --dry-run     # 只看会改什么
    py make_verify_save.py               # 实际写入 sav.9
"""
import argparse
import struct
import sys
from pathlib import Path

RING = 4096
INIT = 0x20
POS = 4078
MIN_MATCH = 3
MAX_MATCH = 18
WARPC_OFFSET = 9200
REC = 1054
# Block B = frame2[3432 .. 9200)，其中 +0xC 起 6 个 word 是队伍名单
BLOCK_B = 3432
PARTY_OFF = BLOCK_B + 0xC   # 3444

W_LEVEL = 2
W_ROLE = 3
W_HP_MAX = 9
W_JP = 32
W_SKILL_SLOTS = 82
W_SKILL_LEARN = 88
W_SKILL_KON = 273       # 273+skill_id -> TKKon 编号（**按角色预生成**）

# 完整的技能→TKKon 映射（取自模板角色 char10）。
# **队伍角色的存档里通常只填了武术段**，其余为 0 ——
# 不补全的话，那些技能在战斗里拿不到参数块，点选后无法执行。
SKILL_KON = {
    # 仙术 11..20
    11: 137, 12: 138, 14: 139, 15: 140, 16: 141, 17: 142, 18: 143, 19: 144, 20: 145,
    # 武术 44..68
    44: 584, 45: 585, 46: 586, 47: 587, 48: 588, 49: 589, 50: 590, 51: 591,
    52: 592, 53: 593, 54: 594, 55: 595, 56: 596, 57: 597, 58: 598, 59: 599,
    60: 600, 61: 601, 62: 602, 63: 603, 64: 604, 65: 605, 66: 606, 67: 607, 68: 608,
    # 辅助 84..98
    84: 569, 85: 570, 86: 571, 87: 572, 88: 573, 89: 574, 90: 575,
    91: 576, 92: 577, 93: 578, 94: 579, 95: 580, 96: 581, 97: 582, 98: 583,
}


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
            ln = (b2 & 0x0F) + MIN_MATCH
            for j in range(ln):
                if len(out) >= total:
                    break
                b = win[(off + j) & 0xFFF]
                out.append(b)
                win[wp] = b
                wp = (wp + 1) & 0xFFF
    return bytes(out)


def compress(src):
    """LZSS 压缩 —— 与原版同算法（全长度优先 + rfind）。

    关键：从 MAX_MATCH 往下逐个长度尝试，用 rfind 找最近匹配。
    这是原版 15% 压缩率的来源；简单的"最长匹配"只能压到 112%。
    """
    sl = len(src)
    flat = bytes(bytearray([INIT] * RING) + bytearray(src))
    tokens = []
    pos = 0
    while pos < sl:
        curr = RING + pos
        ms = min(MAX_MATCH, sl - pos)
        best_len, best_off = 0, 0
        if ms >= MIN_MATCH:
            for length in range(ms, MIN_MATCH - 1, -1):
                pat = flat[curr:curr + length]
                end_idx = curr + length - 1
                start_idx = max(0, curr - RING)
                idx = flat.rfind(pat, start_idx, end_idx)
                if idx != -1:
                    best_len = length
                    best_off = (idx - 18) & 0xFFF
                    break
        if best_len >= MIN_MATCH:
            tokens.append((False, best_off, best_len))
            pos += best_len
        else:
            tokens.append((True, src[pos], 0))
            pos += 1

    # token → 比特流
    stream = bytearray()
    ti = 0
    while ti < len(tokens):
        fb = 0
        be = min(ti + 8, len(tokens))
        for i in range(ti, be):
            if tokens[i][0]:
                fb |= (1 << (i - ti))
        stream.append(fb)
        for i in range(ti, be):
            if tokens[i][0]:
                stream.append(tokens[i][1])
            else:
                off, length = tokens[i][1], tokens[i][2]
                el = length - MIN_MATCH
                stream.append(off & 0xFF)
                stream.append(((off >> 4) & 0xF0) | (el & 0x0F))
        ti = be
    return bytes(stream)


def frame_decode(blob, offset):
    total, orig = struct.unpack_from("<II", blob, offset)
    if total <= 0 or orig <= 0:
        raise ValueError("bad frame header")
    start = offset + 8
    return decompress(blob[start:start + total - 4], orig), offset + 4 + total


def frame_encode(payload):
    stream = compress(bytes(payload))
    return struct.pack("<II", len(stream) + 4, len(payload)) + stream


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--file", default="sav.9")
    args = ap.parse_args()

    path = Path(args.file)
    if not path.exists():
        print("找不到 " + str(path))
        return 1
    blob = path.read_bytes()
    f1, n1 = frame_decode(blob, 0)
    f2, n2 = frame_decode(blob, n1)
    if len(f2) < WARPC_OFFSET + REC:
        print("帧结构异常")
        return 1
    warpc = bytearray(f2[WARPC_OFFSET:])

    def rd16(off):
        return struct.unpack_from("<H", warpc, off)[0]

    def wr16(off, val):
        struct.pack_into("<H", warpc, off, val & 0xFFFF)

    party = []
    for i in range(143):
        b = i * REC
        if rd16(b) == 0:
            continue
        level = rd16(b + W_LEVEL * 2)
        role = struct.unpack_from("<h", warpc, b + W_ROLE * 2)[0]
        hp_max = rd16(b + W_HP_MAX * 2)
        if role == 0 and level > 1 and hp_max > 50:
            party.append((i, level, hp_max))

    print("找到 %d 个队员" % len(party))
    for i, lv, hp in party:
        print("  char%d: lv=%d hp_max=%d" % (i, lv, hp))
    if not party:
        print("没有队员")
        return 1

    targets = party[:6]
    SLOTS = [43, 83, 99, 98, 69, 10]
    changes = []
    for i, level, hp in party:
        b = i * REC
        old_jp = rd16(b + W_JP * 2)
        wr16(b + W_JP * 2, 9999)
        learned = 0
        for sid in range(344):
            woff = b + (W_SKILL_LEARN + sid // 2) * 2
            word = rd16(woff)
            shift = 8 * (sid % 2)
            cur = (word >> shift) & 0xFF
            # **关键**：438F28 的筛选是 `19 < state`，所以必须 > 19。
            # 10 只表示"学会"但不进战斗菜单；20/30 才是可用。
            if cur <= 19:
                wr16(woff, (word & ~(0xFF << shift)) | (30 << shift))
                learned += 1
        for si in range(6):
            wr16(b + (W_SKILL_SLOTS + si) * 2, SLOTS[si])
        # 补全 skill → TKKon 映射，否则辅助/仙术技能在战斗里拿不到参数块
        filled = 0
        for sid, kon in SKILL_KON.items():
            off = b + (W_SKILL_KON + sid) * 2
            if off + 2 > len(warpc):
                continue
            if rd16(off) in (0, 0xFFFF):
                wr16(off, kon)
                filled += 1
        changes.append("char%d: jp %d->9999, 新学 %d, slots=%s"
                       % (i, old_jp, learned, SLOTS))

    for c in changes:
        print("  " + c)

    if args.dry_run:
        print("\n[dry-run] 未写入")
        return 0

    # 队伍名单：写入前面 6 个队员的 char 索引
    f2_mut = bytearray(f2)
    for si in range(6):
        value = targets[si][0] if si < len(targets) else -1
        struct.pack_into("<h", f2_mut, PARTY_OFF + si * 2, value)
    party_now = [struct.unpack_from("<h", f2_mut, PARTY_OFF + i * 2)[0] for i in range(6)]
    print("\n队伍名单 -> %s" % party_now)

    new_f2 = bytes(f2_mut[:WARPC_OFFSET]) + bytes(warpc)
    out = frame_encode(f1) + frame_encode(new_f2)
    path.write_bytes(out)
    print("\n已写入 %s (%d 字节)" % (path, len(out)))

    # 立即回读验证
    chk = path.read_bytes()
    cf1, cn1 = frame_decode(chk, 0)
    cf2, cn2 = frame_decode(chk, cn1)
    print("回读: frame1=%d frame2=%d 消费=%d/%d"
          % (len(cf1), len(cf2), cn2, len(chk)))
    ok = len(cf1) == len(f1) and len(cf2) == len(new_f2) and cn2 == len(chk)
    print("往返一致: " + ("是" if ok else "否"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
