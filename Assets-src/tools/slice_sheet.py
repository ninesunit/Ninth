#!/usr/bin/env python3
"""Cut a creature sprite sheet (3 rows x 4 columns, white background) into one PNG per
creature, named by Assets-src/creatures order, ready for pixelize.py.

  slice_sheet.py sheet.png outdir [--rows 3 --cols 4]
"""
import argparse, os
import numpy as np
from PIL import Image

ORDER = [
    ["wickling", "lumoth", "inklume", "archivoth"],
    ["pebblit", "dashdillo", "strydillo", "bouldash"],
    ["fuzzlet", "riffolotl", "ampolotl", "hazelotl"],
]

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sheet"); ap.add_argument("outdir")
    ap.add_argument("--rows", type=int, default=3); ap.add_argument("--cols", type=int, default=4)
    ap.add_argument("--pad", type=int, default=8)
    a = ap.parse_args()
    img = Image.open(a.sheet).convert("RGB")
    arr = np.asarray(img).astype(np.int32)
    H, W = arr.shape[:2]
    ink = (np.abs(arr - 255).sum(axis=2) > 40)  # non-white pixels
    os.makedirs(a.outdir, exist_ok=True)
    for r in range(a.rows):
        for c in range(a.cols):
            y0, y1 = r * H // a.rows, (r + 1) * H // a.rows
            x0, x1 = c * W // a.cols, (c + 1) * W // a.cols
            ys, xs = np.where(ink[y0:y1, x0:x1])
            if len(ys) == 0:
                print("empty cell", r, c); continue
            box = (max(x0, x0 + xs.min() - a.pad), max(y0, y0 + ys.min() - a.pad),
                   min(x1, x0 + xs.max() + a.pad + 1), min(y1, y0 + ys.max() + a.pad + 1))
            name = ORDER[r][c] if r < len(ORDER) and c < len(ORDER[r]) else f"r{r}c{c}"
            img.crop(box).save(os.path.join(a.outdir, f"{name}.png"))
            print(name, box)

main()
