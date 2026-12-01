"""Draws the Run Coach beach background (390x390, original artwork: no photo licensing).

python tools/make_beach.py            -> resources/drawables/beach.png (dimmed for readability)
python tools/make_beach.py --preview  -> also writes beach_preview.png with sample run text
python tools/make_beach.py --photo C:/path/pic.jpg [--preview]  -> use your own photo instead (center-cropped, dimmed)
beach.png is git-ignored, so a personal photo never ends up in the repo. Run this once before building.
"""
import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

W = H = 390
HORIZON = 205      # sky above, ocean below
SHORE = 275        # sand starts here
DIM = 0.62         # brightness for the watch (keeps white text readable, saves AMOLED power)
ROOT = Path(__file__).resolve().parent.parent


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def scene():
    random.seed(7)
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    # Sky: deep blue at the top to light blue at the horizon
    for y in range(HORIZON):
        d.line([(0, y), (W, y)], fill=lerp((18, 92, 196), (135, 200, 245), y / HORIZON))
    # Sun with a soft glow
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    sx, sy = 290, 78
    for r in range(70, 24, -3):
        a = int(90 * (1 - (r - 24) / 46))
        g.ellipse([sx - r, sy - r, sx + r, sy + r], fill=(255, 236, 160, a))
    g.ellipse([sx - 24, sy - 24, sx + 24, sy + 24], fill=(255, 248, 215, 255))
    img.paste(glow, (0, 0), glow)
    # A few soft clouds
    clouds = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    c = ImageDraw.Draw(clouds)
    for cx, cy, s in [(85, 70, 1.0), (175, 120, 0.7), (330, 150, 0.6)]:
        for dx, dy, r in [(-28, 4, 18), (-8, -8, 24), (16, -2, 20), (34, 6, 14), (4, 8, 20)]:
            rr = r * s
            c.ellipse([cx + dx * s - rr, cy + dy * s - rr, cx + dx * s + rr, cy + dy * s + rr], fill=(255, 255, 255, 215))
    img.paste(clouds.filter(ImageFilter.GaussianBlur(3)), (0, 0), clouds.filter(ImageFilter.GaussianBlur(3)))
    # Ocean: turquoise near the horizon to deeper blue near shore, with wave glints
    for y in range(HORIZON, SHORE):
        t = (y - HORIZON) / (SHORE - HORIZON)
        d.line([(0, y), (W, y)], fill=lerp((20, 120, 175), (25, 165, 185), t))
    for _ in range(140):
        y = random.randint(HORIZON + 3, SHORE - 10)
        x = random.randint(0, W)
        ln = random.randint(6, 22) * (0.4 + (y - HORIZON) / (SHORE - HORIZON))
        d.line([(x, y), (x + ln, y)], fill=(170, 225, 240), width=1)
    # Sun reflection on the water
    for y in range(HORIZON + 2, SHORE - 5, 4):
        w = random.randint(8, 26)
        d.line([(sx - w / 2, y), (sx + w / 2, y)], fill=(255, 240, 190), width=2)
    # Foam line where waves meet the sand
    pts = [(x, SHORE + 6 * math.sin(x / 34) + 3 * math.sin(x / 11)) for x in range(0, W + 1, 3)]
    d.polygon(pts + [(W, H), (0, H)], fill=(236, 214, 168))
    d.line(pts, fill=(250, 250, 245), width=5)
    # Sand: warm gradient with a little grain
    top = int(min(p[1] for p in pts)) + 4
    px = img.load()
    for y in range(top, H):
        base = lerp((236, 214, 168), (214, 182, 128), (y - top) / (H - top))
        for x in range(W):
            if px[x, y] == (236, 214, 168):
                n = random.randint(-7, 7)
                px[x, y] = tuple(max(0, min(255, v + n)) for v in base)
    return img


def dim(img):
    return img.point(lambda v: int(v * DIM))


def preview(img):
    p = img.copy()
    d = ImageDraw.Draw(p)
    try:
        big = ImageFont.truetype("seguisb.ttf", 54)
        lab = ImageFont.truetype("seguisb.ttf", 24)
    except OSError:
        big = lab = ImageFont.load_default()
    for text, font, y in [("COACH", lab, 150), ("RUN 2:55 121", big, 195)]:
        tw = d.textlength(text, font=font)
        x = (W - tw) / 2
        for ox in (-2, 0, 2):
            for oy in (-2, 0, 2):
                d.text((x + ox, y + oy), text, font=font, fill=(0, 0, 0), anchor="lm")
        d.text((x, y), text, font=font, fill=(255, 255, 255), anchor="lm")
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, W - 1, H - 1], fill=255)
    out = Image.new("RGB", (W, H), (0, 0, 0))
    out.paste(p, (0, 0), mask)
    return out


if __name__ == "__main__":
    if "--photo" in sys.argv:
        src = Image.open(sys.argv[sys.argv.index("--photo") + 1]).convert("RGB")
        side = min(src.size)
        left = (src.width - side) // 2
        top = (src.height - side) // 2
        art = src.crop((left, top, left + side, top + side)).resize((W, H), Image.LANCZOS)
    else:
        art = scene()
    dst = ROOT / "resources" / "drawables" / "beach.png"
    dim(art).save(dst)
    print("wrote", dst)
    if "--preview" in sys.argv:
        pv = ROOT / "beach_preview.png"
        preview(dim(art)).save(pv)
        print("wrote", pv)
