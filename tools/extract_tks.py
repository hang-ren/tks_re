#!/usr/bin/env python3
"""《三国群侠传》资源与数据批量导出器.

Asset-format decoders are derived from TKSSuite (ziqtech/TKSSuite, CC BY-NC-SA 4.0).
This fan-remake toolchain is non-commercial and keeps that attribution.

Usage:
    python3 tools/extract_tks.py [grp|jvg|gxp|audio|text|data|all]...
"""
from __future__ import annotations

import argparse
import ast
import json
import os
import re
import shutil
import struct
import sys
import time
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "source" / "真三国群侠传"
OUT = ROOT / "extracted"
SUITE = ROOT / "tools" / "TKSSuite"
sys.path.insert(0, str(SUITE))

from editor_utils import grp_codec  # noqa: E402
from editor_utils.lzss import lzss_decompress_dat  # noqa: E402

SCREEN_W = 640


def log(*a):
    print(*a, flush=True)


# ---------------------------------------------------------------- TKT / text
def load_tkt(path: Path) -> list[dict]:
    raw = path.read_bytes()
    total, count = struct.unpack_from("<II", raw, 0)
    dec = raw[8:8 + total].translate(bytes([i ^ 0xFF for i in range(256)]))
    idsz = count * 4
    out = []
    for i in range(count):
        eid = struct.unpack_from("<i", dec, i * 4)[0]
        off = struct.unpack_from("<I", dec, idsz + i * 4)[0]
        ao = idsz * 2 + off
        if ao >= len(dec):
            continue
        end = dec.find(b"\x00", ao)
        if end < 0:
            end = len(dec)
        blob = dec[ao:end].replace(b"\x1e", b"\n")
        text = blob.decode("big5", errors="replace")
        out.append({"id": eid, "text": text})
    return out


def extract_text():
    tkt = load_tkt(SRC / "TKT.dat")
    import opencc
    cc = opencc.OpenCC("t2s")
    tc, sc = [], []
    for r in tkt:
        tc.append({"id": r["id"], "text": r["text"]})
        sc.append({"id": r["id"], "text": cc.convert(r["text"])})
    d = OUT / "text"
    d.mkdir(parents=True, exist_ok=True)
    (d / "tkt_tc.json").write_text(json.dumps(tc, ensure_ascii=False, indent=0), encoding="utf-8")
    (d / "tkt_sc.json").write_text(json.dumps(sc, ensure_ascii=False, indent=0), encoding="utf-8")
    byid = {str(r["id"]): r["text"] for r in sc}
    (d / "tkt_sc_by_id.json").write_text(json.dumps(byid, ensure_ascii=False, indent=0), encoding="utf-8")
    log(f"[text] TKT {len(sc)} entries -> tkt_tc.json / tkt_sc.json / tkt_sc_by_id.json")
    # TKD script source is XOR 0xFF Big5 text
    raw = (SRC / "TKD.dat").read_bytes()
    txt = raw.translate(bytes([i ^ 0xFF for i in range(256)])).decode("big5", errors="replace")
    (d / "tkd_tc.txt").write_text(txt, encoding="utf-8")
    defs = parse_defines(txt)
    (d / "tkd_defines_tc.json").write_text(
        json.dumps(defs, ensure_ascii=False, indent=0), encoding="utf-8")
    # simplified script copies keep the command syntax intact
    txt_sc = cc.convert(txt)
    (d / "tkd_sc.txt").write_text(txt_sc, encoding="utf-8")
    log(f"[text] TKD {len(txt)} chars, {len(defs)} DEFINE blocks")


DEFINE_RE = re.compile(r"DEFINE\s+(\d+)\s*\r?\n\s*\{", re.MULTILINE)


