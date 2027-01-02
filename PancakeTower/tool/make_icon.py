"""Draws the app icon (art/icon-1024.png) from the game's pancake art."""
import math, os
from PIL import Image, ImageDraw, ImageFilter

here = os.path.dirname(os.path.abspath(__file__))
art = os.path.join(here, "..", "art")
S = 1024
SS = 2  # draw at double size, then shrink

def load(name):
    return Image.open(os.path.join(art, name)).convert("RGBA")

W = S * SS
# Warm sky: peach at the top, strawberry pink at the bottom.
bg = Image.new("RGB", (W, W))
px = bg.load()
top, bottom = (255, 214, 140), (255, 138, 170)
for y in range(W):
    t = y / (W - 1)
    t = t * t * (3 - 2 * t)
    c = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    for x in range(W):
        px[x, y] = c
icon = bg.convert("RGBA")

# Soft sunburst behind the stack.
rays = Image.new("RGBA", (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(rays)
cx, cy = W / 2, W * 0.52
n = 16
for i in range(n):
    a0 = 2 * math.pi * i / n
    a1 = a0 + math.pi / n
    r = W * 1.2
    d.polygon([(cx, cy), (cx + r * math.cos(a0), cy + r * math.sin(a0)),
               (cx + r * math.cos(a1), cy + r * math.sin(a1))], fill=(255, 255, 255, 46))
icon = Image.alpha_composite(icon, rays.filter(ImageFilter.GaussianBlur(W * 0.004)))

glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse([cx - W * 0.42, cy - W * 0.42, cx + W * 0.42, cy + W * 0.42],
                             fill=(255, 250, 225, 170))
icon = Image.alpha_composite(icon, glow.filter(ImageFilter.GaussianBlur(W * 0.07)))

def place(img, width, centre_x, top_y, shadow=True):
    global icon
    h = round(img.height * width / img.width)
    im = img.resize((round(width), h), Image.LANCZOS)
    x = round(centre_x - width / 2)
    y = round(top_y)
    if shadow:
        sh = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        alpha = im.split()[3].point(lambda v: round(v * 0.30))
        sh.paste((120, 55, 40, 255), (x, y + round(W * 0.016)), alpha)
        icon = Image.alpha_composite(icon, sh.filter(ImageFilter.GaussianBlur(W * 0.012)))
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    layer.paste(im, (x, y), im)
    icon = Image.alpha_composite(icon, layer)
    return h

plate, cake, crown = load("plate.png"), load("pancake.png"), load("crown.png")
width = W * 0.68
plate_w = W * 0.90
plate_h = plate.height * plate_w / plate.width
plate_top = W * 0.53
place(plate, plate_w, cx, plate_top)

cake_h = cake.height * width / cake.width
rise = cake_h * 0.21
base_bottom = plate_top + plate_h * 0.60
offsets = [0, 0.016, -0.018, 0.010]
for i, off in enumerate(offsets):
    place(cake, width, cx + W * off, base_bottom - cake_h - i * rise)
# The crowned pancake sits on top.
crown_h = crown.height * width / crown.width
place(crown, width, cx + W * 0.004, base_bottom - crown_h - len(offsets) * rise)

out = icon.convert("RGB").resize((S, S), Image.LANCZOS)
out.save(os.path.join(art, "icon-1024.png"))
print("wrote icon-1024.png")
