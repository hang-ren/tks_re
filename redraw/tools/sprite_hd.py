#!/usr/bin/env python3
"""精灵高清化主流程（可复现、可断点续跑）。

设计目标对应验收要求
--------------------
1. 与地图风格匹配   → 统一的 V2 水彩 prompt + 角色色板（`palette`）
2. 保留原尺寸与辨识度 → 逐帧贴合原版 bbox，写回原版 x_off/y_off；
                       辨识度靠"特征清单 + 原版色板"两条硬约束
3. 严格要求漂移     → `sprite_anim.drift_report()` 量化 + 越界拒绝
4. 服务有问题可整改 → 服务端已按 feedback 改进：`palette` / `color_lock` /
                       walk 8 帧 / stats.leg_spread；参数在 `EDIT_DEFAULTS` 集中可调

用法
----
    python3 redraw/tools/sprite_hd.py inspect   # 打印动作全集，校验数据链路
    python3 redraw/tools/sprite_hd.py refs      # 生成每个独立方向的参考立绘
    python3 redraw/tools/sprite_hd.py anim <slug> <dir> <action>   # 出某方向的序列帧
    python3 redraw/tools/sprite_hd.py fit  <slug> <dir>            # 落位还原到原版帧框
    python3 redraw/tools/sprite_hd.py check <slug> <dir>           # 漂移 + 色调验收
"""
import base64
import json
import os
import sys
import time

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sprite_anim as SA
import sprite_tone as ST

PROJ = os.environ.get('TKS_PROJ', '/Users/tianzuoxin/Desktop/sanguo')
JVG = os.path.join(PROJ, 'game/assets/jvg')
OUT_ROOT = os.path.join(PROJ, 'redraw/sprite_hd')
GW = os.environ.get('LAN_GW_BASE', 'http://192.168.101.9:8800')

# ── 角色定义：块号、独立方向数、每方向帧数、prompt 特征、原版色板来源帧 ──
CHARS = {
    'hero': dict(cha_block=147, groups=8, per=9, kind='hero',
                 ref_dir=4,      # 正面
                 palette_dir=4),
    'nanhua': dict(cha_block=32, groups=2, per=7, kind='sage', ref_dir=0, palette_dir=0),
    'zuoci':  dict(cha_block=33, groups=2, per=7, kind='sage', ref_dir=0, palette_dir=0),
    'yuji':   dict(cha_block=34, groups=2, per=7, kind='sage', ref_dir=0, palette_dir=0),
}

# ── /edit 参数：这些值都是实测定下来的，不是猜的 ──
EDIT_DEFAULTS = dict(steps=16, color_lock=0.7, palette_lock=1.0, palette_tolerance=30)

# ── 角色特征清单（逐条写死，AI 会自作主张加东西）──
FEATURES = {
 'hero': ("The character is the protagonist of a 2002 Chinese role-playing game: a slender young man with spiky "
          "bright cobalt-blue hair standing up in sharp points, thick black eyebrows, large dark eyes, a small "
          "nose, a small closed mouth, a calm alert expression. He wears a pure white V-neck short-sleeved "
          "T-shirt with thin dark navy collar and cuff trim, the short sleeves black, the front of the shirt "
          "completely blank and smooth with no pocket. He wears straight teal-blue denim trousers in one even "
          "colour with a visible waistband, no pockets, not mottled. He wears plain dark brown shoes. "),
 'nanhua': ("The character is a short stout elderly Chinese immortal with a bald crown, two small round buns of "
            "hair at the sides of his head tied with red cords and brown horn-like ornaments, long white hair "
            "streaming to both sides, heavy white eyebrows, closed serene eyes, a wrinkled kindly face and a long "
            "flowing white beard reaching his chest. He wears a loose jade-green robe with wide sleeves and a "
            "cream sash, a violet pleated skirt below, and straw sandals. One hand rests on a gnarled dark staff. "),
 'zuoci': ("The character is a heavy-set middle-aged Chinese immortal with a bald crown ringed by wild spiky "
           "black hair, thick black eyebrows, pink lips and a short black beard. He wears a pale lilac-lavender "
           "robe worn open at the chest exposing a bare belly, an olive-green sash at the waist, loose purple "
           "trousers, dark metallic boots, dark bracers, and a deep purple cape hanging behind him. "),
 'yuji': ("The character is a thin wiry old Chinese immortal with a narrow bony face, sharp black eyebrows, a "
          "long thin white beard, black hair swept back and a mauve headband wrapping his head. He wears a "
          "sleeveless pale blue vest fastened with cloth buttons over a bare chest, dark shorts, dark cloth "
          "shoes, and a long dark purple cloak trailing behind him; he leans on a tall thin dark wooden staff. "),
}

