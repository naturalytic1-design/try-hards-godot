#!/usr/bin/env python3
"""UV-mapped container panel atlas (containers-twin-dec22).

Reference-twin pass (Patrick: containers not same as reference).
The CODM/WZ reference yard is muted: dark navy, burnt orange with
real blue in it, warm cream, rust red, slate blue-grey; small
fleet lettering + unit codes, brown rust weep at the bottom rails,
grime, and SOFT corrugation. The previous atlas was grayscale
(rust could only ever be grey), lettering filled 46% of the side
height, and rib AO + livery contrast + full scan normal stacked
into dark cartoon stripes.

Panel UVs are baked per-vertex in arena_neon.gd
(_bake_container_uv_ao) into these regions; keep in sync:

  side  (0,0,1024,384)     full 6.1 m side, small fleet lettering
  half  (0,384,512,384)    3.05 m half side, compact THL branding
  door  (512,384,512,384)  door end: split, ribs, plates
  back  (0,768,512,256)    blank end wall
  roof  (512,768,256,256)  roof ribs
  pad   (768,768,256,256)  hardware UV pad (flat, near-white)

Albedo is now RGB but stays near-neutral warm (panel mean ~0.60)
so the vertex tint in arena_neon.gd (TINTS x1.55) carries the
livery hue; weathering is painted warm-brown, so under the tint
multiply rust reads dark warm-brown on every colour (properly
brown on cream/orange, grimy shadow-brown on navy) instead of
grey. Lettering is off-white 0.92 with a soft dark keyline:
brighter than the 0.60 panel in-hue on dark boxes, faded
tone-on-tone on cream, like the reference. Weathering is applied
OVER the lettering so print is aged into the paint.
Base detail: Poly Haven Container Side (CC0, Dimitrios Savva)
luminance derivative already vendored as container_livery_512.jpg;
normal/roughness from the same CC0 set. Lettering is original
(Barlow Condensed, OFL, in repo). No yellow anywhere.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont

S = 1024
rng = np.random.default_rng(20261222)
FONT = "fonts/BarlowCondensed-Bold.ttf"
FONT_M = "fonts/BarlowCondensed-SemiBold.ttf"

livery = Image.open("assets/textures/container_livery_512.jpg").convert("L")
nor_src = Image.open(
    "assets/textures/polyhaven/container_side_nor_gl_512.jpg").convert("RGB")
rough_src = Image.open(
    "assets/textures/polyhaven/container_side_rough_512.jpg").convert("L")

# Warm-neutral panel multiplier: keeps cream warm, stops navy
# going electric. Rust/grime colours are absolute atlas RGB.
WARM = np.array([1.02, 1.00, 0.96])
RUST = np.array([0.40, 0.21, 0.12])
RUST_DARK = np.array([0.27, 0.16, 0.10])
GRIME = np.array([0.20, 0.17, 0.14])


def tile(src, w, h, tiles_x, tiles_y=1.0):
    """Tile src into a w x h region; tiles_x repeats across width."""
    tw = int(round(w / tiles_x))
    th = int(round(h / tiles_y))
    small = src.resize((tw, th), Image.LANCZOS)
    out = Image.new(src.mode, (w, h))
    for y in range(0, h, th):
        for x in range(0, w, tw):
            out.paste(small, (x, y))
    return out


def rib_ao(w, h, ribs, depth=0.045):
    """Vertical corrugation AO: soft valleys (reference ribs are
    subtle; geometry + normal already model the profile)."""
    x = np.linspace(0, ribs, w, endpoint=False)
    phase = np.abs((x % 1.0) - 0.5) * 2.0          # 0 valley, 1 crown
    f = 1.0 - depth * (1.0 - phase ** 1.5)
    return np.repeat(f[None, :], h, axis=0)


def blotches(w, h, seed, amp=0.035):
    """Large soft faded-paint patches (low-frequency noise)."""
    r = np.random.default_rng(seed)
    small = r.normal(0, 1, (6, 10)).astype(np.float32)
    img = Image.fromarray(
        ((small - small.min()) / (small.ptp() + 1e-6) * 255).astype(np.uint8))
    big = np.asarray(img.resize((w, h), Image.BICUBIC),
                     dtype=np.float64) / 255.0
    return 1.0 + (big - 0.5) * 2.0 * amp


def panel_region(w, h, ribs, seed, tiles_x):
    """Near-neutral warm panel RGB, mean luminance ~0.60."""
    base = np.asarray(tile(livery, w, h, tiles_x, h / 384.0),
                      dtype=np.float64) / 255.0
    # Livery mean 0.90 with strong rib striping -> compress hard:
    # the scan's own stripes were half the cartoon banding.
    g = 0.60 + (base - 0.90) * 0.34
    g *= rib_ao(w, h, ribs)
    g *= blotches(w, h, seed)
    # Sun-bleach: top of the side fades lighter, bottom dulls.
    yy = np.linspace(0, 1, h)[:, None]
    g *= 1.05 - 0.09 * yy
    # Top rail shadow line only (painted rails weathered later).
    g *= 1.0 - 0.16 * np.clip((0.06 - yy) / 0.06, 0, 1)
    rgb = np.clip(g[:, :, None] * WARM[None, None, :], 0, 1)
    # Corner posts: same paint, grubbier and darker.
    post = max(6, int(w * 0.018))
    rgb[:, :post] = rgb[:, :post] * 0.72 + RUST_DARK * 0.10
    rgb[:, -post:] = rgb[:, -post:] * 0.72 + RUST_DARK * 0.10
    return rgb


def weather(rgb, region, seed, strength=1.0):
    """Rust weep, bottom-rail grime, speckle -- over paint AND
    lettering. region = (x, y, w, h) in atlas pixels."""
    x0, y0, w, h = region
    r = np.random.default_rng(seed)
    sub = rgb[y0:y0 + h, x0:x0 + w]
    yy = np.linspace(0, 1, h)[:, None]
    # Bottom-rail grime gradient with a noisy tide line.
    tide = 0.66 + 0.07 * np.sin(np.linspace(0, 9, w) + seed) \
        + r.normal(0, 0.012, w)
    grad = np.clip((yy - tide[None, :]) / 0.24, 0, 1) ** 1.4
    a = (grad * 0.72 * strength)[:, :, None]
    sub[:] = sub * (1 - a) + GRIME[None, None, :] * a
    # Rust band right at the sill / bottom rail.
    sill = np.clip((yy - 0.90) / 0.10, 0, 1) ** 1.5
    a = (sill * 0.68 * strength)[:, :, None]
    sub[:] = sub * (1 - a) + RUST_DARK[None, None, :] * a
    # Rust weep streaks: mostly from the top rail and mid-panel
    # fittings, running down and fading; a few creep up from sill.
    xs = np.arange(w)
    ys = np.arange(h)
    for _ in range(int(40 * strength)):
        cx = r.integers(0, w)
        from_top = r.random() < 0.55
        y_start = r.integers(0, h // 8) if from_top \
            else r.integers(h // 3, 2 * h // 3)
        length = r.integers(h // 5, h)
        width = r.uniform(1.5, 5.5)
        alpha = r.uniform(0.09, 0.28)
        fall = np.exp(-((xs - cx) ** 2) / (2 * width ** 2))
        vfall = np.clip(1.0 - (ys - y_start) / max(length, 1), 0, 1)
        vfall[ys < y_start] = 0
        m = (alpha * np.outer(vfall, fall))[:, :, None]
        col = RUST if r.random() < 0.7 else RUST_DARK
        sub[:] = sub * (1 - m) + col[None, None, :] * m
    for _ in range(int(24 * strength)):  # upward sill creep
        cx = r.integers(0, w)
        length = r.integers(h // 8, h // 3)
        width = r.uniform(2.0, 6.0)
        alpha = r.uniform(0.14, 0.38)
        fall = np.exp(-((xs - cx) ** 2) / (2 * width ** 2))
        vfall = np.clip(1.0 - (h - ys) / max(length, 1), 0, 1)
        m = (alpha * np.outer(vfall, fall))[:, :, None]
        sub[:] = sub * (1 - m) + RUST[None, None, :] * m
    # Rust speckle clustered low + a little everywhere.
    speck = r.random((h, w))
    low = np.clip((yy - 0.55) / 0.45, 0, 1)
    m = ((speck > 1.0 - 0.022 * strength * (0.25 + low))
         * r.uniform(0.25, 0.6))[:, :, None]
    sub[:] = sub * (1 - m) + RUST_DARK[None, None, :] * m
    # Faint scratches / scuffs (light, sparse).
    img = Image.fromarray((np.clip(sub, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(img)
    for _ in range(int(5 * strength)):
        sx, sy = r.integers(0, w), r.integers(h // 4, h)
        ln = r.integers(14, 60)
        ang = r.uniform(-0.25, 0.25)
        d.line([sx, sy, sx + ln, sy + ln * ang],
               fill=(196, 190, 180), width=1)
    sub[:] = np.asarray(img, dtype=np.float64) / 255.0
    rgb[y0:y0 + h, x0:x0 + w] = sub


def text(draw, xy, s, size, fill, anchor="mm", spacing=0, bold=True):
    f = ImageFont.truetype(FONT if bold else FONT_M, size)
    if spacing:
        widths = [draw.textlength(c, font=f) for c in s]
        total = sum(widths) + spacing * (len(s) - 1)
        x = xy[0] - total / 2
        for c, cw in zip(s, widths):
            draw.text((x + cw / 2, xy[1]), c, font=f, fill=fill,
                      anchor="mm")
            x += cw + spacing
    else:
        draw.text(xy, s, font=f, fill=fill, anchor=anchor)


def lettering(img, cx, cy, word, size, spacing=10):
    """Small fleet word: soft keyline + off-white face (reference
    lettering is ~1/4 of side height, not half of it)."""
    d = ImageDraw.Draw(img)
    text(d, (cx + 2, cy + 3), word, size, (52, 50, 48), spacing=spacing)
    text(d, (cx, cy), word, size, (238, 235, 228), spacing=spacing)


alb = np.zeros((S, S, 3))
nor = np.zeros((S, S, 3))
nor[:] = (128, 128, 255)
rough = np.full((S, S), 0.72)


def put(region, rgb):
    x, y, w, h = region
    alb[y:y + h, x:x + w] = rgb


def put_maps(region, tiles_x):
    x, y, w, h = region
    n = np.asarray(tile(nor_src, w, h, tiles_x, h / 384.0),
                   dtype=np.float64)
    # Blend scan normal well toward flat: geometry ribs + soft AO
    # model the corrugation; full scan normal double-shaded into
    # dark stripes (Patrick's cartoon banding).
    n = 128 + (n - 128) * 0.26
    nor[y:y + h, x:x + w] = n
    r = np.asarray(tile(rough_src, w, h, tiles_x, h / 384.0),
                   dtype=np.float64) / 255.0
    rough[y:y + h, x:x + w] = 0.68 + r * 0.22
    # Grime at the sill is rougher than faded paint.
    yy = np.linspace(0, 1, h)[:, None]
    rough[y:y + h, x:x + w] += 0.14 * np.clip((yy - 0.8) / 0.2, 0, 1)


SIDE = (0, 0, 1024, 384)
HALF = (0, 384, 512, 384)
DOOR = (512, 384, 512, 384)
BACK = (0, 768, 512, 256)
ROOF = (512, 768, 256, 256)
PAD = (768, 768, 256, 256)

# --- Full side: 25.4 ribs over 6.1 m, livery tile 1.9 m -> 3.21x.
put(SIDE, panel_region(1024, 384, 25.4, 11, 3.21))
put_maps(SIDE, 3.21)
img = Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8))
lettering(img, 512, 138, "TRYHARDS", 98, spacing=18)
d = ImageDraw.Draw(img)
text(d, (512, 208), "CONTAINER LINES", 36, (226, 222, 214), spacing=16)
# Unit codes small, where real boxes carry them: top-right type
# code, bottom-left number + weights (reference navy door codes).
text(d, (972, 46), "22G1", 32, (230, 227, 220), bold=False)
text(d, (150, 318), "THLU 221768", 32, (232, 229, 222),
     spacing=3, bold=False)
text(d, (235, 350), "MAX GROSS 30480 KG   TARE 2180 KG", 23,
     (214, 210, 202), spacing=2, bold=False)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Half side: 12.7 ribs over 3.05 m.
put(HALF, panel_region(512, 384, 12.7, 22, 1.6))
put_maps(HALF, 1.6)
img = Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8))
lettering(img, 256, 384 + 132, "THL", 92, spacing=14)
d = ImageDraw.Draw(img)
text(d, (256, 384 + 198), "TRYHARDS LINES", 32, (226, 222, 214),
     spacing=8)
text(d, (128, 384 + 322), "THLU 104512", 28, (232, 229, 222),
     spacing=3, bold=False)
text(d, (140, 384 + 350), "10FT  MAX 15240 KG", 22, (214, 210, 202),
     spacing=2, bold=False)
text(d, (462, 384 + 46), "10G1", 28, (230, 227, 220), bold=False)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Door end: painted split/ribs/plates under real rod hardware.
g = panel_region(512, 384, 8, 33, 1.28)
g[:, 252:260] *= 0.55                       # centre door split
for rx in (70, 180, 332, 442):              # rod shadow lines
    g[:, rx - 3:rx + 3] *= 0.82
put(DOOR, g)
put_maps(DOOR, 1.28)
img = Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(img)
text(d, (512 + 256, 384 + 52), "THLU 221768", 38, (234, 231, 224),
     spacing=4)
text(d, (512 + 256, 384 + 88), "22G1", 26, (222, 218, 210),
     bold=False)
# CSC/data plates either side of the split, small + dull.
for px in (512 + 122, 512 + 390):
    d.rectangle([px - 42, 384 + 168, px + 42, 384 + 232],
                fill=(172, 170, 164))
    for i in range(4):
        yy = 384 + 182 + i * 13
        d.line([px - 32, yy, px + 32 - (i % 3) * 16, yy],
               fill=(104, 102, 98), width=2)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Back end + roof + hardware pad.
put(BACK, panel_region(512, 256, 8, 44, 1.28))
put_maps(BACK, 1.28)
img = Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8))
d = ImageDraw.Draw(img)
text(d, (256, 768 + 46), "THLU 221768", 34, (232, 229, 222),
     spacing=4)
alb = np.asarray(img, dtype=np.float64) / 255.0

g = panel_region(256, 256, 10, 55, 1.0)
g *= 0.94                                   # roof dust film
put(ROOF, g)
put_maps(ROOF, 1.0)

alb[768:, 768:] = 0.94                      # hardware pad
rough[768:, 768:] = 0.46
# Pad normal stays flat (128,128,255) from init.

# Weather everything (over lettering), roof lightly, pad never.
weather(alb, SIDE, 101)
weather(alb, HALF, 202)
weather(alb, DOOR, 303)
weather(alb, BACK, 404, strength=0.8)
weather(alb, ROOF, 505, strength=0.35)
alb = np.clip(alb + rng.normal(0, 0.005, (S, S, 3)), 0, 1)

Image.fromarray((np.clip(alb, 0, 1) * 255).astype(np.uint8)).save(
    "assets/textures/container_atlas_1k.jpg", quality=90)
Image.fromarray(np.clip(nor, 0, 255).astype(np.uint8)).save(
    "assets/textures/container_atlas_nor_1k.jpg", quality=90)
Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8)).resize(
    (512, 512), Image.LANCZOS).save(
    "assets/textures/container_atlas_rough_512.jpg", quality=90)
print("atlas written; albedo mean %.3f" % alb.mean())
