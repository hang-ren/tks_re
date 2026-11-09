"""Real-ESRGAN / ESRGAN super-resolution tuned for TKS sprites.

Key fix vs. the naive pipeline: transparent pixels are *filled* before
inference (edge-aware), so the net never sees the black RGB that PIL stores
under alpha=0. Otherwise every silhouette grows a dark fringe.
"""
import sys, os, argparse
import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rrbd_ext import load_model


def _fill_transparent(rgb, alpha, iters=12):
    """Propagate opaque colour outward into the transparent region only.

    Crucially the known (opaque) pixels are held fixed on every iteration:
    a naive `img = blurred` loop blurs the whole sprite instead of just
    extending its edge colours outward.
    """
    a = (alpha > 0).astype(np.float32)
    known = a.copy()
    img = rgb * a[:, :, None]
    k_col = torch.ones(3, 1, 3, 3, dtype=torch.float32)
    k_w = torch.ones(1, 1, 3, 3, dtype=torch.float32)
    orig = img.copy()
    w = known.copy()
    for _ in range(iters):
        t_img = torch.from_numpy(img.transpose(2, 0, 1)).unsqueeze(0).float()
        t_w = torch.from_numpy(w[None, None]).float()
        ni = F.conv2d(t_img, k_col, padding=1, groups=3)
        nw = F.conv2d(t_w, k_w, padding=1)
        safe = torch.clamp(nw, min=1e-8)
        grown = (ni / safe)[0].numpy().transpose(1, 2, 0)
        gw = torch.clamp(nw, 0, 1)[0, 0].numpy()
        # only write where we do not already have a known colour
        fill = (w < 1e-6) & (gw > 1e-6)
        img[fill] = grown[fill]
        w[fill] = gw[fill]
        if (w >= 1 - 1e-6).all():
            break
    # nothing grew into (fully isolated) holes: fall back to the mean colour
    empty = w < 1e-6
    if empty.any():
        img[empty] = orig[a > 0].mean(axis=0) if (a > 0).any() else 0.0
    img[known > 0] = orig[known > 0]
    return np.clip(img, 0, 1)


def upscale(model, dev, arr, pad=12, edge_snap=True):
    a = arr.astype(np.float32) / 255.0
    rgb, alpha = a[:, :, :3], a[:, :, 3]
    filled = _fill_transparent(rgb, alpha)
    t = torch.from_numpy(filled.transpose(2, 0, 1)).unsqueeze(0).to(dev)
    t = F.pad(t, (pad, pad, pad, pad), mode='replicate')
    with torch.no_grad():
        out = model(t)
    out = out[:, :, pad * 4:-(pad * 4), pad * 4:-(pad * 4)]
    out = out.clamp(0, 1).float().cpu().numpy()[0].transpose(1, 2, 0)

    # Crisp sprite silhouette: binary alpha scaled with NEAREST, so the shape
    # stays pixel-identical and never bleeds.
    ai = Image.fromarray((alpha * 255).astype(np.uint8), 'L')
    ai = ai.resize((out.shape[1], out.shape[0]), Image.NEAREST)
    an = np.array(ai).astype(np.float32) / 255.0
    rgb_out = out
    rgba = np.dstack([np.clip(rgb_out, 0, 1), an])
    return (rgba * 255.0 + 0.5).astype(np.uint8)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('src'); ap.add_argument('dst')
    ap.add_argument('--model', default='RealESRGAN_x4.pth')
    ap.add_argument('--pad', type=int, default=12)
    a = ap.parse_args()
    net, dev = load_model(a.model)
    im = Image.open(a.src).convert('RGBA')
    arr = np.array(im)
    out = upscale(net, dev, arr, pad=a.pad)
    Image.fromarray(out, 'RGBA').save(a.dst)
    print('OK', a.src, im.size, '->', (out.shape[1], out.shape[0]), a.model, dev)


if __name__ == '__main__':
    main()
