#!/usr/bin/env python3
"""Compose the hand-painted in-game menu concept."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path


OUT = Path(__file__).resolve().parent
ASSETS = OUT / "assets"
CLI = "/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli"

INK = "#2B2016"
INK_SOFT = "#5C4933"
GOLD = "#D9B76D"
GOLD_BRIGHT = "#F0D69A"
PAPER = "#EAD9B5"
CINNABAR = "#9D3D2F"
JADE = "#48735F"


class Builder:
    def __init__(self) -> None:
        self.args = [
            CLI, "run", "--new",
            json.dumps({
                "width": 1920, "height": 1440,
                "background": "#181810",
                "name": "handpainted_menu",
            }),
        ]

    def cmd(self, name: str, params: dict) -> None:
        self.args.extend([
            "--cmd", name, "--params",
            json.dumps(params, ensure_ascii=False, separators=(",", ":")),
        ])

    def place(self, asset: str, center: tuple[float, float],
              scale: float = 100) -> None:
        self.cmd("file.placeEmbedded", {
            "path": str(ASSETS / asset), "center": list(center),
            "scale": scale, "smartObject": False,
        })

    def text(self, name: str, x: float, baseline: float, value: str, *,
             font: str = "Kaiti SC", size: float = 20,
             color: str = INK, tracking: float = 0,
             box: list[float] | None = None,
             align: str = "left") -> None:
        params = {
            "name": name, "text": value, "font": font, "size": size,
            "color": color, "tracking": tracking,
        }
        if box is None:
            params.update({"x": x, "y": baseline})
        else:
            params.update({"box": box, "align": align})
        self.cmd("type.create", params)

    def shadow(self, layer: str, opacity: float = 52, distance: float = 11,
               size: float = 19) -> None:
        self.cmd("layer.layerStyle.dropShadow", {
            "layer": layer, "color": "#130D07", "opacity": opacity,
            "blend": "multiply", "angle": 92, "distance": distance,
            "spread": 10, "size": size,
        })

    def props(self, layer: str, **changes) -> None:
        self.cmd("layer.setProps", {"layer": layer, **changes})

    def gradient(self, name: str, rect: list[float],
                 stops: list[list]) -> None:
        self.cmd("shape.create", {
            "name": name, "kind": "rect", "rect": rect,
            "fill": {"gradient": {"stops": stops, "angle": 90,
                                  "style": "linear"}},
        })


def build() -> None:
    b = Builder()

    b.place("menu_background.png", (960, 720))
    b.gradient("top_shade", [0, 0, 1920, 230], [
        [0, [0.02, 0.02, 0.015, 0.78]],
        [1, [0.02, 0.02, 0.015, 0.0]],
    ])
    b.place("paper_overlay.png", (960, 720))
    b.props("paper_overlay", blend="Overlay", opacity=0.10)
    b.place("ink_vignette.png", (960, 720))
    b.props("ink_vignette", opacity=0.82)

    # Main menu tabs as six hanging paper slips.
    tab_labels = ["状 态", "技 能", "物 品", "装 备", "队 伍", "系 统"]
    for index, label in enumerate(tab_labels):
        cx = 540 + index * 232
        selected = index == 2
        b.place("tab_selected.png" if selected else f"tab_{index}.png",
                (cx, 68 if selected else 74))
        if not selected:
            b.shadow(f"tab_{index}", 38, 8, 14)
        else:
            b.shadow("tab_selected", 45, 9, 16)
        b.text(f"tab_text_{index}", cx - 41, 75 if selected else 81, label,
               font="Xingkai SC", size=34,
               color=GOLD_BRIGHT if selected else INK, tracking=8)

    # Party roster as a dark lacquer strip.
    b.place("roster_board.png", (202, 744))
    b.shadow("roster_board", 58, 12, 22)
    b.text("roster_title", 56, 228, "同 行", font="Xingkai SC", size=37,
           color=GOLD_BRIGHT, tracking=24)
    b.place("seal_party.png", (318, 200))
    b.place("brush_divider.png", (188, 258), 72)

    members = [
        ("hero", "天翔", "游侠", "55", "55", "30", "30",
         (108, 360), 112, True),
        ("cao", "曹操", "枭雄", "294", "294", "137", "137",
         (104, 635), 100, False),
        ("guan", "关羽", "武圣", "165", "165", "54", "54",
         (104, 885), 100, False),
    ]
    for name, title, role, hp, max_hp, mp, max_mp, portrait_center, _, selected in members:
        b.place(f"{name}_roster.png", portrait_center)
        if selected:
            b.place("brush_underline.png", (245, 344))
            b.text(f"member_{name}_name", 196, 334, title,
                   font="Xingkai SC", size=35, color=GOLD_BRIGHT,
                   tracking=10)
        else:
            b.text(f"member_{name}_name", 190, 604 if name == "cao" else 854,
                   title, font="Xingkai SC", size=32, color=PAPER,
                   tracking=8)
        title_base = 334 if selected else (604 if name == "cao" else 854)
        b.text(f"member_{name}_role", 198, title_base + 35, role,
               size=15, color="#BFA779", tracking=12)
        b.text(f"member_{name}_hp", 198, title_base + 67, "生命",
               size=18, color="#BFA779", tracking=8)
        b.text(f"member_{name}_hpv", 286, title_base + 67, f"{hp}",
               font="STSong", size=17, color="#D7E0C5")
        b.text(f"member_{name}_mp", 198, title_base + 98, "内力",
               size=18, color="#BFA779", tracking=8)
        b.text(f"member_{name}_mpv", 286, title_base + 98, f"{mp}",
               font="STSong", size=17, color="#C7D5D7")
    b.text("oath_watermark", 92, 1150, "义", font="Xingkai SC", size=260,
           color="#D6BF91")
    b.props("oath_watermark", opacity=0.06)
    b.text("oath_title", 56, 1166, "同 行 江 湖", font="Xingkai SC",
           size=29, color=GOLD, tracking=18)
    b.text("oath_sub", 58, 1202, "肝 胆 相 照 · 不 离 不 弃", size=14,
           color="#9C8B6B", tracking=12)
    b.place("seal_oath.png", (310, 1140), 82)
    b.text("roster_hint", 52, 1300, "Tab 切换角色", size=13,
           color="#94866B", tracking=8)

    # The large paper folio.
    b.place("menu_sheet.png", (1150, 770))
    b.shadow("menu_sheet", 60, 13, 24)
    b.text("watermark", 650, 1010, "物", font="Xingkai SC", size=470,
           color="#7B6849", tracking=0)
    b.props("watermark", opacity=0.07)

    b.text("sheet_title", 458, 262, "行 囊", font="Xingkai SC", size=62,
           color=INK, tracking=22)
    b.place("brush_underline.png", (620, 272), 76)
    b.text("sheet_sub", 462, 301, "随 身 物 品   ·   药 品",
           size=18, color=INK_SOFT, tracking=18)
    b.place("seal_inventory.png", (1816, 224))

    categories = ["药 品", "道 具", "武 器", "防 具", "饰 品", "特 殊"]
    for index, label in enumerate(categories):
        cx = 540 + index * 160
        selected = index == 0
        b.place("cat_tab_selected.png" if selected else f"cat_tab_{index}.png",
                (cx, 357))
        b.text(f"category_{index}", cx - 38, 367, label, size=23,
               color=GOLD_BRIGHT if selected else INK, tracking=8)

    # Item ledger.
    b.place("brush_selected_row.png", (895, 448))
    items = [
        ("小续命丹", "10"),
        ("续命丹", "10"),
        ("大续命丹", "10"),
        ("九转续命丹", "10"),
        ("小培元丹", "10"),
        ("培元丹", "10"),
        ("大培元丹", "10"),
        ("固本培元丹", "10"),
        ("黄天符水", "10"),
        ("冰焰草", "10"),
    ]
    for index, (label, count) in enumerate(items):
        cy = 450 + index * 82
        b.place(f"menu_icon_{index}.png", (512, cy))
        b.text(f"item_{index}", 570, cy + 12, label, font="Xingkai SC",
               size=34, color=INK if index else "#3A2418", tracking=7)
        b.text(f"count_{index}", 1290, cy + 10, count, font="STSong",
               size=29, color=INK_SOFT)
    b.text("item_count_head", 1202, 397, "数量", size=15,
           color=INK_SOFT, tracking=10)

    # Persistent item note: in the final UI this can also serve as the
    # right-click detail layer.
    b.place("menu_detail_note.png", (1658, 735))
    b.shadow("menu_detail_note", 42, 9, 16)
    b.text("detail_title", 1476, 430, "小续命丹", font="Xingkai SC",
           size=39, color=INK, tracking=8)
    b.text("detail_kind", 1478, 458, "药 品   ·   回 复", size=15,
           color=CINNABAR, tracking=12)
    b.place("menu_icon_0.png", (1532, 535), 118)
    b.text("detail_desc", 1478, 600,
           "数味温补药材炼成的小丹。\n回复少量气血，战斗中亦可使用。",
           size=21, color=INK_SOFT, box=[1474, 582, 360, 150])
    b.text("detail_effect", 1478, 748, "回复气血  +60", size=23,
           color=CINNABAR, tracking=8)
    b.place("brush_divider.png", (1655, 786), 76)
    b.text("detail_hold", 1478, 826, "持有  十 粒", size=18,
           color=INK_SOFT, tracking=8)
    b.text("detail_price", 1600, 826, "售价  三十文", size=18,
           color=INK_SOFT, tracking=8)
    b.text("detail_use", 1478, 868, "可于战斗中使用", size=16,
           color=INK_SOFT, tracking=10)

    # Purse and controls.
    b.place("coin.png", (500, 1298))
    b.text("money_label", 542, 1276, "银两", size=16, color=INK_SOFT,
           tracking=10)
    b.text("money_value", 542, 1318, "20000", font="STSong", size=31,
           color=INK)
    b.text("menu_hint", 1432, 1310, "右键：物品说明      ESC：返回",
           size=14, color=INK_SOFT, tracking=10)

    b.text("sheet_caption", 0, 1432,
           "菜 单 页   /   行 囊   ·   手 绘 稿",
           font="STSong", size=10, color="#8E8268", tracking=28,
           box=[0, 1408, 1920, 24], align="center")

    b.args.extend(["--out", str(OUT / "handpainted_menu.pcraft")])
    result = subprocess.run(b.args, capture_output=True, text=True)
    print(result.stdout)
    if result.stderr:
        print(result.stderr)
    if result.returncode != 0:
        raise SystemExit(result.returncode)

    export = subprocess.run(
        [CLI, "run", str(OUT / "handpainted_menu.pcraft"),
         "--out", str(OUT / "handpainted_menu.png")],
        capture_output=True, text=True)
    print(export.stdout)
    if export.stderr:
        print(export.stderr)
    if export.returncode != 0:
        raise SystemExit(export.returncode)


if __name__ == "__main__":
    build()
