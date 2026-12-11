#!/usr/bin/env python3
"""Turns model renders into the paper theme's pop-up cut-outs.

Input: the three passes tools/paper_art/render_models.gd writes per figure (flat colour,
view normal, linear depth). Output: addons/openui/world3d/themes/paper/cutouts/<name>.png,
an illustration printed in a small set of book inks on cream paper:

  * colour  - every pixel snaps to the nearest ink of a limited printed palette, then a mode
              filter flattens texture noise into clean shapes
  * shading - two hard light bands from the normals (lit / half / shadow), the shadow band
              crossed with fine pen hatching
  * line    - a heavy contour around the figure, a medium line where depth jumps, a fine line
              where the surface turns or the ink changes; all of it wobbled a little so it
              reads as pen work, not a shader
  * cut     - a white die-cut margin around the figure, flat along its base like the old
              cut-outs, so the sheet still stands on its hinge

The PNG holds real colour now; paper_cutout.gdshader prints it as is (colour_art) and lets
the theme's paper tone show through the white.

Run from the repo root after the Godot render:
    python3 tools/paper_art/ink_pass.py /tmp/paper_renders [name ...]
"""
import glob
import math
import os
import sys

import numpy as np
from scipy import ndimage
from PIL import Image, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.environ.get("PAPER_OUT") or os.path.join(ROOT, "addons/openui/world3d/themes/paper/cutouts")

# Printed inks. Warm, slightly dusty, like a lithographed picture book.
PALETTE = [
    ("paper", "f4ead2"), ("bone", "e4d2ac"), ("sand", "d2b98a"), ("ochre", "d69e3c"),
    ("gold", "c49a45"), ("vermilion", "c9472e"), ("brick", "93372c"),
    ("wood", "9c6a43"), ("bark", "6a4630"), ("umber", "4a3528"),
    ("leaf", "7f9447"), ("sage", "a9b07a"), ("forest", "46613d"),
    ("sky", "8fb0b4"), ("slate", "5f7690"), ("deep", "3f5068"),
    ("stone", "a8a497"), ("ash", "7c7a72"), ("iron", "55534f"),
]
INK = np.array([27, 26, 23], np.float32)

# Output height in pixels per kind of figure (the theme scales the sheet; this is resolution).
HEIGHT = {"enemy": 1000, "item": 620, "prop": 700, "land": 400}
# Per-figure tweaks. inks: limit the palette (a two-tone texture that should read as one
# material, like the leather of the purse).
OPTIONS = {
    "item_coin_purse": {"inks": ["bark", "wood", "umber"]},
}
LIGHT = np.array([-0.5, 0.62, 0.6], np.float32)


def _srgb_to_lin(c):
    c = c / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _lab(rgb):
    """Rough CIE Lab for palette matching (D65)."""
    lin = _srgb_to_lin(rgb.astype(np.float32))
    m = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]], np.float32)
    xyz = lin @ m.T / np.array([0.9505, 1.0, 1.089], np.float32)
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16.0 / 116.0)
    return np.stack([116 * f[..., 1] - 16, 500 * (f[..., 0] - f[..., 1]), 200 * (f[..., 1] - f[..., 2])], -1)


PAL_RGB = np.array([[int(h[i:i + 2], 16) for i in (0, 2, 4)] for _, h in PALETTE], np.float32)
PAL_LAB = _lab(PAL_RGB)


def _noise(h, w, scale, seed):
    """Smooth value noise in -1..1 (bicubic-upsampled random grid)."""
    rng = np.random.default_rng(seed)
    gh, gw = max(2, int(h / scale) + 2), max(2, int(w / scale) + 2)
    grid = Image.fromarray(((rng.random((gh, gw)) * 255)).astype(np.uint8))
    big = grid.resize((int(gw * scale), int(gh * scale)), Image.BICUBIC)
    return np.asarray(big, np.float32)[:h, :w] / 127.5 - 1.0


def _dilate(mask, r):
    if r <= 0:
        return mask
    im = Image.fromarray((mask * 255).astype(np.uint8))
    size = int(r) * 2 + 1
    im = im.filter(ImageFilter.MaxFilter(min(size, 3)))
    while size > 3:
        im = im.filter(ImageFilter.MaxFilter(3))
        size -= 2
    return np.asarray(im, np.float32) / 255.0


def _grow(mask, r):
    """Round dilation by blur + threshold (smooth outline, no boxy corners)."""
    im = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(r * 0.5))
    a = np.asarray(im, np.float32) / 255.0
    return (a > 0.06).astype(np.float32)


