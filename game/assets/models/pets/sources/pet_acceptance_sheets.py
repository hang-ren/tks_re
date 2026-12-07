"""Build human-review acceptance sheets from delivered sprites and effects."""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[3]
SPRITES = ROOT / "hd/pets"
EFFECTS = ROOT / "effects/pets"
OUT = SPRITES / "acceptance"
OUT.mkdir(parents=True, exist_ok=True)
TILE = (256, 224)
ACTION_FRAMES = {"idle": 8, "move": 8, "attack": 10, "hit": 4, "death": 12}
SPECIES = [
    ("wolf", "野狼", "高速连击", "普通"),
    ("tiger", "猛虎", "近战破甲", "普通"),
    ("elephant", "巨象", "高生命防御", "普通"),
    ("winged_serpent", "翼蛇", "风毒机动", "普通"),
    ("poison_spider", "毒蜘蛛", "中毒牵制", "普通"),
    ("roc", "大鹏金翅鸟", "高速远程", "稀有"),
    ("great_kun", "北溟巨鲲", "水攻", "稀有"),
    ("five_claw_dragon", "五爪金龙", "龙威防御", "稀有"),
    ("qilin", "麒麟", "治疗守护", "稀有"),
]
SKILLS = [
    ("claw_rend", "裂爪", "通用 · 20 内力"),
    ("dread_roar", "震慑咆哮", "通用 · 25 内力"),
    ("tough_hide", "皮糙肉厚", "通用 · 被动"),
    ("spirit_leap", "灵性跃动", "通用 · 被动"),
    ("pack_hunt", "成群结队", "野狼 · 60 内力"),
    ("tiger_pounce", "饿虎扑食", "猛虎 · 40 内力"),
    ("last_stand", "殊死一战", "巨象 · 60 内力"),
    ("gale_spiral", "疾风回旋", "翼蛇 · 35 内力"),
    ("dew_blessing", "天水朝露", "麒麟 · 120 内力"),
    ("silken_web", "天罗地网", "毒蜘蛛 · 50 内力"),
    ("dragon_advance", "横行天下", "五爪金龙 · 120 内力"),
    ("great_wings", "大鹏展翅", "大鹏金翅鸟 · 120 内力"),
    ("tidal_fury", "怒海狂澜", "北溟巨鲲 · 150 内力"),
    ("beast_affinity", "万兽亲和", "捕获表现 · 0 内力"),
]
HEITI = "/System/Library/Fonts/STHeiti Medium.ttc"
LIGHT = "/System/Library/Fonts/STHeiti Light.ttc"


def font(size):
    return ImageFont.truetype(HEITI, size, index=0)


def small(size):
    return ImageFont.truetype(LIGHT, size, index=0)


def frame(atlas, direction_index, frame_index):
    return atlas.crop((direction_index * TILE[0], frame_index * TILE[1], (direction_index + 1) * TILE[0], (frame_index + 1) * TILE[1]))


def composite(cell, background):
    cell = cell.convert("RGBA")
    background.paste(cell, (0, 0), cell)
    return background


