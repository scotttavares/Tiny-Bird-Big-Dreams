"""Draws the Game Center achievement pictures in badges/ from catalog.json (needs Pillow)."""
import json, math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
SIZE = 1024
FONT = sys.argv[1] if len(sys.argv) > 1 else "C:/Windows/Fonts/segoeuib.ttf"

def rgb(h): return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))
def mix(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

def badge(item):
    c = rgb(item["color"])
    img = Image.new("RGB", (SIZE, SIZE))
    px = img.load()
    dark, mid = (9, 13, 22), mix((19, 28, 49), c, 0.18)
    for y in range(SIZE):
        for x in range(SIZE):
            d = min(1.0, math.hypot(x - SIZE / 2, y - SIZE * 0.45) / (SIZE * 0.75))
            px[x, y] = mix(mid, dark, d)
    glow = Image.new("RGB", (SIZE, SIZE))
    ImageDraw.Draw(glow).ellipse((182, 182, 842, 842), fill=mix((0, 0, 0), c, 0.55))
    img = Image.composite(img, Image.blend(img, glow.filter(ImageFilter.GaussianBlur(70)), 0.9), Image.new("L", (SIZE, SIZE), 0))
    orb = Image.new("RGB", (SIZE, SIZE)); op = orb.load()
    mask = Image.new("L", (SIZE * 2, SIZE * 2), 0)
    ImageDraw.Draw(mask).ellipse((424, 424, 1624, 1624), fill=255)
    mask = mask.resize((SIZE, SIZE), Image.LANCZOS)
    for y in range(200, 824):
        for x in range(200, 824):
            d = min(1.0, math.hypot(x - 420, y - 400) / 520)
            op[x, y] = mix(mix(c, (255, 255, 255), 0.35), mix(c, (0, 0, 0), 0.55), d ** 1.3)
    img.paste(orb, (0, 0), mask)
    shine = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(shine).ellipse((300, 262, 560, 420), fill=150)
    shine = shine.rotate(24, center=(430, 340)).filter(ImageFilter.GaussianBlur(18))
    img.paste((255, 255, 255), (0, 0), shine)
    d = ImageDraw.Draw(img)
    d.ellipse((212, 212, 812, 812), outline=mix(c, (255, 255, 255), 0.6), width=8)
    mark = item["mark"]
    if mark == "bullseye":
        for r, col in ((190, (255, 255, 255)), (130, mix(c, (0, 0, 0), 0.25)), (70, (255, 255, 255))):
            d.ellipse((512 - r, 512 - r, 512 + r, 512 + r), fill=col)
    else:
        size = 300 if len(mark) <= 2 else 230 if len(mark) == 3 else 170
        font = ImageFont.truetype(FONT, size)
        box = d.textbbox((0, 0), mark, font=font)
        x, y = 512 - (box[0] + box[2]) / 2, 520 - (box[1] + box[3]) / 2
        d.text((x + 6, y + 8), mark, font=font, fill=mix(c, (0, 0, 0), 0.7))
        d.text((x, y), mark, font=font, fill=(255, 255, 255))
    img.save(os.path.join(HERE, "badges", item["id"] + ".png"), optimize=True)

for a in json.load(open(os.path.join(HERE, "catalog.json")))["achievements"]:
    badge(a)
