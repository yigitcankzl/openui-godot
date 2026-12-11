"""Title cards, code card, end card, captions and badges for demo v8 (tools/record_demo_v8.sh).

    python3 -I tools/make_v8_cards.py <out_dir> [end_background.png]

Writes 1920x1080 PNGs. Cards are opaque; captions and badges are transparent full frames that
record_demo_v8.sh overlays at 0,0, so every shot gets the same caption style.
Fonts: Noto Sans / Noto Sans Mono from the system (fonts-noto-core).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1920, 1080
BG = (13, 14, 19)
INK = (244, 242, 236)
MUTED = (150, 152, 162)
ACCENT = (242, 165, 65)
LIVE = (226, 64, 58)
FONT_DIR = "/usr/share/fonts/truetype/noto/"


def font(size, kind="Bold"):
    name = {"Bold": "NotoSans-Bold.ttf", "Regular": "NotoSans-Regular.ttf", "Mono": "NotoSansMono-Regular.ttf",
            "MonoBold": "NotoSansMono-Bold.ttf"}[kind]
    return ImageFont.truetype(FONT_DIR + name, size)


def card():
    return Image.new("RGB", (W, H), BG)


def frame():
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def centered(draw, y, text, f, fill):
    w = draw.textlength(text, font=f)
    draw.text(((W - w) / 2, y), text, font=f, fill=fill)


def caption(text):
    """Bottom centre, white on a near-black box."""
    im = frame()
    d = ImageDraw.Draw(im)
    f = font(58)
    # Noto Sans has no arrow glyph; arrows come from DejaVu Sans
    fa = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 54)
    pieces = [(p, f) for p in text.split("→")]
    runs = []
    for i, (p, pf) in enumerate(pieces):
        if i: runs.append(("→", fa))
        runs.append((p, pf))
    w = sum(d.textlength(t, font=rf) for t, rf in runs)
    x0, y1 = (W - w) / 2 - 36, 1036
    d.rounded_rectangle([x0, y1 - 98, x0 + w + 72, y1], 18, fill=(8, 8, 12, 218))
    x = x0 + 36
    for t, rf in runs:
        d.text((x, y1 - 90 + (6 if rf is fa else 0)), t, font=rf, fill=ACCENT if rf is fa else INK)
        x += d.textlength(t, font=rf)
    return im


def badge(parts, x=40, y=36, right=False):
    """Pills from the top left (right=True: ending at x from the right edge): [(text, dot, fill)]."""
    im = frame()
    d = ImageDraw.Draw(im)
    f = font(30)
    if right:
        x = W - x - sum(d.textlength(t, font=f) + (34 if dot else 0) + 56 for t, dot, _ in parts) + 16
    for text, dot, fill in parts:
        w = d.textlength(text, font=f) + (34 if dot else 0)
        d.rounded_rectangle([x, y, x + w + 40, y + 54], 27, fill=fill)
        tx = x + 20
        if dot:
            d.ellipse([tx, y + 17, tx + 20, y + 37], fill=dot)
            tx += 34
        d.text((tx, y + 6), text, font=f, fill=INK if fill[0] < 128 else BG)
        x += w + 56
    return im


def key(letter, label):
    """A keycap and its label, top centre."""
    im = frame()
    d = ImageDraw.Draw(im)
    f, fl = font(52), font(34)
    lw = d.textlength(label, font=fl)
    total = 84 + 22 + lw
    x = (W - total) / 2
    y = 40
    d.rounded_rectangle([x - 18, y - 12, x + total + 22, y + 96], 22, fill=(8, 8, 12, 200))
    d.rounded_rectangle([x, y + 6, x + 84, y + 84], 14, fill=(60, 62, 70), outline=(30, 31, 36), width=3)
    d.rounded_rectangle([x, y, x + 84, y + 76], 14, fill=INK)
    lx = x + 42 - d.textlength(letter, font=f) / 2
    d.text((lx, y + 2), letter, font=f, fill=BG)
    d.text((x + 106, y + 14), label, font=fl, fill=INK)
    return im


def title1():
    im = card()
    d = ImageDraw.Draw(im)
    centered(d, 300, "Your AI answers in text.", font(104), INK)
    # what a text answer looks like: a chat bubble
    f = font(42, "Regular")
    lines = ["Two skeleton knights guard a stone bridge.", "A campfire smoulders by a ruined tower.",
             "Roll to strike."]
    bw = max(d.textlength(t, font=f) for t in lines) + 80
    x0 = (W - bw) / 2
    d.rounded_rectangle([x0, 520, x0 + bw, 520 + 64 * len(lines) + 56], 28, fill=(34, 36, 44))
    for i, t in enumerate(lines):
        d.text((x0 + 40, 548 + 64 * i), t, font=f, fill=MUTED)
    return im


def title2():
    im = card()
    d = ImageDraw.Draw(im)
    centered(d, 360, "What if it answered", font(112), INK)
    centered(d, 510, "with a game world?", font(112), ACCENT)
    return im


def code():
    im = card()
    d = ImageDraw.Draw(im)
    centered(d, 150, "A few lines of GDScript", font(72), INK)
    f, fc = font(50, "Mono"), font(40, "Mono")
    kw, ty, fn, cm = (198, 120, 221), (229, 192, 123), (97, 175, 239), (110, 116, 130)
    rows = [
        [("var ", kw), ("view := ", INK), ("OpenUIWorldView", ty), (".", INK), ("new", fn), ("()", INK)],
        [("add_child", fn), ("(view)", INK)],
        [("view.", INK), ("push", fn), ("(chunk)", INK)],
    ]
    comments = [None, None, "# every chunk the model streams"]
    box = [250, 330, W - 250, 790]
    d.rounded_rectangle(box, 26, fill=(24, 26, 33), outline=(48, 51, 61), width=3)
    for i, row in enumerate(rows):
        x, y = box[0] + 70, box[1] + 70 + i * 120
        for text, colour in row:
            d.text((x, y), text, font=f, fill=colour)
            x += d.textlength(text, font=f)
        if comments[i]:
            d.text((x + 40, y + 8), comments[i], font=fc, fill=cm)
    return im


def end(background):
    if background and os.path.exists(background):
        im = Image.open(background).convert("RGB").resize((W, H)).filter(ImageFilter.GaussianBlur(14))
        im = Image.blend(im, Image.new("RGB", (W, H), BG), 0.72)
    else:
        im = card()
    d = ImageDraw.Draw(im)
    centered(d, 330, "OpenUI for Godot", font(132), INK)
    centered(d, 540, "github.com/yigitcankzl/openui-godot", font(58), ACCENT)
    centered(d, 650, "@openuidev", font(46, "Regular"), MUTED)
    return im


def triptych_bg(labels, panels):
    """The triptych's backdrop: title on top, a label under each panel slot."""
    im = card()
    d = ImageDraw.Draw(im)
    centered(d, 34, "One answer. Any style.", font(84), INK)
    for (x, y, w, h), label in zip(panels, labels):
        d.rounded_rectangle([x - 6, y - 6, x + w + 6, y + h + 6], 16, fill=(40, 42, 52))
        f = font(44)
        lw = d.textlength(label, font=f)
        d.text((x + (w - lw) / 2, y + h + 22), label, font=f, fill=INK)
    return im


