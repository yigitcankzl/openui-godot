"""Cards and small overlays for demo v9 (tools/record_demo_v9.sh). No caption strips: v9's words
are the voice-over and YouTube subtitles.

    python3 -I tools/make_v9_cards.py <out_dir> [end_background.png]

Writes 1920x1080 PNGs: the opening card (two states), the code card, the end card, the triptych
backdrop, and transparent full frames for the "2×" badge and the Y/B/C keycaps.
Fonts: Noto Serif Display, Noto Sans and Noto Sans Mono from the system (fonts-noto-core).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1920, 1080
BG = (12, 12, 16)
INK = (240, 236, 226)
MUTED = (138, 138, 148)
ACCENT = (236, 168, 84)
NOTO = "/usr/share/fonts/truetype/noto/"


def font(name, size):
    return ImageFont.truetype(NOTO + name, size)


SERIF = lambda s: font("NotoSerifDisplay-Regular.ttf", s)
SERIF_I = lambda s: font("NotoSerifDisplay-Italic.ttf", s)
SANS = lambda s: font("NotoSans-Regular.ttf", s)
SANS_B = lambda s: font("NotoSans-Bold.ttf", s)
MONO = lambda s: font("NotoSansMono-Regular.ttf", s)


def card():
    return Image.new("RGB", (W, H), BG)


def frame():
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def runs_width(d, runs):
    return sum(d.textlength(t, font=f) for t, f, _ in runs)


def draw_runs(d, y, runs):
    x = (W - runs_width(d, runs)) / 2
    for text, f, colour in runs:
        d.text((x, y), text, font=f, fill=colour)
        x += d.textlength(text, font=f)


def hook(second_line):
    im = card()
    d = ImageDraw.Draw(im)
    draw_runs(d, 380, [("Your AI answers in text.", SERIF(60), MUTED)])
    if second_line:
        draw_runs(d, 500, [("What if it answered with a ", SERIF(84), INK), ("game world", SERIF_I(84), ACCENT),
                           ("?", SERIF(84), INK)])
    return im


def code():
    im = card()
    d = ImageDraw.Draw(im)
    f, fc = MONO(54), MONO(40)
    kw, ty, fn, cm = (198, 120, 221), (229, 192, 123), (97, 175, 239), (106, 112, 126)
    rows = [
        ([("var ", kw), ("view := ", INK), ("OpenUIWorldView", ty), (".", INK), ("new", fn), ("()", INK)], None),
        ([("add_child", fn), ("(view)", INK)], None),
        ([("view.", INK), ("push", fn), ("(chunk)", INK)], "# as the model streams"),
    ]
    # the block is centred on its widest line
    widest = max(sum(d.textlength(t, font=f) for t, _ in row) + (44 + d.textlength(c, font=fc) if c else 0) for row, c in rows)
    x0, y0 = (W - widest) / 2, 400
    for i, (row, comment) in enumerate(rows):
        x, y = x0, y0 + i * 110
        for text, colour in row:
            d.text((x, y), text, font=f, fill=colour)
            x += d.textlength(text, font=f)
        if comment:
            d.text((x + 44, y + 10), comment, font=fc, fill=cm)
    d.text((x0, y0 - 110), "GDScript", font=SANS(34), fill=MUTED)
    return im


def end(background):
    if background and os.path.exists(background):
        im = Image.open(background).convert("RGB").resize((W, H)).filter(ImageFilter.GaussianBlur(16))
        im = Image.blend(im, Image.new("RGB", (W, H), BG), 0.74)
    else:
        im = card()
    d = ImageDraw.Draw(im)
    draw_runs(d, 350, [("OpenUI for Godot", SERIF(124), INK)])
    draw_runs(d, 560, [("github.com/yigitcankzl/openui-godot", SANS(50), ACCENT)])
    draw_runs(d, 650, [("@openuidev", SANS(40), MUTED)])
    return im


PANELS = [(30 + i * 640, 130, 620, 775) for i in range(3)]


def triptych():
    im = card()
    d = ImageDraw.Draw(im)
    for (x, y, w, h), label in zip(PANELS, ["Dungeon", "Pop-up book", "Holo-table"]):
        d.rounded_rectangle([x - 4, y - 4, x + w + 4, y + h + 4], 12, fill=(38, 40, 48))
        f = SERIF(46)
        d.text((x + (w - d.textlength(label, font=f)) / 2, y + h + 26), label, font=f, fill=INK)
    note = "REPLAY of a live answer · one program, three world themes"
    f = SANS(22)
    d.text((W - 30 - d.textlength(note, font=f), H - 44), note, font=f, fill=MUTED)
    return im


def badge_2x():
    im = frame()
    d = ImageDraw.Draw(im)
    f = SANS_B(26)
    w = d.textlength("2×", font=f) + 28
    x, y = W - 30 - w, 96
    d.rounded_rectangle([x, y, x + w, y + 40], 20, fill=ACCENT + (235,))
    d.text((x + 14, y + 3), "2×", font=f, fill=BG)
    return im


def key(letter):
    im = frame()
    d = ImageDraw.Draw(im)
    f = SANS_B(46)
    x, y = (W - 76) / 2, 36
    d.rounded_rectangle([x, y + 6, x + 76, y + 82], 14, fill=(48, 50, 58))
    d.rounded_rectangle([x, y, x + 76, y + 74], 14, fill=INK, outline=(20, 20, 24), width=2)
    d.text((x + 38 - d.textlength(letter, font=f) / 2, y + 5), letter, font=f, fill=BG)
    return im


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    save = lambda im, name: im.save(os.path.join(out, name))
    save(hook(False), "hook-a.png")
    save(hook(True), "hook-b.png")
    save(code(), "code.png")
    save(end(sys.argv[2] if len(sys.argv) > 2 else ""), "end.png")
    save(triptych(), "triptych.png")
    save(badge_2x(), "badge-2x.png")
    for letter in "YBC":
        save(key(letter), "key-%s.png" % letter.lower())
    print("cards:", out)


if __name__ == "__main__":
    main()
