#!/usr/bin/env python3
"""Draws the paper theme's ink-only art: page, map sheet, cards, HUD strips, the river, the
standee for unknown keys. The figures (enemies, items, scenery, map landmarks) are rendered
from models instead: tools/paper_art/render_models.gd, then ink_pass.py.

Every figure is built from a few shapes, filled with paper white and outlined with a
wobbly brush (circles stamped along the path with a slowly varying radius), then
hatched on its shadow side. Output is RGBA: luminance is "how much paper" (1) versus
"how much ink" (0); alpha is the cut line. The Godot shader maps that to the theme's
paper and ink colours, so the same art works under any palette.

Run from the repo root:  python3 tools/paper_art/gen_paper_art.py
"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "addons/openui/world3d/themes/paper/cutouts")
FONT_DIR = os.path.join(ROOT, "addons/openui/world3d/themes/paper/fonts")
SS = 3  # supersampling

INK = 0
SHADE = 205  # "shadow paper" tone inside figures
PAPER = 255


class Art:
    def __init__(self, w, h, seed=1, stroke=11.0, margin=18):
        self.w, self.h = w, h
        self.W, self.H = w * SS, h * SS
        self.rng = random.Random(seed)
        self.stroke = stroke * SS
        self.margin = margin
        # Separate layers keep the fill, shading and ink independent.
        self.fill = Image.new("L", (self.W, self.H), 0)      # where paper exists (figure body)
        self.tone = Image.new("L", (self.W, self.H), PAPER)  # paper tone inside the figure
        self.ink = Image.new("L", (self.W, self.H), 0)       # ink coverage
        self.fd = ImageDraw.Draw(self.fill)
        self.td = ImageDraw.Draw(self.tone)
        self.idr = ImageDraw.Draw(self.ink)
        self.oy = 0.0  # vertical shift/scale so a figure can be re-fitted on its canvas
        self.sc = 1.0

    # -- coordinate helpers: shapes are authored in 0..1 units of the canvas
    def P(self, x, y):
        return ((0.5 + (x - 0.5) * self.sc) * self.W, (self.oy + y * self.sc) * self.H)

    def pts(self, seq):
        return [self.P(x, y) for x, y in seq]

    # -- wobble
    def _noise(self, n, amp, freq):
        phase = [self.rng.uniform(0, 6.28) for _ in range(3)]
        return [amp * (0.6 * math.sin(i * freq + phase[0]) + 0.3 * math.sin(i * freq * 2.3 + phase[1]) + 0.1 * math.sin(i * freq * 5.1 + phase[2])) for i in range(n)]

    def _resample(self, points, closed, step):
        if closed:
            points = points + [points[0]]
        out = []
        for a, b in zip(points, points[1:]):
            d = math.dist(a, b)
            n = max(1, int(d / step))
            for i in range(n):
                t = i / n
                out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
        out.append(points[-1])
        return out

    def _wobble(self, points, closed, amp=1.4):
        pts = self._resample(points, closed, 2.0 * SS)
        n = len(pts)
        nx = self._noise(n, amp * SS, 0.045)
        ny = self._noise(n, amp * SS, 0.051)
        return [(p[0] + nx[i], p[1] + ny[i]) for i, p in enumerate(pts)]

    # -- primitives (coordinates in units)
    def shape(self, seq, tone=PAPER, outline=True, width=1.0, closed=True, fill=True, cover=False):
        p = self.pts(seq)
        if fill and closed:
            self.fd.polygon(p, fill=255)
            self.td.polygon(p, fill=tone)
            if cover:
                # an opaque piece laid over earlier drawing hides the ink under it
                self.idr.polygon(p, fill=0)
        if outline:
            self.stroke_path(p, closed=closed, width=width)

    def ellipse(self, cx, cy, rx, ry, tone=PAPER, outline=True, width=1.0, fill=True, a0=0.0, a1=360.0, segs=64):
        seq = []
        for i in range(segs + 1):
            a = math.radians(a0 + (a1 - a0) * i / segs)
            seq.append((cx + rx * math.cos(a), cy + ry * math.sin(a) * self.w / self.h))
        full = abs(a1 - a0) >= 359.0
        if full:
            seq = seq[:-1]
        self.shape(seq, tone=tone, outline=outline, width=width, closed=full, fill=fill and full)

    def line(self, seq, width=1.0):
        self.stroke_path(self.pts(seq), closed=False, width=width)

    def stroke_path(self, p, closed=False, width=1.0):
        pts = self._wobble(p, closed)
        n = len(pts)
        widths = self._noise(n, 0.22, 0.03)
        base = self.stroke * width * 0.5
        for i, (x, y) in enumerate(pts):
            # Taper open strokes at both ends like a dip pen.
            taper = 1.0
            if not closed:
                t = i / max(1, n - 1)
                taper = 0.55 + 0.45 * min(1.0, min(t, 1 - t) * 6.0)
            r = base * (1.0 + widths[i]) * taper
            self.idr.ellipse((x - r, y - r, x + r, y + r), fill=255)

    @staticmethod
    def smooth(seq, rounds=3):
        """Chaikin corner cutting: turns a few control points into a hand-drawn curve."""
        for _ in range(rounds):
            out = [seq[0]]
            for p, q in zip(seq, seq[1:]):
                out.append((0.75 * p[0] + 0.25 * q[0], 0.75 * p[1] + 0.25 * q[1]))
                out.append((0.25 * p[0] + 0.75 * q[0], 0.25 * p[1] + 0.75 * q[1]))
            out.append(seq[-1])
            seq = out
        return seq

    def pencil(self, seq, width=0.5, value=150, closed=False, curve=False):
        """Printed light-ink line: darkens the paper tone instead of laying full ink."""
        if curve:
            seq = self.smooth(seq)
        pts = self._wobble(self.pts(seq), closed)
        n = len(pts)
        widths = self._noise(n, 0.2, 0.03)
        base = self.stroke * width * 0.5
        for i, (x, y) in enumerate(pts):
            r = base * (1.0 + widths[i])
            self.td.ellipse((x - r, y - r, x + r, y + r), fill=value)

    def pencil_hatch(self, seq, angle=55, gap=0.012, width=0.25, value=185):
        mask = Image.new("L", (self.W, self.H), 0)
        ImageDraw.Draw(mask).polygon(self.pts(seq), fill=255)
        lines = Image.new("L", (self.W, self.H), 0)
        ld = ImageDraw.Draw(lines)
        a = math.radians(angle)
        dx, dy = math.cos(a), math.sin(a)
        L = (self.W + self.H) * 1.2
        g = gap * self.W
        k = -L
        r = max(1.0, self.stroke * width * 0.5)
        while k < L:
            cx = self.W / 2 + k * -dy
            cy = self.H / 2 + k * dx
            ld.line((cx - dx * L, cy - dy * L, cx + dx * L, cy + dy * L), fill=255, width=int(r * 2))
            k += g * self.rng.uniform(0.85, 1.15)
        lines = ImageChops.multiply(lines, mask)
        dark = lines.point(lambda v: int(v * (255 - value) / 255))
        self.tone = ImageChops.subtract(self.tone, dark)
        self.td = ImageDraw.Draw(self.tone)

    def blot(self, seq):
        """Solid ink area (eye sockets, holes)."""
        p = self.pts(seq)
        self.fd.polygon(p, fill=255)
        self.idr.polygon(p, fill=255)
        self.stroke_path(p, closed=True, width=0.6)

    def blot_ellipse(self, cx, cy, rx, ry):
        seq = []
        for i in range(40):
            a = 2 * math.pi * i / 40
            seq.append((cx + rx * math.cos(a), cy + ry * math.sin(a) * self.w / self.h))
        self.blot(seq)

    def hatch(self, seq, angle=55, gap=0.022, width=0.32, density=1.0):
        """Diagonal pen hatching clipped to a polygon (and to the figure)."""
        mask = Image.new("L", (self.W, self.H), 0)
        ImageDraw.Draw(mask).polygon(self.pts(seq), fill=255)
        mask = ImageChops.multiply(mask, self.fill)
        lines = Image.new("L", (self.W, self.H), 0)
        ld = ImageDraw.Draw(lines)
        a = math.radians(angle)
        dx, dy = math.cos(a), math.sin(a)
        L = (self.W + self.H) * 1.2
        g = gap * self.W
        k = -L
        r = max(1.0, self.stroke * width * 0.5)
        while k < L:
            if self.rng.random() <= density:
                cx = self.W / 2 + k * -dy
                cy = self.H / 2 + k * dx
                x0, y0 = cx - dx * L, cy - dy * L
                x1, y1 = cx + dx * L, cy + dy * L
                ld.line((x0, y0, x1, y1), fill=255, width=int(r * 2))
            k += g * self.rng.uniform(0.85, 1.15)
        self.ink = ImageChops.lighter(self.ink, ImageChops.multiply(lines, mask))
        self.idr = ImageDraw.Draw(self.ink)

    def text(self, s, x, y, size, font="DMSerifDisplay-Regular.ttf", anchor="mm"):
        f = ImageFont.truetype(os.path.join(FONT_DIR, font), int(size * self.H))
        self.idr.text(self.P(x, y), s, font=f, fill=255, anchor=anchor)

    # -- output
    def save(self, name, margin=None, flat_bottom=True, keep_canvas=False):
        margin = self.margin if margin is None else margin
        body = ImageChops.lighter(self.fill, self.ink)
        # Die-cut margin: dilate the drawn figure so thin bones/blades become one card.
        m = margin * SS
        cut = body
        if m > 0:
            cut = body.filter(ImageFilter.MaxFilter(3))
            steps = max(1, int(m / 1))
            # grow with a blurred threshold so the cut line is smooth, not boxy
            cut = body.filter(ImageFilter.GaussianBlur(m * 0.55)).point(lambda v: 255 if v > 18 else 0)
            cut = cut.filter(ImageFilter.GaussianBlur(SS * 0.8)).point(lambda v: 255 if v > 127 else 0)
        if flat_bottom:
            # The card stands on a hinge: nothing below the lowest ink, flat cut there.
            bbox = body.getbbox()
            if bbox:
                bottom = bbox[3]
                ImageDraw.Draw(cut).rectangle((0, bottom, self.W, self.H), fill=0)
        lum = Image.new("L", (self.W, self.H), PAPER)
        lum = ImageChops.multiply(lum, self.tone.point(lambda v: v))
        # outside the figure but inside the cut margin: plain paper
        outside = ImageChops.invert(self.fill)
        lum = ImageChops.lighter(lum, ImageChops.multiply(outside, Image.new("L", (self.W, self.H), PAPER)))
        lum = ImageChops.subtract(lum, self.ink)
        rgba = Image.merge("RGBA", (lum, lum, lum, cut))
        rgba = rgba.resize((self.w, self.h), Image.LANCZOS)
        if not keep_canvas:
            bbox = rgba.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
            if bbox:
                pad = 4
                bbox = (max(0, bbox[0] - pad), max(0, bbox[1] - pad), min(self.w, bbox[2] + pad), min(self.h, bbox[3]))
                rgba = rgba.crop(bbox)
        # Pre-bleed RGB under transparent pixels to avoid dark fringes with mipmaps.
        rgb = rgba.convert("RGB")
        alpha = rgba.getchannel("A")
        white = Image.new("RGB", rgba.size, (255, 255, 255))
        rgb = Image.composite(rgb, white, alpha.point(lambda v: 255 if v > 0 else 0))
        out = rgb.copy()
        out.putalpha(alpha)
        path = os.path.join(OUT, name + ".png")
        out.save(path, optimize=True)
        print("wrote", os.path.relpath(path, ROOT), out.size)


# ---------------------------------------------------------------- figure parts


def ground(a, x0, x1, y):
    a.shape([(x0, y - 0.012), (x1, y - 0.012), (x1, y + 0.012), (x0, y + 0.012)], tone=PAPER, outline=False)
    a.line([(x0, y), (x0 + (x1 - x0) * 0.3, y - 0.004), (x0 + (x1 - x0) * 0.7, y + 0.003), (x1, y)], width=0.7)
    r = a.rng
    for i in range(7):
        x = x0 + (x1 - x0) * (0.08 + 0.84 * i / 6) + r.uniform(-0.02, 0.02)
        a.line([(x, y - 0.002), (x - 0.012, y - 0.022)], width=0.35)
        a.line([(x + 0.006, y - 0.002), (x + 0.014, y - 0.018)], width=0.3)


def standee_blank():
    """Unknown asset keys: an artist's placeholder card (clipped corners, a dog-eared corner,
    a pencilled cut line and an unfinished pencil sketch). Godot letters the name on it.
    Square-shouldered on purpose: an arch-topped card read as a gravestone."""
    a = Art(560, 840, seed=71)
    c = 0.06
    k = a.w / a.h
    fold = 0.16
    outer = [(0.08 + c, 0.06), (0.92 - fold, 0.06), (0.92, 0.06 + fold * k), (0.92, 0.93), (0.08, 0.93), (0.08, 0.06 + c * k)]
    a.shape(outer, width=1.1)
    # the dog-ear, folded forward
    a.shape([(0.92 - fold, 0.06), (0.92 - fold, 0.06 + fold * k), (0.92, 0.06 + fold * k)], tone=SHADE, width=0.7)
    # pencilled cut line just inside the edge, in dashes
    inset = 0.045
    path = [(0.08 + inset, 0.06 + 0.05), (0.92 - fold - 0.01, 0.06 + 0.05), (0.92 - inset, 0.06 + fold * k + 0.02), (0.92 - inset, 0.93 - 0.035), (0.08 + inset, 0.93 - 0.035), (0.08 + inset, 0.06 + 0.05)]
    for p, q in zip(path, path[1:]):
        n = max(2, int(math.dist(p, q) / 0.035))
        for i in range(0, n, 2):
            t0, t1 = i / n, min(1.0, (i + 1) / n)
            a.pencil([(p[0] + (q[0] - p[0]) * t0, p[1] + (q[1] - p[1]) * t0), (p[0] + (q[0] - p[0]) * t1, p[1] + (q[1] - p[1]) * t1)], width=0.35, value=150)
    # an unfinished pencil sketch of "something" low on the card, under the lettering
    a.pencil([(0.24, 0.86), (0.3, 0.76), (0.4, 0.7), (0.52, 0.69), (0.62, 0.72), (0.7, 0.78), (0.76, 0.86)], width=0.45, value=165, curve=True)
    a.pencil([(0.58, 0.7), (0.64, 0.64), (0.72, 0.63), (0.76, 0.67), (0.72, 0.7)], width=0.4, value=165, curve=True)
    a.pencil([(0.34, 0.74), (0.3, 0.68), (0.33, 0.64)], width=0.35, value=175, curve=True)
    a.pencil_hatch([(0.3, 0.8), (0.7, 0.8), (0.72, 0.86), (0.28, 0.86)], angle=60, gap=0.02, width=0.25, value=200)
    ground(a, 0.1, 0.9, 0.94)
    a.save("standee_blank")


# ---------------------------------------------------------------- map landmarks
# The landmarks with a model (tower, tree, city, cave, mountain, sign) are rendered by
# render_models.gd + ink_pass.py; the river bridge and the player's pawn stay drawn here.

def landmark(name, draw, w=360, h=420, seed=9):
    a = Art(w, h, seed=seed, stroke=9.0, margin=14)
    draw(a)
    a.save("land_" + name)


def draw_river(a):
    # a little arched bridge over two waves
    a.shape([(0.06, 0.93), (0.08, 0.62), (0.3, 0.48), (0.5, 0.45), (0.7, 0.48), (0.92, 0.62), (0.94, 0.93), (0.74, 0.93), (0.7, 0.75), (0.5, 0.68), (0.3, 0.75), (0.26, 0.93)])
    for x in (0.2, 0.35, 0.5, 0.65, 0.8):
        a.line([(x, 0.47 + abs(x - 0.5) * 0.35), (x, 0.55 + abs(x - 0.5) * 0.35)], width=0.35)
    a.hatch([(0.5, 0.4), (1.0, 0.4), (1.0, 0.95), (0.5, 0.95)], angle=50, gap=0.035, width=0.28)
    for y in (0.82, 0.9):
        a.line([(0.32, y), (0.4, y - 0.02), (0.48, y), (0.56, y - 0.02), (0.64, y)], width=0.45)


def draw_pawn(a):
    # the player's piece: solid ink, so it never reads as scenery
    a.blot([(0.25, 0.93), (0.3, 0.8), (0.4, 0.72), (0.36, 0.55), (0.38, 0.42), (0.5, 0.36), (0.62, 0.42), (0.64, 0.55), (0.6, 0.72),
            (0.7, 0.8), (0.75, 0.93)])
    a.blot_ellipse(0.5, 0.25, 0.14, 0.12)


# ---------------------------------------------------------------- props / UI pieces

def coin():
    a = Art(256, 256, seed=3, stroke=8.0, margin=0)
    a.ellipse(0.5, 0.5, 0.45, 0.45)
    a.ellipse(0.5, 0.5, 0.36, 0.36, fill=False, width=0.45)
    a.shape([(0.5, 0.3), (0.62, 0.5), (0.5, 0.7), (0.38, 0.5)], tone=PAPER, width=0.55)
    a.hatch([(0.5, 0.0), (1.0, 0.0), (1.0, 1.0), (0.5, 1.0)], angle=45, gap=0.05, width=0.25)
    a.save("coin", margin=0, flat_bottom=False, keep_canvas=True)


# Fixed per icon (the seeds the committed icons were drawn with); hash() of a str changes per run.
ICON_SEEDS = {"star": 16, "moon": 1, "sun": 65, "eye": 17, "key": 5}


def icons():
    for name, seed in ICON_SEEDS.items():
        a = Art(256, 256, seed=seed, stroke=8.0, margin=0)
        if name == "star":
            seq = []
            for i in range(10):
                ang = -math.pi / 2 + i * math.pi / 5
                r = 0.42 if i % 2 == 0 else 0.18
                seq.append((0.5 + r * math.cos(ang), 0.52 + r * math.sin(ang)))
            a.shape(seq)
        elif name == "moon":
            seq = [(0.5 + 0.38 * math.cos(math.radians(t)), 0.5 + 0.38 * math.sin(math.radians(t))) for t in range(40, 321, 8)]
            seq += [(0.62 + 0.28 * math.cos(math.radians(t)), 0.47 + 0.28 * math.sin(math.radians(t))) for t in range(300, 59, -8)]
            a.shape(seq)
        elif name == "sun":
            a.ellipse(0.5, 0.5, 0.2, 0.2)
            for i in range(10):
                ang = i * math.pi / 5
                a.line([(0.5 + 0.28 * math.cos(ang), 0.5 + 0.28 * math.sin(ang)), (0.5 + 0.43 * math.cos(ang), 0.5 + 0.43 * math.sin(ang))], width=0.6)
        elif name == "eye":
            seq = [(0.08 + 0.84 * t / 20, 0.5 - 0.26 * math.sin(math.pi * t / 20)) for t in range(21)]
            seq += [(0.92 - 0.84 * t / 20, 0.5 + 0.26 * math.sin(math.pi * t / 20)) for t in range(21)]
            a.shape(seq)
            a.blot_ellipse(0.5, 0.5, 0.13, 0.13)
        elif name == "key":
            a.ellipse(0.28, 0.5, 0.17, 0.17)
            a.ellipse(0.28, 0.5, 0.07, 0.07, tone=PAPER)
            a.shape([(0.43, 0.46), (0.92, 0.46), (0.92, 0.54), (0.43, 0.54)])
            a.shape([(0.78, 0.54), (0.84, 0.54), (0.84, 0.68), (0.78, 0.68)])
            a.shape([(0.66, 0.54), (0.72, 0.54), (0.72, 0.64), (0.66, 0.64)])
        a.save("icon_" + name, margin=0, flat_bottom=False, keep_canvas=True)


def tent_card():
    """ChoiceCard face: a tall card with a printed double border and a drawn frame for the icon."""
    a = Art(512, 720, seed=19, stroke=8.0, margin=0)
    a.shape([(0.03, 0.03), (0.97, 0.03), (0.97, 0.97), (0.03, 0.97)], width=0.9)
    a.shape([(0.08, 0.07), (0.92, 0.07), (0.92, 0.93), (0.08, 0.93)], width=0.35, fill=False)
    for (x, y) in ((0.08, 0.07), (0.92, 0.07), (0.08, 0.93), (0.92, 0.93)):
        a.ellipse(x, y, 0.025, 0.025 * 512 / 720, width=0.45)
    a.ellipse(0.5, 0.3, 0.2, 0.2 * 512 / 720 * 1.0, fill=False, width=0.4)
    a.line([(0.2, 0.56), (0.8, 0.56)], width=0.35)
    a.save("card_face", margin=0, flat_bottom=False, keep_canvas=True)


def note_sheet():
    """Note: a letter with a torn top edge; title/body are lettered live."""
    a = Art(560, 760, seed=29, stroke=8.0, margin=0)
    top = [(0.03 + 0.94 * i / 18, 0.04 + (0.012 if i % 2 else -0.004) + a.rng.uniform(-0.006, 0.006)) for i in range(19)]
    a.shape(top + [(0.97, 0.97), (0.03, 0.97)], width=0.7)
    for i in range(9):
        y = 0.42 + i * 0.055
        a.line([(0.1, y), (0.9, y)], width=0.12)
    a.line([(0.1, 0.33), (0.9, 0.33)], width=0.4)
    a.save("note_sheet", margin=0, flat_bottom=False, keep_canvas=True)


def tag_shape():
    a = Art(512, 300, seed=31, stroke=8.0, margin=0)
    a.shape([(0.16, 0.06), (0.97, 0.06), (0.97, 0.94), (0.16, 0.94), (0.03, 0.5)], width=0.8)
    a.ellipse(0.13, 0.5, 0.035, 0.035 * 512 / 300, width=0.5)
    a.shape([(0.22, 0.14), (0.92, 0.14), (0.92, 0.86), (0.22, 0.86)], width=0.3, fill=False)
    a.save("tag", margin=0, flat_bottom=False, keep_canvas=True)


def bubble():
    a = Art(640, 400, seed=41, stroke=8.0, margin=0)
    seq = [(0.5 + 0.46 * math.cos(math.radians(t)), 0.42 + 0.36 * math.sin(math.radians(t))) for t in range(0, 360, 6)]
    # tail
    i = 18
    seq = seq[:i] + [(0.36, 0.98)] + seq[i + 2:]
    a.shape(seq, width=0.8)
    a.save("bubble", margin=0, flat_bottom=False, keep_canvas=True)


def tray():
    """Dice dish: a folded paper box seen from above (used flat)."""
    a = Art(640, 512, seed=43, stroke=8.0, margin=0)
    a.shape([(0.03, 0.04), (0.97, 0.04), (0.97, 0.96), (0.03, 0.96)], tone=SHADE, width=0.8)
    a.shape([(0.12, 0.15), (0.88, 0.15), (0.88, 0.85), (0.12, 0.85)], tone=PAPER, width=0.5)
    for (p, q) in (((0.03, 0.04), (0.12, 0.15)), ((0.97, 0.04), (0.88, 0.15)), ((0.03, 0.96), (0.12, 0.85)), ((0.97, 0.96), (0.88, 0.85))):
        a.line([p, q], width=0.4)
    a.hatch([(0.03, 0.04), (0.97, 0.04), (0.88, 0.15), (0.12, 0.15)], angle=20, gap=0.02, width=0.22)
    a.hatch([(0.88, 0.15), (0.97, 0.04), (0.97, 0.96), (0.88, 0.85)], angle=70, gap=0.02, width=0.22)
    a.save("tray", margin=0, flat_bottom=False, keep_canvas=True)


def mount():
    """The card a ware stands on: a flat printed mount with a ruled border. It bridges the
    book's gutter, so a piece in the middle of the spread never stands in the fold."""
    a = Art(640, 400, seed=47, stroke=8.0, margin=0)
    a.shape([(0.02, 0.04), (0.98, 0.04), (0.98, 0.96), (0.02, 0.96)], width=0.7)
    a.shape([(0.06, 0.12), (0.94, 0.12), (0.94, 0.88), (0.06, 0.88)], width=0.3, fill=False)
    for (x, y) in ((0.06, 0.12), (0.94, 0.12), (0.06, 0.88), (0.94, 0.88)):
        a.ellipse(x, y, 0.014, 0.014, width=0.35)
    a.save("mount", margin=0, flat_bottom=False, keep_canvas=True)


