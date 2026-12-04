#!/usr/bin/env python3
"""Compose the hand-painted shop concept."""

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
                "name": "handpainted_shop",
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
    b.gradient("top_shade", [0, 0, 1920, 260], [
        [0, [0.02, 0.02, 0.015, 0.76]],
        [1, [0.02, 0.02, 0.015, 0.0]],
    ])
    b.place("paper_overlay.png", (960, 720))
    b.props("paper_overlay", blend="Overlay", opacity=0.10)
    b.place("ink_vignette.png", (960, 720))
    b.props("ink_vignette", opacity=0.84)

    # Party roster. The lower half doubles as the shop's honesty mark.
    b.place("roster_board.png", (202, 744))
    b.shadow("roster_board", 58, 12, 22)
    b.text("roster_title", 56, 228, "同 行", font="Xingkai SC", size=37,
           color=GOLD_BRIGHT, tracking=24)
    b.place("seal_party.png", (318, 200))
    b.place("brush_divider.png", (188, 258), 72)

    members = [
        ("hero", "天翔", "游侠", "55", "30", 112, (108, 360), 334),
        ("cao", "曹操", "枭雄", "294", "137", 100, (104, 635), 604),
        ("guan", "关羽", "武圣", "165", "54", 100, (104, 885), 854),
    ]
    for name, title, role, hp, mp, _, portrait_center, base in members:
        b.place(f"{name}_roster.png", portrait_center)
        selected = name == "hero"
        if selected:
            b.place("brush_underline.png", (245, 344))
        b.text(f"member_{name}_name", 196 if selected else 190, base,
               title, font="Xingkai SC", size=35 if selected else 32,
               color=GOLD_BRIGHT if selected else PAPER, tracking=10)
        b.text(f"member_{name}_role", 198, base + 35, role, size=15,
               color="#BFA779", tracking=12)
        b.text(f"member_{name}_hp", 198, base + 67, "生命", size=18,
               color="#BFA779", tracking=8)
        b.text(f"member_{name}_hpv", 286, base + 67, hp,
               font="STSong", size=17, color="#D7E0C5")
        b.text(f"member_{name}_mp", 198, base + 98, "内力", size=18,
               color="#BFA779", tracking=8)
        b.text(f"member_{name}_mpv", 286, base + 98, mp,
               font="STSong", size=17, color="#C7D5D7")
    b.text("merchant_motto", 56, 1168, "童 叟 无 欺", font="Xingkai SC",
           size=28, color=GOLD, tracking=18)
    b.text("merchant_motto_sub", 58, 1204, "药 真 价 实 · 问 心 无 愧",
           size=14, color="#9C8B6B", tracking=12)
    b.place("seal_shop.png", (308, 1140), 84)
    b.text("roster_hint", 52, 1300, "Tab 切换角色", size=13,
           color="#94866B", tracking=8)

    # Main shop folio.
    b.place("shop_sheet.png", (1150, 770))
    b.shadow("shop_sheet", 62, 13, 24)
    b.text("shop_watermark", 1020, 1200, "药", font="Xingkai SC", size=620,
           color="#7B6849")
    b.props("shop_watermark", opacity=0.055)

    b.place("shop_title_plaque.png", (676, 198))
    b.shadow("shop_title_plaque", 50, 10, 17)
    b.text("shop_title", 492, 224, "百 草 堂", font="Xingkai SC",
           size=45, color=GOLD_BRIGHT, tracking=18)
    b.place("seal_shop.png", (858, 198), 88)

    b.place("shop_mode_selected.png", (1482, 212))
    b.text("mode_buy", 1434, 224, "购 买", font="Xingkai SC", size=33,
           color=GOLD_BRIGHT, tracking=14)
    b.place("seal_buy.png", (1582, 212), 62)
    b.place("shop_mode_idle.png", (1722, 212))
    b.text("mode_sell", 1680, 224, "贩 卖", font="Xingkai SC", size=32,
           color=INK, tracking=14)

    b.place("cat_tab_selected.png", (530, 317))
    b.place("cat_tab_1.png", (690, 317))
    b.text("category_0", 488, 327, "药 品", size=24, color=GOLD_BRIGHT,
           tracking=10)
    b.text("category_1", 646, 327, "杂 物", size=23, color=INK,
           tracking=10)

    # Shop rows.
    header_y = 385
    b.text("shop_col_item", 478, header_y, "货 品", size=14,
           color=INK_SOFT, tracking=10)
    b.text("shop_col_price", 948, header_y, "单 价", size=14,
           color=INK_SOFT, tracking=10)
    b.text("shop_col_stock", 1098, header_y, "库 存", size=14,
           color=INK_SOFT, tracking=10)
    b.text("shop_col_qty", 1218, header_y, "数 量", size=14,
           color=INK_SOFT, tracking=10)

    b.place("brush_selected_row.png", (862, 446))
    items = [
        ("九堇黄", "30 文", "5", "九堇黄"),
        ("河沙散", "30 文", "5", "河沙散"),
        ("小续命丹", "40 文", "5", "小续命丹"),
        ("小培元丹", "40 文", "5", "小培元丹"),
        ("五香药包", "50 文", "5", "五香药包"),
    ]
    for index, (label, price, stock, _) in enumerate(items):
        cy = 446 + index * 116
        b.place(f"shop_icon_{index}.png", (512, cy))
        b.text(f"shop_item_{index}", 570, cy + 12, label, font="Xingkai SC",
               size=34, color="#6B241A" if index == 0 else INK,
               tracking=7)
        b.text(f"shop_price_{index}", 948, cy + 8, price, font="STSong",
               size=19, color=INK_SOFT)
        b.text(f"shop_stock_{index}", 1110, cy + 8, stock, font="STSong",
               size=19, color=INK_SOFT)
        if index == 0:
            for chip_index, chip in enumerate(("qty_1", "qty_5", "qty_all")):
                b.place(f"{chip}.png", (1216 + chip_index * 54, cy))

    # Item note.
    b.place("shop_detail_note.png", (1600, 690))
    b.shadow("shop_detail_note", 42, 9, 16)
    b.text("shop_detail_title", 1420, 420, "九堇黄", font="Xingkai SC",
           size=41, color=INK, tracking=8)
    b.text("shop_detail_kind", 1422, 447, "药 材   ·   清 热", size=15,
           color=CINNABAR, tracking=12)
    b.place("shop_icon_0.png", (1484, 522), 128)
    b.text("shop_detail_desc", 1422, 598,
           "味苦，性寒。\n清热解毒，可入药方。", size=21,
           color=INK_SOFT, box=[1418, 582, 350, 120])
    b.text("shop_property_1", 1422, 720, "药性 · 寒", size=18,
           color=CINNABAR, tracking=10)
    b.text("shop_property_2", 1572, 720, "用途 · 药材", size=18,
           color=INK_SOFT, tracking=10)
    b.place("brush_divider.png", (1605, 758), 76)
    b.text("shop_qty", 1422, 802, "购入  三 份", size=22,
           color=INK, tracking=10)
    b.text("shop_line_total", 1422, 852, "共  九十 文", font="Xingkai SC",
           size=30, color=CINNABAR, tracking=12)
    b.place("shop_button_dark.png", (1700, 935))
    b.text("shop_add", 1652, 947, "加入清单", font="Xingkai SC",
           size=24, color=GOLD_BRIGHT, tracking=8)

    # Cart / footer.
    b.place("brush_divider.png", (1120, 1060), 300)
    b.text("cart_items", 438, 1135, "已选：九堇黄  × 三", size=22,
           color=INK_SOFT, tracking=8)
    b.text("cart_total", 438, 1202, "合计  九十 文", font="Xingkai SC",
           size=40, color=CINNABAR, tracking=12)
    b.place("coin.png", (820, 1184), 70)
    b.text("cart_money_label", 862, 1172, "银两", size=14,
           color=INK_SOFT, tracking=10)
    b.text("cart_money", 862, 1204, "20000", font="STSong", size=27,
           color=INK)

    b.place("shop_button_dark.png", (1570, 1180))
    b.text("confirm", 1512, 1192, "确 认", font="Xingkai SC", size=28,
           color=GOLD_BRIGHT, tracking=12)
    b.place("seal_confirm.png", (1642, 1180), 52)
    b.place("shop_button_light.png", (1760, 1180))
    b.text("cancel", 1710, 1192, "离 开", font="Xingkai SC", size=27,
           color=INK, tracking=12)
    b.place("seal_cancel.png", (1830, 1180), 52)

    b.text("sheet_caption", 0, 1432,
           "商 店 页   /   百 草 堂   ·   手 绘 稿",
           font="STSong", size=10, color="#8E8268", tracking=28,
           box=[0, 1408, 1920, 24], align="center")

    b.args.extend(["--out", str(OUT / "handpainted_shop.pcraft")])
    result = subprocess.run(b.args, capture_output=True, text=True)
    print(result.stdout)
    if result.stderr:
        print(result.stderr)
    if result.returncode != 0:
        raise SystemExit(result.returncode)

    export = subprocess.run(
        [CLI, "run", str(OUT / "handpainted_shop.pcraft"),
         "--out", str(OUT / "handpainted_shop.png")],
        capture_output=True, text=True)
    print(export.stdout)
    if export.stderr:
        print(export.stderr)
    if export.returncode != 0:
        raise SystemExit(export.returncode)


if __name__ == "__main__":
    build()
