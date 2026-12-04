#!/usr/bin/env python3
"""Build the first battle-HUD concept sheet with PhotoCraft's headless CLI."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path


ROOT = Path(__file__).resolve().parents[4]
OUT = Path(__file__).resolve().parent
ASSETS = OUT / "assets"
CLI = "/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli"

INK = [0.030, 0.044, 0.037, 0.95]
INK_SOFT = [0.055, 0.074, 0.061, 0.92]
GOLD = "#D6B46A"
GOLD_SOFT = "#A88F5D"
GOLD_BRIGHT = "#F1D89B"
PARCHMENT = "#F2E5C9"
MUTED = "#B9AA8B"
DIM = "#827A66"
JADE = "#72AD91"
JADE_DARK = "#24483C"
VERMILION = "#CC6150"
VERMILION_DARK = "#4A1D19"


def gradient(stops: list[list], angle: float = 90.0) -> dict:
    return {"gradient": {"stops": stops, "angle": angle, "style": "linear"}}


class Builder:
    def __init__(self) -> None:
        self.args = [CLI, "run", "--new",
                     json.dumps({"width": 1920, "height": 1440,
                                 "background": "#0A100D",
                                 "name": "battle_hud_redesign"})]

    def cmd(self, command: str, params: dict) -> None:
        self.args.extend(["--cmd", command, "--params",
                          json.dumps(params, ensure_ascii=False,
                                     separators=(",", ":"))])

    def shape(self, name: str, rect: list[float], *, kind: str = "roundedRect",
              radii: float | list[float] = 0, fill=INK,
              stroke: dict | None = None, sides: int = 5,
              star_ratio: float = 0.5) -> None:
        params = {"kind": kind, "rect": rect, "name": name, "fill": fill}
        if kind == "roundedRect":
            params["radii"] = radii
        if kind == "star":
            params["sides"] = sides
            params["starRatio"] = star_ratio
        if stroke is not None:
            params["stroke"] = stroke
        self.cmd("shape.create", params)

    def box(self, name: str, rect: list[float], radius: float, fill,
            outline: str | None = None, width: float = 1.5,
            shadow: bool = False) -> None:
        stroke = None
        if outline:
            stroke = {"width": width, "color": outline,
                      "align": "inside", "opacity": 100}
        self.shape(name, rect, kind="roundedRect", radii=radius,
                   fill=fill, stroke=stroke)
        if shadow:
            self.cmd("layer.layerStyle.dropShadow", {
                "layer": name, "color": "#000000", "opacity": 52,
                "blend": "multiply", "angle": 90, "distance": 9,
                "spread": 8, "size": 18,
            })

    def line(self, name: str, start: list[float], end: list[float],
             color: str = GOLD_SOFT, width: float = 1.5,
             opacity: float = 100) -> None:
        self.shape(name, [0, 0, 1, 1], kind="line", fill=None,
                   stroke={"width": width, "color": color,
                           "align": "center", "opacity": opacity,
                           "cap": "round"})
        # shape.create expects from/to for lines, not rect.
        params = self.args[-1]
        data = json.loads(params)
        data["from"] = start
        data["to"] = end
        data.pop("rect", None)
        self.args[-1] = json.dumps(data, ensure_ascii=False,
                                   separators=(",", ":"))

    def text(self, name: str, x: float, baseline: float, value: str, *,
             font: str = "Noto Sans CJK SC", size: float = 20,
             color: str = PARCHMENT, tracking: float = 0,
             shadow: bool = False, box: list[float] | None = None,
             align: str = "left") -> None:
        params = {"x": x, "y": baseline, "text": value, "font": font,
                  "size": size, "color": color, "name": name,
                  "tracking": tracking}
        if box is not None:
            params.pop("x", None)
            params.pop("y", None)
            params["box"] = box
            params["align"] = align
        self.cmd("type.create", params)
        if shadow:
            self.cmd("layer.layerStyle.dropShadow", {
                "layer": name, "color": "#000000", "opacity": 58,
                "blend": "multiply", "angle": 90, "distance": 3,
                "spread": 12, "size": 7,
            })

    def place(self, path: Path, scale: float, center: list[float]) -> None:
        self.cmd("file.placeEmbedded", {
            "path": str(path), "scale": scale, "center": center,
            "smartObject": False,
        })

    def stroke_layer(self, layer: str, color: str, size: float,
                     position: str = "inside") -> None:
        self.cmd("layer.layerStyle.stroke", {
            "layer": layer, "size": size, "position": position,
            "color": color,
        })

    def glow(self, layer: str, color: str, size: float,
             opacity: float = 45) -> None:
        self.cmd("layer.layerStyle.outerGlow", {
            "layer": layer, "color": color, "opacity": opacity,
            "blend": "screen", "technique": "softer", "spread": 8,
            "size": size,
        })


def corner_marks(b: Builder, prefix: str, left: float, top: float,
                 right: float, bottom: float, length: float = 30) -> None:
    b.line(f"{prefix}_corner_tl_h", [left, top], [left + length, top],
           GOLD_SOFT, 1.2, 65)
    b.line(f"{prefix}_corner_tl_v", [left, top], [left, top + length],
           GOLD_SOFT, 1.2, 65)
    b.line(f"{prefix}_corner_br_h", [right, bottom], [right - length, bottom],
           GOLD_SOFT, 1.2, 65)
    b.line(f"{prefix}_corner_br_v", [right, bottom], [right, bottom - length],
           GOLD_SOFT, 1.2, 65)


def icon_sword(b: Builder, cx: float, cy: float, color: str,
               width: float = 2.6) -> None:
    b.line("icon_sword_blade", [cx - 13, cy + 17], [cx + 12, cy - 18],
           color, width)
    b.line("icon_sword_guard", [cx - 11, cy - 1], [cx + 2, cy + 10],
           color, width)
    b.line("icon_sword_grip", [cx - 15, cy + 20], [cx - 8, cy + 13],
           color, width)


def icon_star(b: Builder, cx: float, cy: float, color: str) -> None:
    b.shape("icon_skill_star", [cx - 17, cy - 17, 34, 34], kind="star",
            sides=5, star_ratio=0.45, fill=None,
            stroke={"width": 2.0, "color": color, "align": "center"})


def icon_pouch(b: Builder, cx: float, cy: float, color: str) -> None:
    b.shape("icon_item_pouch", [cx - 14, cy - 9, 28, 23], kind="roundedRect",
            radii=7, fill=None,
            stroke={"width": 1.8, "color": color, "align": "center"})
    b.line("icon_item_tie", [cx - 7, cy - 10], [cx + 7, cy - 10],
           color, 1.8)
    b.line("icon_item_knot", [cx + 4, cy - 13], [cx + 10, cy - 18],
           color, 1.6)


def icon_shield(b: Builder, cx: float, cy: float, color: str) -> None:
    b.cmd("shape.create", {
        "name": "icon_defend_shield", "kind": "path", "fill": None,
        "stroke": {"width": 2.0, "color": color, "align": "center",
                   "join": "round"},
        "path": {"subpaths": [{"closed": True, "opacity": 100,
                              "knots": [[cx - 16, cy - 16],
                                        [cx + 16, cy - 16],
                                        [cx + 14, cy + 5],
                                        [cx, cy + 18],
                                        [cx - 14, cy + 5]]}]},
    })


def icon_move(b: Builder, cx: float, cy: float, color: str) -> None:
    b.line("icon_move_shaft", [cx - 13, cy + 12], [cx + 11, cy - 12],
           color, 2.0)
    b.line("icon_move_head_a", [cx + 2, cy - 12], [cx + 12, cy - 12],
           color, 2.0)
    b.line("icon_move_head_b", [cx + 12, cy - 12], [cx + 12, cy - 2],
           color, 2.0)


def icon_retreat(b: Builder, cx: float, cy: float, color: str) -> None:
    for offset in (-5, 6):
        b.line(f"icon_retreat_{offset}_a", [cx + offset, cy - 10],
               [cx + offset + 12, cy], color, 1.9)
        b.line(f"icon_retreat_{offset}_b", [cx + offset + 12, cy],
               [cx + offset, cy + 10], color, 1.9)


def build() -> None:
    b = Builder()

    # Battlefield and legibility fades.
    b.place(ASSETS / "battlefield.png", 100, [960, 720])
    b.shape("fade_top", [0, 0, 1920, 420],
            kind="rect", fill=gradient([[0, [0.015, 0.030, 0.024, 0.92]],
                                        [0.62, [0.015, 0.030, 0.024, 0.32]],
                                        [1, [0.015, 0.030, 0.024, 0.0]]]))
    b.shape("fade_bottom", [0, 980, 1920, 460],
            kind="rect", fill=gradient([[0, [0.010, 0.020, 0.016, 0.0]],
                                        [0.55, [0.010, 0.020, 0.016, 0.42]],
                                        [1, [0.010, 0.020, 0.016, 0.88]]]))
    b.shape("fade_left", [0, 0, 530, 1440],
            kind="rect", fill=gradient([[0, [0.010, 0.020, 0.016, 0.46]],
                                        [1, [0.010, 0.020, 0.016, 0.0]]],
                                       angle=0))

    # Selection / target rings on the board.
    b.shape("ring_target", [1286, 414, 184, 58], kind="ellipse", fill=None,
            stroke={"width": 2.8, "color": VERMILION, "align": "center",
                    "opacity": 88})
    b.line("target_tick_top", [1378, 402], [1378, 420], VERMILION, 2.2, 80)
    b.line("target_tick_bottom", [1378, 474], [1378, 490], VERMILION, 2.2, 80)

    # Current actor card.
    b.box("actor_panel", [24, 24, 456, 212], 22,
          gradient([[0, [0.072, 0.094, 0.079, 0.96]],
                    [1, [0.020, 0.033, 0.027, 0.95]]]),
          GOLD_SOFT, 1.8, True)
    b.line("actor_highlight", [44, 25], [460, 25], GOLD_BRIGHT, 1.0, 28)
    corner_marks(b, "actor", 40, 40, 464, 220, 28)
    b.box("actor_portrait_back", [46, 46, 156, 156], 18, [0.02, 0.03, 0.025, 1.0],
          "#8F7B52", 2.2, True)
    b.place(ASSETS / "hero_card.png", 100, [124, 124])
    b.stroke_layer("hero_card", GOLD_SOFT, 1.2, "inside")
    b.box("actor_now_pill", [46, 30, 118, 27], 8,
          [0.84, 0.70, 0.43, 0.98], None, 0, True)
    b.text("actor_now_text", 56, 49, "当 前 行 动", font="Noto Sans CJK SC",
           size=13, color="#1A150D")
    b.text("actor_name", 226, 106, "天翔", font="Songti SC", size=58,
           color=PARCHMENT, tracking=20, shadow=True)
    b.text("actor_sub", 228, 139, "游 侠   ·   Lv.12", size=17,
           color=MUTED, tracking=30)
    b.line("actor_divider", [226, 151], [436, 151], GOLD_SOFT, 1.0, 28)
    b.text("hp_label", 226, 177, "气血", size=14, color=GOLD_SOFT)
    b.text("hp_value", 352, 177, "356 / 380", size=14, color=PARCHMENT)
    b.box("hp_bg", [226, 184, 210, 11], 5, [0.22, 0.10, 0.09, 0.92],
          "#6E4938", 1.0)
    b.box("hp_fill", [226, 184, 197, 11], 5,
          gradient([[0, "#78B88A"], [1, "#3D8467"]], 0), None, 0)
    b.line("hp_shine", [232, 186], [416, 186], "#DDF1D2", 1.0, 45)
    b.text("mp_label", 226, 213, "内力", size=14, color=GOLD_SOFT)
    b.text("mp_value", 352, 213, "84 / 120", size=14, color=PARCHMENT)
    b.box("mp_bg", [226, 220, 210, 7], 3, [0.07, 0.13, 0.18, 0.92],
          "#435267", 0.8)
    b.box("mp_fill", [226, 220, 147, 7], 3,
          gradient([[0, "#6FA5C9"], [1, "#3C6B97"]], 0), None, 0)

    # Turn-order ribbon.
    b.box("order_panel", [492, 24, 1404, 132], 20,
          gradient([[0, [0.062, 0.083, 0.069, 0.96]],
                    [1, [0.018, 0.030, 0.024, 0.95]]]),
          GOLD_SOFT, 1.8, True)
    b.line("order_highlight", [512, 25], [1876, 25], GOLD_BRIGHT, 1.0, 28)
    corner_marks(b, "order", 506, 38, 1882, 143, 28)
    b.line("order_header_rule", [690, 44], [690, 138], GOLD_SOFT, 1.2, 45)
    b.line("order_spine", [706, 92], [1570, 92], GOLD_SOFT, 2.0, 30)
    b.line("order_header_accent", [518, 48], [518, 134], GOLD, 3.0, 72)
    b.text("order_title_1", 548, 82, "行动", font="Songti SC", size=32,
           color=GOLD_BRIGHT, tracking=30, shadow=True)
    b.text("order_title_2", 548, 121, "序列", font="Songti SC", size=32,
           color=GOLD_BRIGHT, tracking=30, shadow=True)
    b.text("order_meta", 548, 145, "T U R N   O R D E R", size=9,
           color=DIM, tracking=10)

    # Current turn slot.
    b.box("slot_now", [706, 40, 136, 104], 14,
          gradient([[0, [0.095, 0.150, 0.117, 0.98]],
                    [1, [0.033, 0.064, 0.052, 0.97]]]),
          GOLD, 2.4, True)
    b.glow("slot_now", "#D8AA57", 13, 38)
    b.place(ASSETS / "hero_queue.png", 100, [774, 80])
    b.stroke_layer("hero_queue", GOLD_BRIGHT, 1.4, "inside")
    b.box("slot_now_pill", [718, 28, 82, 24], 7,
          [0.85, 0.70, 0.42, 0.98], None, 0, True)
    b.text("slot_now_text", 730, 46, "当 前", size=12, color="#19130A")
    b.text("slot_now_name", 758, 137, "天翔", font="Songti SC", size=16,
           color=GOLD_BRIGHT, tracking=15)

    slots = [
        ("02", 856, ASSETS / "cao_queue.png",
         "ally"),
        ("03", 986, ASSETS / "enemy_queue_0.png", "enemy"),
        ("04", 1116, ASSETS / "guan_queue.png",
         "ally"),
        ("05", 1246, ASSETS / "enemy_queue_1.png", "enemy"),
        ("06", 1376, ASSETS / "enemy_queue_2.png", "enemy"),
    ]
    for number, x, image, faction in slots:
        edge = JADE if faction == "ally" else VERMILION
        base = [0.040, 0.075, 0.060, 0.96] if faction == "ally" else [
            0.088, 0.043, 0.038, 0.96]
        b.box(f"slot_{number}", [x, 52, 114, 88], 12, base, edge, 1.5, True)
        b.place(image, 100, [x + 57, 92])
        b.stroke_layer(image.stem, edge, 1.2, "inside")
        b.text(f"slot_{number}_no", x + 47, 136, number, size=12,
               color=GOLD_SOFT, tracking=10)

    # Round and weather badge.
    b.box("round_panel", [1584, 44, 288, 92], 14,
          gradient([[0, [0.060, 0.072, 0.056, 0.95]],
                    [1, [0.028, 0.038, 0.030, 0.95]]]),
          "#796C4E", 1.2, True)
    b.line("round_accent", [1602, 58], [1602, 122], GOLD, 2.4, 70)
    b.text("round_label", 1620, 82, "第 3 回 合", font="Songti SC",
           size=25, color=GOLD_BRIGHT, tracking=25)
    b.text("weather_label", 1622, 113, "晴   ·   午时", size=15,
           color=MUTED, tracking=35)
    b.shape("sun_disc", [1806, 72, 28, 28], kind="ellipse",
            fill="#D5A94E", stroke=None)
    b.glow("sun_disc", "#E8B95C", 12, 45)
    for index, (x1, y1, x2, y2) in enumerate([
        (1820, 62, 1820, 68), (1820, 104, 1820, 110),
        (1796, 86, 1802, 86), (1838, 86, 1844, 86),
    ]):
        b.line(f"sun_ray_{index}", [x1, y1], [x2, y2], "#D5A94E", 1.8, 80)

    # Target intelligence card.
    b.box("target_panel", [1512, 772, 384, 188], 18,
          gradient([[0, [0.110, 0.052, 0.044, 0.94]],
                    [1, [0.045, 0.026, 0.024, 0.95]]]),
          "#A44C3F", 1.6, True)
    b.line("target_accent", [1528, 790], [1528, 940], VERMILION, 2.8, 78)
    b.box("target_icon_back", [1538, 792, 98, 98], 12,
          [0.035, 0.025, 0.022, 0.96], "#8B4A3F", 1.4, True)
    b.place(ASSETS / "target_face.png", 100, [1587, 841])
    b.stroke_layer("target_face", "#B95A4A", 1.2, "inside")
    b.text("target_tag", 1840, 793, "目 标", size=10, color="#DFA48F",
           tracking=20)
    b.text("target_name", 1654, 824, "赤豆妖", font="Songti SC", size=31,
           color="#F5D9C9", tracking=12, shadow=True)
    b.text("target_sub", 1656, 849, "等级 3   ·   妖兽", size=14,
           color="#C99882", tracking=18)
    b.text("target_hp_label", 1656, 875, "气血", size=13, color="#D9AA92")
    b.text("target_hp_value", 1772, 875, "34 / 48", size=13,
           color="#F3D9CB")
    b.box("target_hp_bg", [1656, 882, 208, 9], 4,
          [0.16, 0.055, 0.050, 0.95], "#71352E", 0.8)
    b.box("target_hp_fill", [1656, 882, 147, 9], 4,
          gradient([[0, "#D76B59"], [1, "#9D3F34"]], 0), None, 0)
    b.box("target_tag_weak", [1656, 904, 96, 28], 8,
          [0.20, 0.060, 0.045, 0.82], "#A04B3C", 1.0)
    b.text("target_tag_weak_text", 1666, 923, "弱点 · 火", size=13,
           color="#F0B69C")
    b.box("target_tag_burn", [1760, 904, 92, 28], 8,
          [0.20, 0.060, 0.045, 0.82], "#A04B3C", 1.0)
    b.text("target_tag_burn_text", 1770, 923, "灼烧 2", size=13,
           color="#F0B69C")

    # Command deck.
    b.box("command_panel", [1432, 1010, 464, 410], 22,
          gradient([[0, [0.070, 0.088, 0.072, 0.97]],
                    [1, [0.019, 0.031, 0.025, 0.96]]]),
          GOLD_SOFT, 1.8, True)
    b.line("command_highlight", [1452, 1011], [1876, 1011], GOLD_BRIGHT, 1.0, 26)
    corner_marks(b, "command", 1448, 1026, 1880, 1404, 28)
    b.text("command_title", 1462, 1060, "战 斗 指 令", font="Songti SC",
           size=24, color=GOLD_BRIGHT, tracking=25, shadow=True)
    b.text("command_action", 1464, 1094, "攻 击", font="Songti SC", size=19,
           color=GOLD, tracking=15)
    b.text("command_action_sub", 1536, 1094, "选择目标 · 近战", size=13,
           color=MUTED, tracking=10)
    b.line("command_divider", [1460, 1108], [1868, 1108], GOLD_SOFT, 1.0, 35)

    def tile(name: str, label: str, sub: str, x: float, y: float,
             selected: bool = False) -> None:
        fill = (gradient([[0, [0.105, 0.180, 0.140, 0.98]],
                          [1, [0.038, 0.088, 0.067, 0.98]]])
                if selected else [0.042, 0.058, 0.047, 0.86])
        edge = GOLD if selected else "#6B6047"
        b.box(f"command_{name}", [x, y, 194, 78], 12, fill, edge,
              2.0 if selected else 1.1, True)
        if selected:
            b.glow(f"command_{name}", "#D3A34E", 10, 30)
        b.text(f"command_{name}_label", x + 22, y + 45, label,
               font="Songti SC", size=26,
               color=GOLD_BRIGHT if selected else "#D4C4A1",
               tracking=18)
        b.text(f"command_{name}_sub", x + 22, y + 66, sub, size=11,
               color=GOLD_SOFT if selected else DIM, tracking=12)
        return x + 157, y + 39

    cx, cy = tile("attack", "攻 击", "A  ·  近战", 1460, 1122, True)
    icon_sword(b, cx, cy, GOLD_BRIGHT, 2.7)
    cx, cy = tile("skill", "技 能", "S  ·  武学", 1674, 1122)
    icon_star(b, cx, cy, "#A99772")
    cx, cy = tile("item", "物 品", "D  ·  行囊", 1460, 1214)
    icon_pouch(b, cx, cy, "#A99772")
    cx, cy = tile("defend", "防 御", "F  ·  守势", 1674, 1214)
    icon_shield(b, cx, cy, "#A99772")
    cx, cy = tile("move", "移 动", "Q  ·  步法", 1460, 1306)
    icon_move(b, cx, cy, "#A99772")
    cx, cy = tile("retreat", "撤 退", "E  ·  离场", 1674, 1306)
    icon_retreat(b, cx, cy, "#A99772")
    b.text("command_hint", 1462, 1406,
           "左键确认     右键返回     Tab 切换", size=11,
           color=DIM, tracking=12)

    # Small concept-sheet caption.
    b.text("sheet_caption", 0, 1430,
           "战 斗 H U D   /   行 动 序 列   ·   概 念 稿 A",
           size=10, color="#9A927E", tracking=35,
           box=[0, 1408, 1920, 24], align="center")

    b.args.extend(["--out", str(OUT / "battle_hud_mockup.pcraft")])
    result = subprocess.run(b.args, capture_output=True, text=True)
    print(result.stdout)
    if result.stderr:
        print(result.stderr)
    if result.returncode != 0:
        raise SystemExit(result.returncode)

    export = subprocess.run(
        [CLI, "run", str(OUT / "battle_hud_mockup.pcraft"),
         "--out", str(OUT / "battle_hud_mockup.png")],
        capture_output=True, text=True)
    print(export.stdout)
    if export.stderr:
        print(export.stderr)
    if export.returncode != 0:
        raise SystemExit(export.returncode)


if __name__ == "__main__":
    build()
