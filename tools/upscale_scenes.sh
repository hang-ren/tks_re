#!/bin/bash
set -u
ROOT="/Users/tianzuoxin/Desktop/sanguo"
OUT="$ROOT/game/art/hd"
mkdir -p "$OUT"

python3 - "$ROOT" "$OUT" <<'PY'
import os, sys
from PIL import Image, ImageFilter

root, out = sys.argv[1], sys.argv[2]

def one(path):
    base = os.path.basename(path)
    scene_id = base.split('_')[1]
    target = os.path.join(out, scene_id + '.webp')
    if os.path.exists(target):
        return 'SKIP ' + scene_id
    try:
        im = Image.open(path).convert('RGB')
        big = im.resize((im.width * 2, im.height * 2), Image.LANCZOS)
        big = big.filter(ImageFilter.UnsharpMask(radius=1.6, percent=55, threshold=2))
        big.save(target, 'WEBP', quality=90, method=4)
        return 'OK ' + scene_id
    except Exception as exc:
        return 'FAIL %s %s' % (scene_id, exc)

files = []
for name in sorted(os.listdir(os.path.join(root, 'extracted/grp/sc'))):
    if not name.startswith('sc_') or not name.endswith('.png'):
        continue
    if '_l1.' in name or '_l2.' in name:
        continue
    if name.startswith('sc_001_') or name.startswith('sc_000_'):
        continue
    files.append(os.path.join(root, 'extracted/grp/sc', name))

for path in files:
    print(one(path), flush=True)
print('DONE %d' % len(files))
PY