def _warp(mask, amp, scale, seed):
    """Nudges a line mask by smooth noise so strokes wobble like a hand-held pen."""
    h, w = mask.shape
    dx = _noise(h, w, scale, seed) * amp
    dy = _noise(h, w, scale, seed + 1) * amp
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    sx = np.clip(np.rint(xx + dx), 0, w - 1).astype(np.int32)
    sy = np.clip(np.rint(yy + dy), 0, h - 1).astype(np.int32)
    return mask[sy, sx]


def _mode_filter(idx, alpha, k):
    im = Image.fromarray(idx.astype(np.uint8))
    im = im.filter(ImageFilter.ModeFilter(k))
    out = np.asarray(im).astype(np.int32)
    return np.where(alpha > 0.5, out, idx)


def _edges(field, thresh):
    """Pixels where a field jumps against a 4-neighbour by more than thresh."""
    e = np.zeros(field.shape[:2], bool)
    if field.ndim == 2:
        field = field[..., None]
    dx = np.abs(field[:, 1:] - field[:, :-1]).max(-1) > thresh
    dy = np.abs(field[1:, :] - field[:-1, :]).max(-1) > thresh
    e[:, 1:] |= dx
    e[1:, :] |= dy
    return e


def _hatch(h, w, spacing, width, angle_deg, seed):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    a = math.radians(angle_deg)
    t = xx * math.cos(a) + yy * math.sin(a)
    t = t + _noise(h, w, spacing * 6, seed) * spacing * 0.35
    phase = np.mod(t, spacing)
    return (phase < width).astype(np.float32)