def hud_chips():
    """2D chrome for the paper stage (StyleBoxTexture, 9-sliced): a strip torn from a page
    and a ticket stub with a perforated end. White paper and black ink with the drop shadow
    baked in; Godot tints the paper to the theme's surface colour."""
    rng = random.Random(71)

    def torn(w, h, rag, seed_shift=0.0):
        pad = 14
        W, H = w * SS, h * SS
        r = rng
        top = [(pad * SS + i * (W - 2 * pad * SS) / 40, pad * SS + r.uniform(-1.0, 1.0) * SS) for i in range(41)]
        right = [(W - pad * SS - r.uniform(0, rag) * SS, pad * SS + j * (H - 2 * pad * SS) / 10) for j in range(1, 10)]
        bottom = [(W - pad * SS - i * (W - 2 * pad * SS) / 40, H - pad * SS + r.uniform(-1.0, 1.0) * SS) for i in range(41)]
        left = [(pad * SS + r.uniform(0, rag) * SS, H - pad * SS - j * (H - 2 * pad * SS) / 10) for j in range(1, 10)]
        return W, H, top + right + bottom + left

    def finish(name, W, H, poly, ink_draw=None):
        paper = Image.new("L", (W, H), 0)
        ImageDraw.Draw(paper).polygon(poly, fill=255)
        # paper fibre: a faint mottle
        noise = Image.new("L", (W // 6, H // 6))
        noise.putdata([int(max(0, min(255, rng.gauss(128, 14)))) for _ in range((W // 6) * (H // 6))])
        noise = noise.resize((W, H), Image.BICUBIC)
        tone = ImageChops.subtract(Image.new("L", (W, H), 255), noise.point(lambda v: max(0, (v - 128)) // 8))
        rgb = Image.merge("RGB", (tone, tone, tone))
        if ink_draw:
            ink_draw(ImageDraw.Draw(rgb), W, H)
        shadow = paper.filter(ImageFilter.GaussianBlur(5 * SS))
        shadow = ImageChops.offset(shadow, 3 * SS, 4 * SS).point(lambda v: int(v * 0.42))
        black = Image.new("RGB", (W, H), (0, 0, 0))
        rgb = Image.composite(rgb, black, paper)
        alpha = ImageChops.lighter(paper, shadow)
        rgba = rgb.convert("RGBA")
        rgba.putalpha(alpha)
        rgba = rgba.resize((W // SS, H // SS), Image.LANCZOS)
        path = os.path.join(OUT, name + ".png")
        rgba.save(path, optimize=True)
        print("wrote", os.path.relpath(path, ROOT), rgba.size)


    def ticket_ink(d, W, H):
        # a perforated stub with a vermilion diamond, and two printed rules along the ticket
        pad = 14 * SS
        x = pad + 34 * SS
        y = pad + 4 * SS
        while y < H - pad - 3 * SS:
            d.ellipse((x - 1.6 * SS, y - 1.6 * SS, x + 1.6 * SS, y + 1.6 * SS), fill=(40, 38, 34))
            y += 6 * SS
        cy = H // 2
        cx = pad + 17 * SS
        r = 6 * SS
        d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=(217, 56, 30))
        d.rectangle((x + 8 * SS, pad + 4 * SS, W - pad - 8 * SS, pad + 5 * SS), fill=(150, 144, 134))
        d.rectangle((x + 8 * SS, H - pad - 5 * SS, W - pad - 8 * SS, H - pad - 4 * SS), fill=(150, 144, 134))

    def strip_ink(d, W, H):
        # a printed double rule under the lettering, like a running head
        pad = 14 * SS
        y = H - pad - 10 * SS
        d.rectangle((pad + 22 * SS, y, W - pad - 22 * SS, y + 2 * SS), fill=(40, 38, 34))
        d.rectangle((pad + 22 * SS, y + 5 * SS, W - pad - 22 * SS, y + 6 * SS), fill=(40, 38, 34))

    W, H, poly = torn(560, 120, 9)
    finish("hud_strip", W, H, poly)
    W, H, poly = torn(560, 120, 9)
    finish("hud_title", W, H, poly, strip_ink)
    W, H, poly = torn(260, 62, 2)
    finish("hud_ticket", W, H, poly, ticket_ink)


def map_sheet():
    """MapTable sheet: border, compass and margin doodles; the centre stays empty for live landmarks."""
    a = Art(1300, 900, seed=61, stroke=9.0, margin=0)
    edge = []
    for i in range(41):
        edge.append((0.02 + 0.96 * i / 40, 0.03 + a.rng.uniform(-0.006, 0.006)))
    for i in range(1, 29):
        edge.append((0.98 + a.rng.uniform(-0.005, 0.005), 0.03 + 0.94 * i / 28))
    for i in range(1, 41):
        edge.append((0.98 - 0.96 * i / 40, 0.97 + a.rng.uniform(-0.006, 0.006)))
    for i in range(1, 28):
        edge.append((0.02 + a.rng.uniform(-0.005, 0.005), 0.97 - 0.94 * i / 28))
    a.shape(edge, width=0.7)
    a.shape([(0.05, 0.075), (0.95, 0.075), (0.95, 0.925), (0.05, 0.925)], width=0.3, fill=False)
    a.shape([(0.06, 0.09), (0.94, 0.09), (0.94, 0.91), (0.06, 0.91)], width=0.15, fill=False)
    # compass rose bottom-right
    cx, cy, r = 0.88, 0.8, 0.06
    a.ellipse(cx, cy, r, r, fill=False, width=0.35)
    a.shape([(cx, cy - r * 1.9), (cx + r * 0.25, cy), (cx, cy + r * 1.9 * 0.6), (cx - r * 0.25, cy)], width=0.4)
    a.hatch([(cx, cy - r * 2), (cx + r, cy - r * 2), (cx + r, cy), (cx, cy)], angle=80, gap=0.01, width=0.25)
    a.shape([(cx - r * 1.3, cy), (cx, cy - r * 0.25 * 1300 / 900), (cx + r * 1.3, cy), (cx, cy + r * 0.25 * 1300 / 900)], width=0.35)
    a.text("N", cx, cy - r * 2.5, 0.04)
    # waves in the top-left margin, hills bottom-left
    for k in range(3):
        y = 0.14 + k * 0.035
        x0 = 0.08 + k * 0.02
        a.line([(x0 + 0.02 * j, y + (0.008 if j % 2 else -0.008)) for j in range(7)], width=0.3)
    for k in range(3):
        x = 0.08 + k * 0.045
        a.line([(x, 0.88), (x + 0.02, 0.85), (x + 0.04, 0.88)], width=0.35)
    a.save("map_sheet", margin=0, flat_bottom=False, keep_canvas=True)


def page_spread():
    """The open pop-up book: two printed pages. A faint engraved landscape gives the
    pop-ups a place to stand; rules, running heads and folios make it read as a book."""
    a = Art(2048, 1280, seed=83, stroke=6.0, margin=0)
    a.shape([(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)], outline=False)
    r = a.rng
    INKY = 120
    # far hills along the top of both pages
    for x0, x1 in ((0.06, 0.465), (0.535, 0.94)):
        hill = []
        n = 14
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            hill.append((x, 0.24 + 0.05 * math.sin(i * 0.9 + x0 * 9) + r.uniform(-0.01, 0.01)))
        hill = Art.smooth(hill)
        a.pencil(hill, width=0.7, value=INKY)
        a.pencil_hatch(hill + [(x1, 0.34), (x0, 0.34)], angle=70, gap=0.006, width=0.22, value=205)
    # left page: a road winding from the reader into the hills, with tufts
    road_l = [(0.12, 0.92), (0.18, 0.78), (0.3, 0.66), (0.26, 0.52), (0.32, 0.4), (0.3, 0.3)]
    road_r = [(0.2, 0.92), (0.24, 0.78), (0.34, 0.66), (0.3, 0.52), (0.34, 0.4), (0.31, 0.3)]
    a.pencil(road_l, width=0.6, value=INKY, curve=True)
    a.pencil(road_r, width=0.6, value=INKY, curve=True)
    for k in range(40):
        x = r.uniform(0.07, 0.46)
        y = r.uniform(0.4, 0.9)
        a.pencil([(x, y), (x - 0.004, y - 0.018)], width=0.35, value=165)
        a.pencil([(x + 0.003, y), (x + 0.007, y - 0.014)], width=0.3, value=165)
    # trees on the left horizon
    for x in (0.1, 0.14, 0.41, 0.44):
        a.pencil([(x, 0.3), (x, 0.24)], width=0.4, value=INKY)
        a.pencil([(x - 0.012, 0.25), (x, 0.2), (x + 0.012, 0.25), (x - 0.012, 0.25)], width=0.4, value=INKY, closed=True)
    # right page: marsh water and reeds, a far tower
    for k in range(9):
        y = 0.5 + k * 0.045
        x = 0.58 + r.uniform(0, 0.08)
        a.pencil([(x + 0.02 * j, y + (0.004 if j % 2 else -0.004)) for j in range(r.randint(5, 12))], width=0.35, value=165)
    for k in range(26):
        x = r.uniform(0.56, 0.93)
        y = r.uniform(0.38, 0.9)
        a.pencil([(x, y), (x + 0.002, y - 0.035)], width=0.35, value=150)
        a.pencil([(x, y - 0.03), (x + 0.004, y - 0.04)], width=0.7, value=135)
    a.pencil([(0.84, 0.29), (0.84, 0.21), (0.855, 0.21), (0.855, 0.29)], width=0.45, value=INKY, closed=True)
    a.pencil([(0.835, 0.21), (0.8475, 0.18), (0.86, 0.21)], width=0.45, value=INKY)
    # rules, ornaments, running heads, folios
    for x0, x1 in ((0.045, 0.475), (0.525, 0.955)):
        a.shape([(x0, 0.06), (x1, 0.06), (x1, 0.94), (x0, 0.94)], width=0.5, fill=False)
        a.shape([(x0 + 0.008, 0.073), (x1 - 0.008, 0.073), (x1 - 0.008, 0.927), (x0 + 0.008, 0.927)], width=0.2, fill=False)
        for (x, y) in ((x0, 0.06), (x1, 0.06), (x0, 0.94), (x1, 0.94)):
            d = 0.007
            a.shape([(x, y - d * 1.6), (x + d, y), (x, y + d * 1.6), (x - d, y)], width=0.4)
    a.text("THE STORYTELLER'S TABLE", 0.26, 0.035, 0.018)
    a.text("THE SALT ROAD", 0.74, 0.035, 0.018)
    a.text("12", 0.26, 0.968, 0.02)
    a.text("13", 0.74, 0.968, 0.02)
    # map ink: a dotted route from the road to the far tower, an X at its end, a compass
    route = Art.smooth([(0.31, 0.36), (0.38, 0.42), (0.46, 0.4), (0.56, 0.44), (0.66, 0.4), (0.76, 0.34), (0.83, 0.31)])
    for k, (x, y) in enumerate(route):
        if k % 5 == 0:
            a.pencil([(x, y), (x + 0.003, y)], width=0.9, value=110)
    a.pencil([(0.83, 0.325), (0.845, 0.345)], width=0.6, value=95)
    a.pencil([(0.845, 0.325), (0.83, 0.345)], width=0.6, value=95)
    cx, cy, r = 0.895, 0.82, 0.032
    a.pencil([(cx, cy - r * 1.6), (cx, cy + r * 1.6)], width=0.4, value=INKY)
    a.pencil([(cx - r, cy), (cx + r, cy)], width=0.4, value=INKY)
    a.pencil([(cx - r * 0.5, cy), (cx, cy - r * 1.6), (cx + r * 0.5, cy), (cx, cy + r * 1.6)], width=0.35, value=INKY, closed=True)
    a.text("N", cx, cy - r * 2.3, 0.022)
    # margin doodles: a sea serpent in the marsh, a little sailing ship, a sketched bell,
    # and the storyteller's hand-written notes
    serpent = [(0.62, 0.86), (0.64, 0.83), (0.66, 0.86), (0.68, 0.83), (0.7, 0.86), (0.72, 0.84)]
    a.pencil(serpent, width=0.5, value=120, curve=True)
    a.pencil([(0.72, 0.84), (0.735, 0.825), (0.745, 0.835)], width=0.5, value=120)
    for x in (0.6, 0.65, 0.7, 0.75):
        a.pencil([(x, 0.875), (x + 0.012, 0.87), (x + 0.024, 0.875)], width=0.3, value=170)
    sx, sy = 0.14, 0.17
    a.pencil([(sx - 0.03, sy), (sx + 0.03, sy), (sx + 0.02, sy + 0.015), (sx - 0.02, sy + 0.015)], width=0.4, value=INKY, closed=True)
    a.pencil([(sx, sy), (sx, sy - 0.05)], width=0.4, value=INKY)
    a.pencil([(sx, sy - 0.048), (sx + 0.022, sy - 0.012), (sx, sy - 0.012)], width=0.35, value=INKY, closed=True)
    bx, by = 0.395, 0.82
    a.pencil([(bx - 0.018, by + 0.02), (bx - 0.014, by - 0.01), (bx, by - 0.022), (bx + 0.014, by - 0.01), (bx + 0.018, by + 0.02)], width=0.4, value=INKY, curve=True)
    a.pencil([(bx - 0.022, by + 0.02), (bx + 0.022, by + 0.02)], width=0.4, value=INKY)
    a.pencil([(bx, by + 0.02), (bx, by + 0.032)], width=0.6, value=INKY)
    for k in range(3):
        a.pencil([(bx + 0.03 + k * 0.006, by - 0.01 + k * 0.01), (bx + 0.036 + k * 0.006, by - 0.016 + k * 0.01)], width=0.3, value=160)
    a.text("the drowned bell?", 0.395, 0.875, 0.022, font="DMSerifDisplay-Italic.ttf")
    a.text("here the road floods", 0.2, 0.62, 0.02, font="DMSerifDisplay-Italic.ttf")
    a.text("toll", 0.86, 0.37, 0.02, font="DMSerifDisplay-Italic.ttf")
    # gutter: printed hatch plus a soft shadow where the pages bend into the binding
    a.pencil_hatch([(0.49, 0.0), (0.51, 0.0), (0.51, 1.0), (0.49, 1.0)], angle=90, gap=0.002, width=0.3, value=225)
    shade = Image.new("L", (a.W, a.H), 0)
    sd = ImageDraw.Draw(shade)
    for i in range(a.W):
        u = i / a.W
        d = abs(u - 0.5)
        v = 0.0
        if d < 0.06:
            v = max(v, 34.0 * (1.0 - d / 0.06) ** 2)
        # the outer edges of the pages, handled for years, are a touch darker too
        e = min(u, 1.0 - u)
        if e < 0.03:
            v = max(v, 16.0 * (1.0 - e / 0.03))
        if v > 0:
            sd.line((i, 0, i, a.H), fill=int(v))
    for j in range(a.H):
        e = min(j / a.H, 1.0 - j / a.H)
        if e < 0.03:
            sd.line((0, j, a.W, j), fill=int(16.0 * (1.0 - e / 0.03)))
    a.tone = ImageChops.subtract(a.tone, shade)
    a.td = ImageDraw.Draw(a.tone)
    a.save("page_spread", margin=0, flat_bottom=False, keep_canvas=True)


def popup_range():
    """The far pop-up layer that folds up along the head of the book: a mountain range with
    rolling hills in front and a keep on a crag. Drawn for the left page; the right page shows
    it mirrored."""
    a = Art(1600, 330, seed=211, stroke=6.0, margin=7)
    r = a.rng
    ridge = [(0.0, 0.93)]
    peaks = [(0.04, 0.55), (0.1, 0.32), (0.16, 0.5), (0.24, 0.2), (0.31, 0.46), (0.37, 0.36), (0.44, 0.55),
             (0.52, 0.3), (0.6, 0.12), (0.67, 0.4), (0.73, 0.3), (0.8, 0.5), (0.87, 0.26), (0.94, 0.46), (1.0, 0.4)]
    ridge += peaks + [(1.0, 0.93)]
    a.shape(ridge, tone=PAPER, width=0.9)
    # snow caps and shadow hatching on the right flank of each peak
    for (x0, y0), (x1, y1), (x2, y2) in zip(peaks, peaks[1:], peaks[2:]):
        if y1 < y0 and y1 < y2:
            a.hatch([(x1, y1), (x2, y2), (x1 + (x2 - x1) * 0.25, 0.75)], angle=62, gap=0.01, width=0.22)
            if y1 < 0.3:
                a.line([(x1 - 0.012, y1 + 0.07), (x1 - 0.004, y1 + 0.05), (x1 + 0.006, y1 + 0.075), (x1 + 0.014, y1 + 0.055)], width=0.4)
    hills = [(0.0, 0.93), (0.0, 0.7)]
    for i in range(21):
        x = i / 20
        hills.append((x, 0.66 + 0.07 * math.sin(i * 1.1) + r.uniform(-0.015, 0.015)))
    hills += [(1.0, 0.93)]
    a.shape(Art.smooth(hills, rounds=2), tone=PAPER, width=0.8, cover=True)
    # a keep on a crag
    kx = 0.27
    a.shape([(kx - 0.035, 0.93), (kx - 0.03, 0.42), (kx + 0.03, 0.42), (kx + 0.035, 0.93)], tone=PAPER, width=0.8, cover=True)
    a.shape([(kx - 0.04, 0.42), (kx - 0.04, 0.34), (kx - 0.02, 0.34), (kx - 0.02, 0.38), (kx, 0.38), (kx, 0.34), (kx + 0.02, 0.34),
             (kx + 0.02, 0.38), (kx + 0.04, 0.38), (kx + 0.04, 0.42)], tone=SHADE, width=0.7, cover=True)
    a.blot([(kx - 0.006, 0.55), (kx + 0.006, 0.55), (kx + 0.006, 0.62), (kx - 0.006, 0.62)])
    a.hatch([(kx + 0.005, 0.34), (kx + 0.04, 0.34), (kx + 0.04, 0.93), (kx + 0.005, 0.93)], angle=60, gap=0.006, width=0.24)
    a.line([(kx, 0.34), (kx, 0.18)], width=0.4)
    a.shape([(kx, 0.18), (kx + 0.035, 0.21), (kx, 0.24)], tone=SHADE, width=0.4)
    # birds over the range
    for (x, y) in ((0.5, 0.14), (0.54, 0.1), (0.7, 0.2)):
        a.line([(x - 0.01, y), (x - 0.004, y - 0.03), (x, y), (x + 0.004, y - 0.03), (x + 0.01, y)], width=0.35)
    a.save("popup_range", flat_bottom=True)


def popup_trees():
    """The near pop-up layer: a tree line of pines and round oaks on a low bank."""
    a = Art(1600, 230, seed=223, stroke=6.0, margin=7)
    r = a.rng
    x = 0.015
    while x < 0.985:
        if r.random() < 0.55:
            h = r.uniform(0.45, 0.72)
            w = h * 0.085
            top = 0.84 - h
            a.shape([(x - w, 0.84), (x - w * 0.55, top + h * 0.45), (x - w * 0.8, top + h * 0.45), (x, top), (x + w * 0.8, top + h * 0.45),
                     (x + w * 0.55, top + h * 0.45), (x + w, 0.84)], tone=PAPER, width=0.65, cover=True)
            a.hatch([(x, top), (x + w, 0.84), (x, 0.84)], angle=70, gap=0.006, width=0.22)
            x += w * 1.5 + r.uniform(0.004, 0.02)
        else:
            rad = r.uniform(0.022, 0.034)
            cy = 0.84 - rad * 4.6
            a.shape([(x - 0.004, 0.86), (x - 0.003, cy), (x + 0.003, cy), (x + 0.004, 0.86)], tone=SHADE, width=0.5)
            crown = []
            for i in range(16):
                ang = 2 * math.pi * i / 16
                rr = rad * (1.0 + (0.12 if i % 2 == 0 else 0.0))
                crown.append((x + rr * math.cos(ang), cy + rr * math.sin(ang) * a.w / a.h))
            a.shape(crown, tone=PAPER, width=0.65, cover=True)
            a.hatch([(x, cy - rad * 7), (x + rad * 1.3, cy - rad * 7), (x + rad * 1.3, cy + rad * 7), (x, cy + rad * 7)], angle=60, gap=0.006, width=0.22)
            x += rad * 2.2 + r.uniform(0.004, 0.02)
    bank = [(0.0, 0.97), (0.0, 0.84)] + [(i / 16, 0.82 + 0.025 * math.sin(i * 1.7)) for i in range(17)] + [(1.0, 0.97)]
    a.shape(bank, tone=PAPER, width=0.7, cover=True)
    for k in range(40):
        gx = r.uniform(0.01, 0.99)
        a.line([(gx, 0.9), (gx - 0.004, 0.86)], width=0.3)
    a.save("popup_trees", flat_bottom=True)


# ---------------------------------------------------------------- scenery (Prop parts)
# The standing scenery is rendered from models (render_models.gd + ink_pass.py). What lies flat
# on the page is drawn here: the river, and the ground the theme prints round every piece.


def prop_river():
    """The river lies flat on the page: a long band of inked water between two heavy banks,
    a grey wash with flow lines along it, ripple ticks and a few paper-white glints, so it
    reads from the 3/4 view as a printed stream, not a faint smudge."""
    a = Art(1400, 260, seed=47, stroke=8.0, margin=0)
    band = [(0.0, 0.2), (0.2, 0.15), (0.4, 0.22), (0.6, 0.14), (0.8, 0.21), (1.0, 0.17), (1.0, 0.83), (0.8, 0.79), (0.6, 0.86), (0.4, 0.78), (0.2, 0.85), (0.0, 0.8)]
    a.shape(band, tone=118, outline=False)
    a.line(Art.smooth(band[:6]), width=1.5)
    a.line(Art.smooth(band[6:]), width=1.5)
    r = a.rng
    # pen strokes of current along the stream, denser toward the far bank (the shadow side)
    for row in range(9):
        y = 0.26 + row * 0.065
        x = r.uniform(-0.05, 0.05)
        while x < 1.0:
            l = r.uniform(0.08, 0.22)
            if r.random() < (0.85 if row < 4 else 0.55):
                pts = [(x + l * t / 6, y + 0.018 * math.sin((x + l * t / 6) * 40.0 + row)) for t in range(7)]
                a.line(pts, width=0.32)
            x += l + r.uniform(0.02, 0.07)
    # paper-white glints on the water, cut through the ink
    for i in range(16):
        x = 0.03 + 0.94 * i / 15 + r.uniform(-0.015, 0.015)
        y = r.uniform(0.4, 0.66)
        l = r.uniform(0.025, 0.05)
        a.shape([(x, y), (x + l * 0.5, y - 0.035), (x + l, y), (x + l * 0.5, y + 0.02)], tone=240, outline=False, cover=True)
    for i in range(22):
        x = 0.03 + 0.94 * i / 21 + r.uniform(-0.01, 0.01)
        y = r.uniform(0.34, 0.68)
        a.line([(x, y), (x + 0.01, y - 0.05), (x + 0.02, y), (x + 0.03, y - 0.05)], width=0.5)
    # reeds on both banks
    for i in range(14):
        x = r.uniform(0.04, 0.96)
        y = r.choice((0.1, 0.9))
        a.line([(x, y + 0.06), (x - 0.006, y - 0.09)], width=0.5)
        a.line([(x + 0.01, y + 0.06), (x + 0.018, y - 0.07)], width=0.45)
    a.save("prop_river", flat_bottom=False, keep_canvas=True)


def prop_ground():
    """The patch of printed ground under a standing piece of scenery: a hatched cast shadow
    toward the back, grass tufts and pebbles round the foot. Ink only, transparent between the
    strokes, laid flat on the page under the cut-out so it stands somewhere, not on blank paper."""
    a = Art(900, 360, seed=53, stroke=8.0, margin=0)
    r = a.rng
    # cast shadow: an irregular oval of hatching behind the foot line
    oval = [(0.5 + 0.36 * math.cos(t) * (1 + 0.08 * math.sin(3 * t)), 0.44 + 0.24 * math.sin(t)) for t in [i * math.tau / 28 for i in range(28)]]
    mask = Image.new("L", (a.W, a.H), 0)
    ImageDraw.Draw(mask).polygon(a.pts(oval), fill=255)
    a.fill = mask
    a.hatch(oval, angle=28, gap=0.018, width=0.36, density=0.95)
    a.fill = Image.new("L", (a.W, a.H), 0)
    # a broken contour along the near edge of the ground
    for k in range(6):
        t0 = math.pi * (0.06 + 0.15 * k)
        seg = [(0.5 + 0.42 * math.cos(t0 + j * 0.05), 0.5 + 0.3 * math.sin(t0 + j * 0.05)) for j in range(6)]
        a.line(seg, width=0.75)
    # grass tufts and pebbles scattered round the foot
    for i in range(24):
        ang = r.uniform(0, math.tau)
        x = 0.5 + math.cos(ang) * r.uniform(0.18, 0.46)
        y = 0.5 + math.sin(ang) * r.uniform(0.12, 0.34)
        if r.random() < 0.65:
            for k in (-1, 0, 1):
                a.line([(x + k * 0.008, y), (x + k * 0.016 + r.uniform(-0.004, 0.004), y - r.uniform(0.07, 0.12))], width=0.55)
        else:
            a.ellipse(x, y, r.uniform(0.008, 0.014), r.uniform(0.006, 0.01), width=0.6, tone=SHADE)
    ink = a.ink.resize((a.w, a.h), Image.LANCZOS)
    alpha = ink.point(lambda v: 255 if v > 90 else 0)
    lum = ImageChops.invert(ink)
    white = Image.new("L", (a.w, a.h), 255)
    lum = Image.composite(lum, white, alpha)
    out = Image.merge("RGBA", (lum, lum, lum, alpha))
    path = os.path.join(OUT, "prop_ground.png")
    out.save(path, optimize=True)
    print("wrote", os.path.relpath(path, ROOT), out.size)


def main():
    os.makedirs(OUT, exist_ok=True)
    if os.environ.get("ONLY"):
        for name in os.environ["ONLY"].split(","):
            globals()[name]()
        return
    standee_blank()
    landmark("river", draw_river, w=440)
    landmark("pawn", draw_pawn, w=260, h=380)
    coin()
    icons()
    tent_card()
    note_sheet()
    tag_shape()
    bubble()
    tray()
    mount()
    hud_chips()
    map_sheet()
    page_spread()
    popup_range()
    popup_trees()
    prop_river()
    prop_ground()


if __name__ == "__main__":
    main()
