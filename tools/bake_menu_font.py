#!/usr/bin/env python3
"""Bake FONT9696 glyphs into alpha atlases for the Godot menu.

The original menu renders text with FONT9696 (Big5 bitmap font).  Godot cannot
read that format directly, so we pre-render every glyph used by the game text
into a grayscale+alpha atlas plus a metrics JSON.

Output (inside the project, no external links):
    game/art/font/menu24.png / menu24.json
    game/art/font/desc16.png / desc16.json
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools" / "TKSSuite"))

from tks_book.game_font import GameFont  # noqa: E402

FONT_PATH = ROOT / "source" / "真三国群侠传" / "FONT9696"
TEXT_DIR = ROOT / "game" / "assets" / "text"
OUT_DIR = ROOT / "game" / "art" / "font"

MENU_LABELS = (
    "狀態技能物品裝備隊伍系統"
    "生命內力等級經驗升級攻擊防禦命中閃避速度幸運悟性移動技能點數"
    "勝場數敗敵完成任務特殊收納靈魂獸元智慧仁德勇氣醫術"
    "團隊記事功績歷史解散存檔讀檔取消返回金錢兩用時"
    "兵法定身陷阱陣勢"
    "第頁共年月日　"
    "天翔主角玩家名稱"
    "一二三四五六七八九十零百千萬"
    "＋－＝％／＼（）【】〈〉、。，：；！？"
)


def collect_chars() -> set[str]:
    chars = set(MENU_LABELS)
    for name in ("tkt_tc.json", "tkt_sc.json"):
        rows = json.loads((TEXT_DIR / name).read_text(encoding="utf-8"))
        for row in rows:
            chars.update(row["text"])
    for name in ("tkitem.json", "tkskill.json", "warpc.json", "wardata.json"):
        records = json.loads((ROOT / "game" / "assets" / "data" / name).read_text(encoding="utf-8"))
        for record in records:
            for key, value in record.items():
                if key.endswith("_id") and isinstance(value, int) and 0 < value < 100000:
                    text = chars_by_id.get(value)
                    if text:
                        chars.update(text)
    chars.update(chr(c) for c in range(0x20, 0x7F))
    chars.discard("\x00")
    chars.discard("\ufffd")
    chars.discard("\n")
    chars.discard("\r")
    return chars


def load_text_table() -> dict[int, str]:
    rows = json.loads((TEXT_DIR / "tkt_tc.json").read_text(encoding="utf-8"))
    return {int(row["id"]): row["text"] for row in rows}


def load_simplified_table() -> dict[int, str]:
    rows = json.loads((TEXT_DIR / "tkt_sc.json").read_text(encoding="utf-8"))
    return {int(row["id"]): row["text"] for row in rows}


def build_s2t_map() -> dict[str, str]:
    """Align simplified/traditional text per id to map SC chars onto TC glyphs."""
    mapping: dict[str, str] = {}
    for text_id, sc_text in simplified.items():
        tc_text = traditional.get(text_id, "")
        if len(sc_text) != len(tc_text):
            continue
        for sc_ch, tc_ch in zip(sc_text, tc_text):
            if sc_ch != tc_ch and sc_ch not in mapping:
                mapping[sc_ch] = tc_ch
    return mapping


chars_by_id = load_text_table()
traditional = chars_by_id
simplified = load_simplified_table()
s2t = build_s2t_map()


def glyph_alpha(font: GameFont, ch: str, size: int, font_type: int):
    try:
        bs = ch.encode("big5")
    except UnicodeEncodeError:
        return None
    half = False
    if len(bs) == 1:
        code, half = bs[0], True
    else:
        code = (bs[0] << 8) | bs[1]
    alpha = font.glyph_alpha(code, font_type, size, half)
    if alpha is None:
        return None
    return np.asarray(alpha, dtype=np.uint8)


def bake(font: GameFont, chars: set[str], size: int, atlas_w: int, name: str) -> None:
    # Keep the original logical size while retaining a higher-resolution glyph mask.
    render_scale = 2
    render_size = size * render_scale
    pad = render_scale
    cell = render_size + pad
    cols = atlas_w // cell
    entries: dict[str, list[int]] = {}
    glyphs: list[tuple[str, np.ndarray, int, int]] = []
    for ch in sorted(chars):
        alpha = glyph_alpha(font, ch, render_size, 0 if size == 16 else 2)
        advance = size
        width = render_size
        if alpha is None:
            continue
        if len(ch.encode("big5")) == 1:
            advance = size // 2
            width = alpha.shape[1]
        glyphs.append((ch, alpha, width, advance))
    rows = (len(glyphs) + cols - 1) // cols
    atlas_h = max(1, rows * cell)
    # grow atlas width if needed
    atlas = np.zeros((atlas_h, atlas_w, 4), dtype=np.uint8)
    for index, (ch, alpha, width, advance) in enumerate(glyphs):
        gx = (index % cols) * cell
        gy = (index // cols) * cell
        h = min(render_size, alpha.shape[0])
        w = min(width, alpha.shape[1])
        a = alpha[:h, :w].astype(np.uint16) * 8  # 0..32 -> 0..255
        a = np.clip(a, 0, 255).astype(np.uint8)
        atlas[gy:gy + h, gx:gx + w, 0] = 255
        atlas[gy:gy + h, gx:gx + w, 1] = 255
        atlas[gy:gy + h, gx:gx + w, 2] = 255
        atlas[gy:gy + h, gx:gx + w, 3] = a
        entries[ch] = [gx, gy, w, h, advance]
    # Simplified characters reuse the traditional glyph (aligned TKT ids).
    for sc_ch, tc_ch in s2t.items():
        if sc_ch in entries:
            continue
        src = entries.get(tc_ch)
        if src is not None:
            entries[sc_ch] = list(src)
    # opencc fallback for simplified chars absent from the Big5 font.
    try:
        import opencc
        cc = opencc.OpenCC("s2t")
    except Exception:
        cc = None
    if cc is not None:
        for ch in sorted(chars):
            if ch in entries:
                continue
            converted = cc.convert(ch)
            if len(converted) != 1:
                continue
            src = entries.get(converted)
            if src is not None:
                entries[ch] = list(src)
    image = Image.fromarray(atlas, "RGBA")
    image.save(OUT_DIR / f"{name}.png", optimize=True)
    metrics = {
        "size": size,
        "render_scale": render_scale,
        "cell": cell,
        "atlas": [atlas_w, atlas_h],
        "glyphs": entries,
    }
    (OUT_DIR / f"{name}.json").write_text(
        json.dumps(metrics, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    print(f"{name}: {len(glyphs)} glyphs atlas {atlas_w}x{atlas_h} -> {OUT_DIR}")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    chars = collect_chars()
    print(f"unique chars: {len(chars)}")
    font = GameFont(str(FONT_PATH))
    bake(font, chars, 24, 4096, "menu24")
    bake(font, chars, 16, 4096, "desc16")
    font.close()


if __name__ == "__main__":
    main()
