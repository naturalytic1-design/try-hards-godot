#!/usr/bin/env python3
"""Signage/decal atlas for ArenaNeon (map visual pass, 2026-12-21).
Original yard signage drawn with the repo's Barlow Condensed (OFL).
No external art: every marking is generated here, seeded weathering.
Output: assets/textures/signage_atlas.png (1024x1024, RGBA).
Region rects MUST match SIGNAGE_REGIONS in scripts/arena_neon.gd."""
import random, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.join(os.path.dirname(__file__), "..")
FONT = os.path.join(ROOT, "fonts", "BarlowCondensed-Bold.ttf")
FONT_M = os.path.join(ROOT, "fonts", "BarlowCondensed-SemiBold.ttf")
OUT = os.path.join(ROOT, "assets", "textures", "signage_atlas.png")
W = H = 1024
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
rng = random.Random(20261221)
WHITE = (232, 229, 218, 188)  # visual2: faded stencil paint, not fresh white
CHAR = (32, 33, 36, 255)
RED = (178, 34, 28, 255)

def font(size, bold=True):
    return ImageFont.truetype(FONT if bold else FONT_M, size)

def text(x, y, s, size, fill=WHITE, anchor="la", spacing=0, bold=True):
    d.text((x, y), s, font=font(size, bold), fill=fill, anchor=anchor,
           stroke_width=0)

def code_block(x, y, prefix, number, check):
    # visual2: smaller, lower-alpha unit codes (reference codes are
    # modest stencils, not billboards).
    text(x + 30, y + 16, prefix, 54)
    text(x + 30, y + 76, f"{number}  {check}", 50)
    text(x + 30, y + 134, "MAX GROSS 30480 KG   TARE 2180 KG", 25,
         (232, 229, 218, 148))

code_block(0, 0, "THCU", "482913", "7")
code_block(512, 0, "BEAU", "774310", "9")
code_block(0, 256, "EGLU", "221768", "5")

# Hazard band: off-white / charcoal diagonal (no yellow, house rule).
hx, hy, hw, hh = 512, 256, 512, 96
haz = Image.new("RGBA", (hw, hh), (54, 55, 57, 235))  # visual2: muted charcoal
hd = ImageDraw.Draw(haz)
for i in range(-2, 14):
    x0 = i * 64
    hd.polygon([(x0, hh), (x0 + 32, hh), (x0 + 32 + hh, 0),
                (x0 + hh, 0)], fill=(196, 193, 182, 235))  # visual2: dirty off-white, low contrast
img.alpha_composite(haz, (hx, hy))
d = ImageDraw.Draw(img)

# Sector sign: black stencil paint straight on concrete.
sx, sy = 512, 352
d.rectangle([sx + 8, sy + 4, sx + 504, sy + 92],
            fill=(228, 224, 212, 255))
d.rectangle([sx + 8, sy + 4, sx + 504, sy + 92],
            outline=(28, 29, 32, 255), width=5)
text(sx + 24, sy + 8, "SECTOR 7", 68, (28, 29, 32, 255))
d.rectangle([sx + 24, sy + 78, sx + 470, sy + 84], fill=(28, 29, 32, 255))

# KEEP CLEAR red plate.
kx, ky, kw, kh = 0, 448, 384, 192
d.rectangle([kx + 6, ky + 6, kx + kw - 6, ky + kh - 6], fill=RED)
d.rectangle([kx + 18, ky + 18, kx + kw - 18, ky + kh - 18],
            outline=(245, 243, 238, 255), width=6)
