#!/usr/bin/env python3
"""UV-mapped container panel atlas (visual-atlas-dec22).

Replaces world-triplanar livery skin on the real container model:
triplanar could never carry side branding (lettering would repeat
by world position, not per box) and half-length containers squashed
it. Panel UVs are baked per-vertex in arena_neon.gd
(_bake_container_uv_ao) into these regions; keep in sync:

  side  (0,0,1024,384)     full 6.1 m side, big TRYHARDS lettering
  half  (0,384,512,384)    3.05 m half side, compact THL branding
  door  (512,384,512,384)  door end: split, ribs, plates, chevrons
  back  (0,768,512,256)    blank end wall
  roof  (512,768,256,256)  roof ribs
  pad   (768,768,256,256)  hardware UV pad (flat, near-white)

Albedo is luminance-only (mean ~0.58 panel) so vertex tints carry
the livery; lettering is painted at 1.0 with a dark keyline, and
the container material lifts tint x1.28, so letters read ~72%
brighter than the panel in the same hue (tone-on-tone fleet
branding) instead of vanishing at the old 0.90-mean skin.
Base detail: Poly Haven Container Side (CC0, Dimitrios Savva)
luminance derivative already vendored as container_livery_512.jpg;
normal/roughness from the same CC0 set. Lettering is original
(Barlow Condensed, OFL, in repo). No yellow anywhere.
"""
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 1024
rng = np.random.default_rng(20261222)
FONT = "fonts/BarlowCondensed-Bold.ttf"
FONT_M = "fonts/BarlowCondensed-SemiBold.ttf"

livery = Image.open("assets/textures/container_livery_512.jpg").convert("L")
nor_src = Image.open(
    "assets/textures/polyhaven/container_side_nor_gl_512.jpg").convert("RGB")
rough_src = Image.open(
    "assets/textures/polyhaven/container_side_rough_512.jpg").convert("L")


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


def rib_ao(w, h, ribs, depth=0.16):
    """Vertical corrugation AO: dark valleys, lit crowns."""
    x = np.linspace(0, ribs, w, endpoint=False)
    phase = np.abs((x % 1.0) - 0.5) * 2.0          # 0 valley, 1 crown
    f = 1.0 - depth * (1.0 - phase ** 1.5)
    return np.repeat(f[None, :], h, axis=0)


