"""Contact sheet for the in-game Window shots (tools/shoot_gameui.gd).

Top row: the same shop window cropped from each theme's shot. Bottom row: one full in-scene
shot per theme (the shop after a purchase, or the character sheet). Needs Pillow.

    python3 -I tools/gameui_sheet.py <shots dir> <out.jpg> [scene shot name, default buy]
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

THEMES = ["dungeon", "paper", "scifi"]


def main() -> None:
    shots = Path(sys.argv[1])
    out = Path(sys.argv[2])
    scene_shot = sys.argv[3] if len(sys.argv) > 3 else "buy"
    tile_w = 640
    full = [Image.open(shots / f"gameui-{t}-shop.png").convert("RGB") for t in THEMES]
    scale = full[0].width / 1280.0
    # the window docks on the right in the 720p reference frame; crop generously around it
    box = tuple(int(v * scale) for v in (826, 56, 1270, 670))
    crops = [im.crop(box) for im in full]
    crop_h = 620
    scenes = [Image.open(shots / f"gameui-{t}-{scene_shot}.png").convert("RGB") for t in THEMES]
    scene_h = int(tile_w * scenes[0].height / scenes[0].width)
    gap = 8
    label_h = 34
    sheet = Image.new("RGB", (tile_w * 3 + gap * 4, label_h + crop_h + scene_h + gap * 3), (14, 14, 16))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("DejaVuSans-Bold.ttf", 20)
    except OSError:
        font = ImageFont.load_default()
    for i, theme in enumerate(THEMES):
        x = gap + i * (tile_w + gap)
        draw.text((x + 4, 7), theme, fill=(230, 230, 230), font=font)
        # the crop is taller than wide: centre it in its column
        crop_w = int(crop_h * crops[i].width / crops[i].height)
        sheet.paste(crops[i].resize((crop_w, crop_h), Image.LANCZOS), (x + (tile_w - crop_w) // 2, label_h))
        sheet.paste(scenes[i].resize((tile_w, scene_h), Image.LANCZOS), (x, label_h + crop_h + gap))
    sheet.save(out, quality=90)
    print(out)


if __name__ == "__main__":
    main()
