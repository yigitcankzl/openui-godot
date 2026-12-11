#!/usr/bin/env python3
"""Draws the paper theme's cutout art: ink-on-paper figures with a die-cut margin.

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

def bone(a, x0, y0, x1, y1, r=0.022, knob=1.45, tone=PAPER, width=0.8):
    """A limb bone: shaft plus knuckle knobs at both ends."""
    ang = math.atan2((y1 - y0) * a.h, (x1 - x0) * a.w)
    nx, ny = -math.sin(ang) * r, math.cos(ang) * r * a.w / a.h
    a.shape([(x0 + nx, y0 + ny), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny), (x0 - nx, y0 - ny)], tone=tone, width=width)
    for (x, y) in ((x0, y0), (x1, y1)):
        a.ellipse(x, y, r * knob, r * knob, tone=tone, width=width)


def skull(a, cx, cy, s=1.0, jaw=True, sockets=True):
    a.ellipse(cx, cy, 0.165 * s, 0.135 * s)
    if jaw:
        a.shape([(cx - 0.1 * s, cy + 0.035 * s), (cx + 0.1 * s, cy + 0.035 * s), (cx + 0.085 * s, cy + 0.1 * s), (cx + 0.04 * s, cy + 0.118 * s),
                 (cx - 0.04 * s, cy + 0.118 * s), (cx - 0.085 * s, cy + 0.1 * s)])
        for i in range(5):
            x = cx - 0.05 * s + i * 0.025 * s
            a.line([(x, cy + 0.068 * s), (x, cy + 0.1 * s)], width=0.35)
        a.line([(cx - 0.07 * s, cy + 0.07 * s), (cx + 0.07 * s, cy + 0.07 * s)], width=0.45)
    if sockets:
        a.blot_ellipse(cx - 0.06 * s, cy - 0.005 * s, 0.045 * s, 0.032 * s)
        a.blot_ellipse(cx + 0.06 * s, cy - 0.005 * s, 0.045 * s, 0.032 * s)
        a.blot([(cx, cy + 0.03 * s), (cx - 0.018 * s, cy + 0.055 * s), (cx + 0.018 * s, cy + 0.055 * s)])
    # crack
    a.line([(cx + 0.05 * s, cy - 0.12 * s), (cx + 0.035 * s, cy - 0.085 * s), (cx + 0.06 * s, cy - 0.06 * s)], width=0.35)


def ribcage(a, cx, top, s=1.0):
    a.shape([(cx - 0.12 * s, top), (cx + 0.12 * s, top), (cx + 0.15 * s, top + 0.06 * s), (cx + 0.13 * s, top + 0.15 * s),
             (cx + 0.05 * s, top + 0.19 * s), (cx - 0.05 * s, top + 0.19 * s), (cx - 0.13 * s, top + 0.15 * s), (cx - 0.15 * s, top + 0.06 * s)], tone=PAPER)
    a.line([(cx, top), (cx, top + 0.2 * s)], width=0.6)
    for i in range(4):
        y = top + 0.035 * s + i * 0.038 * s
        w = (0.125 - i * 0.012) * s
        a.line([(cx - 0.01, y - 0.004), (cx - w * 0.6, y + 0.006), (cx - w, y + 0.022 * s)], width=0.45)
        a.line([(cx + 0.01, y - 0.004), (cx + w * 0.6, y + 0.006), (cx + w, y + 0.022 * s)], width=0.45)
    # spine below the cage
    for i in range(3):
        y = top + 0.205 * s + i * 0.03 * s
        a.ellipse(cx, y, 0.025 * s, 0.012 * s, width=0.5)


def pelvis(a, cx, y, s=1.0):
    a.shape([(cx - 0.1 * s, y), (cx + 0.1 * s, y), (cx + 0.085 * s, y + 0.05 * s), (cx + 0.03 * s, y + 0.07 * s), (cx, y + 0.05 * s),
             (cx - 0.03 * s, y + 0.07 * s), (cx - 0.085 * s, y + 0.05 * s)])
    a.blot_ellipse(cx - 0.045 * s, y + 0.03 * s, 0.018 * s, 0.012 * s)
    a.blot_ellipse(cx + 0.045 * s, y + 0.03 * s, 0.018 * s, 0.012 * s)


def ground(a, x0, x1, y):
    a.shape([(x0, y - 0.012), (x1, y - 0.012), (x1, y + 0.012), (x0, y + 0.012)], tone=PAPER, outline=False)
    a.line([(x0, y), (x0 + (x1 - x0) * 0.3, y - 0.004), (x0 + (x1 - x0) * 0.7, y + 0.003), (x1, y)], width=0.7)
    r = a.rng
    for i in range(7):
        x = x0 + (x1 - x0) * (0.08 + 0.84 * i / 6) + r.uniform(-0.02, 0.02)
        a.line([(x, y - 0.002), (x - 0.012, y - 0.022)], width=0.35)
        a.line([(x + 0.006, y - 0.002), (x + 0.014, y - 0.018)], width=0.3)


def hand(a, x, y, s=1.0):
    a.ellipse(x, y, 0.032 * s, 0.026 * s, width=0.7)
    for k in (-1, 0, 1):
        a.line([(x + k * 0.016 * s, y + 0.012 * s), (x + k * 0.02 * s, y + 0.04 * s)], width=0.45)


def legs(a, cx, hip, foot, spread=0.075, s=1.0):
    for side in (-1, 1):
        kx = cx + side * spread * 1.1
        ky = hip + (foot - hip) * 0.5
        bone(a, cx + side * spread * 0.7, hip, kx, ky, r=0.021 * s)
        bone(a, kx, ky, cx + side * spread * 1.25, foot - 0.02, r=0.018 * s)
        a.shape([(cx + side * spread * 1.25 - 0.035, foot - 0.03), (cx + side * spread * 1.25 + 0.04 * side + 0.005, foot - 0.03),
                 (cx + side * spread * 1.25 + 0.05 * side, foot), (cx + side * spread * 1.25 - 0.035 * side, foot)], width=0.7)


# ---------------------------------------------------------------- enemies

def skeleton_warrior():
    a = Art(600, 1100, seed=11)
    a.oy, a.sc = 0.16, 0.82
    cx = 0.5
    legs(a, cx, 0.62, 0.93)
    pelvis(a, cx, 0.58)
    ribcage(a, cx, 0.32)
    # left arm (viewer right) holds the shield
    bone(a, cx + 0.13, 0.34, cx + 0.22, 0.46)
    bone(a, cx + 0.22, 0.46, cx + 0.3, 0.52)
    # right arm raised with sword
    bone(a, cx - 0.13, 0.34, cx - 0.24, 0.27)
    bone(a, cx - 0.24, 0.27, cx - 0.3, 0.17)
    # sword
    sx, sy = cx - 0.3, 0.17
    a.shape([(sx - 0.024, sy - 0.02), (sx + 0.024, sy - 0.02), (sx + 0.034, sy - 0.27), (sx, sy - 0.33), (sx - 0.034, sy - 0.27)])
    a.line([(sx, sy - 0.03), (sx, sy - 0.27)], width=0.35)
    a.hatch([(sx, sy - 0.02), (sx + 0.04, sy - 0.02), (sx + 0.04, sy - 0.3), (sx, sy - 0.33)], angle=60, gap=0.02, width=0.3)
    a.shape([(sx - 0.075, sy - 0.03), (sx + 0.075, sy - 0.03), (sx + 0.07, sy - 0.005), (sx - 0.07, sy - 0.005)])
    a.shape([(sx - 0.016, sy - 0.005), (sx + 0.016, sy - 0.005), (sx + 0.014, sy + 0.06), (sx - 0.014, sy + 0.06)], tone=SHADE)
    a.ellipse(sx, sy + 0.07, 0.022, 0.022)
    hand(a, sx, sy + 0.02)
    # shield: round, planked, iron rim, boss
    shx, shy = cx + 0.27, 0.53
    a.ellipse(shx, shy, 0.2, 0.2 * 0.56 * 1024 / 560 * 0.95)
    a.ellipse(shx, shy, 0.17, 0.17 * 0.56 * 1024 / 560 * 0.95, outline=True, width=0.5, fill=False)
    for dx in (-0.06, 0.0, 0.06):
        a.line([(shx + dx, shy - 0.085), (shx + dx, shy + 0.085)], width=0.35)
    a.hatch([(shx, shy - 0.12), (shx + 0.25, shy - 0.12), (shx + 0.25, shy + 0.12), (shx, shy + 0.12)], angle=50, gap=0.018, width=0.28)
    a.ellipse(shx, shy, 0.045, 0.045 * 1024 / 560 * 0.5, tone=PAPER, width=0.8)
    # helm over the skull
    skull(a, cx, 0.2)
    a.shape([(cx - 0.175, 0.2), (cx - 0.16, 0.12), (cx - 0.09, 0.075), (cx, 0.065), (cx + 0.09, 0.075), (cx + 0.16, 0.12), (cx + 0.175, 0.2),
             (cx + 0.12, 0.19), (cx + 0.11, 0.15), (cx + 0.02, 0.145), (cx + 0.02, 0.215), (cx - 0.02, 0.215), (cx - 0.02, 0.145),
             (cx - 0.11, 0.15), (cx - 0.12, 0.19)], tone=SHADE)
    a.hatch([(cx + 0.02, 0.06), (cx + 0.2, 0.06), (cx + 0.2, 0.2), (cx + 0.02, 0.2)], angle=45, gap=0.02, width=0.3)
    for x in (-0.12, -0.06, 0.06, 0.12):
        a.ellipse(cx + x, 0.125 + abs(x) * 0.12, 0.007, 0.007, width=0.5)
    # horns
    a.shape([(cx - 0.15, 0.11), (cx - 0.22, 0.06), (cx - 0.24, 0.0), (cx - 0.19, 0.045), (cx - 0.12, 0.085)])
    a.shape([(cx + 0.15, 0.11), (cx + 0.22, 0.06), (cx + 0.24, 0.0), (cx + 0.19, 0.045), (cx + 0.12, 0.085)])
    ground(a, 0.18, 0.82, 0.945)
    a.save("enemy_skeleton_warrior")


def skeleton_minion():
    a = Art(560, 860, seed=23)
    cx = 0.48
    legs(a, cx, 0.66, 0.93, spread=0.08, s=1.1)
    pelvis(a, cx, 0.62, s=1.1)
    ribcage(a, cx, 0.38, s=1.05)
    # cleaver arm
    bone(a, cx + 0.14, 0.4, cx + 0.26, 0.5)
    bone(a, cx + 0.26, 0.5, cx + 0.33, 0.41)
    bx, by = cx + 0.33, 0.41
    a.shape([(bx - 0.012, by + 0.03), (bx + 0.012, by + 0.03), (bx + 0.012, by - 0.08), (bx - 0.012, by - 0.08)], tone=SHADE)
    a.shape([(bx - 0.03, by - 0.08), (bx + 0.12, by - 0.11), (bx + 0.14, by - 0.2), (bx + 0.05, by - 0.24), (bx - 0.03, by - 0.2)])
    a.hatch([(bx + 0.03, by - 0.24), (bx + 0.16, by - 0.24), (bx + 0.16, by - 0.08), (bx + 0.03, by - 0.08)], angle=35, gap=0.02, width=0.3)
    for i in range(3):
        a.line([(bx + 0.13 - i * 0.012, by - 0.11 - i * 0.03), (bx + 0.115 - i * 0.012, by - 0.125 - i * 0.03)], width=0.4)
    hand(a, bx, by + 0.005)
    # other arm dangling
    bone(a, cx - 0.14, 0.4, cx - 0.22, 0.52)
    bone(a, cx - 0.22, 0.52, cx - 0.21, 0.63)
    hand(a, cx - 0.21, 0.65)
    # oversized cracked skull, tilted
    skull(a, cx - 0.02, 0.25, s=1.25)
    a.hatch([(cx + 0.06, 0.12), (cx + 0.25, 0.12), (cx + 0.25, 0.32), (cx + 0.06, 0.32)], angle=40, gap=0.022, width=0.28)
    ground(a, 0.16, 0.84, 0.945)
    a.save("enemy_skeleton_minion")


def skeleton_rogue():
    a = Art(600, 1024, seed=37)
    cx = 0.5
    legs(a, cx, 0.64, 0.93, spread=0.07)
    # tattered cloak behind, from shoulders to knees
    a.shape([(cx - 0.17, 0.27), (cx + 0.17, 0.27), (cx + 0.25, 0.55), (cx + 0.27, 0.74), (cx + 0.21, 0.71), (cx + 0.17, 0.77), (cx + 0.12, 0.72),
             (cx + 0.07, 0.78), (cx, 0.72), (cx - 0.07, 0.78), (cx - 0.12, 0.72), (cx - 0.17, 0.77), (cx - 0.21, 0.71), (cx - 0.27, 0.74), (cx - 0.25, 0.55)], tone=SHADE)
    a.hatch([(cx + 0.05, 0.27), (cx + 0.3, 0.27), (cx + 0.3, 0.8), (cx + 0.05, 0.8)], angle=62, gap=0.016, width=0.3)
    for x in (-0.13, -0.05, 0.05, 0.13):
        a.line([(cx + x * 0.8, 0.32), (cx + x * 1.3, 0.7)], width=0.35)
    pelvis(a, cx, 0.6)
    ribcage(a, cx, 0.34, s=0.95)
    # crossed daggers held low
    for side in (-1, 1):
        bone(a, cx + side * 0.12, 0.36, cx + side * 0.19, 0.48)
        bone(a, cx + side * 0.19, 0.48, cx + side * 0.07, 0.54)
        hx, hy = cx + side * 0.07, 0.54
        tip = (hx + side * -0.2, hy - 0.16)
        a.shape([(hx - 0.012, hy - 0.01), (hx + 0.012, hy + 0.01), (tip[0], tip[1])])
        a.shape([(hx - 0.035 * side, hy - 0.035), (hx + 0.035 * side, hy + 0.03), (hx + 0.03 * side, hy + 0.04), (hx - 0.04 * side, hy - 0.025)])
        hand(a, hx, hy)
    # hood
    a.shape([(cx - 0.2, 0.31), (cx - 0.2, 0.18), (cx - 0.12, 0.07), (cx + 0.02, 0.02), (cx + 0.1, 0.05), (cx + 0.19, 0.15), (cx + 0.21, 0.31),
             (cx + 0.12, 0.28), (cx + 0.13, 0.17), (cx, 0.12), (cx - 0.13, 0.17), (cx - 0.12, 0.28)], tone=SHADE)
    a.hatch([(cx - 0.25, 0.0), (cx + 0.25, 0.0), (cx + 0.25, 0.32), (cx - 0.25, 0.32)], angle=58, gap=0.016, width=0.3, density=0.9)
    skull(a, cx, 0.225, s=0.75)
    a.blot([(cx - 0.12, 0.17), (cx, 0.13), (cx + 0.12, 0.17), (cx + 0.11, 0.2), (cx, 0.175), (cx - 0.11, 0.2)])
    ground(a, 0.16, 0.84, 0.945)
    a.save("enemy_skeleton_rogue")


def skeleton_mage():
    a = Art(600, 1150, seed=53)
    a.oy, a.sc = 0.06, 0.92
    cx = 0.47
    # robe
    a.shape([(cx - 0.14, 0.34), (cx + 0.14, 0.34), (cx + 0.2, 0.6), (cx + 0.27, 0.9), (cx + 0.18, 0.88), (cx + 0.12, 0.92), (cx + 0.04, 0.89),
             (cx - 0.04, 0.93), (cx - 0.12, 0.89), (cx - 0.19, 0.92), (cx - 0.27, 0.9), (cx - 0.2, 0.6)])
    a.hatch([(cx + 0.06, 0.34), (cx + 0.3, 0.34), (cx + 0.3, 0.95), (cx + 0.06, 0.95)], angle=65, gap=0.015, width=0.3)
    a.line([(cx, 0.4), (cx + 0.01, 0.88)], width=0.45)
    for i in range(5):
        y = 0.82 - i * 0.012
        a.line([(cx - 0.22 + i * 0.01, y + 0.04), (cx + 0.22 - i * 0.01, y + 0.04)], width=0.0001)
    # belt of runes
    a.shape([(cx - 0.17, 0.55), (cx + 0.17, 0.55), (cx + 0.18, 0.585), (cx - 0.18, 0.585)], tone=SHADE, width=0.6)
    for i in range(5):
        x = cx - 0.12 + i * 0.06
        a.line([(x - 0.01, 0.56), (x + 0.01, 0.578)], width=0.3)
    # bony collar/ribs under robe neck
    ribcage(a, cx, 0.31, s=0.7)
    # staff in right hand (viewer left)
    sx = cx - 0.27
    a.shape([(sx - 0.014, 0.1), (sx + 0.014, 0.1), (sx + 0.018, 0.95), (sx - 0.012, 0.95)], tone=SHADE, width=0.8)
    for y in (0.3, 0.55, 0.75):
        a.line([(sx - 0.016, y), (sx + 0.016, y + 0.012)], width=0.35)
    # crystal + claw on the staff
    a.shape([(sx, 0.0), (sx + 0.05, 0.05), (sx + 0.02, 0.12), (sx - 0.02, 0.12), (sx - 0.05, 0.05)], tone=PAPER)
    a.line([(sx, 0.005), (sx, 0.115)], width=0.3)
    a.hatch([(sx, 0.0), (sx + 0.06, 0.0), (sx + 0.06, 0.13), (sx, 0.13)], angle=30, gap=0.014, width=0.26)
    a.line([(sx - 0.05, 0.12), (sx - 0.035, 0.09)], width=0.5)
    a.line([(sx + 0.05, 0.12), (sx + 0.035, 0.09)], width=0.5)
    # sleeves + hands
    a.shape([(cx - 0.13, 0.36), (cx - 0.24, 0.45), (cx - 0.25, 0.5), (cx - 0.19, 0.5), (cx - 0.1, 0.43)], tone=PAPER)
    hand(a, sx + 0.005, 0.48)
    a.shape([(cx + 0.13, 0.36), (cx + 0.24, 0.43), (cx + 0.26, 0.48), (cx + 0.2, 0.49), (cx + 0.1, 0.43)], tone=PAPER)
    hand(a, cx + 0.255, 0.495)
    # skull + tall bent hat
    skull(a, cx, 0.255, s=0.78)
    # brim
    a.shape(Art.smooth([(cx - 0.24, 0.215), (cx - 0.12, 0.185), (cx + 0.12, 0.185), (cx + 0.24, 0.212), (cx + 0.1, 0.228), (cx - 0.1, 0.228), (cx - 0.24, 0.215)], 2), tone=SHADE)
    # cone with a tip that flops over
    a.shape(Art.smooth([(cx - 0.12, 0.192), (cx - 0.07, 0.11), (cx - 0.02, 0.04), (cx + 0.03, 0.0), (cx + 0.1, -0.005), (cx + 0.16, 0.03),
                        (cx + 0.12, 0.03), (cx + 0.07, 0.035), (cx + 0.06, 0.08), (cx + 0.08, 0.14), (cx + 0.12, 0.192)], 2), tone=PAPER)
    a.hatch([(cx + 0.02, -0.05), (cx + 0.25, -0.05), (cx + 0.25, 0.2), (cx + 0.02, 0.2)], angle=50, gap=0.016, width=0.28)
    a.line([(cx - 0.11, 0.175), (cx + 0.115, 0.172)], width=0.6)
    # stars on the hat
    for (x, y) in ((cx - 0.03, 0.12), (cx + 0.04, 0.06)):
        a.line([(x - 0.012, y), (x + 0.012, y)], width=0.35)
        a.line([(x, y - 0.008), (x, y + 0.008)], width=0.35)
    ground(a, 0.14, 0.86, 0.955)
    a.save("enemy_skeleton_mage")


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


# ---------------------------------------------------------------- items (square canvases)

def item(name, draw, w=520, h=640, seed=5, ground_line=True):
    a = Art(w, h, seed=seed, stroke=10.0, margin=16)
    draw(a)
    if ground_line:
        ground(a, 0.18, 0.82, 0.95)
    a.save("item_" + name)


def draw_sword(a):
    cx = 0.5
    a.shape([(cx - 0.035, 0.66), (cx + 0.035, 0.66), (cx + 0.045, 0.14), (cx, 0.04), (cx - 0.045, 0.14)])
    a.line([(cx, 0.12), (cx, 0.63)], width=0.4)
    a.hatch([(cx, 0.03), (cx + 0.06, 0.03), (cx + 0.06, 0.66), (cx, 0.66)], angle=62, gap=0.02, width=0.3)
    a.shape([(cx - 0.17, 0.66), (cx + 0.17, 0.66), (cx + 0.19, 0.7), (cx - 0.19, 0.7)])
    a.shape([(cx - 0.03, 0.7), (cx + 0.03, 0.7), (cx + 0.028, 0.86), (cx - 0.028, 0.86)], tone=SHADE)
    for y in (0.73, 0.77, 0.81):
        a.line([(cx - 0.03, y), (cx + 0.03, y + 0.02)], width=0.35)
    a.ellipse(cx, 0.885, 0.045, 0.045)


def draw_axe(a):
    cx = 0.44
    a.shape([(cx - 0.02, 0.1), (cx + 0.02, 0.1), (cx + 0.025, 0.9), (cx - 0.018, 0.9)], tone=SHADE)
    a.line([(cx - 0.02, 0.6), (cx + 0.02, 0.62)], width=0.35)
    a.line([(cx - 0.02, 0.66), (cx + 0.02, 0.68)], width=0.35)
    a.shape([(cx + 0.02, 0.14), (cx + 0.16, 0.08), (cx + 0.3, 0.05), (cx + 0.27, 0.24), (cx + 0.3, 0.42), (cx + 0.16, 0.37), (cx + 0.02, 0.32)])
    a.hatch([(cx + 0.12, 0.0), (cx + 0.4, 0.0), (cx + 0.4, 0.45), (cx + 0.12, 0.45)], angle=40, gap=0.02, width=0.3)
    a.line([(cx + 0.25, 0.08), (cx + 0.23, 0.24), (cx + 0.26, 0.39)], width=0.4)
    a.shape([(cx - 0.02, 0.16), (cx - 0.1, 0.2), (cx - 0.11, 0.26), (cx - 0.02, 0.28)])


def draw_shield(a):
    cx, cy = 0.5, 0.48
    a.shape([(cx - 0.32, 0.12), (cx + 0.32, 0.12), (cx + 0.31, 0.45), (cx + 0.2, 0.7), (cx, 0.86), (cx - 0.2, 0.7), (cx - 0.31, 0.45)])
    a.shape([(cx - 0.27, 0.16), (cx + 0.27, 0.16), (cx + 0.26, 0.44), (cx + 0.17, 0.66), (cx, 0.8), (cx - 0.17, 0.66), (cx - 0.26, 0.44)], width=0.45, fill=False)
    a.hatch([(cx, 0.1), (cx + 0.4, 0.1), (cx + 0.4, 0.9), (cx, 0.9)], angle=48, gap=0.02, width=0.28)
    # a plain chevron device
    a.shape([(cx - 0.18, 0.5), (cx, 0.32), (cx + 0.18, 0.5), (cx + 0.18, 0.58), (cx, 0.41), (cx - 0.18, 0.58)], tone=PAPER, width=0.7)


def draw_potion(a):
    cx = 0.5
    seq = []
    for i in range(48):
        ang = math.radians(-60 + i * (300 / 47))
        seq.append((cx + 0.26 * math.cos(ang - math.pi / 2 + math.pi / 2), 0.62 + 0.26 * math.sin(ang) * 520 / 640))
    body = [(cx - 0.07, 0.25), (cx + 0.07, 0.25), (cx + 0.07, 0.38)]
    pts = []
    for i in range(41):
        ang = math.radians(-58 + i * 296 / 40)
        pts.append((cx + 0.27 * math.sin(ang + math.pi / 2 - math.pi / 2) * 1.0, 0.63 - 0.27 * math.cos(ang) * 520 / 640))
    a.shape([(cx - 0.07, 0.25), (cx + 0.07, 0.25), (cx + 0.07, 0.4)] + [(cx + 0.27 * math.sin(t), 0.63 - 0.27 * math.cos(t) * 520 / 640) for t in [math.radians(40 + k * 280 / 40) for k in range(41)]] + [(cx - 0.07, 0.4)])
    # liquid line + hatching below it
    a.line([(cx - 0.25, 0.62), (cx - 0.1, 0.6), (cx + 0.05, 0.63), (cx + 0.25, 0.61)], width=0.45)
    a.hatch([(cx - 0.3, 0.61), (cx + 0.3, 0.61), (cx + 0.3, 0.95), (cx - 0.3, 0.95)], angle=55, gap=0.022, width=0.28)
    a.shape([(cx - 0.085, 0.16), (cx + 0.085, 0.16), (cx + 0.075, 0.25), (cx - 0.075, 0.25)], tone=SHADE)
    a.shape([(cx - 0.14, 0.5), (cx + 0.14, 0.5), (cx + 0.13, 0.58), (cx - 0.13, 0.58)], tone=PAPER, width=0.5)
    a.ellipse(cx - 0.14, 0.73, 0.03, 0.03, width=0.4, fill=False)
    a.ellipse(cx + 0.1, 0.79, 0.02, 0.02, width=0.4, fill=False)


def draw_helmet(a):
    """A knight's great helm seen from the front: rounded crown, T-shaped visor slit,
    breathing holes, a riveted brow band and a plume, so it never reads as an animal."""
    cx = 0.5
    k = a.w / a.h
    # crest: a horsehair plume fanning back from the socket, drawn as tapered strands
    tips = [(cx - 0.05, 0.02), (cx + 0.04, -0.0), (cx + 0.13, 0.01), (cx + 0.21, 0.04), (cx + 0.28, 0.09), (cx + 0.32, 0.16), (cx + 0.33, 0.23)]
    fan = [(cx - 0.03, 0.21)] + a.smooth(tips, 2) + [(cx + 0.03, 0.22)]
    a.shape(fan, tone=SHADE, width=0.8)
    for (tx, ty) in tips[1:-1]:
        a.line(a.smooth([(cx, 0.21), (cx + (tx - cx) * 0.35, 0.21 + (ty - 0.21) * 0.75), (tx, ty)], 2), width=0.32)
    a.shape([(cx - 0.05, 0.26), (cx + 0.05, 0.26), (cx + 0.035, 0.2), (cx - 0.035, 0.2)], tone=SHADE, width=0.7)
    # the helm: flat-bottomed barrel with a rounded crown
    crown = [(cx + 0.3 * math.cos(math.radians(t)), 0.44 - 0.2 * math.sin(math.radians(t)) * k * 1.0) for t in range(0, 181, 10)]
    body = [(cx - 0.3, 0.44), (cx - 0.3, 0.86), (cx - 0.24, 0.9), (cx + 0.24, 0.9), (cx + 0.3, 0.86), (cx + 0.3, 0.44)]
    a.shape(crown + body[1:], tone=PAPER)
    # ridge down the middle of the face plate
    a.line([(cx, 0.27), (cx, 0.5)], width=0.45)
    # riveted brow band
    a.shape([(cx - 0.3, 0.44), (cx + 0.3, 0.44), (cx + 0.3, 0.5), (cx - 0.3, 0.5)], tone=SHADE, width=0.6)
    for x in (-0.24, -0.12, 0.12, 0.24):
        a.ellipse(cx + x, 0.47, 0.011, 0.011, width=0.5)
    # T visor: a wide eye slit and the nose / mouth opening below it
    a.blot([(cx - 0.24, 0.54), (cx + 0.24, 0.54), (cx + 0.23, 0.59), (cx + 0.045, 0.59), (cx + 0.045, 0.78), (cx - 0.045, 0.78), (cx - 0.045, 0.59), (cx - 0.23, 0.59)])
    # breathing holes on each cheek
    for side in (-1, 1):
        for i in range(3):
            for j in range(2):
                a.blot_ellipse(cx + side * (0.12 + 0.045 * j), 0.66 + 0.05 * i, 0.009, 0.009)
    # lower rim
    a.line([(cx - 0.29, 0.84), (cx + 0.29, 0.84)], width=0.4)
    # shade side
    a.hatch([(cx + 0.1, 0.27), (cx + 0.4, 0.27), (cx + 0.4, 0.92), (cx + 0.1, 0.92)], angle=50, gap=0.02, width=0.28)


def draw_bow(a):
    cx = 0.5
    pts_out, pts_in = [], []
    for i in range(31):
        t = i / 30
        y = 0.06 + 0.84 * t
        x = cx - 0.05 + 0.25 * math.sin(math.pi * t)
        pts_out.append((x + 0.02, y))
        pts_in.append((x - 0.025, y))
    a.shape(pts_out + pts_in[::-1], tone=SHADE)
    a.line([(cx - 0.05, 0.065), (cx - 0.05, 0.895)], width=0.4)
    a.shape([(cx + 0.17, 0.45), (cx + 0.23, 0.45), (cx + 0.23, 0.53), (cx + 0.17, 0.53)])
    # arrow nocked
    a.line([(cx - 0.27, 0.49), (cx + 0.32, 0.49)], width=0.5)
    a.shape([(cx - 0.33, 0.49), (cx - 0.26, 0.465), (cx - 0.26, 0.515)])
    a.shape([(cx + 0.27, 0.49), (cx + 0.33, 0.45), (cx + 0.35, 0.47), (cx + 0.31, 0.49), (cx + 0.35, 0.51), (cx + 0.33, 0.53)], tone=SHADE)


def draw_staff(a):
    cx = 0.48
    a.shape([(cx - 0.025, 0.2), (cx + 0.02, 0.2), (cx + 0.05, 0.5), (cx + 0.02, 0.92), (cx - 0.02, 0.92), (cx + 0.005, 0.5)], tone=SHADE)
    for y in (0.4, 0.62, 0.8):
        a.line([(cx - 0.015 + (y - 0.2) * 0.05, y), (cx + 0.03, y + 0.015)], width=0.35)
    # gnarled crook holding a stone
    a.shape([(cx - 0.02, 0.22), (cx - 0.1, 0.16), (cx - 0.11, 0.06), (cx - 0.03, 0.02), (cx + 0.07, 0.03), (cx + 0.12, 0.1), (cx + 0.08, 0.2),
             (cx + 0.02, 0.21), (cx + 0.06, 0.14), (cx + 0.05, 0.08), (cx - 0.02, 0.07), (cx - 0.06, 0.1), (cx - 0.05, 0.16)], tone=SHADE)
    a.ellipse(cx + 0.01, 0.135, 0.05, 0.05)
    a.hatch([(cx + 0.01, 0.08), (cx + 0.07, 0.08), (cx + 0.07, 0.2), (cx + 0.01, 0.2)], angle=35, gap=0.014, width=0.24)


def draw_chest(a):
    # front-on chest with a domed lid
    x0, x1 = 0.12, 0.88
    a.shape([(x0, 0.48), (x1, 0.48), (x1, 0.88), (x0, 0.88)])
    lid = [(x0, 0.48)] + [(0.5 + 0.38 * math.cos(math.pi + math.pi * k / 30), 0.48 + 0.2 * math.sin(math.pi + math.pi * k / 30) * 520 / 640 * 1.4) for k in range(31)] + [(x1, 0.48)]
    a.shape(lid, tone=SHADE)
    for y in (0.6, 0.74):
        a.line([(x0, y), (x1, y)], width=0.35)
    for x in (0.22, 0.78):
        a.shape([(x - 0.035, 0.3), (x + 0.035, 0.3), (x + 0.035, 0.88), (x - 0.035, 0.88)], tone=PAPER, width=0.7)
    a.hatch([(0.5, 0.25), (0.95, 0.25), (0.95, 0.9), (0.5, 0.9)], angle=52, gap=0.02, width=0.28)
    a.shape([(0.44, 0.44), (0.56, 0.44), (0.56, 0.58), (0.5, 0.62), (0.44, 0.58)], tone=PAPER)
    a.blot_ellipse(0.5, 0.505, 0.014, 0.014)


def draw_coin_purse(a):
    cx = 0.5
    a.shape([(cx - 0.12, 0.3), (cx + 0.12, 0.3), (cx + 0.3, 0.55), (cx + 0.3, 0.75), (cx + 0.2, 0.88), (cx - 0.2, 0.88), (cx - 0.3, 0.75), (cx - 0.3, 0.55)], tone=SHADE)
    a.shape([(cx - 0.12, 0.3), (cx - 0.18, 0.18), (cx - 0.05, 0.24), (cx, 0.15), (cx + 0.05, 0.24), (cx + 0.18, 0.18), (cx + 0.12, 0.3)])
    a.line([(cx - 0.14, 0.31), (cx + 0.14, 0.31)], width=0.8)
    a.line([(cx + 0.1, 0.31), (cx + 0.2, 0.4), (cx + 0.16, 0.46)], width=0.5)
    a.hatch([(cx + 0.05, 0.3), (cx + 0.35, 0.3), (cx + 0.35, 0.9), (cx + 0.05, 0.9)], angle=55, gap=0.022, width=0.28)
    a.ellipse(cx - 0.32, 0.86, 0.07, 0.05)
    a.ellipse(cx - 0.31, 0.86, 0.04, 0.025, fill=False, width=0.4)


def draw_lantern(a):
    cx = 0.5
    a.line([(cx - 0.08, 0.14), (cx, 0.04), (cx + 0.08, 0.14)], width=0.8)
    a.shape([(cx - 0.16, 0.14), (cx + 0.16, 0.14), (cx + 0.2, 0.22), (cx - 0.2, 0.22)], tone=SHADE)
    a.shape([(cx - 0.17, 0.22), (cx + 0.17, 0.22), (cx + 0.15, 0.78), (cx - 0.15, 0.78)])
    for x in (-0.17, 0.0, 0.17):
        a.line([(cx + x * 0.95, 0.22), (cx + x * 0.88, 0.78)], width=0.6)
    # flame
    a.shape([(cx, 0.36), (cx + 0.05, 0.5), (cx + 0.03, 0.58), (cx - 0.03, 0.58), (cx - 0.05, 0.5)], tone=PAPER, width=0.6)
    a.shape([(cx - 0.2, 0.78), (cx + 0.2, 0.78), (cx + 0.22, 0.88), (cx - 0.22, 0.88)], tone=SHADE)
    a.hatch([(cx + 0.06, 0.2), (cx + 0.3, 0.2), (cx + 0.3, 0.9), (cx + 0.06, 0.9)], angle=60, gap=0.02, width=0.26)


def draw_scroll(a):
    a.shape([(0.22, 0.2), (0.78, 0.2), (0.78, 0.8), (0.22, 0.8)])
    for y in (0.32, 0.4, 0.48, 0.56, 0.64):
        a.line([(0.3, y), (0.3 + a.rng.uniform(0.3, 0.4), y)], width=0.3)
    for y in (0.2, 0.8):
        a.ellipse(0.5, y, 0.32, 0.035, tone=SHADE)
        a.ellipse(0.18, y, 0.04, 0.035)
        a.ellipse(0.82, y, 0.04, 0.035)
    a.hatch([(0.6, 0.15), (0.9, 0.15), (0.9, 0.85), (0.6, 0.85)], angle=58, gap=0.022, width=0.26)
    a.shape([(0.46, 0.8), (0.54, 0.8), (0.58, 0.93), (0.5, 0.89), (0.42, 0.93)], tone=PAPER, width=0.6)


def draw_relic(a):
    """A reliquary: a faceted crystal held in a pronged cup on a stemmed, footed stand,
    so it reads as treasure rather than a standing stone."""
    cx = 0.5
    # crystal: a long hexagonal gem
    gem = [(cx, 0.06), (cx + 0.13, 0.17), (cx + 0.13, 0.36), (cx, 0.46), (cx - 0.13, 0.36), (cx - 0.13, 0.17)]
    a.shape(gem, tone=PAPER)
    a.line([(cx, 0.06), (cx - 0.04, 0.2), (cx, 0.46)], width=0.4)
    a.line([(cx - 0.04, 0.2), (cx - 0.13, 0.17)], width=0.35)
    a.line([(cx - 0.04, 0.2), (cx + 0.13, 0.17)], width=0.35)
    a.line([(cx - 0.04, 0.2), (cx - 0.02, 0.36)], width=0.3)
    a.hatch([(cx + 0.0, 0.06), (cx + 0.14, 0.17), (cx + 0.14, 0.37), (cx, 0.47)], angle=60, gap=0.016, width=0.26)
    a.line([(cx - 0.085, 0.22), (cx - 0.075, 0.3)], width=0.45)
    # pronged cup
    a.shape([(cx - 0.17, 0.4), (cx - 0.11, 0.34), (cx - 0.09, 0.42), (cx, 0.47), (cx + 0.09, 0.42), (cx + 0.11, 0.34), (cx + 0.17, 0.4),
             (cx + 0.13, 0.52), (cx - 0.13, 0.52)], tone=SHADE, width=0.8)
    a.line([(cx - 0.12, 0.48), (cx + 0.12, 0.48)], width=0.35)
    # knopped stem
    a.shape([(cx - 0.035, 0.52), (cx + 0.035, 0.52), (cx + 0.03, 0.7), (cx - 0.03, 0.7)], tone=PAPER, width=0.7)
    a.ellipse(cx, 0.61, 0.07, 0.03, tone=SHADE, width=0.7)
    # stepped round foot
    a.shape([(cx - 0.1, 0.7), (cx + 0.1, 0.7), (cx + 0.12, 0.76), (cx - 0.12, 0.76)], tone=PAPER, width=0.7)
    a.shape([(cx - 0.12, 0.76), (cx + 0.12, 0.76), (cx + 0.22, 0.86), (cx + 0.22, 0.9), (cx - 0.22, 0.9), (cx - 0.22, 0.86)], tone=SHADE, width=0.8)
    a.line([(cx - 0.2, 0.86), (cx + 0.2, 0.86)], width=0.35)
    a.hatch([(cx + 0.04, 0.5), (cx + 0.3, 0.5), (cx + 0.3, 0.92), (cx + 0.04, 0.92)], angle=50, gap=0.018, width=0.26)


def draw_crate(a):
    a.shape([(0.14, 0.3), (0.86, 0.3), (0.86, 0.88), (0.14, 0.88)])
    a.shape([(0.2, 0.36), (0.8, 0.36), (0.8, 0.82), (0.2, 0.82)], fill=False, width=0.45)
    a.shape([(0.2, 0.78), (0.74, 0.36), (0.8, 0.4), (0.26, 0.82)], tone=SHADE, width=0.5)
    a.hatch([(0.5, 0.28), (0.9, 0.28), (0.9, 0.9), (0.5, 0.9)], angle=48, gap=0.022, width=0.26)
    for (x, y) in ((0.17, 0.33), (0.83, 0.33), (0.17, 0.85), (0.83, 0.85)):
        a.ellipse(x, y, 0.01, 0.01, width=0.4)


# ---------------------------------------------------------------- map landmarks

def landmark(name, draw, w=360, h=420, seed=9):
    a = Art(w, h, seed=seed, stroke=9.0, margin=14)
    draw(a)
    a.save("land_" + name)


def draw_tower(a):
    a.shape([(0.3, 0.93), (0.33, 0.35), (0.67, 0.35), (0.7, 0.93)])
    a.shape([(0.26, 0.35), (0.26, 0.24), (0.33, 0.24), (0.33, 0.29), (0.42, 0.29), (0.42, 0.24), (0.58, 0.24), (0.58, 0.29), (0.67, 0.29), (0.67, 0.24), (0.74, 0.24), (0.74, 0.35)], tone=SHADE)
    a.shape([(0.44, 0.93), (0.44, 0.8), (0.5, 0.75), (0.56, 0.8), (0.56, 0.93)], tone=SHADE, width=0.6)
    a.blot([(0.47, 0.5), (0.53, 0.5), (0.53, 0.6), (0.47, 0.6)])
    a.hatch([(0.52, 0.2), (0.8, 0.2), (0.8, 0.95), (0.52, 0.95)], angle=55, gap=0.035, width=0.3)
    a.line([(0.5, 0.24), (0.5, 0.06)], width=0.5)
    a.shape([(0.5, 0.06), (0.66, 0.1), (0.5, 0.14)], tone=SHADE, width=0.5)


def draw_tree(a):
    a.shape([(0.46, 0.93), (0.47, 0.6), (0.53, 0.6), (0.54, 0.93)], tone=SHADE)
    crown = []
    for i in range(18):
        ang = 2 * math.pi * i / 18
        r = 0.3 + (0.05 if i % 2 == 0 else 0.0)
        crown.append((0.5 + r * math.cos(ang), 0.38 + r * math.sin(ang) * 0.86 * 360 / 420))
    a.shape(crown)
    a.hatch([(0.5, 0.05), (0.95, 0.05), (0.95, 0.7), (0.5, 0.7)], angle=60, gap=0.035, width=0.3)
    for (x, y) in ((0.38, 0.32), (0.55, 0.42), (0.42, 0.5)):
        a.line([(x - 0.04, y), (x, y - 0.03), (x + 0.04, y)], width=0.35)


def draw_cave(a):
    a.shape([(0.06, 0.93), (0.16, 0.55), (0.32, 0.3), (0.5, 0.2), (0.7, 0.28), (0.86, 0.5), (0.95, 0.93)], tone=SHADE)
    a.blot([(0.32, 0.93), (0.34, 0.7), (0.42, 0.56), (0.52, 0.53), (0.62, 0.58), (0.68, 0.72), (0.7, 0.93)])
    a.hatch([(0.6, 0.15), (1.0, 0.15), (1.0, 0.95), (0.6, 0.95)], angle=50, gap=0.035, width=0.3)
    a.line([(0.22, 0.5), (0.3, 0.45)], width=0.35)
    a.line([(0.76, 0.42), (0.82, 0.5)], width=0.35)


def draw_city(a):
    for (x0, x1, top, roof) in ((0.08, 0.38, 0.6, 0.42), (0.62, 0.92, 0.62, 0.44), (0.3, 0.7, 0.45, 0.2)):
        a.shape([(x0, 0.93), (x0, top), ((x0 + x1) / 2, roof), (x1, top), (x1, 0.93)])
        a.shape([(x0 - 0.02, top + 0.01), ((x0 + x1) / 2, roof - 0.02), (x1 + 0.02, top + 0.01)], tone=SHADE, width=0.7, closed=False, fill=False)
        a.hatch([((x0 + x1) / 2, roof), (x1, roof), (x1, top), ((x0 + x1) / 2, top)], angle=50, gap=0.03, width=0.28)
    a.blot([(0.46, 0.93), (0.46, 0.78), (0.54, 0.78), (0.54, 0.93)])
    a.blot([(0.18, 0.72), (0.24, 0.72), (0.24, 0.79), (0.18, 0.79)])
    a.blot([(0.74, 0.74), (0.8, 0.74), (0.8, 0.81), (0.74, 0.81)])


def draw_river(a):
    # a little arched bridge over two waves
    a.shape([(0.06, 0.93), (0.08, 0.62), (0.3, 0.48), (0.5, 0.45), (0.7, 0.48), (0.92, 0.62), (0.94, 0.93), (0.74, 0.93), (0.7, 0.75), (0.5, 0.68), (0.3, 0.75), (0.26, 0.93)])
    for x in (0.2, 0.35, 0.5, 0.65, 0.8):
        a.line([(x, 0.47 + abs(x - 0.5) * 0.35), (x, 0.55 + abs(x - 0.5) * 0.35)], width=0.35)
    a.hatch([(0.5, 0.4), (1.0, 0.4), (1.0, 0.95), (0.5, 0.95)], angle=50, gap=0.035, width=0.28)
    for y in (0.82, 0.9):
        a.line([(0.32, y), (0.4, y - 0.02), (0.48, y), (0.56, y - 0.02), (0.64, y)], width=0.45)


def draw_mountain(a):
    a.shape([(0.04, 0.93), (0.36, 0.2), (0.5, 0.38), (0.62, 0.28), (0.96, 0.93)], tone=PAPER)
    a.shape([(0.36, 0.2), (0.44, 0.33), (0.39, 0.32), (0.34, 0.37), (0.29, 0.33)], tone=PAPER, width=0.5)
    a.hatch([(0.36, 0.15), (1.0, 0.15), (1.0, 0.95), (0.36, 0.95)], angle=55, gap=0.035, width=0.3)


def draw_sign(a):
    a.shape([(0.47, 0.93), (0.47, 0.2), (0.53, 0.2), (0.53, 0.93)], tone=SHADE)
    a.shape([(0.2, 0.25), (0.72, 0.22), (0.82, 0.31), (0.72, 0.4), (0.2, 0.42)])
    a.shape([(0.8, 0.5), (0.3, 0.48), (0.2, 0.57), (0.3, 0.66), (0.8, 0.64)])
    a.line([(0.3, 0.31), (0.6, 0.31)], width=0.3)
    a.line([(0.4, 0.57), (0.7, 0.57)], width=0.3)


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


def icons():
    for name in ("star", "moon", "sun", "eye", "key"):
        a = Art(256, 256, seed=hash(name) % 97, stroke=8.0, margin=0)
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
# Pop-up scenery for the book: each piece is a side-view cut-out that folds up from the page,
# drawn bigger and with more detail than the map landmarks. The river lies flat on the page.

def prop(name, draw, w=520, h=640, seed=31, ground_line=True):
    a = Art(w, h, seed=seed, stroke=10.0, margin=16)
    draw(a)
    if ground_line:
        ground(a, 0.06, 0.94, 0.95)
    a.save("prop_" + name)


def _bricks(a, x0, x1, y0, y1, rows=5, width=0.3):
    for i in range(1, rows):
        y = y0 + (y1 - y0) * i / rows
        a.line([(x0 + 0.01, y), (x1 - 0.01, y + 0.003)], width=width)
        off = 0.5 if i % 2 else 0.0
        for k in range(3):
            x = x0 + (x1 - x0) * (k + off + 0.25) / 3.2
            a.line([(x, y), (x, y + (y1 - y0) / rows * 0.95)], width=width * 0.9)


def draw_p_bridge(a):
    # a humped stone bridge with a railing; the arch shows the water beneath
    a.shape([(0.02, 0.93), (0.06, 0.72), (0.2, 0.58), (0.5, 0.52), (0.8, 0.58), (0.94, 0.72), (0.98, 0.93),
             (0.76, 0.93), (0.72, 0.78), (0.6, 0.7), (0.5, 0.685), (0.4, 0.7), (0.28, 0.78), (0.24, 0.93)])
    # voussoirs around the arch
    for t in range(9):
        ang = math.pi * (0.08 + 0.84 * t / 8)
        cx, cy, rx, ry = 0.5, 0.93, 0.27, 0.245
        x0, y0 = cx - rx * math.cos(ang), cy - ry * math.sin(ang)
        x1, y1 = cx - (rx + 0.05) * math.cos(ang), cy - (ry + 0.05) * math.sin(ang)
        a.line([(x0, y0), (x1, y1)], width=0.45)
    a.line([(0.1, 0.68), (0.25, 0.6), (0.5, 0.56), (0.75, 0.6), (0.9, 0.68)], width=0.35)
    # railing posts and rail
    rail = [(0.06, 0.63), (0.2, 0.5), (0.5, 0.44), (0.8, 0.5), (0.94, 0.63)]
    a.line(rail, width=0.8)
    for (x, y) in ((0.08, 0.7), (0.2, 0.58), (0.35, 0.54), (0.5, 0.52), (0.65, 0.54), (0.8, 0.58), (0.92, 0.7)):
        top = y - 0.08
        a.shape([(x - 0.012, y), (x - 0.012, top), (x + 0.012, top), (x + 0.012, y)], tone=SHADE, width=0.5)
    a.hatch([(0.55, 0.5), (1.0, 0.5), (1.0, 0.95), (0.55, 0.95)], angle=50, gap=0.03, width=0.28)
    # water under the arch
    for y in (0.85, 0.9):
        a.line([(0.3, y), (0.38, y - 0.015), (0.46, y), (0.54, y - 0.015), (0.62, y), (0.7, y - 0.015)], width=0.45)


def draw_p_tree(a):
    # a gnarled bare tree, branches drawn as tapered strokes
    a.shape([(0.42, 0.93), (0.45, 0.62), (0.4, 0.42), (0.47, 0.44), (0.5, 0.55), (0.53, 0.38), (0.58, 0.4), (0.55, 0.62), (0.58, 0.93)], tone=SHADE)
    for seq in ([(0.45, 0.55), (0.3, 0.42), (0.2, 0.3), (0.14, 0.27)], [(0.31, 0.43), (0.28, 0.3)],
                [(0.55, 0.52), (0.7, 0.4), (0.82, 0.32), (0.88, 0.2)], [(0.7, 0.4), (0.76, 0.46)],
                [(0.53, 0.38), (0.56, 0.24), (0.52, 0.12)], [(0.42, 0.42), (0.36, 0.22), (0.4, 0.1)], [(0.56, 0.24), (0.66, 0.16)]):
        a.line(seq, width=1.0)
    a.hatch([(0.5, 0.4), (0.62, 0.4), (0.62, 0.93), (0.5, 0.93)], angle=60, gap=0.022, width=0.28)
    a.line([(0.47, 0.7), (0.5, 0.75), (0.48, 0.82)], width=0.35)
    # roots
    a.shape([(0.32, 0.93), (0.43, 0.86), (0.44, 0.93)], tone=SHADE, width=0.5)
    a.shape([(0.56, 0.93), (0.58, 0.86), (0.7, 0.93)], tone=SHADE, width=0.5)


def draw_p_pine(a):
    a.shape([(0.47, 0.93), (0.47, 0.78), (0.53, 0.78), (0.53, 0.93)], tone=SHADE)
    for i, (top, bottom, half) in enumerate(((0.04, 0.3, 0.16), (0.18, 0.5, 0.25), (0.34, 0.68, 0.33), (0.5, 0.82, 0.4))):
        a.shape([(0.5, top), (0.5 + half, bottom), (0.5 + half * 0.6, bottom - 0.02), (0.5 + half * 0.35, bottom + 0.015),
                 (0.5, bottom - 0.01), (0.5 - half * 0.35, bottom + 0.015), (0.5 - half * 0.6, bottom - 0.02), (0.5 - half, bottom)])
        a.hatch([(0.5, top), (0.5 + half, bottom), (0.5, bottom)], angle=58, gap=0.026, width=0.28)
    for (x, y) in ((0.42, 0.42), (0.56, 0.6), (0.38, 0.72)):
        a.line([(x, y), (x + 0.03, y + 0.02)], width=0.3)


def draw_p_rock(a):
    a.shape([(0.06, 0.93), (0.1, 0.7), (0.22, 0.5), (0.4, 0.4), (0.58, 0.44), (0.7, 0.58), (0.8, 0.62), (0.92, 0.76), (0.95, 0.93)])
    a.line([(0.4, 0.4), (0.44, 0.62), (0.36, 0.93)], width=0.45)
    a.line([(0.7, 0.58), (0.66, 0.76), (0.72, 0.93)], width=0.4)
    a.hatch([(0.44, 0.4), (1.0, 0.4), (1.0, 0.95), (0.44, 0.95)], angle=52, gap=0.026, width=0.28)
    a.shape([(0.06, 0.93), (0.12, 0.84), (0.2, 0.86), (0.24, 0.93)], tone=SHADE, width=0.5)


def draw_p_tower(a):
    a.shape([(0.28, 0.93), (0.32, 0.3), (0.68, 0.3), (0.72, 0.93)])
    a.shape([(0.24, 0.3), (0.24, 0.19), (0.31, 0.19), (0.31, 0.24), (0.4, 0.24), (0.4, 0.19), (0.47, 0.19), (0.47, 0.24),
             (0.53, 0.24), (0.53, 0.19), (0.6, 0.19), (0.6, 0.24), (0.69, 0.24), (0.69, 0.19), (0.76, 0.19), (0.76, 0.3)], tone=SHADE)
    _bricks(a, 0.31, 0.69, 0.32, 0.92, rows=9, width=0.25)
    a.shape([(0.42, 0.93), (0.42, 0.78), (0.5, 0.72), (0.58, 0.78), (0.58, 0.93)], tone=SHADE, width=0.7)
    a.line([(0.5, 0.73), (0.5, 0.93)], width=0.35)
    a.blot([(0.47, 0.42), (0.53, 0.42), (0.53, 0.52), (0.47, 0.52)])
    a.blot([(0.47, 0.58), (0.53, 0.58), (0.53, 0.66), (0.47, 0.66)])
    a.hatch([(0.52, 0.18), (0.8, 0.18), (0.8, 0.95), (0.52, 0.95)], angle=55, gap=0.03, width=0.28)
    a.line([(0.5, 0.19), (0.5, 0.04)], width=0.55)
    a.shape([(0.5, 0.04), (0.66, 0.075), (0.5, 0.11)], tone=SHADE, width=0.5)


def draw_p_gate(a):
    # two square towers and a portcullised arch
    for x0, x1 in ((0.04, 0.3), (0.7, 0.96)):
        a.shape([(x0, 0.93), (x0, 0.2), (x0 + 0.04, 0.2), (x0 + 0.04, 0.14), (x0 + 0.09, 0.14), (x0 + 0.09, 0.2), (x1 - 0.09, 0.2), (x1 - 0.09, 0.14),
                 (x1 - 0.04, 0.14), (x1 - 0.04, 0.2), (x1, 0.2), (x1, 0.93)])
        _bricks(a, x0, x1, 0.22, 0.92, rows=8, width=0.24)
        a.blot([((x0 + x1) / 2 - 0.02, 0.36), ((x0 + x1) / 2 + 0.02, 0.36), ((x0 + x1) / 2 + 0.02, 0.46), ((x0 + x1) / 2 - 0.02, 0.46)])
    a.shape([(0.3, 0.93), (0.3, 0.34), (0.7, 0.34), (0.7, 0.93), (0.62, 0.93), (0.62, 0.6), (0.56, 0.5), (0.5, 0.48), (0.44, 0.5), (0.38, 0.6), (0.38, 0.93)], tone=SHADE)
    a.blot([(0.38, 0.93), (0.38, 0.6), (0.44, 0.5), (0.5, 0.48), (0.56, 0.5), (0.62, 0.6), (0.62, 0.93), (0.6, 0.93), (0.6, 0.62), (0.4, 0.62), (0.4, 0.93)])
    for x in (0.44, 0.5, 0.56):
        a.line([(x, 0.52), (x, 0.84)], width=0.6)
    for y in (0.62, 0.72, 0.82):
        a.line([(0.4, y), (0.6, y)], width=0.5)
    a.hatch([(0.7, 0.1), (1.0, 0.1), (1.0, 0.95), (0.7, 0.95)], angle=55, gap=0.03, width=0.28)


def draw_p_wall_ruin(a):
    a.shape([(0.06, 0.93), (0.06, 0.36), (0.14, 0.3), (0.2, 0.36), (0.26, 0.24), (0.34, 0.3), (0.4, 0.2), (0.48, 0.42), (0.56, 0.5),
             (0.64, 0.46), (0.7, 0.6), (0.8, 0.66), (0.86, 0.62), (0.92, 0.74), (0.92, 0.93)])
    _bricks(a, 0.06, 0.92, 0.3, 0.92, rows=7, width=0.26)
    a.blot([(0.22, 0.5), (0.3, 0.5), (0.3, 0.64), (0.22, 0.64)])
    a.hatch([(0.5, 0.4), (0.95, 0.4), (0.95, 0.95), (0.5, 0.95)], angle=52, gap=0.028, width=0.28)
    for (x, y, r) in ((0.78, 0.9, 0.04), (0.88, 0.88, 0.03), (0.66, 0.91, 0.025)):
        a.ellipse(x, y, r, r * 0.7, tone=SHADE, width=0.5)
    a.pencil([(0.4, 0.2), (0.44, 0.28), (0.4, 0.34)], width=0.4, value=160)


def draw_p_house(a):
    a.shape([(0.14, 0.93), (0.14, 0.5), (0.86, 0.5), (0.86, 0.93)])
    a.shape([(0.06, 0.52), (0.5, 0.12), (0.94, 0.52)], tone=SHADE)
    for y in (0.24, 0.32, 0.4, 0.48):
        half = 0.44 * (y - 0.12) / 0.4
        a.line([(0.5 - half, y), (0.5 + half, y)], width=0.35)
    a.shape([(0.66, 0.3), (0.66, 0.14), (0.74, 0.14), (0.74, 0.38)], tone=SHADE, width=0.6)
    a.shape([(0.42, 0.93), (0.42, 0.68), (0.58, 0.68), (0.58, 0.93)], tone=SHADE, width=0.7)
    a.ellipse(0.555, 0.81, 0.008, 0.008, width=0.4)
    for x0 in (0.2, 0.66):
        a.shape([(x0, 0.6), (x0 + 0.14, 0.6), (x0 + 0.14, 0.72), (x0, 0.72)], width=0.6)
        a.line([(x0 + 0.07, 0.6), (x0 + 0.07, 0.72)], width=0.35)
        a.line([(x0, 0.66), (x0 + 0.14, 0.66)], width=0.35)
    a.line([(0.14, 0.62), (0.2, 0.62)], width=0.3)
    a.hatch([(0.5, 0.1), (1.0, 0.1), (1.0, 0.95), (0.5, 0.95)], angle=50, gap=0.03, width=0.28)
    # smoke curl from the chimney
    a.pencil([(0.7, 0.13), (0.68, 0.08), (0.73, 0.05), (0.7, 0.01)], width=0.45, value=150, curve=True)


def draw_p_tent(a):
    a.shape([(0.06, 0.93), (0.5, 0.18), (0.94, 0.93)])
    a.shape([(0.5, 0.18), (0.5, 0.93), (0.34, 0.93), (0.44, 0.6)], tone=SHADE, width=0.6)
    a.blot([(0.5, 0.42), (0.6, 0.93), (0.5, 0.93)])
    for t in (0.33, 0.66):
        a.line([(0.5 - 0.44 * t, 0.18 + 0.75 * t), (0.5 + 0.44 * t, 0.18 + 0.75 * t)], width=0.0001)
    a.hatch([(0.5, 0.18), (0.94, 0.93), (0.5, 0.93)], angle=55, gap=0.03, width=0.28)
    # stripes down the canvas
    for x in (0.28, 0.72):
        a.line([(0.5, 0.2), (x, 0.93)], width=0.4)
    a.line([(0.5, 0.18), (0.5, 0.04)], width=0.55)
    a.shape([(0.5, 0.04), (0.66, 0.07), (0.5, 0.1)], tone=SHADE, width=0.5)
    a.line([(0.06, 0.93), (0.0, 0.95)], width=0.4)
    a.line([(0.94, 0.93), (1.0, 0.95)], width=0.4)


def draw_p_campfire(a):
    # logs crossed under a tall three-tongued flame
    a.shape([(0.14, 0.9), (0.18, 0.82), (0.82, 0.7), (0.86, 0.78)], tone=SHADE, width=0.8)
    a.shape([(0.14, 0.72), (0.18, 0.66), (0.86, 0.86), (0.82, 0.93)], tone=SHADE, width=0.8)
    for (x, y) in ((0.16, 0.86), (0.84, 0.74), (0.16, 0.69), (0.84, 0.9)):
        a.ellipse(x, y, 0.03, 0.04, width=0.5)
    a.shape([(0.28, 0.78), (0.3, 0.55), (0.38, 0.42), (0.4, 0.55), (0.46, 0.3), (0.5, 0.06), (0.56, 0.28), (0.6, 0.48),
             (0.64, 0.36), (0.72, 0.58), (0.72, 0.78)])
    a.shape([(0.4, 0.78), (0.42, 0.6), (0.5, 0.36), (0.56, 0.58), (0.6, 0.78)], tone=SHADE, width=0.6)
    a.blot([(0.46, 0.78), (0.48, 0.66), (0.5, 0.56), (0.53, 0.66), (0.54, 0.78)])
    for (x, y) in ((0.24, 0.3), (0.76, 0.22), (0.66, 0.12)):
        a.ellipse(x, y, 0.012, 0.012, width=0.4)
    for (x, y) in ((0.06, 0.93), (0.22, 0.93), (0.78, 0.93), (0.94, 0.93)):
        a.ellipse(x, y - 0.02, 0.05, 0.035, tone=SHADE, width=0.6)


def draw_p_statue(a):
    # a cloaked knight raising a sword, shield at the hip, on a stepped plinth
    a.shape([(0.2, 0.93), (0.2, 0.86), (0.26, 0.86), (0.26, 0.72), (0.74, 0.72), (0.74, 0.86), (0.8, 0.86), (0.8, 0.93)], tone=SHADE)
    _bricks(a, 0.26, 0.74, 0.72, 0.86, rows=2, width=0.24)
    # cloak and body
    a.shape([(0.32, 0.72), (0.34, 0.52), (0.36, 0.38), (0.42, 0.33), (0.58, 0.33), (0.64, 0.38), (0.66, 0.52), (0.68, 0.72)])
    a.line([(0.45, 0.36), (0.42, 0.72)], width=0.35)
    a.line([(0.55, 0.36), (0.58, 0.72)], width=0.35)
    a.shape([(0.42, 0.44), (0.58, 0.44), (0.57, 0.5), (0.43, 0.5)], tone=SHADE, width=0.5)
    # helmed head
    a.shape([(0.44, 0.33), (0.44, 0.22), (0.47, 0.18), (0.53, 0.18), (0.56, 0.22), (0.56, 0.33)])
    a.line([(0.45, 0.26), (0.55, 0.26)], width=0.5)
    a.line([(0.5, 0.18), (0.5, 0.32)], width=0.3)
    # raised sword arm
    a.shape([(0.58, 0.37), (0.68, 0.26), (0.71, 0.29), (0.62, 0.41)])
    a.shape([(0.685, 0.27), (0.7, 0.03), (0.735, 0.03), (0.715, 0.27)], tone=SHADE, width=0.6)
    a.line([(0.65, 0.255), (0.77, 0.255)], width=0.7)
    # kite shield
    a.shape([(0.3, 0.46), (0.44, 0.46), (0.44, 0.58), (0.37, 0.68), (0.3, 0.58)], tone=PAPER)
    a.line([(0.37, 0.47), (0.37, 0.66)], width=0.35)
    a.line([(0.31, 0.53), (0.43, 0.53)], width=0.35)
    a.hatch([(0.5, 0.15), (0.8, 0.15), (0.8, 0.93), (0.5, 0.93)], angle=58, gap=0.026, width=0.28)
    a.pencil([(0.3, 0.78), (0.4, 0.8)], width=0.35, value=150)


def draw_p_well(a):
    a.shape([(0.2, 0.93), (0.2, 0.62), (0.8, 0.62), (0.8, 0.93)])
    a.ellipse(0.5, 0.62, 0.3, 0.05, tone=SHADE, width=0.8)
    _bricks(a, 0.2, 0.8, 0.64, 0.92, rows=3, width=0.26)
    for x in (0.24, 0.76):
        a.shape([(x - 0.02, 0.62), (x - 0.02, 0.28), (x + 0.02, 0.28), (x + 0.02, 0.62)], tone=SHADE, width=0.6)
    a.shape([(0.12, 0.3), (0.5, 0.1), (0.88, 0.3), (0.82, 0.32), (0.5, 0.16), (0.18, 0.32)], tone=SHADE)
    a.line([(0.24, 0.36), (0.76, 0.36)], width=0.7)
    a.line([(0.5, 0.36), (0.5, 0.48)], width=0.35)
    a.shape([(0.45, 0.48), (0.55, 0.48), (0.54, 0.56), (0.46, 0.56)], tone=SHADE, width=0.5)
    a.hatch([(0.5, 0.6), (0.82, 0.6), (0.82, 0.95), (0.5, 0.95)], angle=52, gap=0.03, width=0.28)


def draw_p_crystal(a):
    shards = [((0.5, 0.06), 0.09, 0.86), ((0.32, 0.3), 0.07, 0.88), ((0.68, 0.34), 0.07, 0.88), ((0.2, 0.56), 0.05, 0.9), ((0.8, 0.58), 0.05, 0.9)]
    for (tip, half, base) in shards:
        x, y = tip
        a.shape([(x, y), (x + half, y + 0.1), (x + half * 0.9, base), (x - half * 0.9, base), (x - half, y + 0.1)])
        a.line([(x, y), (x, base)], width=0.4)
        a.hatch([(x, y), (x + half, y + 0.1), (x + half, base), (x, base)], angle=70, gap=0.022, width=0.26)
    for (x, y) in ((0.42, 0.16), (0.6, 0.2), (0.26, 0.4)):
        a.line([(x - 0.02, y), (x + 0.02, y)], width=0.4)
        a.line([(x, y - 0.02), (x, y + 0.02)], width=0.4)
    a.shape([(0.1, 0.93), (0.16, 0.86), (0.84, 0.86), (0.9, 0.93)], tone=SHADE, width=0.6)


def draw_p_portal(a):
    a.shape([(0.08, 0.93), (0.08, 0.4), (0.2, 0.18), (0.5, 0.08), (0.8, 0.18), (0.92, 0.4), (0.92, 0.93), (0.78, 0.93), (0.78, 0.44), (0.7, 0.28), (0.5, 0.21), (0.3, 0.28), (0.22, 0.44), (0.22, 0.93)])
    for t in range(9):
        ang = math.pi * (0.06 + 0.88 * t / 8)
        a.line([(0.5 - 0.29 * math.cos(ang), 0.5 - 0.3 * math.sin(ang)), (0.5 - 0.42 * math.cos(ang), 0.5 - 0.42 * math.sin(ang))], width=0.4)
    # the rift: an ink-dark opening with a white spiral cut into it
    a.blot([(0.22, 0.93), (0.22, 0.44), (0.3, 0.28), (0.5, 0.21), (0.7, 0.28), (0.78, 0.44), (0.78, 0.93)])
    spiral = []
    for i in range(70):
        t = i / 69 * 3.2 * math.pi
        r = 0.02 + 0.2 * i / 69
        spiral.append((0.5 + r * math.cos(t), 0.56 + r * math.sin(t) * 1.15))
    for p, q in zip(spiral, spiral[1:]):
        x0, y0 = a.P(*p)
        x1, y1 = a.P(*q)
        a.idr.line((x0, y0, x1, y1), fill=0, width=int(a.stroke * 0.45))
    a.hatch([(0.78, 0.1), (1.0, 0.1), (1.0, 0.95), (0.78, 0.95)], angle=55, gap=0.03, width=0.28)


def draw_p_cart(a):
    a.shape([(0.1, 0.62), (0.1, 0.4), (0.18, 0.4), (0.18, 0.5), (0.74, 0.5), (0.74, 0.4), (0.82, 0.4), (0.82, 0.62)], tone=SHADE)
    for x in (0.3, 0.46, 0.62):
        a.line([(x, 0.51), (x, 0.61)], width=0.35)
    a.line([(0.82, 0.58), (0.98, 0.66)], width=0.9)
    for (x, top) in ((0.24, 0.32), (0.44, 0.26)):
        a.shape([(x - 0.08, 0.5), (x - 0.08, top), (x + 0.08, top), (x + 0.08, 0.5)])
        a.line([(x - 0.08, top + 0.06), (x + 0.08, top + 0.06)], width=0.35)
        a.line([(x - 0.08, 0.44), (x + 0.08, 0.44)], width=0.35)
    a.shape([(0.56, 0.5), (0.56, 0.34), (0.72, 0.34), (0.72, 0.5)], tone=SHADE, width=0.7)
    a.line([(0.56, 0.34), (0.72, 0.5)], width=0.4)
    for cx in (0.28, 0.66):
        a.ellipse(cx, 0.78, 0.15, 0.15)
        a.ellipse(cx, 0.78, 0.03, 0.03, tone=SHADE, width=0.6)
        for k in range(6):
            ang = math.pi * k / 3
            a.line([(cx + 0.03 * math.cos(ang), 0.78 + 0.03 * math.sin(ang)), (cx + 0.13 * math.cos(ang), 0.78 + 0.13 * math.sin(ang))], width=0.45)
    a.hatch([(0.5, 0.3), (0.85, 0.3), (0.85, 0.65), (0.5, 0.65)], angle=50, gap=0.028, width=0.28)


def draw_p_barrel(a):
    for (cx, w, top, base) in ((0.38, 0.24, 0.2, 0.93), (0.74, 0.16, 0.5, 0.93)):
        a.shape([(cx - w, base), (cx - w * 1.12, (top + base) / 2), (cx - w, top), (cx + w, top), (cx + w * 1.12, (top + base) / 2), (cx + w, base)])
        a.ellipse(cx, top, w, 0.03, tone=SHADE, width=0.6)
        for t in (0.18, 0.82):
            y = top + (base - top) * t
            a.line([(cx - w * 1.05, y), (cx + w * 1.05, y)], width=0.8)
        for k in (-0.5, 0.0, 0.5):
            a.line([(cx + w * k, top + 0.03), (cx + w * k * 1.12, (top + base) / 2), (cx + w * k, base)], width=0.3)
        a.hatch([(cx, top), (cx + w * 1.2, top), (cx + w * 1.2, base), (cx, base)], angle=60, gap=0.024, width=0.26)


def draw_p_crate(a):
    for (x0, y0, x1, y1) in ((0.06, 0.5, 0.56, 0.93), (0.5, 0.6, 0.94, 0.93), (0.22, 0.14, 0.66, 0.5)):
        a.shape([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])
        a.shape([(x0 + 0.04, y0 + 0.04), (x1 - 0.04, y0 + 0.04), (x1 - 0.04, y1 - 0.04), (x0 + 0.04, y1 - 0.04)], fill=False, width=0.4)
        a.shape([(x0 + 0.04, y1 - 0.07), (x1 - 0.08, y0 + 0.04), (x1 - 0.04, y0 + 0.07), (x0 + 0.08, y1 - 0.04)], tone=SHADE, width=0.45)
        a.hatch([((x0 + x1) / 2, y0), (x1, y0), (x1, y1), ((x0 + x1) / 2, y1)], angle=48, gap=0.026, width=0.26)


def draw_p_banner(a):
    a.shape([(0.28, 0.93), (0.28, 0.06), (0.33, 0.06), (0.33, 0.93)], tone=SHADE)
    a.ellipse(0.305, 0.05, 0.03, 0.03)
    a.line([(0.3, 0.14), (0.78, 0.14)], width=0.8)
    a.shape([(0.36, 0.15), (0.76, 0.15), (0.76, 0.7), (0.56, 0.6), (0.36, 0.7)])
    a.shape([(0.42, 0.24), (0.7, 0.24), (0.7, 0.56), (0.56, 0.5), (0.42, 0.56)], tone=SHADE, width=0.4)
    # a plain device: a tower silhouette
    a.blot([(0.5, 0.46), (0.5, 0.33), (0.53, 0.33), (0.53, 0.36), (0.55, 0.36), (0.55, 0.33), (0.58, 0.33), (0.58, 0.36), (0.6, 0.36), (0.6, 0.33), (0.62, 0.33), (0.62, 0.46)])
    a.hatch([(0.56, 0.14), (0.8, 0.14), (0.8, 0.72), (0.56, 0.72)], angle=60, gap=0.026, width=0.26)
    a.shape([(0.2, 0.93), (0.24, 0.86), (0.38, 0.86), (0.42, 0.93)], tone=SHADE, width=0.5)


def draw_p_signpost(a):
    a.shape([(0.46, 0.93), (0.46, 0.12), (0.54, 0.12), (0.54, 0.93)], tone=SHADE)
    a.shape([(0.44, 0.12), (0.5, 0.06), (0.56, 0.12)], tone=SHADE, width=0.6)
    for (y, d, l) in ((0.2, 1, 0.36), (0.38, -1, 0.34), (0.56, 1, 0.26)):
        x0 = 0.5
        tip = x0 + d * (l + 0.06)
        a.shape([(x0, y), (x0 + d * l, y), (tip, y + 0.06), (x0 + d * l, y + 0.12), (x0, y + 0.12)])
        a.line([(x0 + d * 0.06, y + 0.06), (x0 + d * (l - 0.04), y + 0.06)], width=0.35)
        a.line([(x0 + d * 0.08, y + 0.04), (x0 + d * 0.08, y + 0.08)], width=0.3)
    a.hatch([(0.5, 0.1), (0.6, 0.1), (0.6, 0.93), (0.5, 0.93)], angle=60, gap=0.02, width=0.26)
    a.shape([(0.36, 0.93), (0.42, 0.86), (0.58, 0.86), (0.64, 0.93)], tone=SHADE, width=0.5)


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


def props():
    prop("bridge", draw_p_bridge, w=760, h=480, seed=201)
    prop("tree", draw_p_tree, seed=202)
    prop("pine", draw_p_pine, w=460, h=680, seed=203)
    prop("rock", draw_p_rock, w=560, h=380, seed=204)
    prop("tower", draw_p_tower, w=400, h=760, seed=205)
    prop("gate", draw_p_gate, w=700, h=560, seed=206)
    prop("wall_ruin", draw_p_wall_ruin, w=680, h=520, seed=207)
    prop("house", draw_p_house, w=620, h=600, seed=208)
    prop("tent", draw_p_tent, w=600, h=520, seed=209)
    prop("campfire", draw_p_campfire, w=460, h=460, seed=210)
    prop("statue", draw_p_statue, w=420, h=680, seed=211)
    prop("well", draw_p_well, w=520, h=600, seed=212)
    prop("crystal", draw_p_crystal, w=480, h=560, seed=213)
    prop("portal", draw_p_portal, w=560, h=640, seed=214)
    prop("cart", draw_p_cart, w=640, h=460, seed=215)
    prop("barrel", draw_p_barrel, w=520, h=460, seed=216)
    prop("crate", draw_p_crate, w=520, h=520, seed=217)
    prop("banner", draw_p_banner, w=420, h=680, seed=218)
    prop("signpost", draw_p_signpost, w=520, h=640, seed=219)
    prop_river()


def main():
    os.makedirs(OUT, exist_ok=True)
    if os.environ.get("ONLY"):
        for name in os.environ["ONLY"].split(","):
            globals()[name]()
        return
    skeleton_warrior()
    skeleton_minion()
    skeleton_rogue()
    skeleton_mage()
    standee_blank()
    item("sword", draw_sword, seed=101)
    item("axe", draw_axe, seed=102)
    item("shield", draw_shield, seed=103)
    item("potion", draw_potion, seed=104)
    item("helmet", draw_helmet, seed=105)
    item("bow", draw_bow, seed=106)
    item("staff", draw_staff, seed=107)
    item("chest", draw_chest, w=640, h=560, seed=108)
    item("coin_purse", draw_coin_purse, seed=109)
    item("lantern", draw_lantern, seed=110)
    item("scroll", draw_scroll, seed=111)
    item("relic", draw_relic, seed=112)
    item("crate", draw_crate, w=600, h=560, seed=113)
    landmark("tower", draw_tower)
    landmark("tree", draw_tree)
    landmark("cave", draw_cave, w=420)
    landmark("city", draw_city, w=440)
    landmark("river", draw_river, w=440)
    landmark("mountain", draw_mountain, w=440)
    landmark("sign", draw_sign)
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
    props()


if __name__ == "__main__":
    main()
