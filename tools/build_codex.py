#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《三国群侠传》资料库生成器 — 由已解出的原版数据生成 codex/。

只读 game/assets/{data,text,grp} 下的 JSON，不接触 source/ 原始二进制。
字段标签、状态表、脚本指令语义全部复用 TKSSuite 的权威定义，不另立一套术语。

用法:
    python3 tools/build_codex.py [--out codex]

产出:
    codex/INDEX.md            总目录（人读）
    codex/index.json          稳定 ID + 交叉引用图（机读）
    codex/characters/NNNN.md  人物（WarPC）
    codex/items/NNNN.md       物品（TKItem，按 item_id）
    codex/skills/NNNN.md      技能（TKSkill）
    codex/scenes/NNNN.md      场景（SC.GRP + TKMat）
    codex/battles/NNNN.md     战斗（WarData + WarWay + WSC.GRP）
    codex/story/NNNN.md       剧情（按场景聚合：TKMat 链 → TKDefUnit → TKD DEFINE → TKT）
    codex/reference/*.md      状态 / 全局标志 / 脚本指令 / 文本控制码
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "game" / "assets"
SUITE = ROOT / "tools" / "TKSSuite"
sys.path.insert(0, str(SUITE))
sys.path.insert(0, str(ROOT / "tools"))

from tks_book import book_loader as BL                              # noqa: E402
from editor_utils.game_defs import STATUS_NAMES, STATUS_DESCRIPTIONS  # noqa: E402
from editor_utils.skill_table import SKILL_TYPES                     # noqa: E402
from warpc_editor import warpc_schema as WS                          # noqa: E402
from mat_editor import mat_constants as MC                           # noqa: E402
from mat_editor import mat_script_desc as MSD                        # noqa: E402
from extract_tks import module_constants                             # noqa: E402

SHOP_CONST = module_constants(SUITE / "shop_editor" / "shop_editor.py")
AREA_NAMES = SHOP_CONST["AREA_NAMES"]

# 列传文本块实测只覆盖 WarPC 0..30（TKT 9050..9080）；31..35 是吕布/貂蝉/华陀/张角/孟获的
# 敌方副本，9081 起为 "0" 占位，9150 起已是技能名文本，故不能无条件套 9050+index。
HISTORY_MAX_INDEX = 30
PLACEHOLDER_ITEM_IDS = {0, 1, 550}
DIR8 = {1: "上", 2: "右上", 3: "右", 4: "右下", 5: "下", 6: "左下", 7: "左", 8: "左上"}
TRAP_TYPES = {1: "山崩", 2: "泥沼", 3: "漩渦", 4: "火焰", 5: "滾木", 6: "瘴氣"}
SPEAKER_NAMES = {0: "我", 20: "南华老仙", 309: "？？？"}
SAGE_CHA_BLOCKS = {32: "南华老仙", 33: "左慈", 34: "于吉"}
SAGE_ANI_BLOCKS = {27: "南华老仙", 26: "左慈", 25: "于吉"}
TALK_CMDS = {"TalkB": 1, "TalkA": 1, "SetTalkB": 1, "BlackTalk": 0, "SysTalk": 0}
SKILL_STATE_LABELS = {0: "不会", 1: "等待学", 10: "可以学", 20: "组技能学会", 30: "子技能学会", 40: "临时态"}


def esc(value) -> str:
    return str(value).replace("|", "\\|").replace("\r", "").replace("\n", "<br>")


def table(headers, rows) -> str:
    if not rows:
        return "_（无）_\n"
    out = ["| " + " | ".join(headers) + " |",
           "|" + "|".join("---" for _ in headers) + "|"]
    out += ["| " + " | ".join(esc(c) for c in row) + " |" for row in rows]
    return "\n".join(out) + "\n"


def bits(value, names) -> str:
    v = int(value) & 0xFFFF
    if v == 0:
        return "无"
    return ", ".join(label for i, label in enumerate(names) if v & (1 << i)) or f"0x{v:04X}"


def mask_statuses(lo, hi) -> str:
    v = (int(lo) & 0xFFFF) | ((int(hi) & 0xFFFF) << 16)
    if not v:
        return "无"
    return ", ".join(STATUS_NAMES[i] for i in range(31) if v & (1 << i))


def placement(x, y) -> str:
    """enemy_xy / ally_xy / trap_xy 共用同一套 X 语义。
    依据 docs/wardata_editor/战场随机逻辑详解.md:109-118。"""
    x, y = int(x), int(y)
    if -5 <= x <= -1:
        return f"区域{-x} 随机格"
    if 0 <= x <= 31:
        return f"({x}, {y})"
    return f"X={x}（无效）"


def pair_range(lo, hi, le_fixed=True) -> str:
    """严格 min<max 才随机。
    宝物数量：sub_434510 原地改 word_953932，max<=min 时分支不执行 → 原值即固定值
    （decompile/434510.c:36-37，见 docs/warpc_editor/掉落物品概率分析.md:246-255）。
    陷阱威力：sub_431428:296 的简化 snippet 未示 max<=min 时 power 的初始化，
    故 le_fixed=False，只列原始 pair 不推定有效值
    （docs/wardata_editor/战场陷阱系统完整逆向分析.md:308-315）。"""
    lo, hi = int(lo), int(hi)
    if hi > lo:
        return f"{lo}~{hi} 随机"
    return f"{lo} 固定" if le_fixed else f"{lo}/{hi} 待核"


# ── TKT 文本 ────────────────────────────────────────────────────────────────

def strip_codes(raw: str) -> str:
    """等价 GameData.display_text：去控制符、保留换行、两端去空白。"""
    out = []
    for ch in raw.replace("\r", ""):
        code = ord(ch)
        if code == 10:
            out.append("\n")
        elif code >= 32:
            out.append(ch)
    return "".join(out).strip()


def first_line(raw: str) -> str:
    return strip_codes(raw).split("\n")[0].strip()


# ── SCE 脚本解析（镜像 game/features/story/script_runtime/ScriptVM.gd 的 tokenizer + 递归下降）──

TOKEN_RE = re.compile(r";[^\n]*|//[^\n]*|[{}(),]|-?\d+|[A-Za-z_][A-Za-z0-9_]*")


def tokenize(source: str) -> list:
    tokens = []
    for m in TOKEN_RE.finditer(source):
        text = m.group(0)
        if text.startswith(";") or text.startswith("//"):
            tokens.append(("comment", text.lstrip(";/").strip()))
        elif text in "{}(),":
            tokens.append(text)
        elif re.fullmatch(r"-?\d+", text):
            tokens.append(int(text))
        else:
            tokens.append(text)
    return tokens


class ScriptParser:
    def __init__(self, tokens):
        self.tokens = tokens
        self.pos = 0

    def peek(self):
        return self.tokens[self.pos] if self.pos < len(self.tokens) else None

    def parse(self) -> list:
        return self.statements()

    def skip_comments(self) -> list:
        found = []
        while self.pos < len(self.tokens) and isinstance(self.tokens[self.pos], tuple):
            if self.tokens[self.pos][1]:
                found.append(self.tokens[self.pos][1])
            self.pos += 1
        return found

    def statements(self) -> list:
        result = []
        pending = self.skip_comments()
        while self.pos < len(self.tokens):
            token = self.tokens[self.pos]
            if token == "}":
                self.pos += 1
                if pending:
                    result.append(self.comment_node(pending))
                return result
            if not isinstance(token, str):
                self.pos += 1
                pending += self.skip_comments()
                continue
            name = token
            self.pos += 1
            pending += self.skip_comments()
            if name == "Else":
                body = None
                if self.peek() == "{":
                    self.pos += 1
                    body = self.statements()
                result.append({"name": "Else", "args": [], "body": body,
                               "else_body": [], "comments": pending})
                pending = self.skip_comments()
                continue
            args = []
            if self.peek() == "(":
                self.pos += 1
                args = self.arguments()
                pending += self.skip_comments()
            body = None
            if self.peek() == "{":
                self.pos += 1
                body = self.statements()
                pending += self.skip_comments()
            else_body = []
            if body is not None and self.peek() == "Else":
                self.pos += 1
                pending += self.skip_comments()
                if self.peek() == "{":
                    self.pos += 1
                    else_body = self.statements()
                    pending += self.skip_comments()
            result.append({"name": name, "args": args, "body": body,
                           "else_body": else_body, "comments": pending})
            pending = []
        if pending:
            result.append(self.comment_node(pending))
        return result

    @staticmethod
    def comment_node(comments) -> dict:
        return {"name": "#comment", "args": [], "body": None, "else_body": [], "comments": comments}

    def arguments(self) -> list:
        args = []
        while self.pos < len(self.tokens):
            token = self.tokens[self.pos]
            if token == ")":
                self.pos += 1
                break
            if token == "," or isinstance(token, tuple):
                self.pos += 1
                continue
            args.append(token)
            self.pos += 1
        return args


def walk(nodes):
    for node in nodes:
        yield node
        if node["body"]:
            yield from walk(node["body"])
        if node["else_body"]:
            yield from walk(node["else_body"])


# ── 资料库 ──────────────────────────────────────────────────────────────────

class Codex:
    def __init__(self, out: Path):
        self.out = out
        self.meta = {}          # cid -> {path, title, source}
        self.bodies = {}        # cid -> markdown
        self.refs = defaultdict(set)
        self.anchors = defaultdict(set)
        self.cur_cid = None
        self.cur_path = None
        self.stats = {}
        self.warnings = []
        self.define_hits = Counter()
        self.talk_expected = set()
        self.talk_cited = set()

    # ── 加载 ──

    def jload(self, rel):
        return json.loads((ASSETS / rel).read_text(encoding="utf-8"))

    def load(self):
        self.tkt = {int(k): v for k, v in self.jload("text/tkt_sc_by_id.json").items()}
        self.items = self.jload("data/tkitem.json")
        self.skills = self.jload("data/tkskill.json")
        self.chars = self.jload("data/warpc.json")
        self.entities = self.jload("data/tkmat.json")
        self.defunits = {r["index"]: r for r in self.jload("data/tkdefunit.json")}
        self.defines = {r["id"]: r for r in self.jload("text/tkd_defines_sc.json")}
        self.kon = self.jload("data/tkkon.json")
        self.act = self.jload("data/tkact.json")
        self.shops = self.jload("data/tkshop.json")
        self.battles = {r["battle_id"]: r for r in self.jload("data/wardata.json")}
        self.warway = {r["map_id"]: r["grid"] for r in self.jload("data/warway.json")}
        self.bgm = self.jload("data/scene_bgm.json")
        self.sc_manifest = self.jload("grp/sc/manifest.json")
        self.wsc_manifest = self.jload("grp/wsc/manifest.json")
        self.scenes = {r["section"]: r for r in self.sc_manifest}

        self.item_by_id = {r["item_id"]: r for r in self.items
                           if r["item_id"] not in PLACEHOLDER_ITEM_IDS}
        self.item_by_index = {r["index"]: r for r in self.items}
        self.skill_by_id = {r["index"]: r for r in self.skills}
        self.char_by_id = {r["index"]: r for r in self.chars}
        self.entity_by_id = {r["index"]: r for r in self.entities}

        self.parsed = {}
        for did, record in self.defines.items():
            self.parsed[did] = ScriptParser(tokenize(record["body"])).parse()

        # mat_script_desc 的角色名缓存原本由 WarPC.dat 填充；本生成器只读 JSON，直接注入。
        MSD._char_name_cache = {r["index"]: self.char_name(r["index"]) for r in self.chars}
        self.item_names = {r["item_id"]: self.item_name(r["item_id"])
                           for r in self.item_by_id.values()}
        self.item_names[10000] = "银两"

    # ── 名称 ──

    def text(self, text_id):
        return self.tkt.get(int(text_id))

    def display(self, text_id) -> str:
        raw = self.text(text_id)
        return strip_codes(raw) if raw is not None else ""

    def char_name(self, index) -> str:
        if index == 0:
            return "主角"
        if index == 36:
            return "主角[敌]"
        record = self.char_by_id.get(index)
        if not record:
            return f"角色#{index}"
        return first_line(self.text(record["name_id"]) or "") or f"角色#{index}"

    def item_name(self, item_id) -> str:
        if int(item_id) == 10000:
            return "银两"
        record = self.item_by_id.get(int(item_id))
        if not record:
            return ""
        return strip_codes(self.text(record["name_id"]) or "")

    def skill_name(self, skill_id) -> str:
        record = self.skill_by_id.get(int(skill_id))
        if not record:
            return ""
        raw = (self.text(record["skill_text_id"]) or "").replace("\r", "")
        line = raw.split("\n")[0]
        return "".join(c for c in line if ord(c) >= 32).lstrip()

    def scene_name(self, scene_id) -> str:
        if scene_id == -1:
            return "全局实体"
        name = self.display(BL.SCENE_NAME_TKT_BASE + scene_id)
        if name:
            return name
        return self.scenes.get(scene_id, {}).get("name", "") or f"场景#{scene_id}"

    def speaker_name(self, entity_id) -> str:
        entity_id = int(entity_id)
        if entity_id in SPEAKER_NAMES:
            return SPEAKER_NAMES[entity_id]
        char_id = self.entity_char.get(entity_id, -1)
        if char_id >= 0:
            return self.char_name(char_id)
        record = self.entity_by_id.get(entity_id)
        if record:
            raw = record["raw"]
            if record["type"] == 200:
                sage = SAGE_CHA_BLOCKS.get(int(raw[51]))
                if sage:
                    return sage
                block = int(raw[51])
                if 1 <= block <= 30:
                    return self.char_name(block - 1)
            else:
                sage = SAGE_ANI_BLOCKS.get(int(raw[64]))
                if sage:
                    return sage
        return "？？？"

    def speaker_for(self, arg, owner) -> str:
        arg = int(arg)
        if arg == -1:
            return ""
        return self.speaker_name(owner if arg == -2 else arg)

    # ── 文本宏展开 ──

    def render_text(self, text_id, depth=0) -> str:
        raw = self.text(text_id)
        if raw is None:
            return ""
        out = []
        i, n = 0, len(raw)
        while i < n:
            code = ord(raw[i])
            if code in (10, 0x1E):
                out.append("\n")
                i += 1
                continue
            if code == 13:
                i += 1
                continue
            spec = MC._CONTROL_TAGS.get(code)
            if spec:
                name, size = spec
                params = [ord(raw[i + 1 + k]) if i + 1 + k < n else 0 for k in range(size)]
                i += 1 + size
                if name == "TEXT":
                    ref = params[0] | (params[1] << 8)
                    sub = self.render_text(ref, depth + 1) if depth < 4 else ""
                    out.append(sub or f"{{文本#{ref}}}")
                elif name == "VARNUM":
                    out.append("{数字变量?}" if params[0] == 0xFFFD else f"{{数字变量{params[0]}}}")
                elif name == "VARTXT":
                    out.append("{文本变量?}" if params[0] == 0xFFFD else f"{{文本变量{params[0]}}}")
                elif name == "NAME":
                    out.append({1: "{主角姓}", 2: "{主角名}"}.get(params[0], f"{{NAME{params[0]}}}"))
                continue
            if code < 32:
                i += 1
                continue
            out.append(raw[i])
            i += 1
        return "".join(out).strip()

    # ── 链解析 ──

    def chain(self, entity_id, chain_index):
        record = self.entity_by_id.get(entity_id)
        if not record:
            return [], 0
        raw = record["raw"]
        head, max_stage = int(raw[39 + chain_index]), int(raw[30 + chain_index])
        nodes = []
        index = head
        for stage in range(1, max_stage + 1):
            unit = self.defunits.get(index)
            if index <= 0 or unit is None:
                break
            nodes.append({"stage": stage, "defunit": index, "define_id": unit["define_id"]})
            index = int(unit["next"])
        return nodes, max_stage

    def entity_scene(self, entity_id):
        record = self.entity_by_id.get(entity_id)
        return int(record["scene"]) if record else None

    # ── 页面注册与链接 ──

    def register(self, cid, path, title, source):
        self.meta[cid] = {"path": path, "title": title, "source": source}

    def register_all(self):
        for r in self.chars:
            i = r["index"]
            self.register(f"char:{i}", f"characters/{i:04d}.md", self.char_name(i), f"WarPC.dat #{i}")
        for r in self.item_by_id.values():
            i = r["item_id"]
            self.register(f"item:{i}", f"items/{i:04d}.md", self.item_name(i), f"TKItem.dat #{r['index']} (item_id={i})")
        for r in self.skills:
            i = r["index"]
            self.register(f"skill:{i}", f"skills/{i:04d}.md", self.skill_name(i) or f"技能#{i}", f"TKSkill.dat #{i}")
        scene_ids = sorted(set(self.scenes) | {r["scene"] for r in self.entities if r["type"] != 0})
        for s in scene_ids:
            slug = "global" if s == -1 else f"{s:03d}"
            self.register(f"scene:{s}", f"scenes/{slug}.md", self.scene_name(s), f"SC.GRP #{s} + TKMat.dat")
            self.register(f"story:{s}", f"story/{slug}.md", f"剧情 · {self.scene_name(s)}", f"TKD.dat + TKMat.dat + TKDefUnit.dat")
        for b in sorted(self.battles):
            self.register(f"battle:{b}", f"battles/{b:03d}.md", f"战斗 #{b}", f"WarData.dat #{b}")
        self.scene_ids = scene_ids
        self.register("story:orphans", "story/orphans.md", "剧情 · 未定位场景的 DEFINE", "TKD.dat")
        for cid, path, title, source in [
            ("ref:statuses", "reference/statuses.md", "状态表", "editor_utils/game_defs.py"),
            ("ref:flags", "reference/flags.md", "全局标志", "TKD.dat"),
            ("ref:commands", "reference/commands.md", "脚本指令表", "DEFCMD.LST + sub_40EBD4"),
            ("ref:macros", "reference/text_macros.md", "文本控制码", "TKT.dat"),
            ("INDEX", "INDEX.md", "总目录", "全部"),
        ]:
            self.register(cid, path, title, source)

    def begin(self, cid):
        self.cur_cid = cid
        self.cur_path = self.meta[cid]["path"]

    def anchor(self, name):
        self.anchors[self.cur_path].add(name)
        return f'<a id="{name}"></a>\n'

    def rel(self, path) -> str:
        return os.path.relpath(path, os.path.dirname(self.cur_path)).replace(os.sep, "/")

    def link(self, cid, label=None, anchor=None) -> str:
        target = self.meta.get(cid)
        if not target:
            return label or cid
        self.refs[self.cur_cid].add(cid)
        text = label if label is not None else target["title"]
        suffix = f"#{anchor}" if anchor else ""
        return f"[{esc(text)}]({self.rel(target['path'])}{suffix})"

    def ref_link(self, path, anchor, label) -> str:
        return f"[{esc(label)}]({self.rel(path)}#{anchor})"

    def flag_link(self, flag_id) -> str:
        self.refs[self.cur_cid].add(f"flag:{flag_id}")
        return self.ref_link("reference/flags.md", f"f{flag_id}", f"标志#{flag_id}")

    def status_link(self, status_id) -> str:
        if not 0 <= status_id < len(STATUS_NAMES):
            return f"状态#{status_id}"
        self.refs[self.cur_cid].add(f"status:{status_id}")
        return self.ref_link("reference/statuses.md", f"s{status_id}", STATUS_NAMES[status_id])

    def item_link(self, item_id, label=None) -> str:
        item_id = int(item_id)
        if item_id == 10000:
            return "银两"
        if item_id in PLACEHOLDER_ITEM_IDS or item_id not in self.item_by_id:
            return f"物品#{item_id}" if item_id else "—"
        return self.link(f"item:{item_id}", label or self.item_name(item_id))

    def skill_link(self, skill_id, label=None) -> str:
        skill_id = int(skill_id)
        if skill_id not in self.skill_by_id:
            return "—" if skill_id <= 0 else f"技能#{skill_id}"
        return self.link(f"skill:{skill_id}", label or self.skill_name(skill_id) or f"技能#{skill_id}")

    def char_link(self, char_id, label=None) -> str:
        char_id = int(char_id)
        if char_id not in self.char_by_id:
            return f"角色#{char_id}"
        return self.link(f"char:{char_id}", label or self.char_name(char_id))

    def scene_link(self, scene_id, label=None) -> str:
        if f"scene:{scene_id}" not in self.meta:
            return f"场景#{scene_id}"
        return self.link(f"scene:{scene_id}", label or self.scene_name(scene_id))

    def battle_link(self, battle_id, label=None) -> str:
        battle_id = int(battle_id)
        if battle_id not in self.battles:
            return f"战斗#{battle_id}"
        return self.link(f"battle:{battle_id}", label or f"战斗 #{battle_id}")

    def entity_label(self, entity_id) -> str:
        record = self.entity_by_id.get(int(entity_id))
        if not record:
            return f"实体#{entity_id}"
        scene = self.entity_scene(int(entity_id))
        name = self.speaker_name(int(entity_id))
        kind = MC.ENTITY_TYPES.get(record["type"], str(record["type"]))
        base = f"实体#{entity_id}（{kind}·{name}）"
        if f"story:{scene}" in self.meta:
            anchor = f"e{entity_id}" if int(entity_id) in self.story_entities else None
            return self.link(f"story:{scene}", base, anchor) + f" @ {self.scene_name(scene)}"
        return base

    # ── 交叉索引 ──

    def build_indexes(self):
        self.entity_char = {}
        for r in self.chars:
            linked = int(r.get("entity_link", 0))
            if linked > 0:
                self.entity_char[linked] = r["index"]
        self.scene_entities = defaultdict(list)
        for r in self.entities:
            if r["type"] != 0:
                self.scene_entities[int(r["scene"])].append(r["index"])
        # 与 render_story 的 eids 规则一致：只有挂链实体才有 #e 锚点
        self.story_entities = {e for s in self.scene_ids for e in self.scene_entities.get(s, [])
                               if any(self.chain(e, c)[0] for c in range(3))}

        self.char_scenes = defaultdict(set)
        for eid, cid in self.entity_char.items():
            scene = self.entity_scene(eid)
            if scene is not None:
                self.char_scenes[cid].add(scene)
        for r in self.entities:
            if r["type"] == 200:
                block = int(r["raw"][51])
                if 1 <= block <= 30:
                    self.char_scenes[block - 1].add(int(r["scene"]))

        self.char_battles = defaultdict(lambda: {"must": set(), "enemy": set()})
        for bid, b in self.battles.items():
            for v in b["must_chars"]:
                if v not in (0, 255):
                    self.char_battles[v - 1]["must"].add(bid)
            for i, eid in enumerate(b["enemy_ids"]):
                if eid > 0 or b["enemy_lv"][i] > 0:
                    self.char_battles[eid + 35]["enemy"].add(bid)

        self.skill_learners = defaultdict(lambda: defaultdict(list))
        self.char_learn = {}
        for r in self.chars:
            raw = r["_raw16"]
            states = {}
            for skill_id in range(BL.SKILL_LEARN_COUNT):
                word = int(raw[BL.SKILL_LEARN_BASE + skill_id // 2])
                state = (word >> (8 * (skill_id % 2))) & 0xFF
                if state:
                    states[skill_id] = state
                    self.skill_learners[skill_id][state].append(r["index"])
            self.char_learn[r["index"]] = states

        self.skill_out = defaultdict(list)
        self.skill_in = defaultdict(list)
        for r in self.skills:
            for i in range(8):
                target, weight = int(r[f"ref_skill{i}"]), int(r[f"ref_type{i}"])
                if target > 0 and weight > 0:
                    self.skill_out[r["index"]].append((target, weight))
                    self.skill_in[target].append((r["index"], weight))

        self.char_command_kon = defaultdict(dict)
        for r in self.chars:
            raw = r["_raw16"]
            for slot in range(BL.WARPC_LEGACY_SKILL_MAX):
                kon_index = int(raw[273 + slot])
                if 0 < kon_index < len(self.kon):
                    self.char_command_kon[r["index"]][slot] = kon_index

        self.item_sources = defaultdict(lambda: defaultdict(list))
        self.skill_sources = defaultdict(lambda: defaultdict(list))
        self.battle_triggers = defaultdict(lambda: {"scripts": [], "zones": []})
        self.flag_uses = defaultdict(list)
        self.scene_shops = defaultdict(set)
        self.define_scene = {}
        self.scene_defines = defaultdict(list)
        self.chain_defines = defaultdict(set)
        self.note_uses = defaultdict(list)
        self.var_uses = defaultdict(list)

        for r in self.shops:
            ref = int(r["item_ref"])
            record = self.item_by_index.get(ref)
            if record and record["item_id"] not in PLACEHOLDER_ITEM_IDS:
                self.item_sources[record["item_id"]]["shop"].append(r)

        for r in self.chars:
            for i in range(4):
                iid = int(r[f"equip_id{i}"])
                if iid in self.item_by_id:
                    self.item_sources[iid]["equipped"].append((r["index"], i))
            for i in range(3):
                iid = int(r[f"drop_item{i}"])
                if iid in self.item_by_id:
                    self.item_sources[iid]["drop"].append((r["index"], i))
        for r in self.item_by_id.values():
            for key in ("attach_skill", "equip_learn", "use_learn1", "use_learn2"):
                sid = int(r.get(key, 0))
                if sid in self.skill_by_id:
                    self.skill_sources[sid][key].append(r["item_id"])

        for bid, b in self.battles.items():
            for i, iid in enumerate(b["trea_sub"]):
                if iid:
                    self.item_sources[int(iid)]["battle_treasure"].append((bid, i))

        for r in self.entities:
            eid, typ = r["index"], r["type"]
            raw = r["raw"]
            scene = int(r["scene"])
            if typ == 16:
                for g in range(3):
                    bid = int(raw[52 + g])
                    if bid in self.battles:
                        self.battle_triggers[bid]["zones"].append((eid, g, int(raw[55 + g])))
            if typ == 110:
                lo, hi = int(raw[53]), int(raw[54])
                if 0 < lo <= hi and hi - lo <= 64:
                    for iid in range(lo, hi + 1):
                        if iid in self.item_by_id:
                            self.item_sources[iid]["machine"].append(eid)
            for c in range(3):
                nodes, _ = self.chain(eid, c)
                for node in nodes:
                    self.chain_defines[scene].add(node["define_id"])

        for did, record in self.defines.items():
            scene = self.entity_scene(int(record["entity"]))
            self.define_scene[did] = scene
            if scene is not None:
                self.scene_defines[scene].append(did)
            for node in walk(self.parsed[did]):
                self.scan_command(node, did, scene)
                if node["name"] in TALK_CMDS:
                    idx = TALK_CMDS[node["name"]]
                    if len(node["args"]) > idx and isinstance(node["args"][idx], int):
                        self.talk_expected.add(node["args"][idx])

        self.all_chain_defines = set().union(*self.chain_defines.values()) if self.chain_defines else set()
        self.orphan_defines = sorted(d for d in self.defines
                                     if d not in self.all_chain_defines and self.define_scene.get(d) is None)
        self.stats["entities_total"] = len(self.entities)
        self.stats["entities_active"] = sum(1 for r in self.entities if r["type"] != 0)
        self.stats["defines_total"] = len(self.defines)
        self.stats["defines_chain_linked"] = len(self.all_chain_defines & set(self.defines))
        self.stats["defines_unassigned"] = sum(1 for s in self.define_scene.values() if s is None)
        self.stats["defines_orphan"] = len(self.orphan_defines)

    def scan_command(self, node, did, scene):
        name, args = node["name"], node["args"]
        a = [int(x) if isinstance(x, int) else None for x in args]
        loc = (scene, did)
        if name in ("SetFlag", "AddFlag", "SetFlagVar", "AddFlagVar") and a and a[0] is not None:
            self.flag_uses[a[0]].append((loc, name, args))
        elif name == "CheckFlag" and a and a[0] is not None:
            self.flag_uses[a[0]].append((loc, name, args))
        if name == "GetItem" and len(a) >= 1 and a[0] is not None:
            self.item_sources[a[0]]["script"].append((loc, args))
        if name == "CheckItem" and a and a[0] is not None:
            self.item_sources[a[0]]["check"].append((loc, args))
        if name == "War" and a and a[0] is not None and a[0] in self.battles:
            self.battle_triggers[a[0]]["scripts"].append(loc)
        if name == "BuyMenu" and len(a) >= 2 and a[1] is not None:
            self.scene_shops[scene].add(a[1])
        if name == "Note" and len(a) >= 2 and None not in a[:2]:
            self.note_uses[a[0]].append((loc, a[1]))
        if name in ("SetVar", "Random", "SetSwitch", "CheckResult", "MenuTalk") and a:
            slot = a[1] if name in ("MenuTalk", "CheckResult") and len(a) > 1 else a[0]
            if slot is not None:
                self.var_uses[(name, slot)].append(loc)
        if name in ("TeamMember", "CheckMember", "Attribute") and a and a[0] is not None and a[0] >= 0:
            if scene is not None:
                self.char_scenes[a[0]].add(scene)

    # ── 脚本渲染 ──

    def cmd_desc(self, name, args) -> str:
        fn = MSD.SCRIPT_CMD_DESC.get(name)
        str_args = [str(a) for a in args]
        if fn:
            try:
                return fn(str_args, self.tkt, self.item_names)
            except TypeError:
                try:
                    return fn(str_args, self.tkt)
                except Exception:
                    pass
            except Exception:
                pass
        return f"{name}({', '.join(str_args)})"

    def quote(self, text, pad) -> list:
        lines = []
        for line in (text or "").split("\n"):
            lines.append(f"{pad}> {line}".rstrip())
        return lines

    def render_nodes(self, nodes, owner, depth=0) -> list:
        pad = "  " * depth
        lines = []
        for node in nodes:
            for comment in node["comments"]:
                lines.append(f"{pad}- *原注：{esc(comment)}*")
            name, args = node["name"], node["args"]
            if name == "#comment":
                continue
            desc = self.cmd_desc(name, args)
            extra = self.command_links(name, args)
            lines.append(f"{pad}- {esc(desc)}" + (f"　{extra}" if extra else ""))
            if name in TALK_CMDS:
                text_id = args[TALK_CMDS[name]] if len(args) > TALK_CMDS[name] else None
                if isinstance(text_id, int):
                    self.talk_cited.add(text_id)
                    text = self.render_text(text_id)
                    speaker = self.speaker_for(args[0], owner) if TALK_CMDS[name] and args else ""
                    if not text:
                        lines.append(f"{pad}  > _（TKT #{text_id} 无文本）_")
                        self.warnings.append(f"TKT #{text_id} 无文本")
                    else:
                        prefix = f"**{esc(speaker)}**：" if speaker else ""
                        body = self.quote(text, pad + "  ")
                        if prefix:
                            body[0] = body[0].replace("> ", "> " + prefix, 1)
                        lines += body
                        lines.append(f"{pad}  > <small>TKT #{text_id}</small>")
            if name == "MenuTalk" and args and isinstance(args[0], int):
                for i, opt in enumerate((self.render_text(args[0]) or "").split("\n")):
                    if opt.strip():
                        lines.append(f"{pad}  {i}. {esc(opt.strip())}")
            if node["body"] is not None:
                label = {"War": "胜利", "MiniGame": "通关"}.get(name, "成立")
                lines.append(f"{pad}  - **{label}：**")
                lines += self.render_nodes(node["body"], owner, depth + 2)
            if node["else_body"]:
                label = {"War": "失败", "MiniGame": "未通关"}.get(name, "否则")
                lines.append(f"{pad}  - **{label}：**")
                lines += self.render_nodes(node["else_body"], owner, depth + 2)
        return lines

    def command_links(self, name, args) -> str:
        a = [int(x) if isinstance(x, int) else None for x in args]
        out = []
        if name in ("SetFlag", "AddFlag", "CheckFlag", "SetFlagVar", "AddFlagVar") and a and a[0] is not None:
            out.append(self.flag_link(a[0]))
        if name in ("GetItem", "CheckItem") and a and a[0] is not None:
            out.append(self.item_link(a[0]))
        if name == "War" and a and a[0] is not None:
            out.append(self.battle_link(a[0]))
        if name in ("TeamMember", "CheckMember") and a and a[0] is not None and a[0] >= 0:
            out.append(self.char_link(a[0]))
        if name == "ChangeScene" and a and a[0] is not None:
            out.append(self.scene_link(a[0]))
        if name in ("TalkB", "TalkA", "SetTalkB") and a and a[0] is not None and a[0] >= 0:
            out.append(self.entity_label(a[0]))
        if name == "SetMusic" and a and a[0] is not None:
            out.append(self.scene_link(a[0]))
        return " · ".join(out)

    # ── 人物页 ──

    def render_characters(self):
        for r in self.chars:
            i = r["index"]
            cid = f"char:{i}"
            self.begin(cid)
            raw = r["_raw16"]
            parts = [f"# {self.char_name(i)}\n",
                     f"`{self.meta[cid]['source']}` · 数据：`game/assets/data/warpc.json`\n"]
            if i <= 30:
                parts.append("分类：主角团 / 可招募角色（WarPC 0–30）\n")
            elif i <= 35:
                parts.append("分类：特殊角色敌方副本（WarPC 31–35）\n")
            else:
                parts.append("分类：敌军角色（WarPC 36–142，敌军 ID = 索引 − 35）\n")

            hid = int(raw[BL.HISTORY_FIELD_IDX]) or (BL.HISTORY_TKT_BASE + i)
            bio = self.render_text(hid) if (int(raw[BL.HISTORY_FIELD_IDX]) or i <= HISTORY_MAX_INDEX) else ""
            parts.append("## 列传\n")
            if bio and bio not in ("0", ""):
                parts.append(f"> {bio.replace(chr(10), chr(10) + '> ')}\n")
                parts.append(f"<small>来源 TKT #{hid}（原版公式 9050 + 角色序号，见 "
                             f"`tools/TKSSuite/tks_book/book_loader.py` HISTORY_TKT_BASE）</small>\n")
            else:
                parts.append("_原版无列传文本。列传块实测仅 TKT 9050–9080 对应 WarPC 0–30；"
                             "序号 31 起该规则会落到占位符或技能名文本，故不套用。_\n")

            parts.append("## 关联\n")
            linked = int(r.get("entity_link", 0))
            rows = [["地图实体", self.entity_label(linked) if linked > 0 else "无（补丁字段 [263]=0）"],
                    ["头像", f"Fa.JVG 块 {r['portrait'] * 2}（大）/ {r['portrait'] * 2 + 1}（缩略）"],
                    ["队伍头像", f"Mu.JVG 块 {int(raw[261]) or r['portrait'] + 211}"],
                    ["战场图集", f"Awk/Awt.JVG 块 {int(raw[260])}" if int(raw[260]) else "原版硬编码公式（索引+6 / 记录号+12）"]]
            scenes = sorted(self.char_scenes.get(i, set()))
            rows.append(["出现场景", ", ".join(self.scene_link(s) for s in scenes) or "无"])
            cb = self.char_battles.get(i)
            if cb:
                rows.append(["必须出场", ", ".join(self.battle_link(b) for b in sorted(cb["must"])) or "无"])
                rows.append(["作为敌军", ", ".join(self.battle_link(b) for b in sorted(cb["enemy"])) or "无"])
            parts.append(table(["项", "值"], rows))

            parts.append("## 字段表\n")
            parts.append("<small>标签与偏移取自 `tools/TKSSuite/warpc_editor/warpc_schema.py`；"
                         "偏移为 int16 字索引（文档字节偏移 ÷ 2）。</small>\n")
            for group, keys in WS.SCHEMA_GROUPS:
                rows = []
                for key in keys:
                    fd = WS.FIELD_SCHEMA.get(key)
                    if fd is None or key not in r:
                        continue
                    rows.append([fd.label, self.char_value(i, key, r[key]),
                                 fd.offset // 2, fd.comment or ""])
                if rows:
                    parts.append(f"### {group}\n")
                    parts.append(table(["字段", "值", "字偏移", "原版说明"], rows))

            parts.append("## 技能\n")
            slots = [int(raw[82 + k]) for k in range(6)]
            parts.append(table(["槽", "字偏移", "技能"],
                               [[k, 82 + k, self.skill_link(v)] for k, v in enumerate(slots)]))
            states = self.char_learn.get(i, {})
            if states:
                grouped = defaultdict(list)
                for sid, state in sorted(states.items()):
                    grouped[state].append(sid)
                rows = []
                for state, sids in sorted(grouped.items()):
                    if 1 <= state <= 9:
                        label = f"等待学（进度 {state}）"
                    else:
                        label = SKILL_STATE_LABELS.get(state, f"状态{state}")
                    rows.append([f"{state} · {label}", len(sids),
                                 ", ".join(self.skill_link(s) for s in sids)])
                parts.append("### 学习状态（打包字节 [88]–[259]，344 技能 × 1 byte）\n")
                parts.append(table(["状态", "数量", "技能"], rows))
                parts.append("<small>解包方式同 `GameState._load_base_skills`："
                             "`word = raw[88 + id//2]`，`state = (word >> (8*(id%2))) & 0xFF`。"
                             "20/30 = 已学会。</small>\n")
            kon = self.char_command_kon.get(i, {})
            if kon:
                parts.append("### 指令技能 → TKKon（[273+技能ID]）\n")
                parts.append(table(["技能", "TKKon", "TKAct"],
                                   [[self.skill_link(s), f"#{k}",
                                     f"#{self.kon[k]['tkact_id']}"] for s, k in sorted(kon.items())]))
            self.bodies[cid] = "\n".join(parts)

    def char_value(self, index, key, value):
        v = int(value)
        if key == "name_id":
            return f"{v} → {self.char_name(index)}"
        if key.startswith("equip_id"):
            return f"{v} → {self.item_link(v)}" if v else "0（空）"
        if key.startswith("drop_item"):
            return f"{v} → {self.item_link(v)}" if v else "0（空）"
        if key in ("equip_skill0", "equip_skill1", "equip_skill2", "equip_skill3", "passive1", "passive2"):
            return f"{v} → {self.skill_link(v)}" if v > 0 else f"{v}"
        if key == "entity_link":
            return f"{v} → {self.entity_label(v)}" if v > 0 else "0"
        if key == "history_text_id":
            return f"{v}（0 = 用原公式 9050+序号）"
        if key == "special_flag":
            return f"{v} = {bits(v, [n for _, n, _ in WS.COMBAT_FLAG_BITS])}"
        if key == "move_flags":
            return f"{v} = {bits(v, [n for _, n, _ in WS.MOVE_FLAG_BITS])}"
        if key in WS.USE_RIGHT_DEFS:
            label, opts = WS.USE_RIGHT_DEFS[key]
            return f"{v} = " + (", ".join(n for bit, n in opts if bit == 0 or v & bit) or "无")
        if key == "reaction_group":
            return WS.REACTION_GROUP_VALUES[v] if 0 <= v < len(WS.REACTION_GROUP_VALUES) else str(v)
        if key.startswith("status_slot"):
            lo, hi = v & 0xFF, (v >> 8) & 0xFF
            if not lo:
                return "0（空）"
            return f"{v} = {self.status_link(lo - 1)}（ID {lo}）持续 {hi} 回合"
        if key == "cause_mask1":
            return f"{v} = {mask_statuses(v, self.char_by_id[index].get('cause_mask2', 0))}"
        if key == "cause_mask2":
            return f"{v}（与 cause_mask1 合成 32 位掩码）"
        fd = WS.FIELD_SCHEMA.get(key)
        if fd and fd.enum_items:
            for item in fd.enum_items:
                if str(item).startswith(f"{v}-"):
                    return str(item)
        return str(v)

    # ── 物品页 ──

    def render_items(self):
        for r in sorted(self.item_by_id.values(), key=lambda x: x["item_id"]):
            iid, index = r["item_id"], r["index"]
            cid = f"item:{iid}"
            self.begin(cid)
            page = int(r["tab_code"])
            parts = [f"# {self.item_name(iid)}\n",
                     f"`{self.meta[cid]['source']}` · 数据：`game/assets/data/tkitem.json`\n",
                     f"分类：**{BL.PAGE_NAMES.get(page, f'页{page}')}**（tab_code={page}） · "
                     f"使用权限：{BL.use_right_label(int(r['equip_type']), page)}"
                     f"（equip_type={r['equip_type']} 位掩码）\n"]
            desc = self.render_text(r["desc_id"])
            parts.append("## 说明\n")
            parts.append(f"> {desc.replace(chr(10), chr(10) + '> ')}\n" if desc else "_（无说明文本）_\n")
            parts.append(f"<small>TKT #{r['desc_id']}；名称 TKT #{r['name_id']}；"
                         f"图标 Mu.JVG 帧 {int(r['icon']) + 130}（icon={r['icon']}）</small>\n")

            rows = [["价格", r["price"]], ["医术要求", r["medicine"]],
                    ["生命上限+", r["hp_inc"]], ["内力上限+", r["mp_inc"]],
                    ["生命恢复", r["hp_heal"]], ["内力恢复", r["mp_heal"]],
                    ["攻击", r["atk"]], ["防御", r["def_"]], ["命中", r["hit"]],
                    ["闪避", r["dodge"]], ["速度", r["spd"]], ["幸运", r["luk"]],
                    ["精神", r["spi"]], ["体力", r["vit"]], ["JP 加成", r["jp_bonus"]]]
            parts.append("## 数值\n")
            parts.append(table(["字段", "值"], [row for row in rows if int(row[1]) != 0] or [["（全为 0）", ""]]))
            parts.append(f"战斗标志：{bits(r['combat_flag'], BL.COMBAT_FLAG_NAMES)}（combat_flag={r['combat_flag']}）\n")
            parts.append(f"额外标志：{bits(r['extra_flags'], BL.EXTRA_FLAG_NAMES)}（extra_flags={r['extra_flags']}）\n")
            parts.append(f"攻击导致状态：{mask_statuses(r['cause_mask1'], r['cause_mask2'])}\n")
            parts.append(f"解除状态：{mask_statuses(r['cure_mask1'], r['cure_mask2'])}\n")

            parts.append("## 技能关联\n")
            parts.append(table(["字段", "值"], [
                ["附加技能 attach_skill", self.skill_link(r["attach_skill"]) if int(r["attach_skill"]) > 0 else "无"],
                ["装备学习 equip_learn", self.skill_link(r["equip_learn"]) if int(r["equip_learn"]) > 0 else "无"],
                ["使用学习1 use_learn1", self.skill_link(r["use_learn1"]) if int(r["use_learn1"]) > 0 else "无"],
                ["使用学习2 use_learn2", self.skill_link(r["use_learn2"]) if int(r["use_learn2"]) > 0 else "无"],
            ]))
            kon_index = int(r["tkkon_index"])
            if 0 < kon_index < len(self.kon):
                kon = self.kon[kon_index]
                parts.append(f"使用效果链：TKKon #{kon_index} → TKAct #{kon['tkact_id']}"
                             f"（exec_mode={kon['exec_mode']} target_param={kon['target_param']} "
                             f"target_filter={kon['target_filter']}）\n")

            src = self.item_sources.get(iid, {})
            parts.append("## 获取途径\n")
            if src.get("shop"):
                rows = []
                for s in src["shop"]:
                    cond = int(s["condition"])
                    rule = "随机抽选（最多 5 件）" if cond == 1 else \
                        f"出现概率 = clamp(基准值 − {cond}, 0, 100)%（药店基准=医术，其余=队伍最大幸运）"
                    rows.append([f"TKShop #{s['index']}", AREA_NAMES.get(int(s["area_id"]), s["area_id"]), rule])
                parts.append("### 商店\n" + table(["记录", "区域", "出现条件"], rows))
            if src.get("script"):
                rows = [[self.scene_link(s) if s is not None and f"scene:{s}" in self.meta else "全局",
                         f"DEFINE {d}", self.cmd_desc("GetItem", a)]
                        for (s, d), a in src["script"]]
                parts.append("### 脚本给予 / 扣除\n" + table(["场景", "DEFINE", "指令"], rows))
            if src.get("drop"):
                labels = ["必掉落（死亡 100% / 探宝 80%）", "高概率（死亡 20% / 探宝 15%）", "低概率（死亡 5% / 探宝 5%）"]
                parts.append("### 角色掉落\n" + table(["角色", "槽"],
                             [[self.char_link(c), labels[i]] for c, i in src["drop"]]))
            if src.get("battle_treasure"):
                parts.append("### 战场宝物\n" + table(["战斗", "宝物组"],
                             [[self.battle_link(b), f"#{i}"] for b, i in src["battle_treasure"]]))
            if src.get("machine"):
                parts.append("### 场景机关（TKMat type=110）\n" +
                             ", ".join(self.entity_label(e) for e in src["machine"]) + "\n")
            if src.get("equipped"):
                parts.append("### 初始装备者\n" + table(["角色", "槽"],
                             [[self.char_link(c), f"#{i}"] for c, i in src["equipped"]]))
            if not src:
                parts.append("_原版数据中未找到商店 / 脚本 / 掉落 / 宝物 / 机关来源。_\n")
            self.bodies[cid] = "\n".join(parts)

    # ── 技能页 ──

    def render_skills(self):
        for r in self.skills:
            i = r["index"]
            cid = f"skill:{i}"
            self.begin(cid)
            name = self.skill_name(i) or f"技能#{i}"
            parts = [f"# {name}\n",
                     f"`{self.meta[cid]['source']}` · 数据：`game/assets/data/tkskill.json`\n",
                     f"类型：**{SKILL_TYPES.get(int(r['type']), r['type'])}** · "
                     f"JP 消耗 {r['jp_cost']} · 内力消耗 {r['mp_cost']} · "
                     f"攻击类型 {BL.ATK_TYPES.get(int(r['atk_type']), r['atk_type'])}\n"]
            desc = self.render_text(r["skill_desc_id"])
            parts.append("## 说明\n")
            parts.append(f"> {desc.replace(chr(10), chr(10) + '> ')}\n" if desc else "_（无说明文本）_\n")
            parts.append(f"<small>名称 TKT #{r['skill_text_id']}（原版 `sub_418C90` 以 `%-10.10s%4d` "
                         f"打印，前导空格有意义）；说明 TKT #{r['skill_desc_id']}</small>\n")

            parts.append("## 效果参数\n")
            rows = [[k, v] for k, v in r.items() if k not in ("index", "skill_text_id", "skill_desc_id", "type")
                    and not k.startswith(("ref_skill", "ref_type"))]
            parts.append(table(["字段", "值"], rows))
            caveats = []
            if int(r.get("trigger_prob", 0)) in (50, 75):
                caveats.append(f"`trigger_prob={r['trigger_prob']}` 的档位语义")
            if int(r.get("turn_shift", 0)) != 0:
                caveats.append(f"`turn_shift={r['turn_shift']}` 速度系数的接入时序")
            if caveats:
                parts.append("\n<small>⚠ 未对齐项（不臆造语义）：" + "、".join(caveats)
                             + "，原版依据尚未核实。见 `AGENTS.md`。</small>\n")

            parts.append("## 学习链\n")
            out = self.skill_out.get(i, [])
            parts.append("### 本技能积累到的目标（ref_skill / ref_type）\n")
            parts.append(table(["目标技能", "权重"], [[self.skill_link(t), w] for t, w in out]) if out
                         else "_（无）_\n")
            parts.append("<small>权重累加到目标的学习进度 byte_757FB8，≥10 转「可以学」"
                         "（`sub_41E248`，见 `docs/skill_editor`）。</small>\n")
            inc = self.skill_in.get(i, [])
            parts.append("### 哪些技能为本技能积累进度\n")
            parts.append(table(["来源技能", "权重"], [[self.skill_link(s), w] for s, w in inc]) if inc
                         else "_（无）_\n")

            learners = self.skill_learners.get(i, {})
            if learners:
                parts.append("## 角色学习状态\n")
                rows = []
                for state, chars in sorted(learners.items()):
                    rows.append([f"{state} · {SKILL_STATE_LABELS.get(state, '进度' + str(state))}",
                                 len(chars), ", ".join(self.char_link(c) for c in chars)])
                parts.append(table(["状态", "人数", "角色"], rows))
            holders = [c for c, slots in self.char_command_kon.items() if i in slots]
            if holders:
                parts.append("### 作为指令技能挂在角色身上（WarPC [273+技能ID] → TKKon）\n")
                parts.append(table(["角色", "TKKon"],
                                   [[self.char_link(c), f"#{self.char_command_kon[c][i]}"] for c in sorted(holders)]))
            src = self.skill_sources.get(i, {})
            if src:
                parts.append("## 物品来源\n")
                labels = {"attach_skill": "附加技能", "equip_learn": "装备学习",
                          "use_learn1": "使用学习1", "use_learn2": "使用学习2"}
                rows = []
                for key, ids in src.items():
                    for iid in ids:
                        rows.append([labels.get(key, key), self.item_link(iid)])
                parts.append(table(["关系", "物品"], rows))
            self.bodies[cid] = "\n".join(parts)

    # ── 场景页 ──

    def render_scenes(self):
        for s in self.scene_ids:
            cid = f"scene:{s}"
            self.begin(cid)
            info = self.scenes.get(s, {})
            parts = [f"# {self.scene_name(s)}\n",
                     f"`{self.meta[cid]['source']}` · 场景 ID **{s}** · 名称 TKT #{BL.SCENE_NAME_TKT_BASE + s}\n"]
            if s == -1:
                parts.append("全局实体（TKMat.scene = −1），不属于任何单一场景，在所有场景生效。\n")
            else:
                if info.get("type") == "image":
                    img = f"../../game/assets/grp/sc/{info['image']}"
                    parts.append(f"背景：[{info['image']}]({img}) · {info['width']}×{info['height']} px"
                                 f" · 遮挡层 {'有' if info.get('has_layer2') else '无'}\n")
                    parts.append(f"![{self.scene_name(s)}]({img})\n")
                else:
                    parts.append(f"背景：SC.GRP 第 {s} 段为占位段（{info.get('size', 0)} 字节，无图像数据），"
                                 f"原版该场景不绘制独立背景。\n")
                music = int(self.bgm[s]) if s < len(self.bgm) else -1
                parts.append(f"BGM：{f'Sound/{music:04d}.mp3' if 0 <= music < 255 else '无'}"
                             f"（`scene_bgm.json[{s}]` = {music}，原版 byte_755B74）\n")
            parts.append(f"剧情页：{self.link(f'story:{s}')}\n")

            eids = self.scene_entities.get(s, [])
            counts = Counter(self.entity_by_id[e]["type"] for e in eids)
            parts.append("## 实体概览\n")
            parts.append(table(["类型", "数量"],
                               [[f"{t} · {MC.ENTITY_TYPES.get(t, '?')}", n] for t, n in sorted(counts.items())]))
            parts.append(f"合计 {len(eids)} 个实体（TKMat 全表 {self.stats['entities_total']} 条；"
                         f"`extract_tks.py` 导出时已按 `_has_data` 过滤空记录）。\n")

            rows = []
            for e in eids:
                rec = self.entity_by_id[e]
                if rec["type"] == 10:
                    raw = rec["raw"]
                    rows.append([e, f"({rec['x']}, {rec['y']})",
                                 self.scene_link(int(raw[52])),
                                 f"({int(raw[53])}, {int(raw[54])})", DIR8.get(int(raw[56]), raw[56]),
                                 int(raw[50]), int(raw[51])])
            if rows:
                parts.append("## 出入传送点（type=10，`sub_4081F8`）\n")
                parts.append(table(["实体", "位置", "目标场景", "目标坐标", "朝向", "通过条件", "面向掩码"], rows))

            rows = []
            for e in eids:
                rec = self.entity_by_id[e]
                if rec["type"] == 16:
                    raw = rec["raw"]
                    groups = ", ".join(f"{self.battle_link(int(raw[52 + g]))}（{int(raw[55 + g])}%）"
                                       for g in range(3) if int(raw[52 + g]) in self.battles)
                    rows.append([e, f"({rec['x']}, {rec['y']})",
                                 f"{int(raw[20])}×{int(raw[21])}", groups,
                                 "追随队伍" if int(raw[62]) else "固定等级", int(raw[60])])
            if rows:
                parts.append("## 随机战斗区（type=16，`sub_4084E0`）\n")
                parts.append(table(["实体", "位置", "碰撞盒", "战斗组（概率）", "等级同步", "冷却基准"], rows))
                parts.append("<small>3 个战斗 ID 连续存于 [52]–[54]，3 个概率连续存于 [55]–[57]（非交错）。</small>\n")

            rows = []
            for e in eids:
                rec = self.entity_by_id[e]
                if rec["type"] == 200:
                    raw = rec["raw"]
                    char_id = self.entity_char.get(e, -1)
                    if char_id < 0 and 1 <= int(raw[51]) <= 30:
                        char_id = int(raw[51]) - 1
                    rows.append([e, self.char_link(char_id) if char_id >= 0 else self.speaker_name(e),
                                 f"Cha.JVG #{int(raw[51])}", f"({rec['x']}, {rec['y']})",
                                 DIR8.get(int(rec["dir"]), rec["dir"]),
                                 "行走" if int(raw[70]) else "站桩", int(raw[15])])
            if rows:
                parts.append("## NPC（type=200）\n")
                parts.append(table(["实体", "身份", "立绘", "位置", "朝向", "移动模式", "交互距离"], rows))
                parts.append("<small>身份解析顺序同 `GameData.speaker_name`：entity_link → 三仙造型 → "
                             "Cha 块 1–30 对应 WarPC 0–29。Cha 块 0/147 是通用造型，不据此判定身份。</small>\n")

            rows = []
            for e in eids:
                rec = self.entity_by_id[e]
                if rec["type"] == 110:
                    raw = rec["raw"]
                    lo, hi = int(raw[53]), int(raw[54])
                    ql, qh = int(raw[55]), int(raw[56])
                    item = self.item_link(lo) if lo == hi else f"{self.item_link(lo)} ~ {self.item_link(hi)}"
                    rows.append([e, f"({rec['x']}, {rec['y']})", item,
                                 f"{ql}~{qh}" if ql != qh else str(ql),
                                 "已拾取" if int(raw[2]) & 0x100 else "未拾取"])
            if rows:
                parts.append("## 宝物机关（type=110，`sub_408B30`）\n")
                parts.append(table(["实体", "位置", "物品", "数量", "状态"], rows))

            rows = []
            for e in eids:
                rec = self.entity_by_id[e]
                if rec["type"] in (15, 20, 5):
                    raw = rec["raw"]
                    kind = MC.ENTITY_TYPES[rec["type"]]
                    detail = f"Ani.JVG #{int(raw[64])}" if rec["type"] == 20 else \
                        f"碰撞盒 {int(raw[20])}×{int(raw[21])}" if rec["type"] == 15 else "脚本自由字段"
                    rows.append([e, kind, f"({rec['x']}, {rec['y']})", detail,
                                 int(raw[30]), int(raw[31]), int(raw[32])])
            if rows:
                parts.append("## 触发区 / 事件对象 / 脚本对象\n")
                parts.append(table(["实体", "类型", "位置", "细节", "A链长", "B链长", "C链长"], rows))

            shops = sorted(self.scene_shops.get(s, set()))
            if shops:
                parts.append("## 商店\n")
                parts.append("<small>脚本 `BuyMenu(商店编号, 分类, 附加)` 的第 2 参数即 TKShop.area_id"
                             "（`sub_40EBD4` case50 → `sub_40D804` → `sub_4233C4`）。"
                             "分类 3 在指令表中标为「药品+道具」、在商店编辑器中标为「杂货」，两处标签不一致，"
                             "此处按 area_id 原值列出。\n"
                             "出现条件（`sub_4244CC`，见 `tools/TKSSuite/shop_editor/shop_editor.py` 模块头）："
                             "`condition==1` → 每次进店随机抽选，最多 5 件；"
                             "`condition!=1` → 概率 = clamp(基准值 − condition, 0, 100)%，"
                             "基准值药店取医术、其余取队伍最大幸运。"
                             "注意 `condition≤0` **不是**无条件必出，只是差值更大更易出现。</small>\n")
                for area in shops:
                    rows = []
                    for rec in self.shops:
                        if int(rec["area_id"]) != area:
                            continue
                        item = self.item_by_index.get(int(rec["item_ref"]))
                        if not item or item["item_id"] in PLACEHOLDER_ITEM_IDS:
                            continue
                        cond = int(rec["condition"])
                        rows.append([f"#{rec['index']}", self.item_link(item["item_id"]),
                                     item["price"],
                                     "随机抽选（最多 5 件）" if cond == 1 else f"概率 clamp(基准−{cond},0,100)%"])
                    parts.append(f"### area_id={area} · {AREA_NAMES.get(area, '未知')}\n")
                    parts.append(table(["TKShop", "物品", "价格", "出现条件"], rows))
            self.bodies[cid] = "\n".join(parts)

    # ── 战斗页 ──

    def render_battles(self):
        for bid, b in sorted(self.battles.items()):
            cid = f"battle:{bid}"
            self.begin(cid)
            parts = [f"# 战斗 #{bid}\n",
                     f"`{self.meta[cid]['source']}` · 数据：`game/assets/data/wardata.json`\n",
                     "_名称：原版数据表 `name_id`（字节 30–31）全 219 条均为 0，战斗名不在 WarData/TKT 内。"
                     "War.dll 官方战场编辑器的 69 条名称硬编码于其字符串表 0x66A8，未随游戏数据导出，"
                     "故此处不臆造名称。依据：`tools/TKSSuite/wardata_editor/wardata_editor.py` 模块头。_\n"]
            map_id = int(b["map_id"])
            wsc = self.wsc_manifest[map_id] if 0 <= map_id < len(self.wsc_manifest) else None
            rows = [["战场地图", f"WSC.GRP #{map_id}" + (f" · {wsc['width']}×{wsc['height']} px" if wsc else "")],
                    ["flags", f"{b['flags']}（bit1=失败条件 `sub_43CA64:102`，bit2=随机敌军 `sub_4307CC:200`）"],
                    ["回合限制", b["battle_turn_limit"] or "无"],
                    ["等级浮动", f"{b['lv_spread_lo']} ~ {b['lv_spread_hi']}"]]
            parts.append(table(["项", "值"], rows))
            if wsc:
                img = f"../../game/assets/grp/wsc/{wsc['image']}"
                parts.append(f"![战场 {bid} 地图]({img})\n")
            parts.append("<small>注意：`map_id` 索引 WSC.GRP（战场图），与场景页的 SC.GRP 编号不是同一空间；"
                         "`GameData.battle_map_info` 按位置取 `grp/wsc/manifest.json[map_id]`。</small>\n")

            must = [v - 1 for v in b["must_chars"] if v not in (0, 255)]
            parts.append("## 必须出场角色\n")
            parts.append(", ".join(self.char_link(c) for c in must) if must else "_（无）_")
            parts.append("\n<small>`must_chars` 为 +1 编码，0/255 = 空（`sub_4307CC:51`）。</small>\n")

            rows = []
            for i in range(18):
                eid = int(b["enemy_ids"][i])
                lv = int(b["enemy_lv"][i])
                if eid == 0 and lv == 0 and int(b["enemy_power"][i]) == 0:
                    continue
                flags = int(b["enemy_flags"][i])
                fl = ", ".join(n for bit, n in [(0, "精英"), (1, "特殊")] if flags & (1 << bit))
                if flags & (1 << 13):
                    fl += ", 阵营bit13"
                if flags & (1 << 14):
                    fl += ", 阵营bit14"
                rows.append([i, self.char_link(eid + 35), lv,
                             f"{b['enemy_lv_range'][2 * i]}, {b['enemy_lv_range'][2 * i + 1]}",
                             b["enemy_power"][i] or "普通士兵",
                             placement(b["enemy_xy"][2 * i], b["enemy_xy"][2 * i + 1]),
                             DIR8.get(int(b["enemy_delay"][i]), "随机" if not b["enemy_delay"][i] else b["enemy_delay"][i]),
                             fl or "—", flags])
            parts.append("## 敌军（18 槽）\n")
            parts.append(table(["槽", "角色", "等级", "等级参数", "属性加成", "位置", "朝向", "标志", "enemy_flags"], rows))
            parts.append("<small>敌军 ID + 35 = WarPC 索引（WarPC 0–34 玩家/独特角色，35–142 敌军）。"
                         "`enemy_power` = 属性加成倍率，0=普通士兵（可增援），≥1=将领 HP×N。"
                         "`enemy_delay` 实为敌方朝向（0=随机，1–4 四方向）。\n"
                         "位置列：X=0~31 为固定格 (X,Y)；X=-1~-5 为**区域请求**，从 WarWay 第 -X 区随机取一空格，"
                         "此时 Y 是占位值、放置时被覆写；X≥32 无效。"
                         "依据 `sub_431428:106-159,224-282`，见 "
                         "`docs/wardata_editor/战场随机逻辑详解.md:109-118`。</small>\n")

            rows = [[i, placement(b["ally_xy"][2 * i], b["ally_xy"][2 * i + 1]),
                     DIR8.get(int(b["ally_facing"][i]), b["ally_facing"][i])] for i in range(6)]
            parts.append("## 我方初始位置（6 槽）\n")
            parts.append(table(["槽", "位置", "朝向"], rows))
            parts.append("\n<small>位置语义同敌军（`ally_xy` 与 `enemy_xy` 共用上表规则）。</small>\n")

            rows = []
            for i in range(28):
                iid = int(b["trea_sub"][i]) if i < 10 else 0
                tt = int(b["trap_type"][i])
                if not iid and not tt:
                    continue
                rows.append([i,
                             placement(b["trap_xy"][2 * i], b["trap_xy"][2 * i + 1]),
                             self.item_link(iid) if iid else "—",
                             pair_range(b["trea_quant"][2 * i], b["trea_quant"][2 * i + 1]) if iid else "—",
                             TRAP_TYPES.get(tt, f"类型{tt}") if tt else "—",
                             pair_range(b["trap_pwr"][2 * i], b["trap_pwr"][2 * i + 1], False) if tt else "—"])
            parts.append("## 宝物与陷阱（28 槽，共享 X/Y）\n")
            parts.append(table(["槽", "位置", "宝物", "数量", "陷阱", "威力"], rows) if rows
                         else "_（无）_")
            if rows:
                parts.append("\n<small>原版是**一张 28 槽表**，`trap_xy[2i]/[2i+1]` 同时供宝物与陷阱使用"
                             "（`sub_431428:198-323`，编辑器标题「宝物和陷阱 — 28槽位, 共享X/Y」）。"
                             "宝物取 `trea_sub[i]` + `trea_quant[2i]/[2i+1]`（仅 i<10），陷阱取 `trap_type[i]` + "
                             "`trap_pwr[2i]/[2i+1]`；两者按字段独立判定、可在同一槽共存，原版数据未这样用。\n"
                             "设计师惯例：宝物走 0–9 槽，陷阱走 10–27 槽（`docs/wardata_editor/WarData_宝物陷阱槽位分析.md:205-224`）。\n"
                             "数量：`sub_434510` 原地改 min，仅当 min&lt;max 才加随机量，否则原值即**固定数量**"
                             "（`decompile/434510.c:36-37`，见 `docs/warpc_editor/掉落物品概率分析.md:246-255`）。"
                             "全 219 场 144 个宝物槽中 124 个 max=0，即固定数量，不是缺数据。\n"
                             "威力：`sub_431428:296` 同样只在 max&gt;min 时随机、结果为 0 时强制为 1；"
                             "但现有简化 snippet 未示 max≤min 分支的 power 初始化，故该情形标「待核」只列原始 pair"
                             "（74 个陷阱槽中有 5 个）。见 `docs/wardata_editor/战场陷阱系统完整逆向分析.md:308-315`。\n"
                             "陷阱伤害走 TKKon[type+551] 的 40 字节基础值，HP/MP 各 ×威力，属性相克再 ×2"
                             "（`sub_434C0C`，见 `docs/wardata_editor/战场陷阱系统完整逆向分析.md:367-392`）。</small>\n")

            grid = self.warway.get(map_id)
            if grid:
                parts.append(f"## 地形网格（WarWay #{map_id}，32×32）\n")
                # warway.json 存无符号字节，原版是 signed char（255 = -1 障碍）
                signed = [v - 256 if v > 127 else v for v in grid]
                counts = Counter(signed)
                parts.append(", ".join(f"{v}={n} 格" for v, n in sorted(counts.items())) + "\n")
                rows = ["".join("#" if v == -1 else "." if v == 0 else str(v) for v in signed[y * 32:(y + 1) * 32])
                        for y in range(32)]
                parts.append("`.`=可通行(0) `#`=障碍(-1/0xFF) `1`–`5`=特殊区域（触发地格特效）\n"
                             "<small>值语义依据 `sub_4355C4` + `sub_431428:106` + `sub_434D7C:60`，"
                             "见 `tools/TKSSuite/wardata_editor/wardata_editor.py` 模块头。</small>\n"
                             "```\n" + "\n".join(rows) + "\n```\n")

            trig = self.battle_triggers.get(bid, {"scripts": [], "zones": []})
            parts.append("## 触发来源\n")
            if trig["scripts"]:
                parts.append("### 脚本 `War(id)`\n")
                parts.append(table(["场景", "DEFINE"],
                                   [[self.scene_link(s) if s is not None and f"scene:{s}" in self.meta else "全局",
                                     f"`{d}`"] for s, d in trig["scripts"]]))
            if trig["zones"]:
                parts.append("### 随机战斗区（TKMat type=16）\n")
                parts.append(table(["实体", "组", "概率"],
                                   [[self.entity_label(e), g, f"{p}%"] for e, g, p in trig["zones"]]))
            if not trig["scripts"] and not trig["zones"]:
                parts.append("_原版 TKD 脚本与 TKMat 战斗区中均未引用此战斗 ID。_\n")
            self.bodies[cid] = "\n".join(parts)

    # ── 剧情页（按场景聚合）──

    def render_story(self):
        for s in self.scene_ids:
            cid = f"story:{s}"
            self.begin(cid)
            parts = [f"# 剧情 · {self.scene_name(s)}\n",
                     f"`{self.meta[cid]['source']}` · 场景页：{self.link(f'scene:{s}')}\n",
                     "<small>链路：TKMat 实体 [39+链] 头索引 / [30+链] 链长 → TKDefUnit.next 逐节点 → "
                     "DEFINE_ID = (实体号 << 16) | 块号 → TKD DEFINE  body → TalkB/TalkA 文本 ID → TKT。"
                     "A 链由 tick 自动执行，B 链由交互/传送/战斗触发，C 链原版未使用"
                     "（`mat_constants.SCRIPT_FIELDS`，`sub_40EBD4`）。</small>\n"]
            eids = [e for e in self.scene_entities.get(s, [])
                    if any(self.chain(e, c)[0] for c in range(3))]
            own_defines = [d for d in self.scene_defines.get(s, []) if d not in self.all_chain_defines]
            linked = sorted(self.chain_defines.get(s, set()) & set(self.defines))
            if not eids and not own_defines:
                parts.append("_该场景在原版 TKD 中没有 DEFINE 脚本，也没有挂链实体。_\n")
                self.bodies[cid] = "\n".join(parts)
                continue

            talk_ids, flags, items, wars = set(), set(), set(), set()
            for did in linked + own_defines:
                for node in walk(self.parsed.get(did, [])):
                    a = [int(x) if isinstance(x, int) else None for x in node["args"]]
                    if node["name"] in TALK_CMDS:
                        idx = TALK_CMDS[node["name"]]
                        if len(a) > idx and a[idx] is not None:
                            talk_ids.add(a[idx])
                    if node["name"] in ("SetFlag", "AddFlag", "CheckFlag", "SetFlagVar", "AddFlagVar") and a and a[0] is not None:
                        flags.add(a[0])
                    if node["name"] in ("GetItem", "CheckItem") and a and a[0] is not None:
                        items.add(a[0])
                    if node["name"] == "War" and a and a[0] is not None:
                        wars.add(a[0])
            parts.append("## 概览\n")
            parts.append(table(["项", "数量"], [
                ["挂链实体", len(eids)], ["链上 DEFINE", len(linked)],
                ["未挂链 DEFINE", len(own_defines)], ["对话文本", len(talk_ids)],
                ["涉及全局标志", len(flags)], ["涉及物品", len(items)], ["涉及战斗", len(wars)]]))
            if flags:
                parts.append("涉及标志：" + ", ".join(self.flag_link(f) for f in sorted(flags)) + "\n")
            if wars:
                parts.append("涉及战斗：" + ", ".join(self.battle_link(w) for w in sorted(wars)) + "\n")
            if items:
                parts.append("涉及物品：" + ", ".join(self.item_link(i) for i in sorted(items)) + "\n")

            rendered = set()
            toc = []
            for e in eids:
                rec = self.entity_by_id[e]
                toc.append(f"- [实体#{e} · {self.speaker_name(e)}](#e{e})")
            if own_defines:
                toc.append("- [未挂链的 DEFINE](#unlinked)")
            parts.append("## 目录\n" + "\n".join(toc) + "\n")

            for e in eids:
                rec = self.entity_by_id[e]
                raw = rec["raw"]
                parts.append(self.anchor(f"e{e}"))
                parts.append(f"## 实体#{e} · {self.speaker_name(e)}\n")
                parts.append(f"{MC.ENTITY_TYPES.get(rec['type'], rec['type'])} · 位置 ({rec['x']}, {rec['y']}) · "
                             f"朝向 {DIR8.get(int(rec['dir']), rec['dir'])} · "
                             f"Cha.JVG #{int(raw[51])} · Ani.JVG #{int(raw[64])}\n")
                for c, label in enumerate("ABC"):
                    nodes, max_stage = self.chain(e, c)
                    if not max_stage and not nodes:
                        continue
                    cur = int(raw[33 + c])
                    parts.append(f"### {label} 链（长 {max_stage}，当前进度 {cur}，头索引 {int(raw[39 + c])}）\n")
                    if not nodes:
                        parts.append("_链长为 0 或头索引无效，无节点。_\n")
                    for node in nodes:
                        did = node["define_id"]
                        mark = " ← 当前" if node["stage"] == cur else ""
                        if did in rendered:
                            parts.append(f"- 位置 {node['stage']}{mark}：DEFINE {did} → [见上文](#d{did})\n")
                            continue
                        rendered.add(did)
                        parts.append(self.render_define(did, f"位置 {node['stage']}{mark} · TKDefUnit #{node['defunit']}"))
            unlinked = [d for d in own_defines if d not in rendered]
            if unlinked:
                parts.append(self.anchor("unlinked"))
                parts.append("## 未挂链的 DEFINE\n")
                parts.append("<small>这些 DEFINE 的实体号属于本场景，但未被任何场景的 A/B/C 链引用"
                             "（可能由 `SetNowDef` 跳转、跨场景调用，或原版遗留未用）。</small>\n")
                for did in sorted(unlinked):
                    parts.append(self.render_define(did, "未挂链"))
            self.bodies[cid] = "\n".join(parts)

        self.begin("story:orphans")
        parts = ["# 剧情 · 未定位场景的 DEFINE\n",
                 f"`{self.meta['story:orphans']['source']}`\n",
                 "<small>这些 DEFINE 既未被任何 A/B/C 链引用，其实体号也无法在 TKMat 中定位到场景。"
                 "为保证资料完整仍全文收录，不猜测归属。</small>\n"]
        if not self.orphan_defines:
            parts.append("_（无）_\n")
        for did in self.orphan_defines:
            parts.append(self.render_define(did, "未定位场景"))
        self.bodies["story:orphans"] = "\n".join(parts)

    def render_define(self, did, label) -> str:
        self.define_hits[did] += 1
        record = self.defines.get(did)
        parts = [self.anchor(f"d{did}")]
        if record is None:
            parts.append(f"### DEFINE {did} · {label}\n_数据缺失：TKD 中无此 DEFINE。_\n")
            self.warnings.append(f"DEFINE {did} 缺失")
            return "\n".join(parts)
        comment = record.get("comment") or ""
        comment_tc = record.get("comment_tc") or ""
        title = f"DEFINE {did} · {label}"
        parts.append(f"### {title}\n")
        owner = int(record["entity"])
        parts.append(f"<small>实体号 {owner}（{self.entity_label(owner)}） · 块号 {record['block']}"
                     + (f" · 原注：{esc(comment)}" if comment else "")
                     + (f" · 繁体原注：{esc(comment_tc)}" if comment_tc and comment_tc != comment else "")
                     + "</small>\n")
        nodes = self.parsed.get(did, [])
        if not nodes:
            parts.append("_（空脚本）_\n")
        else:
            parts += self.render_nodes(nodes, owner)
            parts.append("")
        return "\n".join(parts)

    # ── 参考页 ──

    def render_reference(self):
        self.begin("ref:statuses")
        self.cur_path = "reference/statuses.md"
        parts = ["# 状态表（31 种）\n",
                 "<small>来源：`tools/TKSSuite/editor_utils/game_defs.py` STATUS_NAMES / STATUS_DESCRIPTIONS，"
                 "描述含反编译核验结论（官方说明与战斗代码不一致处已标注）。"
                 "图标 = Mu.JVG 帧 `状态ID + 242`。</small>\n"]
        rows = []
        for i, (name, (cat, duration, desc)) in enumerate(zip(STATUS_NAMES, STATUS_DESCRIPTIONS)):
            # 锚点必须落在各自表格行内，否则 31 个 #sN 链接全部跳到表头
            rows.append([self.anchor(f"s{i}").rstrip() + str(i), i + 1, name, cat,
                         "持续" if duration == -1 else f"{duration} 回合", desc])
        parts.append(table(["位", "游戏编号", "名称", "类别", "持续", "效果"], rows))
        parts.append("\n<small>⚠ idx14 与 idx15 同名「连计」，默认回合数分别为 5 与 0（byte_4EB790），是两个独立位。</small>\n")
        self.bodies["ref:statuses"] = "\n".join(parts)

        self.begin("ref:flags")
        self.cur_path = "reference/flags.md"
        parts = ["# 全局标志（SetFlag / AddFlag / CheckFlag）\n",
                 f"<small>从 {len(self.defines)} 个 DEFINE 的脚本中提取，共 {len(self.flag_uses)} 个不同标志 ID。"
                 "原版引擎未给标志命名，语义只能由读写它的脚本推断；此处只列客观使用位置，不臆造含义。</small>\n"]
        for flag in sorted(self.flag_uses):
            uses = self.flag_uses[flag]
            parts.append(self.anchor(f"f{flag}"))
            parts.append(f"## 标志 #{flag}\n")
            reads = [u for u in uses if u[1] == "CheckFlag"]
            writes = [u for u in uses if u[1] != "CheckFlag"]
            parts.append(f"读取 {len(reads)} 次 · 写入 {len(writes)} 次\n")
            rows = []
            for (scene, did), name, args in uses:
                rows.append([self.scene_link(scene) if scene is not None and f"scene:{scene}" in self.meta else "全局",
                             f"`{did}`", name, self.cmd_desc(name, args)])
            parts.append(table(["场景", "DEFINE", "指令", "描述"], rows))
        self.bodies["ref:flags"] = "\n".join(parts)

        self.begin("ref:commands")
        self.cur_path = "reference/commands.md"
        parts = ["# SCE 脚本指令表\n",
                 "<small>操作码来源：`game/assets/data/DEFCMD.LST` + `sub_40EBD4`；"
                 "描述与参数语义来源：`tools/TKSSuite/mat_editor/mat_script_desc.py` "
                 "SCRIPT_CMD_DESC / SCRIPT_CMD_PARAMS（含反编译引证）。</small>\n"]
        used = Counter()
        for nodes in self.parsed.values():
            for node in walk(nodes):
                if node["name"] != "#comment":
                    used[node["name"]] += 1
        rows = []
        for name, count in used.most_common():
            params = MSD.SCRIPT_CMD_PARAMS.get(name, [])
            spec = ", ".join(f"{i + 1}·{label}" for i, (label, _) in enumerate(params)) or "—"
            rows.append([name, count, len(params), spec])
        parts.append(table(["指令", "语料中出现次数", "参数数", "参数含义"], rows))
        parts.append("\n## 语料中未出现的标准指令\n")
        absent = [n for n in MSD.SCRIPT_COMMANDS if n not in used]
        parts.append(", ".join(absent) + "\n")
        self.bodies["ref:commands"] = "\n".join(parts)

        self.begin("ref:macros")
        self.cur_path = "reference/text_macros.md"
        counts = Counter()
        for text in self.tkt.values():
            i, n = 0, len(text)
            while i < n:
                spec = MC._CONTROL_TAGS.get(ord(text[i]))
                if spec:
                    counts[spec[0]] += 1
                    i += 1 + spec[1]
                else:
                    i += 1
        parts = ["# TKT 文本控制码\n",
                 "<small>字节长度取自 `tools/TKSSuite/mat_editor/mat_constants.py` _CONTROL_TAGS"
                 "（与 `tkt_editor` 编码器、`docs/tkt_editor/控制标签体系.md` 一致）。"
                 "渲染依据 `sub_44E49C`，展开依据 `sub_409C60`。</small>\n",
                 table(["码", "名称", "参数字节", "语料出现次数", "本资料库处理"], [
                     ["0x01", "FRESET", 1, counts["FRESET"], "剥离（颜色还原）"],
                     ["0x02", "FCOLOR", 1, counts["FCOLOR"], "剥离（设色 1–32）"],
                     ["0x03", "FCOLORD", 3, counts["FCOLORD"], "剥离（仅渲染器使用）"],
                     ["0x04", "FSIZE", 1, counts["FSIZE"], "剥离（字号 12–48）"],
                     ["0x05", "FTYPE", 1, counts["FTYPE"], "剥离（字体 1–8）"],
                     ["0x14", "TEXT", 2, counts["TEXT"], "递归展开为目标 TKT 文本（小端 uint16）"],
                     ["0x15", "VARNUM", 1, counts["VARNUM"], "渲染为 {数字变量N}"],
                     ["0x16", "VARTXT", 1, counts["VARTXT"], "渲染为 {文本变量N}"],
                     ["0x1D", "NAME", 1, counts["NAME"], "1 → {主角姓}，2 → {主角名}"],
                     ["0x1E", "换行", 0, "—", "导出时已转为 \\n"],
                 ])]
        parts.append("\n## 已知数据缺陷\n")
        parts.append("- TKT #9 / #10（`GetItem` 的「得到银两 X 两」「得到 X」系统提示）的 VARNUM/VARTXT "
                     "参数字节在 Big5 解码时成为 U+FFFD，原版变量号不可从现有 JSON 恢复，"
                     "本资料库渲染为 `{数字变量?}` / `{文本变量?}`。修复需回到 `source/TKT.dat` 按字节重解。\n")
        parts.append("- 必须**顺序**消费控制码及其参数字节：单独扫描 0x14 会把 FCOLOR,20（`0x02 0x14`）"
                     "误判为 TEXT 宏。语料中真正的 TEXT 宏只出现在测试条目 TKT #19。\n")
        self.bodies["ref:macros"] = "\n".join(parts)

    # ── 总目录 ──

    def render_index(self):
        self.cur_cid = "INDEX"
        self.cur_path = "INDEX.md"
        s = self.stats
        parts = ["# 《三国群侠传》资料库\n",
                 "本资料库由 `tools/build_codex.py` **自动生成**，只读 `game/assets/` 下已解出的原版数据 JSON。"
                 "数据更新后重跑生成器即可同步，不存在手抄失配。\n",
                 "```bash\npython3 tools/build_codex.py\n```\n",
                 "## 保真声明\n",
                 "- 每一页都标注来源表与原版记录号；字段标签、状态描述、脚本指令语义全部复用 TKSSuite 的权威定义"
                 "（`warpc_schema.py` / `game_defs.py` / `mat_constants.py` / `mat_script_desc.py` / `book_loader.py`），"
                 "不另立术语。\n"
                 "- 文本为简体，由原版 Big5 繁体经 opencc 转换；繁体原文在 `game/assets/text/tkt_tc.json` 与 "
                 "`tkt_sc_by_id.json` 对应的 `tkd_defines_tc.json`。\n"
                 "- 排版控制码（FCOLOR/FRESET/FSIZE/FTYPE/FCOLORD）已剥离；语义宏 NAME/TEXT/VARNUM/VARTXT "
                 "显式展开为占位符，不静默丢弃。详见 [文本控制码](reference/text_macros.md)。\n"
                 "- 原版没有的数据一律标注缺失，不臆造：战斗名（硬编码在 War.dll 字符串表 0x66A8，未导出）、"
                 "WarPC 31+ 的列传、`TKSkill.trigger_prob` 的 50/75 档语义、`turn_shift` 接入时序、技能强化等级。\n"
                 "- 重制版自身的改动（如 `GameData.SCRIPT_PATCHES` 把 DEFINE 94109954 的 `GetItem(10000,300)` "
                 "改成 600 并追加 `AddTeamJP(50)`）**不属于原版数据**，本资料库只反映原版 TKD，不混入补丁。\n",
                 "## 统计\n",
                 table(["类别", "页数", "来源"], [
                     ["人物", len(self.chars), "WarPC.dat 143×1054B"],
                     ["物品", len(self.item_by_id), f"TKItem.dat 600 条，剔除 {len(self.items) - len(self.item_by_id)} 条占位（item_id ∈ {{0,1,550}}）"],
                     ["技能", len(self.skills), "TKSkill.dat 350×94B"],
                     ["场景", len(self.scene_ids), "SC.GRP 214 段 + TKMat 全局实体"],
                     ["战斗", len(self.battles), "WarData.dat 219×498B + WarWay.dat 100×1024B"],
                     ["剧情", sum(1 for c in self.bodies if c.startswith("story:")), "TKD.dat 1539 DEFINE + TKDefUnit.dat 1541 节点"],
                 ]),
                 f"TKMat 实体 {s['entities_total']} 条（导出时已按 `_has_data` 过滤空记录）；"
                 f"DEFINE {s['defines_total']} 个，其中 {s['defines_chain_linked']} 个被 A/B/C 链引用，"
                 f"{s['defines_unassigned']} 个的实体号无法定位场景。\n",
                 "## 参考表\n",
                 "- [状态表（31 种）](reference/statuses.md)\n"
                 "- [全局标志](reference/flags.md)\n"
                 "- [SCE 脚本指令表](reference/commands.md)\n"
                 "- [TKT 文本控制码](reference/text_macros.md)\n",
                 "## 人物\n"]
        for lo, hi, label in [(0, 30, "主角团 / 可招募（WarPC 0–30）"),
                              (31, 35, "特殊角色敌方副本（WarPC 31–35）"),
                              (36, 142, "敌军（WarPC 36–142）")]:
            parts.append(f"### {label}\n")
            parts.append(", ".join(self.link(f"char:{i}") for i in range(lo, hi + 1)
                                   if f"char:{i}" in self.meta) + "\n")
        parts.append("## 物品\n")
        for page, label in sorted(BL.PAGE_NAMES.items()):
            ids = sorted(r["item_id"] for r in self.item_by_id.values() if int(r["tab_code"]) == page)
            if not ids:
                continue
            parts.append(f"### {label}（{len(ids)}）\n")
            parts.append(", ".join(self.link(f"item:{i}") for i in ids) + "\n")
        parts.append("## 技能\n")
        for typ, label in sorted(SKILL_TYPES.items()):
            ids = [r["index"] for r in self.skills if int(r["type"]) == typ]
            parts.append(f"### {label}（{len(ids)}）\n")
            parts.append(", ".join(self.link(f"skill:{i}", self.skill_name(i) or f"#{i}") for i in ids) + "\n")
        parts.append("## 场景与剧情\n")
        parts.append("<small>每行：场景页（地图/实体/传送/商店） · 剧情页（脚本链/对话/标志）</small>\n")
        rows = []
        for sc in self.scene_ids:
            eids = self.scene_entities.get(sc, [])
            rows.append([sc, self.link(f"scene:{sc}"), self.link(f"story:{sc}"), len(eids),
                         len(self.chain_defines.get(sc, set()) & set(self.defines))])
        parts.append(table(["ID", "场景", "剧情", "实体数", "链上DEFINE"], rows))
        parts.append("## 战斗\n")
        parts.append(", ".join(self.link(f"battle:{b}") for b in sorted(self.battles)) + "\n")
        self.bodies["INDEX"] = "\n".join(parts)

    # ── 写出与校验 ──

    def write(self):
        for cid, body in self.bodies.items():
            path = self.out / self.meta[cid]["path"]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body.rstrip() + "\n", encoding="utf-8")
        index = {
            "generator": "tools/build_codex.py",
            "source_root": "game/assets",
            "stats": self.stats,
            "entries": [
                {"id": cid, "name": self.meta[cid]["title"], "file": self.meta[cid]["path"],
                 "source": self.meta[cid]["source"], "refs": sorted(self.refs.get(cid, set()))}
                for cid in sorted(self.bodies) if cid != "INDEX"
            ],
        }
        (self.out / "index.json").write_text(json.dumps(index, ensure_ascii=False, indent=1), encoding="utf-8")

    def validate(self):
        link_re = re.compile(r"\]\(([^)]+)\)")
        broken, bad_anchor = [], []
        for cid, body in self.bodies.items():
            path = self.meta[cid]["path"]
            for target in link_re.findall(body):
                if target.startswith(("http:", "https:", "#")):
                    continue
                file_part, _, anchor = target.partition("#")
                resolved = (self.out / path).parent / file_part
                resolved = Path(os.path.normpath(resolved))
                if not resolved.exists():
                    broken.append((path, target))
                    continue
                if anchor:
                    rel = str(resolved.relative_to(self.out)).replace(os.sep, "/")
                    if anchor not in self.anchors.get(rel, set()):
                        bad_anchor.append((path, target))
        report = {
            "pages": len(self.bodies),
            "broken_links": len(broken),
            "broken_anchors": len(bad_anchor),
            "placeholder_items_excluded": len(self.items) - len(self.item_by_id),
            "defines_total": len(self.defines),
            "defines_rendered_once": sum(1 for v in self.define_hits.values() if v == 1),
            "defines_missing": len(set(self.defines) - set(self.define_hits)),
            "defines_duplicated": sum(1 for v in self.define_hits.values() if v > 1),
            "talk_texts_expected": len(self.talk_expected),
            "talk_texts_rendered": len(self.talk_expected & self.talk_cited),
            "warnings": len(self.warnings),
        }
        print(json.dumps(report, ensure_ascii=False, indent=2))
        for row in broken[:15]:
            print("  断链:", row)
        for row in bad_anchor[:15]:
            print("  断锚:", row)
        for did in sorted(set(self.defines) - set(self.define_hits))[:10]:
            print("  未收录 DEFINE:", did)
        for tid in sorted(self.talk_expected - self.talk_cited)[:10]:
            print("  未渲染对话 TKT:", tid)
        for w in sorted(set(self.warnings))[:15]:
            print("  警告:", w)
        return report


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", default=str(ROOT / "codex"))
    args = ap.parse_args()
    cx = Codex(Path(args.out))
    cx.load()
    cx.register_all()
    cx.build_indexes()
    cx.render_characters()
    cx.render_items()
    cx.render_skills()
    cx.render_scenes()
    cx.render_battles()
    cx.render_story()
    cx.render_reference()
    cx.render_index()
    cx.write()
    report = cx.validate()
    total = sum(len(b) for b in cx.bodies.values())
    print(f"写出 {len(cx.bodies)} 页，{total / 1024 / 1024:.2f} MiB → {cx.out}")
    return 1 if (report["broken_links"] or report["broken_anchors"]
                 or report["defines_missing"] or report["defines_duplicated"]
                 or report["talk_texts_rendered"] != report["talk_texts_expected"]) else 0


if __name__ == "__main__":
    sys.exit(main())