OUTLINE = ("Draw clean smooth flowing outlines with a confident varied brush stroke; the silhouette must be smooth "
           "and rounded, NOT stepped, NOT blocky, NOT pixelated, NOT stair-stepped. ")

STYLE = ("Style: warm dark-brown rounded linework with visible brush thickness variation, two-tone cel shading "
         "with a distinct darker second tone, soft watercolour washes with visible pigment. ")

NEGATIVE = ("NO background at all: no bamboo, no tree, no plant, no hut, no roof, no building, no wall, no path, "
            "no ground, no grass, no rock, no sky, no horizon, no scenery, no floor line, no cast shadow. "
            "NO added accessories, no extra jewellery, no extra weapon, no logo, no print, no letters, no emblem. "
            "NO text, no watermark, no border, no frame. The background is 100% flat pure white.")

ERASE = ("First erase the entire background and every piece of scenery, leaving only the single character "
         "standing on a completely blank, flat, empty pure-white field that covers the whole canvas edge to edge. ")

REPAINT = ("Then repaint only that character as a high-resolution Chinese game sprite in soft Chinese ink-wash "
           "and gouache, changing only the rendering technique and nothing else. ")

POSE = {
 0: "He stands facing completely AWAY from the viewer: we see his back, the back of his head and the back of his "
    "hair, both arms hanging at his sides, no face visible.",
 1: "The character is seen from the back three-quarters, angled away from the viewer, with only a sliver of the "
    "cheek visible.",
 2: "The character is in profile facing to the viewer's LEFT: one ear, the side of the nose, the near arm visible.",
 3: "The character is turned three-quarters towards the viewer, facing front-left, most of the face visible.",
 4: "The character faces the viewer straight on, full front view, both arms hanging down, face fully visible and "
    "symmetrical.",
 5: "The character is turned three-quarters towards the viewer, facing front-right, most of the face visible.",
 6: "The character is in profile facing to the viewer's RIGHT: one ear, the side of the nose, the near arm visible.",
 7: "The character is seen from the back three-quarters, angled away to the viewer's right, only a sliver of the "
    "cheek visible.",
}


# ─────────────────────────── 数据 ───────────────────────────
def cha_manifest():
    return json.load(open(os.path.join(JVG, 'Cha/manifest.json')))


def frames_of(cha_block):
    return {b['index']: b for b in cha_manifest()['blocks']}[cha_block]['frames']


def orig_frame_path(cha_block, index):
    fr = frames_of(cha_block)
    return os.path.join(JVG, 'Cha', fr[index]['png'])


def palette_for(slug, k=8):
    """从原版帧提取该角色的主色板（hex 列表），供 /edit 的 palette 参数使用。"""
    cfg = CHARS[slug]
    idx = cfg['palette_dir'] * cfg['per']
    pal = ST.palette_extract(orig_frame_path(cfg['cha_block'], idx), k=k)
    # 丢掉过暗（描边）的条目：描边不需要锁色，锁了反而会污染其它色
    out = []
    for rgb, pct in pal:
        lum = 0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]
        if lum < 34:
            continue
        out.append('#%02X%02X%02X' % tuple(int(v) for v in rgb))
    return out


# ─────────────────────────── 网关 ───────────────────────────
def _post(path, payload, timeout=700):
    import urllib.request
    req = urllib.request.Request(GW + path, data=json.dumps(payload).encode(),
                                 headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read())


def build_prompt(slug, direction, action_hint=''):
    cfg = CHARS[slug]
    pose = POSE.get(direction, POSE[4]) if cfg['groups'] == 8 else \
        ("The character is seen from the back three-quarters." if direction == 0 else
         "The character is turned three-quarters towards the viewer with the face visible.")
    return ERASE + REPAINT + FEATURES[slug] + pose + ' ' + action_hint + OUTLINE + STYLE + NEGATIVE


def repaint(slug, direction, out_png, seed=-1, width=448, height=1024, extra_prompt=''):
    """用原版该方向的帧作参考做 i2i，返回 (out_png, seed_used)。"""
    cfg = CHARS[slug]
    ref = os.path.join(OUT_ROOT, 'refs', '%s_%d_dir%d.png' % (cfg['kind'], cfg['cha_block'], direction)
                       if cfg['kind'] == 'hero' else '%s_%d_dir%d.png' % (slug, cfg['cha_block'], direction))
    if not os.path.exists(ref):
        ref = make_ref(slug, direction)
    payload = dict(prompt=build_prompt(slug, direction, extra_prompt),
                   images=[base64.b64encode(open(ref, 'rb').read()).decode()],
                   width=width, height=height, seed=seed, steps=EDIT_DEFAULTS['steps'],
                   color_lock=EDIT_DEFAULTS['color_lock'],
                   palette=palette_for(slug),
                   palette_lock=EDIT_DEFAULTS['palette_lock'],
                   palette_tolerance=EDIT_DEFAULTS['palette_tolerance'])
    r = _post('/edit', payload)
    os.makedirs(os.path.dirname(out_png) or '.', exist_ok=True)
    open(out_png, 'wb').write(base64.b64decode(r['images'][0]))
    return out_png, r.get('seed')


