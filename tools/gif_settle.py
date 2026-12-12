#!/usr/bin/env python3
"""Holds still pixels still across a run of PNG frames, so a GIF of them stays small.

A rendered scene shimmers: candle flicker, a hologram's scan lines and soft light change almost
every pixel by a shade or two each frame, and the GIF encoder pays for every changed pixel. A pixel
that moved less than THRESHOLD (max over R, G, B, 0-255) against what was last drawn there keeps
it; anything that really moves (a figure, the camera) comes through, along with the pixels right
next to a big change, so a moving edge leaves no trail. A pixel that stays off by half the threshold
for PERSIST frames in a row is redrawn too, so nothing that faded or vanished over a similar
colour lingers. The last frame is kept exactly as rendered.

usage: gif_settle.py THRESHOLD frame_dir     (rewrites the frame_dir/*.png in name order)
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

PERSIST = 4


def grow(mask: np.ndarray) -> np.ndarray:
    """The mask and its 8 neighbours."""
    out = mask.copy()
    out[1:, :] |= mask[:-1, :]
    out[:-1, :] |= mask[1:, :]
    out[:, 1:] |= out[:, :-1].copy()
    out[:, :-1] |= out[:, 1:].copy()
    return out


def main() -> None:
    threshold = int(sys.argv[1])
    frames = sorted(Path(sys.argv[2]).glob("*.png"))
    held = None
    stale = None
    for index, path in enumerate(frames):
        image = np.asarray(Image.open(path).convert("RGB")).astype(np.int16)
        if held is None:
            held = image
            stale = np.zeros(image.shape[:2], dtype=np.int16)
            continue
        diff = np.abs(image - held).max(axis=2)
        stale = np.where(diff >= threshold / 2, stale + 1, 0)
        moved = (diff >= threshold) | grow(diff >= threshold * 2) | (stale >= PERSIST)
        stale[moved] = 0
        held = image if index == len(frames) - 1 else np.where(moved[..., None], image, held)
        Image.fromarray(held.astype(np.uint8)).save(path)


if __name__ == "__main__":
    main()