def process(src_dir, name, seed):
    alb_im = Image.open(os.path.join(src_dir, name + "_albedo.png")).convert("RGBA")
    nrm_im = Image.open(os.path.join(src_dir, name + "_normal.png")).convert("RGB")
    dep_im = Image.open(os.path.join(src_dir, name + "_depth.png")).convert("RGB")
    alb = np.asarray(alb_im, np.float32)
    alpha = (alb[..., 3] > 127).astype(np.float32)
    # drop crumbs: pieces far smaller than the figure (tent pegs, stray pebbles) would get
    # their own little die-cut islands
    lab_ids, count = ndimage.label(alpha > 0)
    if count > 1:
        sizes = ndimage.sum(alpha > 0, lab_ids, range(1, count + 1))
        keep = np.isin(lab_ids, 1 + np.nonzero(sizes >= sizes.max() * 0.02)[0])
        alpha = alpha * keep
    # close pinholes (gaps between leaf cards) so the canopy reads as one mass
    alpha = ndimage.binary_closing(alpha > 0, iterations=2).astype(np.float32)
    ys, xs = np.nonzero(alpha)
    if len(ys) == 0:
        print("empty render", name)
        return
    H = alb.shape[0]
    # crop to the figure, with room for the margin
    pad = int(H * 0.06)
    y0, y1 = max(0, ys.min() - pad), min(alb.shape[0], ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(alb.shape[1], xs.max() + pad + 1)
    alb = alb[y0:y1, x0:x1]
    alpha = alpha[y0:y1, x0:x1]
    nrm = np.asarray(nrm_im, np.float32)[y0:y1, x0:x1] / 127.5 - 1.0
    dep = np.asarray(dep_im, np.float32)[y0:y1, x0:x1]
    depth = (dep[..., 0] * 256.0 + dep[..., 1]) / 65535.0
    h, w = alpha.shape
    fig_h = ys.max() - ys.min() + 1
    u = fig_h / 1000.0  # one unit = a thousandth of the figure's height

    # --- colour: snap to the printed inks, flatten texture noise
    # texture grain (wood, cloth trim sheets) would speckle into two inks: smooth it first
    smooth = Image.fromarray(alb[..., :3].astype(np.uint8)).filter(ImageFilter.MedianFilter(7)).filter(ImageFilter.GaussianBlur(1.5))
    rgb = np.asarray(smooth, np.float32)
    lab = _lab(rgb)
    d = ((lab[..., None, :] - PAL_LAB[None, None]) ** 2 * np.array([0.45, 1.0, 1.0], np.float32)).sum(-1)
    inks = OPTIONS.get(name, {}).get("inks")
    if inks:
        allowed = np.array([n in inks for n, _ in PALETTE])
        d[..., ~allowed] = np.inf
    idx = d.argmin(-1)
    idx = _mode_filter(idx, alpha, 5)
    idx = _mode_filter(idx, alpha, 5)
    base = PAL_RGB[idx]

    # --- light bands
    n = nrm / np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-4)
    L = LIGHT / np.linalg.norm(LIGHT)
    lam = (n * L).sum(-1)
    lam = np.asarray(Image.fromarray(((lam * 0.5 + 0.5) * 255).astype(np.uint8)).filter(ImageFilter.ModeFilter(5)), np.float32) / 127.5 - 1.0
    lit = lam > 0.32
    half = (lam > -0.08) & ~lit
    shadow = ~lit & ~half
    shade = np.ones((h, w, 3), np.float32)
    shade[half] = (0.86, 0.83, 0.85)
    shade[shadow] = (0.7, 0.66, 0.72)
    col = base * shade
    # a paper-white glint on the brightest facets keeps it from looking flat-filled
    glint = lam > 0.9
    col[glint] = col[glint] * 0.65 + 255 * 0.35

    # --- hatching across the shadow band
    hatch = _hatch(h, w, spacing=max(5.0, 11 * u), width=max(1.2, 2.2 * u), angle_deg=-38, seed=seed)
    hatch_mask = shadow.astype(np.float32) * hatch * alpha
    col = col * (1 - hatch_mask[..., None] * 0.55) + INK * hatch_mask[..., None] * 0.55

    # --- ink lines
    inside = alpha > 0.5
    contour = np.clip(_grow(alpha, max(2.0, 9 * u)) - alpha + _edges(alpha, 0.5), 0, 1)
    dep_edges = _edges(np.where(inside, depth, 1.0), 0.012) & inside
    nrm_edges = (_edges(n, 0.55) & inside)
    ink_edges = _edges(idx.astype(np.float32), 0.5) & inside
    lines = np.zeros((h, w), np.float32)
    lines = np.maximum(lines, _dilate(dep_edges.astype(np.float32), max(1, 3.0 * u)))
    lines = np.maximum(lines, _dilate(nrm_edges.astype(np.float32), max(1, 1.6 * u)))
    lines = np.maximum(lines, _dilate(ink_edges.astype(np.float32), max(1, 1.2 * u)) * 0.85)
    lines = _warp(lines, amp=2.2 * u + 0.5, scale=60 * u + 8, seed=seed)
    lines *= alpha
    contour = _warp(contour, amp=2.0 * u + 0.5, scale=80 * u + 8, seed=seed + 7)
    figure = np.clip(alpha + contour, 0, 1)
    ink = np.clip(np.maximum(lines, contour), 0, 1)
    col = col * (1 - ink[..., None]) + INK * ink[..., None]

    # --- die-cut margin: paper white around the figure, flat along the base
    margin = max(6.0, 26 * u)
    cut = _grow(figure, margin)
    cut = np.asarray(Image.fromarray((cut * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2)), np.float32) / 255.0
    cut = (cut > 0.5).astype(np.float32)
    rows = np.nonzero(figure.max(1) > 0)[0]
    bottom = rows.max() + 1
    cut[bottom:, :] = 0
    out = np.where(figure[..., None] > 0, col, 255.0)
    rgba = np.dstack([np.clip(out, 0, 255), cut * 255]).astype(np.uint8)
    im = Image.fromarray(rgba, "RGBA")
    bbox = im.getchannel("A").getbbox()
    im = im.crop(bbox)
    kind = name.split("_", 1)[0]
    target = HEIGHT.get(kind, 640)
    scale = target / float(im.height)
    im = im.resize((max(1, int(round(im.width * scale))), target), Image.LANCZOS)
    # pre-bleed white under transparent pixels so mipmaps do not fringe dark
    a = im.getchannel("A")
    white = Image.new("RGB", im.size, (255, 255, 255))
    rgb_out = Image.composite(im.convert("RGB"), white, a.point(lambda v: 255 if v > 0 else 0))
    rgb_out.putalpha(a)
    # the print has few inks: a 256-colour palette PNG is a fifth of the size and looks the same
    rgb_out = rgb_out.quantize(256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.NONE)
    path = os.path.join(OUT, name + ".png")
    rgb_out.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT), rgb_out.size)


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else "/tmp/paper_renders"
    wanted = sys.argv[2:]
    names = sorted(os.path.basename(p)[:-len("_albedo.png")] for p in glob.glob(os.path.join(src, "*_albedo.png")))
    for i, name in enumerate(names):
        if wanted and name not in wanted:
            continue
        process(src, name, seed=1000 + sum(map(ord, name)))


if __name__ == "__main__":
    main()