def species_final():
    width, height = 1840, 1570
    page = Image.new("RGB", (width, height), "#0e151c")
    draw = ImageDraw.Draw(page)
    draw.rounded_rectangle((26, 26, width - 26, height - 26), 30, fill="#17222b", outline="#405462", width=2)
    draw.text((62, 50), "PET ANIMALS  /  CURRENT SPRITE REVIEW", fill="#d2bd8c", font=small(16))
    draw.text((62, 78), "九种灵兽 · 当前低模图集检查", fill="#f2ede4", font=font(36))
    draw.text((62, 124), "当前版：首帧待机 × 第 5 帧攻击 · 八向地图视角；非最终精修稿", fill="#9db2bd", font=small(17))
    for index, (slug, name, role, rarity) in enumerate(SPECIES):
        col, row = index % 3, index // 3
        x, y = 62 + col * 586, 180 + row * 443
        card_h = 409
        draw.rounded_rectangle((x, y, x + 556, y + card_h), 19, fill="#101a23", outline="#3d5261", width=1)
        idle = Image.open(SPRITES / f"{slug}_idle_atlas.png").convert("RGBA")
        attack = Image.open(SPRITES / f"{slug}_attack_atlas.png").convert("RGBA")
        for cell_index, (atlas, frame_index, label) in enumerate(((idle, 0, "IDLE"), (attack, 4, "ATTACK"))):
            cx = x + 12 + cell_index * 266
            cy = y + 12
            cell = frame(atlas, 2, frame_index).resize((256, 224), Image.Resampling.LANCZOS)
            bg = Image.new("RGBA", (256, 224), (17, 28, 38, 255))
            page.paste(composite(cell, bg).convert("RGB"), (cx, cy))
            draw.text((cx + 10, cy + 194), label, fill="#88a4b4", font=small(13))
        draw.text((x + 18, y + 246), name, fill="#efe8dc", font=font(28))
        draw.text((x + 172, y + 254), role, fill="#adc0c9", font=small(17))
        draw.text((x + 484, y + 254), rarity, fill="#d4bf8b" if rarity == "稀有" else "#8fa4af", font=small(17))
        moves = []
        for action in ("idle", "move", "attack", "hit", "death"):
            moves.append(f"{action} {ACTION_FRAMES[action]}f")
        draw.text((x + 18, y + 300), " · ".join(moves), fill="#8fa5b0", font=small(15))
        draw.text((x + 18, y + 333), "256×224 · 8 directions · 16.67 fps · RGBA", fill="#6f8997", font=small(14))
        draw.text((x + 18, y + 365), f"{slug}_*_atlas.png", fill="#637e8b", font=small(13))
    draw.text((62, 1522), "Source: Blender 4.5.17 LTS · PhotoCraft 0.23.1 grade · indexed by game/assets/hd/pets/manifest.json", fill="#728893", font=small(15))
    page.save(OUT / "01_species_current_review.png", optimize=True)


def action_contact():
    width, height = 1840, 1180
    page = Image.new("RGB", (width, height), "#0e151c")
    draw = ImageDraw.Draw(page)
    draw.rounded_rectangle((26, 26, width - 26, height - 26), 30, fill="#17222b", outline="#405462", width=2)
    draw.text((62, 50), "ANIMATION CONTACT  /  ATTACK, HIT, DEATH", fill="#d2bd8c", font=small(16))
    draw.text((62, 78), "野狼动作验收 · 攻击 → 受击 → 阵亡", fill="#f2ede4", font=font(34))
    draw.text((62, 124), "每一横行为一个动作，取 d3（正东）面向；帧间差异与运动弧线可直接查看", fill="#9db2bd", font=small(17))
    y = 176
    for action in ("attack", "hit", "death"):
        atlas = Image.open(SPRITES / f"wolf_{action}_atlas.png").convert("RGBA")
        total = ACTION_FRAMES[action]
        show = min(total, 10)
        draw.text((62, y), action.upper(), fill="#d2bd8c", font=font(20))
        for i in range(show):
            index = round(i * (total - 1) / max(1, show - 1))
            cell = frame(atlas, 2, index)
            bg = Image.new("RGBA", TILE, (17, 28, 38, 255))
            page.paste(composite(cell, bg).convert("RGB"), (62 + i * 176, y + 34))
            draw.text((72 + i * 176, y + 232), f"f{index:02d}", fill="#8aa3b0", font=small(12))
        y += 300
    page.save(OUT / "02_wolf_attack_hit_death_contact.png", optimize=True)


