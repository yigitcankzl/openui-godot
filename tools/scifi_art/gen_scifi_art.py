#!/usr/bin/env python3
"""Draws the sci-fi theme's small 2D art: line glyphs for choice cards, the targeting
reticle, the player chevron and the 9-patch frames used to restyle 2D chrome.

Everything is white on transparent (alpha = coverage) so the Godot side tints it with the
theme palette. Lines are drawn at 4x and downsampled for clean anti-aliasing.

Run from the repo root:  python3 tools/scifi_art/gen_scifi_art.py
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "addons/openui/world3d/themes/scifi/textures")
SS = 4
WHITE = (255, 255, 255, 255)


def canvas(w, h):
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def save(img, name, w, h):
    img.resize((w, h), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))


def poly(d, pts, width, closed=True):
    pts = [(x * SS, y * SS) for x, y in pts]
    if closed:
        pts = pts + [pts[0]]
    d.line(pts, fill=WHITE, width=int(width * SS), joint="curve")


def glyph_star():
    img, d = canvas(256, 256)
    c, ro, ri = 128, 96, 40
    pts = []
    for i in range(8):
        a = -math.pi / 2 + i * math.pi / 4
        r = ro if i % 2 == 0 else ri
        pts.append((c + r * math.cos(a), c + r * math.sin(a)))
    poly(d, pts, 9)
    d.ellipse([(c - 12) * SS, (c - 12) * SS, (c + 12) * SS, (c + 12) * SS], fill=WHITE)
    save(img, "glyph_star", 256, 256)


def glyph_moon():
    # a faceted crescent: outer octagon minus an offset octagon, drawn as an outline
    oct8 = [i * math.pi / 4 + math.pi / 8 for i in range(8)]
    fill = Image.new("L", (256 * SS, 256 * SS), 0)
    fd = ImageDraw.Draw(fill)
    fd.polygon([((128 + 96 * math.cos(a)) * SS, (128 + 96 * math.sin(a)) * SS) for a in oct8], fill=255)
    fd.polygon([((166 + 82 * math.cos(a)) * SS, (100 + 82 * math.sin(a)) * SS) for a in oct8], fill=0)
    inner = fill.filter(ImageFilter.MinFilter(9 * SS + 1 if (9 * SS) % 2 == 0 else 9 * SS))
    ring = ImageChops.subtract(fill, inner)
    img = Image.new("RGBA", fill.size, (255, 255, 255, 0))
    img.putalpha(ring)
    save(img, "glyph_moon", 256, 256)


def glyph_sun():
    img, d = canvas(256, 256)
    hexa = [(128 + 46 * math.cos(a), 128 + 46 * math.sin(a)) for a in [i * math.pi / 3 for i in range(6)]]
    poly(d, hexa, 9)
    for i in range(6):
        a = i * math.pi / 3 + math.pi / 6
        poly(d, [(128 + 70 * math.cos(a), 128 + 70 * math.sin(a)), (128 + 104 * math.cos(a), 128 + 104 * math.sin(a))], 9, False)
    save(img, "glyph_sun", 256, 256)


def glyph_eye():
    img, d = canvas(256, 256)
    poly(d, [(20, 128), (74, 74), (182, 74), (236, 128), (182, 182), (74, 182)], 9)
    dia = [(128, 92), (164, 128), (128, 164), (92, 128)]
    poly(d, dia, 9)
    d.polygon([(x * SS, y * SS) for x, y in [(128, 114), (142, 128), (128, 142), (114, 128)]], fill=WHITE)
    save(img, "glyph_eye", 256, 256)


def glyph_key():
    img, d = canvas(256, 256)
    hexa = [(84 + 46 * math.cos(a), 128 + 46 * math.sin(a)) for a in [i * math.pi / 3 for i in range(6)]]
    poly(d, hexa, 9)
    poly(d, [(130, 128), (236, 128)], 9, False)
    poly(d, [(200, 128), (200, 164)], 9, False)
    poly(d, [(226, 128), (226, 154)], 9, False)
    save(img, "glyph_key", 256, 256)


def glyph_unknown():
    img, d = canvas(256, 256)
    poly(d, [(128, 16), (232, 128), (128, 240), (24, 128)], 7)
    # a squared question mark
    poly(d, [(96, 96), (96, 72), (160, 72), (160, 120), (128, 120), (128, 150)], 12, False)
    d.rectangle([120 * SS, 170 * SS, 136 * SS, 186 * SS], fill=WHITE)
    save(img, "glyph_unknown", 256, 256)


def reticle():
    img, d = canvas(256, 256)
    L, t, m = 40, 4, 8
    for (x, y, sx, sy) in [(m, m, 1, 1), (256 - m, m, -1, 1), (m, 256 - m, 1, -1), (256 - m, 256 - m, -1, -1)]:
        poly(d, [(x, y + sy * L), (x, y), (x + sx * L, y)], t, False)
    save(img, "reticle", 256, 256)


def chevron():
    img, d = canvas(128, 128)
    d.polygon([(x * SS, y * SS) for x, y in [(64, 10), (116, 112), (64, 84), (12, 112)]], fill=WHITE)
    save(img, "chevron", 128, 128)


def frame_9(name, fill_alpha, rule_alpha, chamfer, tick):
    """64x64 nine-patch (margins 16): dark glass, 1 px rule, chamfered top-left, bright corner ticks."""
    w = h = 64
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = chamfer
    shape = [(c, 0), (w - 1, 0), (w - 1, h - 1), (0, h - 1), (0, c)]
    d.polygon(shape, fill=(7, 14, 27, fill_alpha))
    d.line(shape + [shape[0]], fill=(63, 224, 232, rule_alpha), width=1)
    if tick:
        bright = (234, 246, 255, 255)
        d.line([(w - 1 - 10, 0), (w - 1, 0), (w - 1, 10)], fill=bright, width=2)
        d.line([(0, h - 1 - 10), (0, h - 1), (10, h - 1)], fill=bright, width=2)
        d.line([(0, c), (c, 0)], fill=(63, 224, 232, 255), width=2)
    img.save(os.path.join(OUT, name + ".png"))


def strip_9():
    """Lower-third strip: transparent with a cyan left bar and a hairline under it."""
    w, h = 64, 32
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, h - 1], fill=(5, 9, 18, 196))
    d.rectangle([0, 0, 2, h - 1], fill=(63, 224, 232, 255))
    d.line([(3, h - 1), (w - 1, h - 1)], fill=(63, 224, 232, 90), width=1)
    img.save(os.path.join(OUT, "strip_9.png"))


def screen():
    """A console screen: dim readout rows, a bar graph and a bright header rule (tinted cyan in Godot)."""
    w, h = 256, 160
    img = Image.new("RGBA", (w, h), (40, 40, 40, 255))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w - 1, 14], fill=(150, 150, 150, 255))
    import random
    rng = random.Random(7)
    for row in range(7):
        y = 26 + row * 15
        x = 10
        while x < 140:
            seg = rng.randint(8, 30)
            d.rectangle([x, y, min(x + seg, 140), y + 5], fill=(110, 110, 110, 255))
            x += seg + rng.randint(5, 10)
    for i in range(9):
        bh = rng.randint(12, 90)
        d.rectangle([156 + i * 10, 140 - bh, 162 + i * 10, 140], fill=(200, 200, 200, 255) if i == 6 else (120, 120, 120, 255))
    d.line([(150, 141), (250, 141)], fill=(200, 200, 200, 255), width=1)
    img.save(os.path.join(OUT, "screen.png"))


if __name__ == "__main__":
    screen()
    os.makedirs(OUT, exist_ok=True)
    glyph_star()
    glyph_moon()
    glyph_sun()
    glyph_eye()
    glyph_key()
    glyph_unknown()
    reticle()
    chevron()
    frame_9("frame_9", 214, 150, 10, True)
    frame_9("frame_9_hot", 230, 255, 10, True)
    strip_9()
    print("wrote", sorted(os.listdir(OUT)))
