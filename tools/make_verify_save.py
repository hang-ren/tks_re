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
# Block B 里的全局计数器（与 TKSSaveCodec 的 B_* 常量一致）
B_MONEY = BLOCK_B + 0x02
B_SOULS = BLOCK_B + 0x1684   # 灵魂（counter 16）
B_BEASTS = BLOCK_B + 0x1686  # 兽元（counter 17）← 召唤技能需要

W_LEVEL = 2
W_ROLE = 3
W_HP_MAX = 8   # 与 TKSSaveCodec 一致；用貂蝉 145/174 交叉核对确认
W_JP = 32
W_SKILL_SLOTS = 82
W_SKILL_LEARN = 88
W_SKILL_KON = 273       # 273+skill_id -> TKKon 编号（**按角色预生成**）

# 完整的技能→TKKon 映射（取自模板角色 char10）。
# **队伍角色的存档里通常只填了武术段**，其余为 0 ——
# 不补全的话，那些技能在战斗里拿不到参数块，点选后无法执行。
SKILL_KON = {
    # 组头 0
    1: 68,
    2: 69,
    3: 70,
    4: 639,
    5: 639,
    6: 639,
    7: 639,
    8: 639,
    9: 639,
    # 组头 10
    11: 7,
    12: 8,
    13: 275,
    14: 9,
    15: 10,
    16: 11,
    17: 12,
    18: 13,
    19: 14,
    20: 15,
    # 组头 21
    22: 16,
    23: 17,
    24: 18,
    25: 19,
    26: 20,
    27: 21,
    28: 22,
    29: 23,
    30: 24,
    31: 25,
    # 组头 32
    33: 26,
    34: 27,
    35: 28,
    36: 29,
    37: 30,
    38: 31,
    39: 32,
    40: 33,
    41: 34,
    42: 35,
    # 组头 43
    44: 584,
    45: 585,
    46: 586,
    47: 587,
    48: 588,
    49: 589,
    50: 590,
    51: 591,
    52: 592,
    53: 593,
    54: 594,
    55: 595,
    56: 596,
    57: 597,
    58: 598,
    59: 599,
    60: 600,
    61: 601,
    62: 602,
    63: 603,
    64: 604,
    65: 605,
    66: 606,
    67: 607,
    68: 608,
    # 组头 69
    70: 36,
    71: 609,
    72: 610,
    73: 611,
    74: 3,
    75: 3,
    76: 612,
    77: 3,
    78: 613,
    79: 614,
    80: 615,
    81: 616,
    82: 617,
    # 组头 83
    84: 569,
    85: 570,
    86: 571,
    87: 572,
    88: 573,
    89: 574,
    90: 575,
    91: 576,
    92: 577,
    93: 578,
    94: 579,
    95: 580,
    96: 581,
    97: 582,
    98: 583,
    # 组头 100
    101: 40,
    102: 41,
    103: 42,
    104: 43,
    105: 44,
    106: 45,
    # 组头 107
    108: 46,
    109: 47,
    110: 48,
    111: 49,
    112: 50,
    113: 51,
    114: 52,
    115: 53,
    116: 54,
    117: 37,
    118: 39,
    119: 38,
    120: 65,
    121: 66,
    122: 131,
    123: 132,
    124: 179,
    125: 180,
    126: 153,
    127: 220,
    128: 89,
    129: 161,
    130: 163,
    131: 155,
    132: 256,
    133: 91,
    134: 204,
    135: 205,
    136: 206,
    137: 207,
    138: 208,
    139: 209,
    140: 210,
    141: 211,
    142: 93,
    # 组头 143
    144: 81,
    145: 82,
    146: 83,
    147: 84,
    148: 85,
    149: 86,
    150: 87,
    # 组头 151
    152: 146,
    153: 147,
    154: 148,
    155: 149,
    156: 150,
    157: 151,
    # 组头 158
    159: 562,
    160: 563,
    161: 564,
    162: 565,
    163: 195,
    164: 196,
    165: 197,
    166: 198,
    167: 199,
    168: 200,
    169: 201,
    170: 202,
    # 组头 171
    172: 122,
    173: 123,
    174: 124,
    175: 125,
    176: 126,
    177: 127,
    178: 128,
    179: 129,
    # 组头 180
    189: 107,
    190: 108,
    191: 109,
    192: 110,
    # 组头 193
    194: 566,
    195: 567,
    196: 568,
    197: 175,
    198: 176,
    199: 177,
    200: 216,
    201: 258,
    202: 259,
    203: 260,
    204: 261,
    205: 262,
    206: 263,
    207: 264,
    208: 265,
    # 组头 209
    210: 618,
    211: 619,
    212: 620,
    213: 621,
    214: 57,
    215: 58,
    216: 59,
    217: 60,
    218: 61,
    219: 62,
    220: 63,
    221: 637,
    222: 638,
    # 组头 223
    224: 55,
    225: 55,
    226: 55,
    227: 55,
    228: 55,
    229: 55,
    230: 55,
    231: 55,
    232: 56,
    # 组头 233
    234: 622,
    235: 623,
    236: 624,
    238: 625,
    239: 626,
    240: 627,
    # 组头 241
    242: 628,
    243: 629,
    244: 630,
    245: 631,
    246: 632,
    247: 633,
    # 组头 248
    249: 634,
    250: 635,
    251: 636,
    252: 251,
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
    # A18 泼风刀需要甘宁（char19）+ 装备泼风刀（物品 183）
    # 甘宁的武器权限 bit0 = 刀，泼风刀 equip_type=1 属于刀类
    GANNING = 19
    SPLASH_BLADE = 183
    # 甘宁 char19 在原始档里 role=-1（未入队）、level=15、hp_max=35。
    # 需要先激活（role=0）并补足 HP，否则他会以残血状态上场。
    GANNING_LEVEL = 30
    if all(t[0] != GANNING for t in targets):
        gb = GANNING * REC
        # WarPC 记录布局（实测 char19）：
        #   word0=name_id  1=portrait  2=level  3=role
        #   4=hp_base  5=hp_max  6=cur_hp  7=mp_base ...
        wr16(gb + 2 * 2, GANNING_LEVEL)           # level
        wr16(gb + 3 * 2, 0)                       # role = 0（入队）
        wr16(gb + 5 * 2, 300)                     # 当前HP
        wr16(gb + 7 * 2, 300)                     # HP基础
        wr16(gb + 8 * 2, 300)                     # HP上限
        print("加入甘宁 char19（level=%d, role=0, hp=300）" % GANNING_LEVEL)
        targets.append((GANNING, GANNING_LEVEL, 300))
    # **槽位按类型约束**（实测 143 角色 0 例外）：
    #   槽0/1 = type 0（指令/组头，白色）
    #   槽2/3 = type 1（主动，蓝色）
    #   槽4   = type 2（被动/反应，黄色）
    #   槽5   = type 3（移动加成，绿色）
    #
    # 10 个观察项需要 10 个指令槽位，正好铺满 5 个角色的槽0/1：
    #   吕布: 兵法(0)=A17七星阵   飞虹(100)=B04
    #   貂蝉: 辩才(171)=A24       召唤(223)=A27
    #   华陀: 异位障碍(193)=A09b/c 情报(233)=A11a
    #   张角: 单双(241)=A11b      独立140=泼风刀 A18
    #   孟获: 独立130=死战 A19/A20
    #
    # 槽2/3 放 type=1 主动技样本，槽4 放 type=2 被动，槽5 放 type=3 移动，
    # 让每个槽位都符合类型约束（便于顺带验证槽位规则本身）。
    SLOT_PLANS = [
        [0, 100, 276, 281, 310, 332],
        [171, 223, 284, 287, 304, 337],
        [193, 233, 289, 299, 329, 339],
        [241, 140, 302, 276, 310, 342],
        [130, 98, 281, 284, 304, 335],   # 槽1=脱离战场(98)，用 luk=55 测逃跑概率
    ]
    changes = []
    for member_index, (i, level, hp) in enumerate(targets):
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
        # **全员 HP/MP 拉高**：观察类战斗往往要撑很久（测逃跑概率、等特技触发），
        # 原始档里孟获只有 75 HP、甘宁 35 HP，还没测就阵亡。
        # WarPC 记录布局。**用貂蝉 char32 交叉核对定死**：
        #   界面显示 145/174，而记录里 w5=145 w7=145 w8=174
        #   → w5 = 当前HP，w8 = 上限，w7 = 基础值
        # 完整布局：
        #   w0=name_id  w1=portrait  w2=level  w3=role
        #   w4=exp_to_next（**不是 HP**）
        #   w5=当前HP（W_CUR_HP）  w6=当前MP（W_CUR_MP）
        #   w7=HP基础（W_HP_BASE） w8=HP上限（W_HP_MAX）
        #   w9=MP基础（W_MP_BASE） w10=MP上限（W_MP_MAX）
        #   w12=atk_base w13=atk_cur w14=def_base w15=def_cur
        # 与 `TKSSaveCodec` 的 W_* 常量完全一致。
        wr16(b + 5 * 2, 900)      # 当前HP
        wr16(b + 7 * 2, 900)      # HP基础
        wr16(b + 8 * 2, 900)      # HP上限
        wr16(b + 6 * 2, 500)      # 当前MP
        wr16(b + 9 * 2, 500)      # MP基础
        wr16(b + 10 * 2, 500)     # MP上限
        # 甘宁装备泼风刀（武器槽 0）
        if i == GANNING:
            wr16(b + 73 * 2, SPLASH_BLADE)
            print("  甘宁装备泼风刀（物品 %d）" % SPLASH_BLADE)
        plan = SLOT_PLANS[member_index % len(SLOT_PLANS)]
        for si in range(6):
            wr16(b + (W_SKILL_SLOTS + si) * 2, plan[si])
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
                       % (i, old_jp, learned, plan))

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

    # 把兽元与灵魂拉满，否则召唤技能（cost_res2 = 2..20）会被菜单过滤
    struct.pack_into("<H", f2_mut, B_BEASTS, 999)
    struct.pack_into("<H", f2_mut, B_SOULS, 999)
    struct.pack_into("<H", f2_mut, B_MONEY, 30000)
    print("资源 -> 兽元=%d 灵魂=%d 金钱=%d" % (
        struct.unpack_from("<H", f2_mut, B_BEASTS)[0],
        struct.unpack_from("<H", f2_mut, B_SOULS)[0],
        struct.unpack_from("<H", f2_mut, B_MONEY)[0]))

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