text(kx + kw // 2, ky + 26, "KEEP", 66, anchor="ma")
text(kx + kw // 2, ky + 94, "CLEAR", 66, anchor="ma")

# NO ENTRY plate.
nx, ny, nw, nh = 384, 448, 320, 192
d.rectangle([nx + 6, ny + 6, nx + nw - 6, ny + nh - 6],
            fill=(236, 234, 226, 255))
d.ellipse([nx + 105, ny + 14, nx + 215, ny + 124], outline=RED, width=16)
d.rectangle([nx + 122, ny + 58, nx + 198, ny + 80], fill=RED)
text(nx + nw // 2, ny + 130, "NO ENTRY", 52, (28, 29, 32, 255), anchor="ma")

# Harbor logistics plate.
gx, gy, gw, gh = 704, 448, 320, 192
d.rectangle([gx + 6, gy + 6, gx + gw - 6, gy + gh - 6],
            fill=(226, 222, 210, 255))
d.rectangle([gx + 6, gy + 6, gx + gw - 6, gy + 44], fill=CHAR)
text(gx + gw // 2, gy + 10, "HARBOR LOGISTICS", 36, anchor="ma")
text(gx + gw // 2, gy + 56, "BAY 07", 88, (28, 29, 32, 255), anchor="ma")
text(gx + gw // 2, gy + 148, "AUTHORIZED VEHICLES ONLY", 27,
     (28, 29, 32, 230), anchor="ma")

# Ground numbers, big worn paint.
text(128, 648, "07", 230, (236, 233, 224, 158), anchor="ma")
text(384, 648, "12", 230, (236, 233, 224, 158), anchor="ma")

# Oil / grime blotch: layered soft ellipses.
oil = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
od = ImageDraw.Draw(oil)
# visual2 iter2: sparse, broken, mid-dark — iter1 rendered as solid
# black puddle blobs (alpha-scissor makes any solid core read flat).
for i in range(16):
    cx, cy = 128 + rng.gauss(0, 52), 128 + rng.gauss(0, 52)
    r = rng.uniform(14, 52)
    od.ellipse([cx - r, cy - r * 0.7, cx + r, cy + r * 0.7],
               fill=(92, 86, 76, rng.randint(38, 78)))  # dirt-grey, not black
for i in range(5):
    cx, cy = 128 + rng.gauss(0, 30), 128 + rng.gauss(0, 30)
    r = rng.uniform(10, 30)
    od.ellipse([cx - r, cy - r * 0.65, cx + r, cy + r * 0.65],
               fill=(76, 71, 63, rng.randint(70, 108)))
oil = oil.filter(ImageFilter.GaussianBlur(9))
img.alpha_composite(oil, (512, 640))
d = ImageDraw.Draw(img)

# Safety poster.
px, py, pw, ph = 768, 640, 256, 256
d.rectangle([px + 8, py + 8, px + pw - 8, py + ph - 8],
            fill=(214, 96, 26, 255))
d.rectangle([px + 8, py + 8, px + pw - 8, py + 78], fill=CHAR)
text(px + pw // 2, py + 16, "SAFETY", 56, anchor="ma")
text(px + pw // 2, py + 92, "FIRST", 84, anchor="ma")
text(px + pw // 2, py + 182, "WEAR PPE IN YARD", 32, anchor="ma")
text(px + pw // 2, py + 216, "REPORT DAMAGE", 32, anchor="ma")

# Crate stencil.
text(24, 902, "07  LOT 07", 56, (236, 233, 224, 172))
text(24, 966, "THIS SIDE UP", 36, (236, 233, 224, 155))
d.polygon([(330, 966), (352, 918), (374, 966)], fill=(240, 238, 230, 210))

# Barrel label.
bx, by = 384, 896
d.rectangle([bx + 10, by + 14, bx + 310, by + 114],
            fill=(232, 230, 222, 235))
d.rectangle([bx + 10, by + 14, bx + 310, by + 52], fill=RED)
text(bx + 160, by + 15, "FUEL", 32, anchor="ma")
text(bx + 160, by + 58, "87  -  NO SMOKING", 34, (28, 29, 32, 255), anchor="ma")

# Ground direction chevrons.
ax, ay = 704, 896
for i in range(3):
    x0 = ax + 30 + i * 92
    d.polygon([(x0, ay + 24), (x0 + 52, ay + 64), (x0, ay + 104),
               (x0 + 26, ay + 64)], fill=(236, 233, 224, 150))

# Weathering: speckle-erase + vertical streaks, seeded, whole atlas
# (plates get chipped too, like the reference yard).
pxls = img.load()
for _ in range(42000):  # visual2: heavier chipping everywhere
    x, y = rng.randrange(W), rng.randrange(H)
    r, g, b, a = pxls[x, y]
    if a > 0:
        pxls[x, y] = (r, g, b, max(0, a - rng.randint(90, 255)))
for _ in range(240):
    x, y = rng.randrange(W), rng.randrange(H - 90)
    ln = rng.randint(18, 90)
    for yy in range(y, min(H, y + ln)):
        r, g, b, a = pxls[x, yy]
        if a > 0:
            pxls[x, yy] = (r, g, b, max(0, a - 70))

# visual2: hazard strip + codes get a second, heavier wear pass so
# the thin tunnel strip reads as old paint, never a cartoon band.
for _ in range(9000):
    x = rng.randrange(512, 1024); y = rng.randrange(256, 352)
    r, g, b, a = pxls[x, y]
    if a > 0:
        pxls[x, y] = (r, g, b, max(0, a - rng.randint(110, 255)))
for _ in range(26000):  # punch holes in oil so it breaks up
    x = rng.randrange(512, 768); y = rng.randrange(640, 896)
    r, g, b, a = pxls[x, y]
    if a > 0:
        pxls[x, y] = (r, g, b, max(0, a - rng.randint(80, 255)))
for _ in range(7000):
    x = rng.randrange(0, 1024); y = rng.randrange(0, 448)
    r, g, b, a = pxls[x, y]
    if a > 0:
        pxls[x, y] = (r, g, b, max(0, a - rng.randint(90, 255)))

os.makedirs(os.path.dirname(OUT), exist_ok=True)
img.save(OUT, optimize=True)
print("wrote", OUT, os.path.getsize(OUT))