def grime(w, h, seed, base_grad=0.30):
    r = np.random.default_rng(seed)
    g = np.ones((h, w))
    # Base-rail grime gradient + top rail shadow.
    yy = np.linspace(0, 1, h)[:, None]
    g *= 1.0 - base_grad * np.clip((yy - 0.78) / 0.22, 0, 1) ** 1.5
    g *= 1.0 - 0.18 * np.clip((0.07 - yy) / 0.07, 0, 1)
    # Rust weep streaks running down from random heights.
    for _ in range(46):
        cx = r.integers(0, w)
        y0 = r.integers(0, h // 2)
        length = r.integers(h // 4, h)
        width = r.uniform(1.0, 4.0)
        strength = r.uniform(0.05, 0.20)
        xs = np.arange(w)
        fall = np.exp(-((xs - cx) ** 2) / (2 * width ** 2))
        ys = np.arange(h)
        vfall = np.clip(1.0 - (ys - y0) / max(length, 1), 0, 1)
        vfall[ys < y0] = 0
        g -= strength * np.outer(vfall, fall)
    g += r.normal(0, 0.008, (h, w))
    return g


def panel_region(w, h, ribs, seed, tiles_x):
    base = np.asarray(tile(livery, w, h, tiles_x, h / 384.0),
                      dtype=np.float64) / 255.0
    # Livery mean 0.90 -> panel mean ~0.70 so 1.0 lettering pops.
    g = 0.58 + (base - 0.90) * 1.15
    g *= rib_ao(w, h, ribs)
    g *= grime(w, h, seed)
    # Painted top/bottom rails + corner posts (dark bands).
    g[:int(h * 0.055), :] *= 0.62
    g[int(h * 0.945):, :] *= 0.55
    post = max(6, int(w * 0.018))
    g[:, :post] *= 0.60
    g[:, -post:] *= 0.60
    return np.clip(g, 0, 1)


def text(draw, xy, s, size, fill, anchor="mm", spacing=0, bold=True):
    f = ImageFont.truetype(FONT if bold else FONT_M, size)
    if spacing:
        # Manual letterspacing for the big fleet word.
        widths = [draw.textlength(c, font=f) for c in s]
        total = sum(widths) + spacing * (len(s) - 1)
        x = xy[0] - total / 2
        for c, cw in zip(s, widths):
            draw.text((x + cw / 2, xy[1]), c, font=f, fill=fill,
                      anchor="mm")
            x += cw + spacing
    else:
        draw.text(xy, s, font=f, fill=fill, anchor=anchor)


def lettering(img, cx, cy, word, size, spacing=6):
    d = ImageDraw.Draw(img)
    # Dark keyline offset down-right, then near-white face. The
    # keyline is what survives mip blur at lane distance.
    text(d, (cx + 3, cy + 4), word, size, 38, spacing=spacing)
    text(d, (cx, cy), word, size, 255, spacing=spacing)


alb = np.zeros((S, S))
nor = np.zeros((S, S, 3))
nor[:] = (128, 128, 255)
rough = np.full((S, S), 0.66)


def put(region, g):
    x, y, w, h = region
    alb[y:y + h, x:x + w] = g


def put_maps(region, tiles_x, ribs):
    x, y, w, h = region
    n = np.asarray(tile(nor_src, w, h, tiles_x, h / 384.0),
                   dtype=np.float64)
    # Blend scan normal toward flat: geometry ribs + painted AO
    # already model the corrugation; full scan normal double-shades.
    n = 128 + (n - 128) * 0.55
    nor[y:y + h, x:x + w] = n
    r = np.asarray(tile(rough_src, w, h, tiles_x, h / 384.0),
                   dtype=np.float64) / 255.0
    rough[y:y + h, x:x + w] = 0.58 + r * 0.30


SIDE = (0, 0, 1024, 384)
HALF = (0, 384, 512, 384)
DOOR = (512, 384, 512, 384)
BACK = (0, 768, 512, 256)
ROOF = (512, 768, 256, 256)
PAD = (768, 768, 256, 256)

# --- Full side: 25.4 ribs over 6.1 m, livery tile 1.9 m -> 3.21x.
put(SIDE, panel_region(1024, 384, 25.4, 11, 3.21))
put_maps(SIDE, 3.21, 25.4)
img = Image.fromarray((alb * 255).astype(np.uint8))
lettering(img, 512, 168, "TRYHARDS", 178, spacing=10)
d = ImageDraw.Draw(img)
text(d, (512, 292), "CONTAINER LINES", 44, 235, spacing=14)
text(d, (512, 332), "THLU 221768  MAX GROSS 30480 KG", 30, 210,
     spacing=3, bold=False)
text(d, (968, 52), "22G1", 34, 220, bold=False)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Half side: 12.7 ribs over 3.05 m.
put(HALF, panel_region(512, 384, 12.7, 22, 1.6))
put_maps(HALF, 1.6, 12.7)
img = Image.fromarray((alb * 255).astype(np.uint8))
lettering(img, 256, 384 + 158, "THL", 190, spacing=8)
d = ImageDraw.Draw(img)
text(d, (256, 384 + 282), "TRYHARDS LINES", 40, 235, spacing=6)
text(d, (256, 384 + 324), "THLU 104512  10FT", 30, 210, spacing=3,
     bold=False)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Door end: painted split/ribs/plates under real rod hardware.
g = panel_region(512, 384, 8, 33, 1.28)
g[:, 252:260] *= 0.45                       # centre door split
for rx in (70, 180, 332, 442):              # rod shadow lines
    g[:, rx - 3:rx + 3] *= 0.72
put(DOOR, g)
put_maps(DOOR, 1.28, 8)
img = Image.fromarray((alb * 255).astype(np.uint8))
d = ImageDraw.Draw(img)
text(d, (512 + 256, 384 + 58), "THLU 221768", 44, 240, spacing=4)
# CSC/data plates either side of the split.
for px in (512 + 118, 512 + 394):
    d.rectangle([px - 52, 384 + 150, px + 52, 384 + 238], fill=205)
    for i in range(5):
        yy = 384 + 166 + i * 15
        d.line([px - 40, yy, px + 40 - (i % 3) * 18, yy], fill=70,
               width=4)
# Off-white/charcoal chevron band at the sill (never yellow).
for i in range(8):
    x0 = 512 + i * 64
    d.polygon([(x0, 384 + 384), (x0 + 32, 384 + 338),
               (x0 + 64, 384 + 384)], fill=225 if i % 2 == 0 else 45)
alb = np.asarray(img, dtype=np.float64) / 255.0

# --- Back end + roof + hardware pad.
put(BACK, panel_region(512, 256, 8, 44, 1.28))
put_maps(BACK, 1.28, 8)
img = Image.fromarray((alb * 255).astype(np.uint8))
d = ImageDraw.Draw(img)
text(d, (256, 768 + 52), "THLU 221768", 38, 225, spacing=4)
alb = np.asarray(img, dtype=np.float64) / 255.0

g = panel_region(256, 256, 10, 55, 1.0)
g *= 0.92                                   # roof dust film
put(ROOF, g)
put_maps(ROOF, 1.0, 10)

alb[768:, 768:] = 0.94                      # hardware pad
rough[768:, 768:] = 0.42
# Pad normal stays flat (128,128,255) from init.

# Weather the lettering back into the paint: speckle + streaks
# over everything, so print does not read as a fresh sticker.
wear = rng.random((S, S))
alb = np.where(wear < 0.012, alb * 0.55, alb)
alb = np.clip(alb + rng.normal(0, 0.006, (S, S)), 0, 1)

Image.fromarray((alb * 255).astype(np.uint8)).save(
    "assets/textures/container_atlas_1k.jpg", quality=88)
Image.fromarray(np.clip(nor, 0, 255).astype(np.uint8)).save(
    "assets/textures/container_atlas_nor_1k.jpg", quality=88)
Image.fromarray((np.clip(rough, 0, 1) * 255).astype(np.uint8)).resize(
    (512, 512), Image.LANCZOS).save(
    "assets/textures/container_atlas_rough_512.jpg", quality=88)
print("atlas written; albedo mean %.3f" % alb.mean())