def make_ref(slug, direction, zoom=7):
    """把原版该方向的帧放大成白底参考图（i2i 的构图锚点）。"""
    cfg = CHARS[slug]
    idx = direction * cfg['per']
    im = Image.open(orig_frame_path(cfg['cha_block'], idx)).convert('RGBA')
    pad = Image.new('RGBA', (im.width + 6, im.height + 6), (255, 255, 255, 255))
    pad.alpha_composite(im, (3, 3))
    big = pad.resize((pad.width * zoom, pad.height * zoom), Image.LANCZOS).convert('RGB')
    d = os.path.join(OUT_ROOT, 'refs')
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, '%s_dir%d.png' % (slug, direction))
    big.save(p)
    return p


def cutout(src, dst):
    """白底 → 透明。四角 alpha 必须为 0。"""
    im = Image.open(src).convert('RGB')
    a = np.array(im).astype(np.int16)
    d = (255 - a).max(axis=2)
    alpha = np.clip((d - 6) / 26.0, 0, 1)
    img = Image.fromarray(np.dstack([np.array(im), (alpha * 255).astype(np.uint8)]), 'RGBA')
    bb = img.split()[3].getbbox()
    if bb:
        img = img.crop(bb)
    os.makedirs(os.path.dirname(dst) or '.', exist_ok=True)
    img.save(dst, optimize=True)
    c = [img.getpixel(p) for p in [(0, 0), (img.width - 1, 0), (0, img.height - 1),
                                   (img.width - 1, img.height - 1)]]
    if any(p[3] != 0 for p in c):
        raise RuntimeError('cutout %s: corners not transparent: %s' % (dst, c))
    return img