def effects_contact():
    manifest = json.loads((EFFECTS / "pixelfx_manifest.json").read_text())
    effects = {effect["key"]: effect for effect in manifest["effects"]}
    tile_width, tile_height = manifest["cell_px"]
    atlas_columns = manifest["columns"]
    frame_count = manifest["frames"]
    fps = manifest["fps"]
    sample_frames = [round((frame_count - 1) * fraction) for fraction in (0.1, 0.27, 0.52, 0.74)]
    card_w, card_h = 844, 450
    rows = math.ceil(len(SKILLS) / 2)
    width, height = 1840, 176 + rows * 476 + 36
    page = Image.new("RGB", (width, height), "#0e151c")
    draw = ImageDraw.Draw(page)
    draw.rounded_rectangle((26, 26, width - 26, height - 26), 30, fill="#17222b", outline="#405462", width=2)
    draw.text((62, 48), "SKILL + CAPTURE FX  /  PIXELFX FRAME REVIEW", fill="#d2bd8c", font=small(16))
    draw.text((62, 76), "13 项宠物技能 + 万兽亲和 · 共 14 套特效", fill="#f2ede4", font=font(34))
    draw.text((62, 122), f"攻击/施法者与受击/受效目标独立展示 · 各段 {frame_count} 帧 · {fps:g} FPS · 前后景合成", fill="#9db2bd", font=small(17))
    for index, (slug, name, category) in enumerate(SKILLS):
        col, row = index % 2, index // 2
        x, y = 62 + col * 872, 176 + row * 476
        draw.rounded_rectangle((x, y, x + card_w, y + card_h), 16, fill="#101a23", outline="#3b5060", width=1)
        draw.text((x + 18, y + 12), name, fill="#efe8dc", font=font(23))
        draw.text((x + 280, y + 18), category, fill="#88a2b0", font=small(15))
        effect = effects[slug]
        for phase_index, (phase, label) in enumerate((("attack", "攻击 / 施法者"), ("hit", "受击 / 受效目标"))):
            phase_y = y + 48 + phase_index * 198
            if phase not in effect:
                draw.text((x + 18, phase_y + 20), "被动 · 战斗开始时自身强化", fill="#88a2b0", font=small(15))
                continue
            draw.text((x + 18, phase_y), label, fill="#b8c8d0", font=small(15))
            front = Image.open(EFFECTS / effect[phase]["front"]).convert("RGBA")
            back = Image.open(EFFECTS / effect[phase]["back"]).convert("RGBA")
            for sub, frame_index in enumerate(sample_frames):
                sx = (frame_index % atlas_columns) * tile_width
                sy = (frame_index // atlas_columns) * tile_height
                bounds = (sx, sy, sx + tile_width, sy + tile_height)
                cell = Image.alpha_composite(back.crop(bounds), front.crop(bounds))
                cell.thumbnail((176, 154), Image.Resampling.NEAREST)
                cx, cy = x + 26 + sub * 202, phase_y + 22
                page.paste(cell, (cx + (176 - cell.width) // 2, cy + (154 - cell.height) // 2), cell)
                draw.text((cx + 6, phase_y + 178), f"{frame_index / fps:.2f} s  ·  f{frame_index:02d}", fill="#88a2b0", font=small(13))
    page.save(OUT / "03_all_skill_fx_review.png", optimize=True)


def wall():
    sources = [OUT / "01_species_current_review.png", OUT / "02_wolf_attack_hit_death_contact.png", OUT / "03_all_skill_fx_review.png"]
    images = [Image.open(path).convert("RGB") for path in sources]
    width = max(image.width for image in images)
    height = sum(image.height for image in images) + 40
    page = Image.new("RGB", (width, height), "#0b1218")
    y = 0
    for image in images:
        page.paste(image, (0, y))
        y += image.height + 20
    page.save(SPRITES / "pet_current_review_wall.png", optimize=True)


def main():
    species_final()
    action_contact()
    effects_contact()
    wall()
    print(json.dumps({"species": str(OUT / "01_species_current_review.png"), "actions": str(OUT / "02_wolf_attack_hit_death_contact.png"), "effects": str(OUT / "03_all_skill_fx_review.png"), "wall": str(SPRITES / "pet_current_review_wall.png")}))


if __name__ == "__main__":
    main()
