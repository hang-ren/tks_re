#!/usr/bin/env python3
"""Compose the hand-painted battle HUD concept in PhotoCraft."""

from __future__ import annotations

import json
import subprocess
from pathlib import Path


OUT = Path(__file__).resolve().parent
ASSETS = OUT / "assets"
CLI = "/Applications/PhotoCraft.app/Contents/MacOS/photocraft-cli"

INK = "#2A1F15"
INK_SOFT = "#5B4730"
BRONZE = "#957342"
GOLD = "#D9B96F"
GOLD_BRIGHT = "#F0D393"
PAPER = "#E9D8B3"
CINNABAR = "#9C3D2F"
JADE = "#456F5D"


class Builder:
    def __init__(self) -> None:
        self.args = [
            CLI, "run", "--new",
            json.dumps({
                "width": 1920, "height": 1440,
                "background": "#171710",
                "name": "battle_hud_handpainted",
            }),
        ]

    def cmd(self, name: str, params: dict) -> None:
        self.args.extend([
            "--cmd", name, "--params",
            json.dumps(params, ensure_ascii=False, separators=(",", ":")),
        ])

    def place(self, asset: str | Path, center: tuple[float, float],
              scale: float = 100) -> None:
        path = ASSETS / asset if isinstance(asset, str) else asset
        self.cmd("file.placeEmbedded", {
            "path": str(path), "center": list(center), "scale": scale,
            "smartObject": False,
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

    def shadow(self, layer: str, opacity: float = 48, distance: float = 10,
               size: float = 18) -> None:
        self.cmd("layer.layerStyle.dropShadow", {
            "layer": layer, "color": "#160F08", "opacity": opacity,
            "blend": "multiply", "angle": 92, "distance": distance,
            "spread": 10, "size": size,
        })

    def props(self, layer: str, **changes) -> None:
        self.cmd("layer.setProps", {"layer": layer, **changes})


def build() -> None:
    b = Builder()

    # Ground the scene in aged paper and ink without flattening the artwork.
    b.place("battlefield.png", (960, 720))
    b.place("paper_overlay.png", (960, 720))
    b.props("paper_overlay", blend="Overlay", opacity=0.12)
    b.place("ink_vignette.png", (960, 720))
    b.props("ink_vignette", opacity=0.82)

    # Current character: a small hand-inked dossier.
    b.place("actor_panel.png", (258, 140))
    b.shadow("actor_panel", 55, 12, 20)
    b.place("hero_panel.png", (130, 130))
    b.place("seal_current.png", (442, 76))
    b.text("actor_name", 224, 111, "天 翔", font="Xingkai SC", size=66,
           color=INK, tracking=10)
    b.place("brush_underline_ink.png", (335, 129))
    b.text("actor_sub", 224, 160, "游 侠   ·   等 级 十 二", size=19,
           color=INK_SOFT, tracking=18)
    b.text("hp_label", 224, 187, "气血", size=17, color=INK_SOFT,
           tracking=8)
    b.text("hp_value", 352, 187, "356 / 380", font="STSong", size=16,
           color=INK)
    b.place("hp_bg.png", (334, 201))
    b.place("hp_fill.png", (327, 201))
    b.text("mp_label", 224, 226, "内力", size=17, color=INK_SOFT,
           tracking=8)
    b.text("mp_value", 352, 226, "84 / 120", font="STSong", size=16,
           color=INK)
    b.place("mp_bg.png", (334, 239))
    b.place("mp_fill.png", (297, 239))

    # Turn order as a length of rice paper between two wooden rollers.
    b.place("order_scroll.png", (1200, 102))
    b.shadow("order_scroll", 52, 11, 18)
    b.text("order_title_1", 552, 84, "行 动", font="Xingkai SC", size=38,
           color=INK, tracking=15)
    b.text("order_title_2", 552, 125, "次 序", font="Xingkai SC", size=38,
           color=INK, tracking=15)
    b.place("seal_order.png", (686, 103))
    b.place("brush_timeline.png", (1088, 102))

    b.place("hero_order.png", (770, 99))

    queue = [
        ("02", "cao_order.png", (904, 100)),
        ("03", "enemy0_order.png", (1024, 100)),
        ("04", "guan_order.png", (1144, 100)),
        ("05", "enemy1_order.png", (1264, 100)),
        ("06", "enemy2_order.png", (1384, 100)),
    ]
    for number, asset, center in queue:
        b.place(asset, center)
        b.text(f"order_{number}", center[0] - 11, 162, number,
               font="STSong", size=12, color=INK_SOFT, tracking=8)

    b.text("round_title", 1548, 81, "第 三 回 合", font="Xingkai SC",
           size=27, color=INK, tracking=18)
    b.text("round_weather", 1550, 116, "晴   ·   午时", size=16,
           color=INK_SOFT, tracking=30)
    b.place("seal_round.png", (1798, 80))

    # Target note, pinned to the right side of the field.
    b.place("target_note.png", (1704, 888))
    b.shadow("target_note", 44, 9, 15)
    b.place("target_portrait.png", (1578, 860))
    b.place("seal_enemy.png", (1836, 824))
    b.text("target_name", 1644, 851, "赤豆妖", font="Xingkai SC", size=37,
           color=INK)
    b.text("target_sub", 1646, 880, "等 级 三   ·   妖 兽", size=16,
           color=INK_SOFT, tracking=14)
    b.text("target_hp_label", 1646, 906, "气血", size=15,
           color=INK_SOFT, tracking=8)
    b.text("target_hp_value", 1776, 906, "34 / 48", font="STSong",
           size=14, color=INK)
    b.place("target_hp_bg.png", (1758, 918))
    b.place("target_hp_fill.png", (1735, 918))
    b.text("target_weak", 1648, 952, "畏 火", size=17, color=CINNABAR,
           tracking=12)
    b.text("target_burn", 1730, 952, "灼 烧 二", size=17, color=CINNABAR,
           tracking=10)

    # Dark lacquer command board.
    b.place("command_board.png", (1664, 1212))
    b.shadow("command_board", 62, 13, 22)
    b.place("seal_command.png", (1838, 1046))
    b.text("command_title", 1456, 1063, "战 斗 指 令", font="Xingkai SC",
           size=31, color=GOLD_BRIGHT, tracking=22)
    b.place("brush_divider.png", (1552, 1075))
    b.text("command_selected", 1458, 1100, "攻 击   ·   择 敌",
           size=16, color="#C76A53", tracking=12)

    b.place("brush_attack_smear.png", (1552, 1148))
    commands = [
        ("attack", "攻 击", 1478, 1158, "sword", True),
        ("skill", "技 能", 1692, 1158, "skill", False),
        ("item", "物 品", 1478, 1250, "item", False),
        ("defend", "防 御", 1692, 1250, "defend", False),
        ("move", "移 动", 1478, 1342, "move", False),
        ("retreat", "撤 退", 1692, 1342, "retreat", False),
    ]
    for command, label, x, baseline, icon, selected in commands:
        b.text(f"command_{command}", x, baseline, label,
               font="Xingkai SC", size=34,
               color=GOLD_BRIGHT if selected else PAPER, tracking=14)
        b.place(f"icon_{icon}_{'attack' if selected else 'cream'}.png",
                (x + 151, baseline - 19))
    b.place("brush_divider_wide.png", (1660, 1198))
    b.place("brush_divider_wide.png", (1660, 1290))
    b.text("command_hint", 1460, 1402,
           "左键：确认     右键：返回", size=12, color="#A6926F",
           tracking=10)

    # Small paper-stock caption, kept deliberately quiet.
    b.text("sheet_caption", 0, 1431,
           "战 斗 H U D   /   行 动 次 序   ·   手 绘 稿 B",
           font="STSong", size=10, color="#8E8268", tracking=28,
           box=[0, 1408, 1920, 24], align="center")

    b.args.extend(["--out", str(OUT / "battle_hud_handpainted.pcraft")])
    result = subprocess.run(b.args, capture_output=True, text=True)
    print(result.stdout)
    if result.stderr:
        print(result.stderr)
    if result.returncode != 0:
        raise SystemExit(result.returncode)

    export = subprocess.run(
        [CLI, "run", str(OUT / "battle_hud_handpainted.pcraft"),
         "--out", str(OUT / "battle_hud_handpainted.png")],
        capture_output=True, text=True)
    print(export.stdout)
    if export.stderr:
        print(export.stderr)
    if export.returncode != 0:
        raise SystemExit(export.returncode)


if __name__ == "__main__":
    build()