# ─────────────────────────── 落位 ───────────────────────────
def fit_direction(slug, direction, frames_png, out_dir=None):
    """把服务帧还原到原版该方向每帧的 bbox 与 x_off/y_off。

    frames_png 可以少于原版该方向的帧数：会按顺序循环取用（服务产物 8 帧 ↔ 原版 9 帧）。
    """
    cfg = CHARS[slug]
    fr = frames_of(cfg['cha_block'])
    out_dir = out_dir or os.path.join(OUT_ROOT, 'out', slug, 'dir%d' % direction)
    os.makedirs(out_dir, exist_ok=True)
    rows = []
    for k in range(cfg['per']):
        i = direction * cfg['per'] + k
        src = fr[i]
        spr = Image.open(frames_png[k % len(frames_png)]).convert('RGBA')
        bb = spr.split()[3].getbbox()
        if bb:
            spr = spr.crop(bb)
        tw, th = src['w'], src['h']
        r = min(tw / spr.width, th / spr.height)
        nw, nh = max(1, int(round(spr.width * r))), max(1, int(round(spr.height * r)))
        body = spr.resize((nw, nh), Image.LANCZOS)
        canvas = Image.new('RGBA', (tw, th), (0, 0, 0, 0))
        canvas.alpha_composite(body, ((tw - nw) // 2, th - nh))
        p = os.path.join(out_dir, '%s_%04d.png' % (slug, i))
        canvas.save(p, optimize=True)
        rows.append(dict(index=i, out=os.path.relpath(p, OUT_ROOT), out_size=[tw, th],
                         x_off=src['x_off'], y_off=src['y_off'],
                         src=[src['w'], src['h']], fit=[nw, nh]))
    return rows


# ─────────────────────────── 主流程 ───────────────────────────
# ── 视角 + 步态 pose（必须显式写视角：内置 walk 假定 facing the viewer，
#    与三仙背身持杖的方向直接冲突，实测会导致叠人和比例压瘦）──
VIEW = {
 0: ("seen from directly BEHIND: the back of the head and the back of the body face the viewer, the face "
     "is completely hidden, the cloak hangs down the back, the staff is held in the right hand with its tip "
     "resting on the ground beside him"),
 1: ("seen from the FRONT with the face fully visible and both eyes shown, the body turned very slightly to "
     "the character's left, the staff is held in the right hand with its tip resting on the ground beside him"),
 2: ("in profile facing to the viewer's left, one ear and the side of the nose visible, the staff held in "
     "the near hand"),
 3: ("turned three-quarters towards the viewer, facing front-left, most of the face visible"),
 4: ("facing the viewer straight on, full front view, the face fully visible and symmetrical"),
 5: ("turned three-quarters towards the viewer, facing front-right, most of the face visible"),
 6: ("in profile facing to the viewer's right, one ear and the side of the nose visible"),
 7: ("seen from the back three-quarters, angled away to the viewer's right, only a sliver of the cheek visible"),
}

WALK_STEPS = [
 "standing still, both feet together, legs straight",
 "left heel just lifting, weight shifting onto the right leg",
 "left leg passing forward, knee slightly bent, foot off the ground",
 "left foot planted ahead, right foot still behind",
 "standing with both feet apart, weight centred",
 "right heel just lifting, weight shifting onto the left leg",
 "right leg passing forward, knee slightly bent, foot off the ground",
 "right foot planted ahead, left foot still behind",
]


def build_poses(slug, direction, steps=None):
    """生成明确视角的 poses 列表。必须用它替代内置 action，见 SPEC §5.3。"""
    view = VIEW.get(direction, VIEW[4])
    steps = steps or WALK_STEPS
    return [{'name': '%s_d%d_%d' % (slug, direction, i + 1), 'pose': view + ', ' + st}
            for i, st in enumerate(steps)]


def run_direction(slug, direction, action='walk', sizes=(128, 256), extra_prompt=''):
    """完整一轮：参考立绘 → 抠图 → 序列帧 → 漂移校验 → 落位还原。"""
    cfg = CHARS[slug]
    base = os.path.join(OUT_ROOT, 'work', slug, 'dir%d' % direction)
    os.makedirs(base, exist_ok=True)

    ref_png = os.path.join(base, 'repaint.png')
    ref_png, seed = repaint(slug, direction, ref_png, extra_prompt=extra_prompt)
    ref_cut = cutout(ref_png, os.path.join(base, 'repaint_cutout.png'))

    # 用 poses 而非内置 action：内置 walk 假定正面朝观众，
    # 与背身/侧身方向冲突，会叠人并压瘦人物（SPEC §5.3）
    job = SA.animate(os.path.join(base, 'repaint_cutout.png'),
                     os.path.join(base, action), poses=build_poses(slug, direction),
                     sizes=sizes, seed=20261111, steps=16, consistency=True)

    rows = SA.drift_report(os.path.join(base, action), str(max(sizes)))
    summary = SA.drift_summary(rows)
    stats = (job.get('result') or {}).get('stats') or {}

    # 服务端结构指标 + 我方叠影检测，两道都要过
    ok_struct, struct_rows, struct_bad = SA.structure_report(os.path.join(base, action), str(max(sizes)))
    report = dict(slug=slug, direction=direction, action=action, seed=seed,
                  job_id=job.get('_job_id'), drift=summary, stats=stats,
                  structure_ok=ok_struct, structure_bad=struct_bad,
                  single_figure_ok=stats.get('single_figure_ok'),
                  aspect_ok=stats.get('aspect_ok'),
                  palette=palette_for(slug))
    if summary['bad']:
        report['status'] = 'drift_rejected'
        return report
    if not ok_struct or stats.get('single_figure_ok') is False or stats.get('aspect_ok') is False:
        report['status'] = 'structure_rejected'
        return report

    size = str(max(sizes))
    fitted = fit_direction(slug, direction, job['_local']['frames'][size],
                           os.path.join(OUT_ROOT, 'out', slug, 'dir%d' % direction))
    report['status'] = 'ok'
    report['frames'] = fitted
    return report


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else 'inspect'
    if cmd == 'inspect':
        for slug, cfg in CHARS.items():
            fr = frames_of(cfg['cha_block'])
            print('%s: Cha block %d, %d frames, %d independent dirs x %d'
                  % (slug, cfg['cha_block'], len(fr), cfg['groups'], cfg['per']))
            print('   palette:', palette_for(slug))
    elif cmd == 'refs':
        for slug, cfg in CHARS.items():
            for d in range(cfg['groups']):
                print('ref', make_ref(slug, d))
    elif cmd == 'repaint':
        slug, d = sys.argv[2], int(sys.argv[3])
        p, seed = repaint(slug, d, os.path.join(OUT_ROOT, 'work', slug, 'dir%d' % d, 'repaint.png'))
        print(p, 'seed', seed)
    elif cmd == 'run':
        slug, d = sys.argv[2], int(sys.argv[3])
        action = sys.argv[4] if len(sys.argv) > 4 else 'walk'
        rep = run_direction(slug, d, action)
        print(json.dumps(rep, ensure_ascii=False, indent=1)[:4000])
    else:
        print(__doc__)


if __name__ == '__main__':
    main()