TRIPTYCH_PANELS = [(30 + i * 640, 170, 620, 775) for i in range(3)]

CAPTIONS = {
    "ask": "Ask for a scene",
    "stream": "Live model  →  OpenUI Lang  →  Godot nodes",
    "keyy": None,
    "edit": "Edit any part",
    "bake": "Bake it to a real scene file",
    "editor": "Open it in the Godot editor",
    "menus": "Menus too.",
    "menus_theme": "They follow the theme",
    "menus_sheet": "Shops, quest logs, character sheets",
    "games": "Drops into your Godot game",
}


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    save = lambda im, name: im.save(os.path.join(out, name))
    save(title1(), "title1.png")
    save(title2(), "title2.png")
    save(code(), "code.png")
    save(end(sys.argv[2] if len(sys.argv) > 2 else ""), "end.png")
    save(triptych_bg(["Dungeon", "Pop-up book", "Holo-table"], TRIPTYCH_PANELS), "triptych.png")
    for name, text in CAPTIONS.items():
        if text: save(caption(text), "cap-%s.png" % name)
    dark = (10, 10, 14, 215)
    save(badge([("2× speed", None, ACCENT + (255,))], x=30, y=112, right=True), "badge-2x.png")
    save(badge([("REPLAY of the live answer", None, dark)]), "badge-replay.png")
    for name, text in [("city", "Starter Kit City Builder"), ("tps", "TPS Demo"), ("rpg", "Godot Open RPG")]:
        save(badge([(text, None, dark)], y=980), "badge-%s.png" % name)
    save(key("Y", "next theme"), "key-y.png")
    save(key("B", "shop"), "key-b.png")
    save(key("C", "character sheet"), "key-c.png")
    print("cards:", out)


if __name__ == "__main__":
    main()