def parse_defines(txt: str) -> list[dict]:
    out = []
    for m in DEFINE_RE.finditer(txt):
        did = int(m.group(1))
        i = m.end() - 1  # at '{'
        depth = 0
        j = i
        while j < len(txt):
            c = txt[j]
            if c == "{":
                depth += 1
            elif c == "}":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        body = txt[i + 1:j]
        tail = txt[j + 1:j + 80].splitlines()[0] if j + 1 < len(txt) else ""
        comment = ""
        mm = re.search(r";(.*?)(?:\s*end)?\s*$", tail)
        if mm:
            comment = mm.group(1).strip()
        out.append({"id": did, "entity": did >> 16, "block": did & 0xFFFF,
                    "comment": comment, "body": body})
    return out


# ---------------------------------------------------------------- GRP images
def grp_sections(grp: Path, idx: Path):
    data = grp.read_bytes()
    ib = idx.read_bytes()
    offs = list(struct.unpack("<%dI" % (len(ib) // 4), ib))
    if offs and offs[-1] == len(data):
        offs = offs[:-1]
    return data, offs


_LUT = None


def save_rgba_png(path: Path, w: int, h: int, a565: bytes):
    import numpy as np
    global _LUT
    if _LUT is None:
        v = np.arange(65536, dtype=np.uint32)
        r5 = (v >> 11) & 0x1F
        g6 = (v >> 5) & 0x3F
        b5 = v & 0x1F
        _LUT = (((r5 << 3) | (r5 >> 2)).astype(np.uint8),
                ((g6 << 2) | (g6 >> 4)).astype(np.uint8),
                ((b5 << 3) | (b5 >> 2)).astype(np.uint8))
    r, g, b = _LUT
    v = np.frombuffer(a565, dtype="<u2")
    rgba = np.empty((w * h, 4), dtype=np.uint8)
    rgba[:, 0] = r[v]
    rgba[:, 1] = g[v]
    rgba[:, 2] = b[v]
    rgba[:, 3] = 255
    Image.fromarray(rgba.reshape(h, w, 4), "RGBA").save(path)


def extract_grp():
    d = OUT / "grp"
    names = {r["id"]: r["text"] for r in load_tkt(SRC / "TKT.dat")}
    for tag in ("SC", "WSC"):
        grp = SRC / f"{tag}.GRP"
        idx = SRC / f"{tag}.IDX"
        data, offs = grp_sections(grp, idx)
        sub = d / tag.lower()
        sub.mkdir(parents=True, exist_ok=True)
        manifest = []
        t0 = time.time()
        for i, o in enumerate(offs):
            e = offs[i + 1] if i + 1 < len(offs) else len(data)
            sec = data[o:e]
            dec = grp_codec.decode_section(sec)
            name = names.get(i + 300, "") if tag == "SC" else ""
            if dec is None:
                manifest.append({"section": i, "type": "placeholder", "size": len(sec),
                                 "name": name})
                continue
            w, h = dec["width"], dec["height"]
            base = f"{tag.lower()}_{i:03d}_{w}x{h}"
            save_rgba_png(sub / (base + ".png"), w, h, dec["A"])
            Image.frombytes("L", (w, h), dec["L1"]).save(sub / (base + "_l1.png"))
            l1_max = max(dec["L1"]) if dec["L1"] else 0
            l2info = []
            if dec["L2"] is not None:
                Image.frombytes("L", (w, h), dec["L2"]).save(sub / (base + "_l2.png"))
                l2info = sorted(set(dec["L2"]))
            manifest.append({
                "section": i, "type": "image", "scene_id": i if tag == "SC" else None,
                "name": name, "width": w, "height": h,
                "has_layer2": dec["has_layer2"], "l1_max": l1_max,
                "l2_values": l2info[:32], "image": base + ".png",
                "l1": base + "_l1.png",
                "l2": (base + "_l2.png") if dec["L2"] is not None else None,
            })
            if i % 20 == 0:
                log(f"[grp] {tag} {i}/{len(offs)} {w}x{h} {name}")
        (sub / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
        log(f"[grp] {tag}: {len(offs)} sections in {time.time()-t0:.1f}s")


# ---------------------------------------------------------------- JVG
def load_jvg(path: Path):
    data = path.read_bytes()
    if data[:4] != b"@JVG":
        raise ValueError("not @JVG")
    bc = struct.unpack_from("<I", data, 8)[0]
    off = 32
    blocks = []
    for bi in range(bc):
        if off + 32 > len(data) or data[off:off + 4] != b"@JVM":
            break
        sc = struct.unpack_from("<I", data, off + 4)[0]
        ds = struct.unpack_from("<I", data, off + 12)[0]
        s1 = off + 32
        co = [struct.unpack_from("<I", data, s1 + j * 4)[0] for j in range(sc + 1)]
        po = s1 + (sc + 1) * 4
        pal = [struct.unpack_from("<H", data, po + j * 2)[0] for j in range(256)]
        dr = po + 512
        frames = []
        for si in range(sc):
            mo = dr + co[si]
            ws = struct.unpack_from("<8H", data, mo)
            frames.append({
                "x_max": ws[0], "y_max": ws[1], "width": ws[2], "height": ws[3],
                "row_count": ws[7],
                "data": data[mo + 16:mo + co[si + 1] - co[si]],
            })
        blocks.append({"index": bi, "palette": pal, "frames": frames})
        off += 32 + (sc + 1) * 4 + 512 + ds
    return blocks


def decode_jvg_frame(enc: bytes, w: int, h: int, pal_rgb: bytes):
    total = w * h
    out = bytearray(total)
    alpha = bytearray(total)
    recs = []
    pos = 0
    while pos + 4 <= len(enc):
        sk, rw = struct.unpack_from("<HH", enc, pos)
        pos += 4
        px = enc[pos:pos + min(rw, len(enc) - pos)] if rw else b""
        pos += len(px)
        recs.append((sk, rw, px))
    if not recs:
        return bytes(out), bytes(alpha)
    simple = recs[0][0] == 0 and recs[0][1] == w and all(
        r[0] == 0 and r[1] == w for r in recs)
    if simple:
        for ri, (_, rw, px) in enumerate(recs):
            if ri >= h:
                break
            tr = h - 1 - ri
            for c in range(min(rw, len(px))):
                out[tr * w + c] = px[rw - 1 - c]
                alpha[tr * w + c] = 255
    else:
        gap = max(SCREEN_W - w, 0)
        bp = total - 1
        pg = 0
        for sa, rw, px in recs:
            rem = sa - pg
            pg = 0
            if rem < 0:
                rem = 0
            while rem > 0 and bp >= 0:
                col = (total - 1 - bp) % w
                tb = w - col
                if rem <= tb:
                    bp -= rem
                    rem = 0
                else:
                    bp -= tb
                    rem -= tb + gap
                    rem = max(rem, 0)
            cb = (total - 1 - bp) % w if bp >= 0 else 0
            al = min(rw, len(px))
            for k in range(al):
                if 0 <= bp < total:
                    out[bp] = px[k]
                    alpha[bp] = 255
                bp -= 1
            pg = gap if al > 0 and cb + al >= w else 0
    return bytes(out), bytes(alpha)


def extract_jvg():
    d = OUT / "jvg"
    d.mkdir(parents=True, exist_ok=True)
    for p in sorted(SRC.glob("*.JVG")):
        stem = p.stem
        blocks = load_jvg(p)
        sub = d / stem
        sub.mkdir(exist_ok=True)
        manifest = {"file": p.name, "blocks": []}
        t0 = time.time()
        total = 0
        for blk in blocks:
            pal = blk["palette"]
            rgb = bytearray(768)
            for i, e in enumerate(pal):
                r5, g6, b5 = (e >> 11) & 0x1F, (e >> 5) & 0x3F, e & 0x1F
                rgb[i * 3] = (r5 << 3) | (r5 >> 2)
                rgb[i * 3 + 1] = (g6 << 2) | (g6 >> 4)
                rgb[i * 3 + 2] = (b5 << 3) | (b5 >> 2)
            rt = bytes(rgb[i * 3] for i in range(256))
            gt = bytes(rgb[i * 3 + 1] for i in range(256))
            bt = bytes(rgb[i * 3 + 2] for i in range(256))
            bdir = sub / f"b{blk['index']:03d}"
            bdir.mkdir(exist_ok=True)
            bm = {"index": blk["index"], "frames": []}
            for fi, f in enumerate(blk["frames"]):
                w, h = f["width"], f["height"]
                if w <= 0 or h <= 0:
                    continue
                pix, alpha = decode_jvg_frame(f["data"], w, h, bytes(rgb))
                rgba = bytearray(w * h * 4)
                rgba[0::4] = pix.translate(rt)
                rgba[1::4] = pix.translate(gt)
                rgba[2::4] = pix.translate(bt)
                rgba[3::4] = alpha
                fn = f"f{fi:04d}.png"
                Image.frombytes("RGBA", (w, h), bytes(rgba)).save(bdir / fn)
                xm, ym = f["x_max"], f["y_max"]
                x_off = (xm - 65536 if xm >= 32768 else xm) - w + 1
                y_off = (ym - 65536 if ym >= 32768 else ym) - h + 1
                bm["frames"].append({"index": fi, "w": w, "h": h,
                                     "x_off": x_off, "y_off": y_off,
                                     "row_count": f["row_count"], "png": f"b{blk['index']:03d}/{fn}"})
                total += 1
            manifest["blocks"].append(bm)
        (sub / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False), encoding="utf-8")
        log(f"[jvg] {stem}: {len(blocks)} blocks / {total} frames in {time.time()-t0:.1f}s")


# ---------------------------------------------------------------- GXP
def extract_gxp():
    d = OUT / "gxp"
    d.mkdir(parents=True, exist_ok=True)
    for p in sorted(SRC.glob("*.gxp")):
        data = p.read_bytes()
        if data[:4] != b"JGXP":
            log(f"[gxp] skip {p.name}")
            continue
        w = ~struct.unpack_from("<i", data, 4)[0]
        h = ~struct.unpack_from("<i", data, 8)[0]
        cs = struct.unpack_from("<I", data, 12)[0]
        us = struct.unpack_from("<I", data, 48)[0]
        from editor_utils.lzss import lzss_decompress_stream
        raw = lzss_decompress_stream(data[52:48 + cs], us)
        save_rgba_png(d / (p.stem + ".png"), w, h, raw)
        log(f"[gxp] {p.name} {w}x{h}")


# ---------------------------------------------------------------- audio
def extract_audio():
    d = OUT / "audio"
    (d / "bgm").mkdir(parents=True, exist_ok=True)
    (d / "wav").mkdir(parents=True, exist_ok=True)
    for p in sorted((SRC / "Sound").glob("*.mp3")):
        shutil.copy2(p, d / "bgm" / p.name)
    for tag in ("SSF", "SWS", "SMG"):
        data, offs = grp_sections(SRC / f"{tag}.GRP", SRC / f"{tag}.IDX")
        sub = d / "wav" / tag
        sub.mkdir(parents=True, exist_ok=True)
        manifest = []
        for i, o in enumerate(offs):
            e = offs[i + 1] if i + 1 < len(offs) else len(data)
            sec = data[o:e]
            if sec[:4] != b"RIFF":
                continue
            fn = f"{i:03d}.wav"
            (sub / fn).write_bytes(sec)
            info = {"index": i, "file": fn, "bytes": len(sec)}
            if len(sec) >= 46:
                try:
                    ch, rate = struct.unpack_from("<HI", sec, 22)
                    bits = struct.unpack_from("<H", sec, 34)[0]
                    info.update({"channels": ch, "rate": rate, "bits": bits})
                except Exception:
                    pass
            manifest.append(info)
        (sub / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
        log(f"[audio] {tag}: {len(manifest)} wav")


# ---------------------------------------------------------------- data tables
def module_constants(path: Path) -> dict:
    tree = ast.parse(path.read_text(encoding="utf-8"))
    env = {}

    def ev(n):
        if isinstance(n, ast.Constant):
            return n.value
        if isinstance(n, ast.Name):
            return env[n.id]
        if isinstance(n, ast.List):
            return [ev(e) for e in n.elts]
        if isinstance(n, ast.Tuple):
            return tuple(ev(e) for e in n.elts)
        if isinstance(n, ast.Dict):
            return {ev(k): ev(v) for k, v in zip(n.keys, n.values)}
        if isinstance(n, ast.BinOp) and isinstance(n.op, ast.Add):
            return ev(n.left) + ev(n.right)
        if isinstance(n, ast.UnaryOp) and isinstance(n.op, ast.USub):
            return -ev(n.operand)
        if isinstance(n, ast.Call) and getattr(n.func, "id", "") == "list":
            return list(ev(n.args[0]))
        if isinstance(n, ast.ListComp):
            out = []
            if len(n.generators) == 1 and isinstance(n.generators[0].target, ast.Name):
                g = n.generators[0]
                tname = g.target.id
                for item in ev(g.iter):
                    env2 = dict(env)
                    env2[tname] = item
                    saved = env
                    env.update(env2)
                    out.append(ev(n.elt))
                    env.clear()
                    env.update(saved)
            return out
        raise ValueError(type(n).__name__)

    for node in tree.body:
        if isinstance(node, ast.Assign):
            for t in node.targets:
                if isinstance(t, ast.Name):
                    try:
                        env[t.id] = ev(node.value)
                    except Exception:
                        pass
    return env


def collect_field_names(env: dict) -> dict:
    """env 中所有 (name, byte_offset, ...) 字段元组 -> {name: byte_offset}"""
    out = {}
    for k, v in env.items():
        if not isinstance(v, (list, tuple)) or len(v) < 1:
            continue
        if not k.endswith("FIELDS"):
            continue
        for item in v:
            if isinstance(item, (list, tuple)) and len(item) >= 2 \
                    and isinstance(item[0], str) and isinstance(item[1], int):
                out.setdefault(item[0], item[1])
    return out


def i16s(buf: bytes) -> list[int]:
    return list(struct.unpack("<%dh" % (len(buf) // 2), buf))


def named_records(dec: bytes, rec_size: int, fields: dict, extra=()):
    n = len(dec) // rec_size
    out = []
    for i in range(n):
        vals = i16s(dec[i * rec_size:(i + 1) * rec_size])
        rec = {"index": i}
        for name, off in fields.items():
            if 0 <= off // 2 < len(vals):
                rec[name] = vals[off // 2]
        for name, off, size, signed in extra:
            if off + size <= rec_size:
                rec[name] = int.from_bytes(dec[i * rec_size + off:i * rec_size + off + size],
                                           "little", signed=signed)
        out.append(rec)
    return out


def extract_data():
    d = OUT / "data"
    rawdir = d / "raw"
    rawdir.mkdir(parents=True, exist_ok=True)

    def dec_dat(name, filename=None):
        raw = (SRC / (filename or (name + ".dat"))).read_bytes()
        (rawdir / (name + ".dat")).write_bytes(raw)
        return lzss_decompress_dat(raw)

    # --- items (600 x 64)
    env = module_constants(SUITE / "item_editor" / "item_editor.py")
    item_fields = collect_field_names(env)
    dec = dec_dat("TKItem")
    items = named_records(dec, 64, item_fields)
    for r in items:  # price lives at bytes 62..63
        r["price"] = struct.unpack_from("<h", dec, r["index"] * 64 + 62)[0]
    (d / "tkitem.json").write_text(json.dumps(items, ensure_ascii=False), encoding="utf-8")
    log(f"[data] TKItem {len(items)} records, {len(item_fields)} named fields")

    # --- skills (350 x 94)
    env = module_constants(SUITE / "skill_editor" / "skill_editor.py")
    skill_fields = collect_field_names(env)
    # TREE_FIELDS 由编辑器用循环拼出，collect_field_names 收不到，这里显式补 8 组
    for i in range(8):
        skill_fields.setdefault("ref_skill%d" % i, 8 + i * 4)
        skill_fields.setdefault("ref_type%d" % i, 10 + i * 4)
    dec = dec_dat("TKSkill")
    skills = named_records(dec, 94, skill_fields)
    (d / "tkskill.json").write_text(json.dumps(skills, ensure_ascii=False), encoding="utf-8")
    log(f"[data] TKSkill {len(skills)} records, {len(skill_fields)} named fields")

    # --- kon (650 x 40)
    env = module_constants(SUITE / "kon_editor" / "kon_editor.py")
    kon_fields = collect_field_names(env)
    dec = dec_dat("TKKon")
    kons = named_records(dec, 40, kon_fields)
    (d / "tkkon.json").write_text(json.dumps(kons, ensure_ascii=False), encoding="utf-8")
    log(f"[data] TKKon {len(kons)} records")

    # --- shop (240 x 8)
    dec = dec_dat("TKShop")
    shops = []
    for i in range(len(dec) // 8):
        area, ref, cond = struct.unpack_from("<hhh", dec, i * 8)
        shops.append({"index": i, "area_id": area, "item_ref": ref,
                      "condition": cond, "display": dec[i * 8 + 6],
                      "reserved": dec[i * 8 + 7]})
    (d / "tkshop.json").write_text(json.dumps(shops, ensure_ascii=False), encoding="utf-8")
    log(f"[data] TKShop {len(shops)} records")

    # --- WarPC (143 x 1054)
    sys.path.insert(0, str(SUITE / "warpc_editor"))
    import warpc_schema
    warpc_fields = {n: o for n, o, _l, _c in warpc_schema.ALL_NAMED_FIELDS}
    dec = dec_dat("WarPC")
    chars = named_records(dec, 1054, warpc_fields)
    for r in chars:
        vals = i16s(dec[r["index"] * 1054:(r["index"] + 1) * 1054])
        r["_raw16"] = vals
    (d / "warpc.json").write_text(json.dumps(chars, ensure_ascii=False), encoding="utf-8")
    log(f"[data] WarPC {len(chars)} records, {len(warpc_fields)} named fields")

    # --- WarData (219 x 498, uncompressed)
    wd = (SRC / "WarData.dat").read_bytes()
    wards = []
    for i in range(len(wd) // 498):
        c = wd[i * 498:(i + 1) * 498]
        r = {"index": i, "battle_id": i, "flags": c[0],
             "must_chars": list(c[2:8]),
             "battle_name_id": struct.unpack_from("<H", c, 30)[0],
             "map_id": struct.unpack_from("<H", c, 32)[0],
             "enemy_ids": list(struct.unpack_from("<18H", c, 34)),
             "enemy_lv": list(c[70:88]), "enemy_power": list(c[88:106]),
             "enemy_lv_range": list(struct.unpack_from("<36b", c, 106)),
             "enemy_xy": list(struct.unpack_from("<36b", c, 142)),
             "ally_xy": list(struct.unpack_from("<12b", c, 178)),
             "enemy_delay": list(c[190:208]), "ally_facing": list(c[208:214]),
             "trap_xy": list(struct.unpack_from("<56b", c, 214)),
             "trap_pwr": list(c[270:326]),
             "trea_sub": list(struct.unpack_from("<10H", c, 326)),
             "trea_quant": list(struct.unpack_from("<20H", c, 346)),
             "trap_type": list(struct.unpack_from("<28H", c, 386)),
             "enemy_flags": list(struct.unpack_from("<18H", c, 442)),
             "lv_spread_lo": c[478], "lv_spread_hi": c[480],
             "battle_turn_limit": struct.unpack_from("<H", c, 482)[0]}
        wards.append(r)
    (d / "wardata.json").write_text(json.dumps(wards, ensure_ascii=False), encoding="utf-8")
    log(f"[data] WarData {len(wards)} records")

    # --- WarWay (100 x 32x32)
    ww = (SRC / "WarWay.dat").read_bytes()
    ways = []
    for i in range(len(ww) // 1024):
        grid = list(ww[i * 1024:(i + 1) * 1024])
        ways.append({"map_id": i, "grid": grid})
    (d / "warway.json").write_text(json.dumps(ways), encoding="utf-8")
    log(f"[data] WarWay {len(ways)} grids")

    # --- TKAct (650 x 784)
    act = (SRC / "TKAct.dat").read_bytes()
    entries = []
    for i in range(len(act) // 784):
        c = act[i * 784:(i + 1) * 784]
        entries.append({
            "index": i,
            "dirs": [list(c[d * 8:d * 8 + 8]) for d in range(4)],
            "param16": list(struct.unpack_from("<24h", c, 32)),
            "layers": [list(struct.unpack_from("<40h", c, 80 + s * 80)) for s in range(8)],
            "tail": list(struct.unpack_from("<32h", c, 720)),
        })
    (d / "tkact.json").write_text(json.dumps(entries), encoding="utf-8")
    log(f"[data] TKAct {len(entries)} entries")

    # --- TKMat (6000 x 384)
    sys.path.insert(0, str(SUITE / "mat_editor"))
    import mat_dat_io
    sys.path.insert(0, str(SUITE))
    mats = mat_dat_io.load_mat(str(SRC / "TKMat.Dat"))
    named = []
    for rec in mats:
        if not rec.get("_has_data"):
            continue
        dw = [rec.get(f"d{i}", 0) for i in range(96)]
        named.append({
            "index": rec["index"], "type": dw[0], "scene": dw[1], "flags": dw[2],
            "wait": dw[3], "tick": dw[4], "cursor": dw[8], "anim_set": dw[9],
            "x": dw[10], "y": dw[11], "dir": dw[13], "frame": dw[14],
            "interact_dist": dw[15], "frames_total": dw[16],
            "box": dw[18:22], "priority": dw[22], "blend": dw[24],
            "blend_param": dw[25], "sprite_off": dw[26:28], "text_color": dw[28],
            "max_abc": dw[30:33], "cur_abc": dw[33:36], "head_abc": dw[39:42],
            "script_pc": dw[42], "saved_pc": dw[43], "defunit": dw[44],
            "cond": dw[50], "dir_mask": dw[51], "target": dw[52],
            "target_x": dw[53], "target_y": dw[54], "shadow": dw[55],
            "extra": dw[56:62], "sub_anim": dw[64:66], "end_frame": dw[69],
            "moving": dw[70], "raw": dw,
        })
    (d / "tkmat.json").write_text(json.dumps(named, ensure_ascii=False), encoding="utf-8")
    log(f"[data] TKMat {len(named)} non-empty entities")

    # --- TKDefUnit (5000 x 16)
    du = (SRC / "TKDefUnit.dat").read_bytes()
    defs = []
    for i in range(len(du) // 16):
        a, b, c, d_ = struct.unpack_from("<4i", du, i * 16)
        if a or b or c or d_:
            defs.append({"index": i, "define_id": a, "ptr": b, "unk2": c, "next": d_})
    (d / "tkdefunit.json").write_text(json.dumps(defs), encoding="utf-8")
    log(f"[data] TKDefUnit {len(defs)} non-empty")

    # --- TKObj = ending AVI
    (OUT / "video").mkdir(parents=True, exist_ok=True)
    shutil.copy2(SRC / "TKObj.dat", OUT / "video" / "TKObj.avi")
    log("[data] TKObj.dat -> video/TKObj.avi")

    # --- DEFCMD
    shutil.copy2(SRC / "DEFCMD.LST", d / "DEFCMD.LST")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("what", nargs="*", default=["all"])
    args = ap.parse_args()
    what = args.what
    if "all" in what:
        what = ["grp", "jvg", "gxp", "audio", "text", "data"]
    OUT.mkdir(exist_ok=True)
    if "text" in what:
        extract_text()
    if "grp" in what:
        extract_grp()
    if "jvg" in what:
        extract_jvg()
    if "gxp" in what:
        extract_gxp()
    if "audio" in what:
        extract_audio()
    if "data" in what:
        extract_data()


if __name__ == "__main__":
    main()