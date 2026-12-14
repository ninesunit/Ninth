#!/usr/bin/env python3
"""Turn a soft, high-res "pixel art" render into a true low-res sprite:
area-downscale by a fixed factor (same for every creature, so relative sizes stay right),
remove the white background by flood fill from the borders, snap to the shared Ninth palette,
re-draw a clean 1px outline, crop.

  downscale_sprite.py in.png out.png [--factor 4] [--outline]
"""
import argparse, sys, os
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from importlib import util
spec = util.spec_from_file_location("px", os.path.join(os.path.dirname(__file__), "pixelize.py"))

PALETTE_HEX = ('#fff4e0','#ffffff','#f6b3c4','#e8718f','#e0525e','#a83a55','#ffd97d','#f4c24f',
    '#f6a05a','#ff9a7a','#e0aa6e','#9a6440','#5f3b2c','#a6e6c8','#74c77f','#3f8a5c','#5aaa63','#9fd2f5',
    '#5f95e0','#3c4b91','#cfc6e2','#9b7fd6','#6d55b0','#bab5cc','#7d7695','#3a2e4a','#231a2e','#a8dcf5',
    '#6fb8e8','#d67650','#fff1a8','#ffc24a','#ff7a3a','#e8453c','#9c97a8','#fbf3df')
PAL = np.array([[int(h[i:i+2], 16) for i in (1, 3, 5)] for h in PALETTE_HEX], np.int32)
OUTLINE = np.array([0x23, 0x1a, 0x2e], np.uint8)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("inp"); ap.add_argument("out")
    ap.add_argument("--factor", type=float, default=4.0)
    ap.add_argument("--tol", type=int, default=60)
    ap.add_argument("--outline", action="store_true")
    ap.add_argument("--colors", type=int, default=0, help="per-sprite palette size (0 = snap to shared palette)")
    ap.add_argument("--exclude", default="", help="comma-separated hex colours to leave out of the shared palette")
    a = ap.parse_args()
    src = Image.open(a.inp).convert("RGB")
    # mask background on the full-res image first (white, connected to the border)
    arr = np.asarray(src).astype(np.int32)
    h, w = arr.shape[:2]
    near = (255 * 3 - arr.sum(axis=2)) < a.tol
    bg = np.zeros((h, w), bool)
    stack = [(y, x) for y in range(h) for x in (0, w - 1)] + [(y, x) for x in range(w) for y in (0, h - 1)]
    while stack:
        y, x = stack.pop()
        if 0 <= y < h and 0 <= x < w and not bg[y, x] and near[y, x]:
            bg[y, x] = True
            stack += [(y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)]
    W, H = max(1, round(w / a.factor)), max(1, round(h / a.factor))
    rgb = src.resize((W, H), Image.BOX)
    cover = Image.fromarray((~bg).astype(np.uint8) * 255).resize((W, H), Image.BOX)
    rgb = np.asarray(rgb).astype(np.int32)
    alpha = np.asarray(cover) >= 128
    out = np.zeros((H, W, 4), np.uint8)
    if a.colors:
        # per-sprite palette from the opaque pixels only (keeps the art's own colours)
        opaque = rgb[alpha].astype(np.uint8).reshape(1, -1, 3)
        q = Image.fromarray(opaque).quantize(colors=a.colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
        pal = np.array(q.getpalette()[: a.colors * 3], np.int32).reshape(-1, 3)
    else:
        drop = {h.strip().lower() for h in a.exclude.split(",") if h.strip()}
        pal = np.array([[int(h[i:i+2], 16) for i in (1, 3, 5)] for h in PALETTE_HEX if h not in drop], np.int32)
    # perceptual-ish weighting (green matters most, blue least)
    diff = rgb[:, :, None, :] - pal[None, None]
    rmean = (rgb[:, :, None, 0] + pal[None, None, :, 0]) / 2
    d = (2 + rmean / 256) * diff[..., 0] ** 2 + 4 * diff[..., 1] ** 2 + (2 + (255 - rmean) / 256) * diff[..., 2] ** 2
    out[..., :3] = pal[d.argmin(axis=2)].astype(np.uint8)
    out[..., 3] = np.where(alpha, 255, 0)
    if a.outline:
        # any opaque pixel touching transparency becomes outline colour
        pad = np.pad(alpha, 1)
        edge = alpha & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
        out[edge, :3] = OUTLINE
    ys, xs = np.where(out[..., 3] > 0)
    out = out[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    Image.fromarray(out).save(a.out)
    print(f"{os.path.basename(a.inp)} -> {out.shape[1]}x{out.shape[0]}")

main()
