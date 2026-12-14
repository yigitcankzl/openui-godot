#!/usr/bin/env python3
"""Side-by-side before | after sheet for one world theme, plus a pixel difference per shot.

    python3 tools/size_compare_shots.py <before_dir> <after_dir> <theme> <out.png> [shot ...]

Reads <dir>/theme-<theme>-<shot>.png (written by tools/shoot_themes.gd with SHOT_OUT=<dir>/),
writes one row per shot (before left, after right, 640x360 each) and prints, per shot, the mean
absolute difference over all pixels and channels (0-255) and the share of pixels that differ by
more than 8 in any channel, both on the full-size shots. Used by docs/SIZE.md.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

TILE = (640, 360)


def main():
    if len(sys.argv) < 5:
        sys.exit(__doc__)
    before, after, theme, out = sys.argv[1:5]
    shots = sys.argv[5:] or ["map", "ambush", "dead", "loot", "shop"]
    rows = []
    for shot in shots:
        name = f"theme-{theme}-{shot}.png"
        a = Image.open(os.path.join(before, name)).convert("RGB")
        b = Image.open(os.path.join(after, name)).convert("RGB")
        da, db = np.asarray(a, dtype=np.int16), np.asarray(b, dtype=np.int16)
        diff = np.abs(da - db)
        changed = float((diff.max(axis=2) > 8).mean()) * 100.0
        print(f"{theme:8s} {shot:7s} mean abs diff {diff.mean():.3f}  pixels off by >8: {changed:.2f} %")
        rows.append((shot, a.resize(TILE, Image.LANCZOS), b.resize(TILE, Image.LANCZOS)))
    sheet = Image.new("RGB", (TILE[0] * 2, TILE[1] * len(rows)), "black")
    draw = ImageDraw.Draw(sheet)
    for i, (shot, a, b) in enumerate(rows):
        y = i * TILE[1]
        sheet.paste(a, (0, y))
        sheet.paste(b, (TILE[0], y))
        for x, label in ((0, f"before  {theme} {shot}"), (TILE[0], f"after  {theme} {shot}")):
            draw.rectangle((x, y, x + 8 + 7 * len(label), y + 16), fill="black")
            draw.text((x + 4, y + 2), label, fill="white")
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    sheet.save(out, optimize=True)


if __name__ == "__main__":
    main()
